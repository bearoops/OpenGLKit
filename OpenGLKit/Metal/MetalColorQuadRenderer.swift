//
//  MetalColorQuadRenderer.swift
//  OpenGLKit
//
//  Metal 版顶点颜色与插值 —— 对应 ColorInterpolationRenderer
//  交错顶点布局、索引缓冲、varying 插值。
//

#if os(iOS)
import Foundation
import Metal

final class MetalColorQuadRenderer: MetalExampleRenderer {
    private var pipeline: MTLRenderPipelineState?
    private var vertexBuffer: MTLBuffer?
    private var indexBuffer: MTLBuffer?
    private var uniformBuffer: MTLBuffer?

    private struct Params {
        var invAspect: Float = 1
        var scale: Float = 1
        var pad0: Float = 0
        var pad1: Float = 0
    }

    private static let msl = """
    #include <metal_stdlib>
    using namespace metal;

    struct Params {
        float invAspect;
        float scale;
        float pad0;
        float pad1;
    };

    struct VertexOut {
        float4 position [[position]];
        float3 color;
    };

    // 交错布局：6 个 float / 顶点（position3 + color3），直接按 stride 取
    vertex VertexOut vertexMain(
        const device float *vertices [[buffer(0)]],
        constant Params &params [[buffer(1)]],
        uint vid [[vertex_id]]
    ) {
        int base = int(vid) * 6;
        float3 p = float3(vertices[base + 0], vertices[base + 1], vertices[base + 2]);
        VertexOut out;
        out.position = float4(p.x * params.invAspect * params.scale, p.y * params.scale, p.z, 1.0);
        out.color = float3(vertices[base + 3], vertices[base + 4], vertices[base + 5]);
        return out;
    }

    fragment float4 fragmentMain(VertexOut in [[stage_in]]) {
        return float4(in.color, 1.0);
    }
    """

    func setup(device: MTLDevice) throws {
        let library = try MetalSupport.makeLibrary(device: device, source: Self.msl)
        pipeline = try MetalSupport.makePipeline(device: device, library: library)

        let s: Float = 0.42
        let vertices: [Float] = [
            -s, -s, 0.0,  0.95, 0.25, 0.25,
             s, -s, 0.0,  0.30, 0.88, 0.45,
             s,  s, 0.0,  0.25, 0.55, 0.95,
            -s,  s, 0.0,  0.95, 0.80, 0.25
        ]
        vertexBuffer = MetalSupport.makeBuffer(device: device, vertices)
        indexBuffer = MetalSupport.makeBuffer(device: device, [UInt16(0), 1, 2, 2, 3, 0])
        uniformBuffer = device.makeBuffer(length: MemoryLayout<Params>.size, options: .storageModeShared)
    }

    func encode(
        in commandBuffer: MTLCommandBuffer,
        renderPassDescriptor: MTLRenderPassDescriptor,
        drawable: MTLDrawable,
        time: TimeInterval,
        aspect: Float
    ) {
        guard let pipeline, let vertexBuffer, let indexBuffer, let uniformBuffer else { return }
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 1)
        var params = Params(invAspect: 1 / max(aspect, 0.0001), scale: 1.0 + 0.06 * sin(Float(time) * 1.5))
        uniformBuffer.contents().copyMemory(from: &params, byteCount: MemoryLayout<Params>.size)

        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: 6, indexType: .uint16, indexBuffer: indexBuffer, indexBufferOffset: 0)
        encoder.endEncoding()
    }

    func teardown() {
        pipeline = nil
        vertexBuffer = nil
        indexBuffer = nil
        uniformBuffer = nil
    }
}
#endif
