//
//  MetalTextureRenderer.swift
//  OpenGLKit
//
//  Metal 版纹理贴图 —— 对应 TextureRenderer
//  MTLTexture + MTLSamplerState + 显式 mipmap 生成。
//

#if os(iOS)
import Foundation
import Metal
import simd

final class MetalTextureRenderer: MetalExampleRenderer {
    private var pipeline: MTLRenderPipelineState?
    private var vertexBuffer: MTLBuffer?
    private var indexBuffer: MTLBuffer?
    private var uniformBuffer: MTLBuffer?
    private var texture: MTLTexture?
    private var sampler: MTLSamplerState?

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
        float2 texCoord;
    };

    vertex VertexOut vertexMain(
        const device float *vertices [[buffer(0)]],
        constant Uniforms &u [[buffer(1)]],
        uint vid [[vertex_id]]
    ) {
        int base = int(vid) * 5;
        VertexOut out;
        out.position = u.mvp * float4(vertices[base + 0], vertices[base + 1], vertices[base + 2], 1.0);
        out.texCoord = float2(vertices[base + 3], vertices[base + 4]);
        return out;
    }

    fragment float4 fragmentMain(
        VertexOut in [[stage_in]],
        texture2d<float> tex [[texture(0)]],
        sampler samp [[sampler(0)]]
    ) {
        return tex.sample(samp, in.texCoord);
    }
    """

    func setup(device: MTLDevice) throws {
        let library = try MetalSupport.makeLibrary(device: device, source: Self.msl)
        pipeline = try MetalSupport.makePipeline(device: device, library: library)

        let s: Float = 0.8
        let vertices: [Float] = [
            -s, -s, 0.0,  0.0, 1.0,
             s, -s, 0.0,  1.0, 1.0,
             s,  s, 0.0,  1.0, 0.0,
            -s,  s, 0.0,  0.0, 0.0
        ]
        vertexBuffer = MetalSupport.makeBuffer(device: device, vertices)
        indexBuffer = MetalSupport.makeBuffer(device: device, [UInt16(0), 1, 2, 2, 3, 0])
        uniformBuffer = device.makeBuffer(length: MemoryLayout<Uniforms>.size, options: .storageModeShared)

        // 复用 OpenGL 示例的程序化棋盘格像素
        let size = 256
        let pixels = TextureRenderer.makeCheckerboard(size: size)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: size,
            height: size,
            mipmapped: true
        )
        descriptor.usage = .shaderRead
        texture = device.makeTexture(descriptor: descriptor)
        pixels.withUnsafeBytes { raw in
            texture?.replace(
                region: MTLRegionMake2D(0, 0, size, size),
                mipmapLevel: 0,
                withBytes: raw.baseAddress!,
                bytesPerRow: size * 4
            )
        }
        generateMipmaps(device: device)

        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.mipFilter = .linear
        samplerDescriptor.sAddressMode = .repeat
        samplerDescriptor.tAddressMode = .repeat
        sampler = device.makeSamplerState(descriptor: samplerDescriptor)
    }

    /// Metal 没有 glGenerateMipmap，需要用 blit 编码器逐级生成
    private func generateMipmaps(device: MTLDevice) {
        guard let texture else { return }
        guard let commandQueue = device.makeCommandQueue(),
              let buffer = commandQueue.makeCommandBuffer(),
              let blit = buffer.makeBlitCommandEncoder() else { return }
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        buffer.commit()
    }

    func encode(
        in commandBuffer: MTLCommandBuffer,
        renderPassDescriptor: MTLRenderPassDescriptor,
        drawable: MTLDrawable,
        time: TimeInterval,
        aspect: Float
    ) {
        guard let pipeline, let vertexBuffer, let indexBuffer, let uniformBuffer,
              let texture, let sampler else { return }
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 1)

        let t = Float(time)
        let model = simd_float4x4.rotationY(t * 0.75) * simd_float4x4.rotationX(sin(t * 0.45) * 0.28)
        let distance: Float = 3.0 / min(aspect, 1.0)
        let view = simd_float4x4.lookAt(eye: SIMD3<Float>(0, 0, distance), center: .zero, up: SIMD3<Float>(0, 1, 0))
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: aspect, near: 0.1, far: 50)
        var uniforms = Uniforms(mvp: projection * view * model)
        uniformBuffer.contents().copyMemory(from: &uniforms, byteCount: MemoryLayout<Uniforms>.size)

        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
        encoder.setFragmentTexture(texture, index: 0)
        encoder.setFragmentSamplerState(sampler, index: 0)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: 6, indexType: .uint16, indexBuffer: indexBuffer, indexBufferOffset: 0)
        encoder.endEncoding()
    }

    func teardown() {
        pipeline = nil
        vertexBuffer = nil
        indexBuffer = nil
        uniformBuffer = nil
        texture = nil
        sampler = nil
    }
}
#endif
