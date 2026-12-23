//
//  MetalInstancingRenderer.swift
//  OpenGLKit
//
//  Metal 版实例化绘制 —— 对应 InstancingRenderer
//  drawPrimitives(type:vertexStart:vertexCount:instanceCount:) + 每实例 matrix buffer。
//

#if os(iOS)
import Foundation
import Metal
import simd

final class MetalInstancingRenderer: MetalExampleRenderer {
    private let gridSize = 16
    private let spacing: Float = 0.26
    private var instanceCount: Int { gridSize * gridSize }

    private var pipeline: MTLRenderPipelineState?
    private var depthState: MTLDepthStencilState?
    private var vertexBuffer: MTLBuffer?
    private var indexBuffer: MTLBuffer?
    private var instanceBuffer: MTLBuffer?
    private var uniformBuffer: MTLBuffer?
    private var indexCount = 0
    private var instanceMatrices: [simd_float4x4] = []

    /// 每实例数据：16 个 float（列主序 mat4，与 OpenGL 侧完全一致）
    private struct Uniforms {
        var viewProjection: simd_float4x4 = matrix_identity_float4x4
    }

    private static let msl = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms {
        float4x4 viewProjection;
    };

    struct VertexOut {
        float4 position [[position]];
        float3 color;
    };

    // 每个实例一个 mat4（64 字节），由 instanceCount 驱动步进
    vertex VertexOut vertexMain(
        const device float *vertices [[buffer(0)]],
        constant float4x4 *instanceModels [[buffer(1)]],
        constant Uniforms &u [[buffer(2)]],
        uint vid [[vertex_id]],
        uint iid [[instance_id]]
    ) {
        float4x4 model = instanceModels[iid];
        float4 world = model * float4(vertices[vid * 3 + 0], vertices[vid * 3 + 1], vertices[vid * 3 + 2], 1.0);
        float3 offset = model[3].xyz;

        VertexOut out;
        out.position = u.viewProjection * world;
        out.color = float3(
            0.55 + 0.45 * sin(offset.x * 1.9 + 0.4),
            0.55 + 0.45 * sin(offset.z * 1.7 + 2.2),
            0.70 + 0.30 * sin((offset.x + offset.z) * 1.1 + 4.0)
        );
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

        let cube = GLGeometry.cubePositions(size: 0.5)
        vertexBuffer = MetalSupport.makeBuffer(device: device, cube.vertices)
        indexBuffer = MetalSupport.makeBuffer(device: device, cube.indices)
        indexCount = cube.indices.count

        instanceMatrices = [simd_float4x4](repeating: matrix_identity_float4x4, count: instanceCount)
        instanceBuffer = device.makeBuffer(
            length: instanceCount * MemoryLayout<simd_float4x4>.size,
            options: .storageModeShared
        )
        uniformBuffer = device.makeBuffer(length: MemoryLayout<Uniforms>.size, options: .storageModeShared)
    }

    func encode(
        in commandBuffer: MTLCommandBuffer,
        renderPassDescriptor: MTLRenderPassDescriptor,
        drawable: MTLDrawable,
        time: TimeInterval,
        aspect: Float
    ) {
        guard let pipeline, let depthState, let vertexBuffer, let indexBuffer,
              let instanceBuffer, let uniformBuffer else { return }
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 1)
        renderPassDescriptor.depthAttachment?.clearDepth = 1.0

        let t = Float(time)
        updateInstanceMatrices(time: t)
        instanceBuffer.contents().copyMemory(
            from: instanceMatrices,
            byteCount: instanceCount * MemoryLayout<simd_float4x4>.size
        )

        let distance: Float = 6.2 / min(aspect, 1.0)
        let view = simd_float4x4.lookAt(
            eye: SIMD3<Float>(0, distance * 0.48, distance * 0.88),
            center: SIMD3<Float>(0, -0.05, 0),
            up: SIMD3<Float>(0, 1, 0)
        )
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: aspect, near: 0.1, far: 100)
        var uniforms = Uniforms(viewProjection: projection * view)
        uniformBuffer.contents().copyMemory(from: &uniforms, byteCount: MemoryLayout<Uniforms>.size)

        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depthState)
        MetalSupport.configureRasterizer(encoder: encoder, cullMode: .back, winding: .counterClockwise)
        encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(instanceBuffer, offset: 0, index: 1)
        encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 2)
        encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: indexCount,
            indexType: .uint16,
            indexBuffer: indexBuffer,
            indexBufferOffset: 0,
            instanceCount: instanceCount
        )
        encoder.endEncoding()
    }

    private func updateInstanceMatrices(time: Float) {
        let half = Float(gridSize - 1) * 0.5
        let axis = simd_normalize(SIMD3<Float>(0.3, 1.0, 0.2))

        for row in 0..<gridSize {
            for column in 0..<gridSize {
                let index = row * gridSize + column
                let x = (Float(column) - half) * spacing
                let z = (Float(row) - half) * spacing
                let y = sin(x * 1.3 + time * 1.2) * cos(z * 1.1 + time * 0.9) * 0.45
                let angle = time * (0.8 + (x + z) * 0.15) + x * 0.7 + z * 0.4

                instanceMatrices[index] = simd_float4x4.translation(SIMD3<Float>(x, y, z))
                    * simd_float4x4.rotation(angle: angle, axis: axis)
                    * simd_float4x4.scale(0.14)
            }
        }
    }

    func teardown() {
        pipeline = nil
        depthState = nil
        vertexBuffer = nil
        indexBuffer = nil
        instanceBuffer = nil
        uniformBuffer = nil
    }
}
#endif
