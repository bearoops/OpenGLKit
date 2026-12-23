//
//  MetalBlendingRenderer.swift
//  OpenGLKit
//
//  Metal 版混合与半透明 —— 对应 BlendingRenderer
//  混合规则固化在 pipeline state 中，深度写入由 depthStencilState 控制。
//

#if os(iOS)
import Foundation
import Metal
import simd

final class MetalBlendingRenderer: MetalExampleRenderer {
    private struct TranslucentQuad {
        let center: SIMD3<Float>
        let color: SIMD4<Float>
        let rotationSpeed: Float
        let baseAngle: Float
    }

    private let translucentQuads: [TranslucentQuad] = [
        TranslucentQuad(center: SIMD3<Float>(-0.42, 0.12, 0.00), color: SIMD4<Float>(0.98, 0.30, 0.30, 0.62), rotationSpeed: 0.55, baseAngle: 0.0),
        TranslucentQuad(center: SIMD3<Float>(0.42, -0.05, -0.55), color: SIMD4<Float>(0.30, 0.90, 0.50, 0.62), rotationSpeed: -0.45, baseAngle: 0.7),
        TranslucentQuad(center: SIMD3<Float>(0.00, 0.32, 0.55), color: SIMD4<Float>(0.35, 0.55, 1.00, 0.62), rotationSpeed: 0.40, baseAngle: 1.5)
    ]

    private struct DrawParams {
        var mvp: simd_float4x4 = matrix_identity_float4x4
        var color = SIMD4<Float>(1, 1, 1, 1)
    }

    private var pipeline: MTLRenderPipelineState?
    private var depthWriteOn: MTLDepthStencilState?
    private var depthWriteOff: MTLDepthStencilState?
    private var vertexBuffer: MTLBuffer?
    private var indexBuffer: MTLBuffer?
    private var uniformBuffer: MTLBuffer?

    private static let msl = """
    #include <metal_stdlib>
    using namespace metal;

    struct DrawParams {
        float4x4 mvp;
        float4 color;
    };

    vertex float4 vertexMain(
        const device float *vertices [[buffer(0)]],
        constant DrawParams &p [[buffer(1)]],
        uint vid [[vertex_id]]
    ) {
        int base = int(vid) * 3;
        return p.mvp * float4(vertices[base + 0], vertices[base + 1], vertices[base + 2], 1.0);
    }

    fragment float4 fragmentMain(constant DrawParams &p [[buffer(1)]]) {
        return p.color;
    }
    """

    func setup(device: MTLDevice) throws {
        let library = try MetalSupport.makeLibrary(device: device, source: Self.msl)
        pipeline = try MetalSupport.makePipeline(device: device, library: library, depthEnabled: true, blending: true)
        depthWriteOn = MetalSupport.makeDepthState(device: device, writeEnabled: true)
        depthWriteOff = MetalSupport.makeDepthState(device: device, writeEnabled: false)

        let quad = GLGeometry.quad(size: 0.65)
        vertexBuffer = MetalSupport.makeBuffer(device: device, quad.vertices)
        indexBuffer = MetalSupport.makeBuffer(device: device, quad.indices)
        uniformBuffer = device.makeBuffer(length: 256 * 8, options: .storageModeShared)
    }

    private func writeParams(_ params: DrawParams, slot: Int) {
        var copy = params
        // 同一 command buffer 内多次 draw 不能复用同一块 uniform 内存：
        // GPU 在 commit 时才读取，必须为每个 draw 分配独立偏移（256 字节对齐）
        let offset = slot * 256
        uniformBuffer?.contents().advanced(by: offset).copyMemory(from: &copy, byteCount: MemoryLayout<DrawParams>.size)
    }

    func encode(
        in commandBuffer: MTLCommandBuffer,
        renderPassDescriptor: MTLRenderPassDescriptor,
        drawable: MTLDrawable,
        time: TimeInterval,
        aspect: Float
    ) {
        guard let pipeline, let depthWriteOn, let depthWriteOff,
              let vertexBuffer, let indexBuffer, let uniformBuffer else { return }
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 1)
        renderPassDescriptor.depthAttachment?.clearDepth = 1.0

        let t = Float(time)
        let distance: Float = 4.4 / min(aspect, 1.0)
        let view = simd_float4x4.lookAt(eye: SIMD3<Float>(0, 0, distance), center: .zero, up: SIMD3<Float>(0, 1, 0))
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: aspect, near: 0.1, far: 100)

        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder.setRenderPipelineState(pipeline)
        MetalSupport.configureRasterizer(encoder: encoder)
        encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)

        // 1. 不透明背板：写深度
        encoder.setDepthStencilState(depthWriteOn)
        let backdropModel = simd_float4x4.translation(SIMD3<Float>(0, 0, -1.2)) * simd_float4x4.scale(0.95)
        let backdropParams = DrawParams(
            mvp: projection * view * backdropModel,
            color: SIMD4<Float>(0.32, 0.36, 0.44, 1.0)
        )
        writeParams(backdropParams, slot: 0)
        encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
        encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 1)
        drawQuad(encoder: encoder, indexBuffer: indexBuffer)

        // 2. 半透明：关闭深度写入，仍保留深度测试，由远到近排序
        encoder.setDepthStencilState(depthWriteOff)
        let items: [(model: simd_float4x4, color: SIMD4<Float>, viewZ: Float)] = translucentQuads.map { quad in
            let model = simd_float4x4.translation(quad.center)
                * simd_float4x4.rotationZ(quad.baseAngle + quad.rotationSpeed * t)
            let viewPosition = view * model * SIMD4<Float>(0, 0, 0, 1)
            return (model, quad.color, viewPosition.z)
        }.sorted { $0.viewZ < $1.viewZ }

        for (index, item) in items.enumerated() {
            let params = DrawParams(mvp: projection * view * item.model, color: item.color)
            writeParams(params, slot: index + 1)
            encoder.setVertexBuffer(uniformBuffer, offset: (index + 1) * 256, index: 1)
            encoder.setFragmentBuffer(uniformBuffer, offset: (index + 1) * 256, index: 1)
            drawQuad(encoder: encoder, indexBuffer: indexBuffer)
        }
        encoder.endEncoding()
    }

    private func drawQuad(encoder: MTLRenderCommandEncoder, indexBuffer: MTLBuffer) {
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: 6, indexType: .uint16, indexBuffer: indexBuffer, indexBufferOffset: 0)
    }

    func teardown() {
        pipeline = nil
        depthWriteOn = nil
        depthWriteOff = nil
        vertexBuffer = nil
        indexBuffer = nil
        uniformBuffer = nil
    }
}
#endif
