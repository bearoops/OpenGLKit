//
//  MetalPointSpritesRenderer.swift
//  OpenGLKit
//
//  Metal 版点精灵粒子 —— 对应 PointSpritesRenderer
//  [[point_size]] / [[point_coord]] 与加色混合管线。
//

#if os(iOS)
import Foundation
import Metal

final class MetalPointSpritesRenderer: MetalExampleRenderer {
    private let particleCount = 320
    private var pipeline: MTLRenderPipelineState?
    private var seedBuffer: MTLBuffer?
    private var uniformBuffer: MTLBuffer?

    private struct Uniforms {
        var time: Float = 0
        var invAspect: Float = 1
        var pad0: Float = 0
        var pad1: Float = 0
    }

    private static let msl = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms {
        float time;
        float invAspect;
        float pad0;
        float pad1;
    };

    struct VertexOut {
        float4 position [[position]];
        float pointSize [[point_size]];
        float4 color;
    };

    vertex VertexOut vertexMain(
        const device float4 *seeds [[buffer(0)]],
        constant Uniforms &u [[buffer(1)]],
        uint vid [[vertex_id]]
    ) {
        float4 seed = seeds[vid];
        float t = u.time * (0.35 + seed.z * 0.9);
        float angle = seed.x * 6.2831853 + t;
        float radius = 0.12 + seed.y * 0.78;
        float3 pos = float3(
            cos(angle) * radius,
            sin(angle) * radius * 0.82,
            sin(angle * 2.0 + seed.x * 12.0) * 0.25
        );

        VertexOut out;
        out.position = float4(pos.x * u.invAspect, pos.y, pos.z, 1.0);
        float twinkle = 0.55 + 0.45 * sin(u.time * 2.2 + seed.x * 30.0);
        out.pointSize = (10.0 + seed.w * 34.0) * twinkle;
        out.color = float4(0.5 + 0.5 * cos(u.time * 0.6 + seed.xyz + float3(0.0, 2.1, 4.2)), 1.0);
        return out;
    }

    fragment float4 fragmentMain(
        VertexOut in [[stage_in]],
        float2 pointCoord [[point_coord]]
    ) {
        float dist = length(pointCoord - float2(0.5));
        if (dist > 0.5) discard_fragment();
        float glow = smoothstep(0.5, 0.0, dist);
        glow *= glow;
        return float4(in.color.rgb * glow, glow);
    }
    """

    func setup(device: MTLDevice) throws {
        let library = try MetalSupport.makeLibrary(device: device, source: Self.msl)
        pipeline = try MetalSupport.makePipeline(device: device, library: library, blending: true, additive: true)

        // 与 OpenGL 侧相同的确定性伪随机种子
        var state: UInt64 = 0x9E3779B97F4A7C15
        func random() -> Float {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Float((state >> 33) & 0xFFFFFF) / Float(0xFFFFFF)
        }
        var seeds: [Float] = []
        seeds.reserveCapacity(particleCount * 4)
        for _ in 0..<particleCount {
            seeds.append(contentsOf: [random(), random(), random(), random()])
        }
        seedBuffer = MetalSupport.makeBuffer(device: device, seeds)
        uniformBuffer = device.makeBuffer(length: MemoryLayout<Uniforms>.size, options: .storageModeShared)
    }

    func encode(
        in commandBuffer: MTLCommandBuffer,
        renderPassDescriptor: MTLRenderPassDescriptor,
        drawable: MTLDrawable,
        time: TimeInterval,
        aspect: Float
    ) {
        guard let pipeline, let seedBuffer, let uniformBuffer else { return }
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.02, green: 0.025, blue: 0.06, alpha: 1)

        var uniforms = Uniforms(time: Float(time), invAspect: 1 / max(aspect, 0.0001))
        uniformBuffer.contents().copyMemory(from: &uniforms, byteCount: MemoryLayout<Uniforms>.size)

        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(seedBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
        encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: particleCount)
        encoder.endEncoding()
    }

    func teardown() {
        pipeline = nil
        seedBuffer = nil
        uniformBuffer = nil
    }
}
#endif
