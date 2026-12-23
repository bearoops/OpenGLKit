//
//  MetalTriangleRenderer.swift
//  OpenGLKit
//
//  Metal 版 Hello Triangle —— 对应 TriangleRenderer
//  显式创建 MTLDevice / MTLCommandQueue / MTLRenderPipelineState，
//  用 MTLCommandEncoder 编码绘制命令。
//

#if os(iOS)
import Foundation
import Metal

final class MetalTriangleRenderer: MetalExampleRenderer {
    private var pipeline: MTLRenderPipelineState?
    private var vertexBuffer: MTLBuffer?
    private var uniformBuffer: MTLBuffer?

    private struct Params {
        var invAspect: Float = 1
        var hue: Float = 0
        var pad0: Float = 0
        var pad1: Float = 0
    }

    private static let msl = """
    #include <metal_stdlib>
    using namespace metal;

    struct Params {
        float invAspect;
        float hue;
        float pad0;
        float pad1;
    };

    struct VertexOut {
        float4 position [[position]];
    };

    vertex VertexOut vertexMain(
        constant float3 *positions [[buffer(0)]],
        constant Params &params [[buffer(1)]],
        uint vid [[vertex_id]]
    ) {
        VertexOut out;
        float3 p = positions[vid];
        out.position = float4(p.x * params.invAspect, p.y, p.z, 1.0);
        return out;
    }

    fragment float4 fragmentMain(
        constant Params &params [[buffer(1)]]
    ) {
        float h = fract(params.hue) * 6.0;
        int i = int(h);
        float f = h - floor(h);
        float3 rgb = float3(0.0);
        switch (i) {
            case 0: rgb = float3(1.0, f, 0.0); break;
            case 1: rgb = float3(1.0 - f, 1.0, 0.0); break;
            case 2: rgb = float3(0.0, 1.0, f); break;
            case 3: rgb = float3(0.0, 1.0 - f, 1.0); break;
            case 4: rgb = float3(f, 0.0, 1.0); break;
            default: rgb = float3(1.0, 0.0, 1.0 - f); break;
        }
        return float4(mix(float3(1.0), rgb, 0.62), 1.0);
    }
    """

    func setup(device: MTLDevice) throws {
        let library = try MetalSupport.makeLibrary(device: device, source: Self.msl)
        pipeline = try MetalSupport.makePipeline(device: device, library: library)
        vertexBuffer = MetalSupport.makeBuffer(device: device, [
            Float(0.00), Float(0.42), Float(0.0),
            Float(-0.30), Float(-0.32), Float(0.0),
            Float(0.30), Float(-0.32), Float(0.0)
        ])
        uniformBuffer = device.makeBuffer(length: MemoryLayout<Params>.size, options: .storageModeShared)
    }

    func encode(
        in commandBuffer: MTLCommandBuffer,
        renderPassDescriptor: MTLRenderPassDescriptor,
        drawable: MTLDrawable,
        time: TimeInterval,
        aspect: Float
    ) {
        guard let pipeline, let vertexBuffer, let uniformBuffer else { return }
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 1)
        var params = Params(invAspect: 1 / max(aspect, 0.0001), hue: Float(time * 0.18))
        uniformBuffer.contents().copyMemory(from: &params, byteCount: MemoryLayout<Params>.size)

        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
        encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    func teardown() {
        pipeline = nil
        vertexBuffer = nil
        uniformBuffer = nil
    }
}
#endif
