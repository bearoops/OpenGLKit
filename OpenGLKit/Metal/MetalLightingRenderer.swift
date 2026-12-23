//
//  MetalLightingRenderer.swift
//  OpenGLKit
//
//  Metal 版 Phong 光照 —— 对应 LightingRenderer
//  MSL 中手动实现法线矩阵的逆转置（或传 CPU 预算好的矩阵）。
//

#if os(iOS)
import Foundation
import Metal
import simd

final class MetalLightingRenderer: MetalExampleRenderer {
    private var pipeline: MTLRenderPipelineState?
    private var depthState: MTLDepthStencilState?
    private var vertexBuffer: MTLBuffer?
    private var indexBuffer: MTLBuffer?
    private var uniformBuffer: MTLBuffer?
    private var indexCount = 0

    /// 与 MSL 的 Uniforms 严格对齐（全部 16 字节对齐）
    private struct Uniforms {
        var model: simd_float4x4 = matrix_identity_float4x4
        var view: simd_float4x4 = matrix_identity_float4x4
        var projection: simd_float4x4 = matrix_identity_float4x4
        var normalMatrix: simd_float4x4 = matrix_identity_float4x4
        var viewPos = SIMD4<Float>(0, 0, 0, 0)
        var lightPos = SIMD4<Float>(0, 0, 0, 0)
        var baseColor = SIMD4<Float>(0.95, 0.62, 0.28, 1)
    }

    private static let msl = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms {
        float4x4 model;
        float4x4 view;
        float4x4 projection;
        float4x4 normalMatrix;
        float4 viewPos;
        float4 lightPos;
        float4 baseColor;
    };

    struct VertexOut {
        float4 position [[position]];
        float3 worldPos;
        float3 normal;
    };

    vertex VertexOut vertexMain(
        const device float *vertices [[buffer(0)]],
        constant Uniforms &u [[buffer(1)]],
        uint vid [[vertex_id]]
    ) {
        int base = int(vid) * 6;
        float4 world = u.model * float4(vertices[base + 0], vertices[base + 1], vertices[base + 2], 1.0);
        float3 n = float3(vertices[base + 3], vertices[base + 4], vertices[base + 5]);
        VertexOut out;
        out.position = u.projection * u.view * world;
        out.worldPos = world.xyz;
        out.normal = (u.normalMatrix * float4(n, 0.0)).xyz;
        return out;
    }

    fragment float4 fragmentMain(
        VertexOut in [[stage_in]],
        constant Uniforms &u [[buffer(1)]]
    ) {
        float3 N = normalize(in.normal);
        float3 L = normalize(u.lightPos.xyz - in.worldPos);
        float3 V = normalize(u.viewPos.xyz - in.worldPos);
        float3 H = normalize(L + V);

        float ambient = 0.16;
        float diffuse = max(dot(N, L), 0.0);
        float specular = pow(max(dot(N, H), 0.0), 64.0);

        float3 color = (ambient + diffuse) * u.baseColor.rgb
                     + specular * float3(1.0, 0.95, 0.86) * 0.75;
        return float4(color, 1.0);
    }
    """

    func setup(device: MTLDevice) throws {
        let library = try MetalSupport.makeLibrary(device: device, source: Self.msl)
        pipeline = try MetalSupport.makePipeline(device: device, library: library, depthEnabled: true)
        depthState = MetalSupport.makeDepthState(device: device)

        let sphere = GLGeometry.sphere(radius: 1.0, rings: 28, sectors: 36)
        vertexBuffer = MetalSupport.makeBuffer(device: device, sphere.vertices)
        indexBuffer = MetalSupport.makeBuffer(device: device, sphere.indices)
        indexCount = sphere.indices.count
        uniformBuffer = device.makeBuffer(length: MemoryLayout<Uniforms>.size, options: .storageModeShared)
    }

    func encode(
        in commandBuffer: MTLCommandBuffer,
        renderPassDescriptor: MTLRenderPassDescriptor,
        drawable: MTLDrawable,
        time: TimeInterval,
        aspect: Float
    ) {
        guard let pipeline, let depthState, let vertexBuffer, let indexBuffer, let uniformBuffer else { return }
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 1)
        renderPassDescriptor.depthAttachment?.clearDepth = 1.0

        let t = Float(time)
        let model = simd_float4x4.rotationY(t * 0.45)
            * simd_float4x4.rotationX(0.35)
            * simd_float4x4.scale(SIMD3<Float>(1.3, 0.85, 1.0))
        let distance: Float = 4.6 / min(aspect, 1.0)
        let eye = SIMD3<Float>(0, 0, distance)
        let view = simd_float4x4.lookAt(eye: eye, center: .zero, up: SIMD3<Float>(0, 1, 0))
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: aspect, near: 0.1, far: 100)
        let lightPos = SIMD3<Float>(3.2 * cos(t * 0.8), 2.6, 3.2 * sin(t * 0.8))

        var uniforms = Uniforms()
        uniforms.model = model
        uniforms.view = view
        uniforms.projection = projection
        uniforms.normalMatrix = model.normalMatrix
        uniforms.viewPos = SIMD4<Float>(eye.x, eye.y, eye.z, 1)
        uniforms.lightPos = SIMD4<Float>(lightPos.x, lightPos.y, lightPos.z, 1)
        uniformBuffer.contents().copyMemory(from: &uniforms, byteCount: MemoryLayout<Uniforms>.size)

        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depthState)
        MetalSupport.configureRasterizer(encoder: encoder, cullMode: .back, winding: .counterClockwise)
        encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
        encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 1)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: indexCount, indexType: .uint16, indexBuffer: indexBuffer, indexBufferOffset: 0)
        encoder.endEncoding()
    }

    func teardown() {
        pipeline = nil
        depthState = nil
        vertexBuffer = nil
        indexBuffer = nil
        uniformBuffer = nil
    }
}
#endif
