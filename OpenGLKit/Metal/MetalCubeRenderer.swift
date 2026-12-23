//
//  MetalCubeRenderer.swift
//  OpenGLKit
//
//  Metal 版 3D 立方体 —— 对应 CubeRenderer
//  显式 depthStencilState + cullMode，深度附件必须在 pipeline 中声明。
//

#if os(iOS)
import Foundation
import Metal
import simd

final class MetalCubeRenderer: MetalExampleRenderer {
    private var pipeline: MTLRenderPipelineState?
    private var depthState: MTLDepthStencilState?
    private var vertexBuffer: MTLBuffer?
    private var indexBuffer: MTLBuffer?
    private var uniformBuffer: MTLBuffer?
    private var indexCount = 0

    private struct Uniforms {
        var mvp: simd_float4x4 = matrix_identity_float4x4
    }

    private static let msl = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms {
        float4x4 mvp;
    };

    struct VertexOut {
        float4 position [[position]];
        float3 color;
    };

    vertex VertexOut vertexMain(
        const device float *vertices [[buffer(0)]],
        constant Uniforms &u [[buffer(1)]],
        uint vid [[vertex_id]]
    ) {
        int base = int(vid) * 6;
        VertexOut out;
        out.position = u.mvp * float4(vertices[base + 0], vertices[base + 1], vertices[base + 2], 1.0);
        out.color = float3(vertices[base + 3], vertices[base + 4], vertices[base + 5]);
        return out;
    }

    fragment float4 fragmentMain(VertexOut in [[stage_in]]) {
        return float4(in.color, 1.0);
    }
    """

    func setup(device: MTLDevice) throws {
        let library = try MetalSupport.makeLibrary(device: device, source: Self.msl)
        pipeline = try MetalSupport.makePipeline(device: device, library: library, depthEnabled: true)
        depthState = MetalSupport.makeDepthState(device: device)

        let cube = GLGeometry.coloredCube(size: 0.7)
        vertexBuffer = MetalSupport.makeBuffer(device: device, cube.vertices)
        indexBuffer = MetalSupport.makeBuffer(device: device, cube.indices)
        indexCount = cube.indices.count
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
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 1)
        renderPassDescriptor.depthAttachment?.clearDepth = 1.0

        let t = Float(time)
        let model = simd_float4x4.rotation(
            angle: t * 0.7,
            axis: simd_normalize(SIMD3<Float>(1.0, 0.8, 0.35))
        )
        let distance: Float = 4.0 / min(aspect, 1.0)
        let view = simd_float4x4.lookAt(eye: SIMD3<Float>(0, 0, distance), center: .zero, up: SIMD3<Float>(0, 1, 0))
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: aspect, near: 0.1, far: 100)
        var uniforms = Uniforms(mvp: projection * view * model)
        uniformBuffer.contents().copyMemory(from: &uniforms, byteCount: MemoryLayout<Uniforms>.size)

        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depthState)
        MetalSupport.configureRasterizer(encoder: encoder, cullMode: .back, winding: .counterClockwise)
        encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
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
