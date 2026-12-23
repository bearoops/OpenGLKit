//
//  MetalOffscreenRenderer.swift
//  OpenGLKit
//
//  Metal 版离屏渲染与后处理 —— 对应 OffscreenRenderer
//  两个 render pass：Pass 1 绘制到离屏 MTLTexture，Pass 2 全屏采样做后处理。
//  与 OpenGL 的 FBO 绑定形成直接对比。
//

#if os(iOS)
import Foundation
import Metal
import simd

final class MetalOffscreenRenderer: MetalExampleRenderer {
    private var scenePipeline: MTLRenderPipelineState?
    private var postPipeline: MTLRenderPipelineState?
    private var depthState: MTLDepthStencilState?
    private var cubeVertexBuffer: MTLBuffer?
    private var cubeIndexBuffer: MTLBuffer?
    private var fullscreenBuffer: MTLBuffer?
    private var fullscreenIndexBuffer: MTLBuffer?
    private var sceneUniformBuffer: MTLBuffer?
    private var postUniformBuffer: MTLBuffer?

    private var offscreenColor: MTLTexture?
    private var offscreenDepth: MTLTexture?
    private var offscreenWidth = 0
    private var offscreenHeight = 0
    private var screenWidth = 0
    private var screenHeight = 0
    private var samplerState: MTLSamplerState?

    private struct SceneUniforms {
        var mvp: simd_float4x4 = matrix_identity_float4x4
    }

    private struct PostUniforms {
        var time: Float = 0
        var pad0: Float = 0
        var pad1: Float = 0
        var pad2: Float = 0
    }

    private static let sceneMSL = """
    #include <metal_stdlib>
    using namespace metal;

    struct SceneUniforms { float4x4 mvp; };
    struct VertexOut {
        float4 position [[position]];
        float3 color;
    };

    vertex VertexOut sceneVertex(
        const device float *vertices [[buffer(0)]],
        constant SceneUniforms &u [[buffer(1)]],
        uint vid [[vertex_id]]
    ) {
        int base = int(vid) * 6;
        VertexOut out;
        out.position = u.mvp * float4(vertices[base + 0], vertices[base + 1], vertices[base + 2], 1.0);
        out.color = float3(vertices[base + 3], vertices[base + 4], vertices[base + 5]);
        return out;
    }

    fragment float4 sceneFragment(VertexOut in [[stage_in]]) {
        return float4(in.color, 1.0);
    }
    """

    private static let postMSL = """
    #include <metal_stdlib>
    using namespace metal;

    struct PostUniforms { float time; float pad0; float pad1; float pad2; };
    struct VertexOut {
        float4 position [[position]];
        float2 texCoord;
    };

    vertex VertexOut postVertex(
        const device float *vertices [[buffer(0)]],
        uint vid [[vertex_id]]
    ) {
        int base = int(vid) * 5;
        VertexOut out;
        out.position = float4(vertices[base + 0], vertices[base + 1], vertices[base + 2], 1.0);
        out.texCoord = float2(vertices[base + 3], vertices[base + 4]);
        return out;
    }

    fragment float4 postFragment(
        VertexOut in [[stage_in]],
        texture2d<float> tex [[texture(0)]],
        sampler samp [[sampler(0)]],
        constant PostUniforms &u [[buffer(1)]]
    ) {
        float3 color = tex.sample(samp, in.texCoord).rgb;
        float luma = dot(color, float3(0.299, 0.587, 0.114));
        float mixAmount = (0.5 + 0.5 * sin(u.time * 1.2)) * 0.85;
        color = mix(color, float3(luma), mixAmount);
        float dist = length(in.texCoord - float2(0.5));
        float vignette = 1.0 - smoothstep(0.30, 0.78, dist);
        color *= mix(0.45, 1.0, vignette);
        return float4(color, 1.0);
    }
    """

    func setup(device: MTLDevice) throws {
        let sceneLib = try MetalSupport.makeLibrary(device: device, source: Self.sceneMSL)
        let postLib = try MetalSupport.makeLibrary(device: device, source: Self.postMSL)
        scenePipeline = try MetalSupport.makePipeline(
            device: device, library: sceneLib,
            vertex: "sceneVertex", fragment: "sceneFragment",
            depthEnabled: true
        )
        postPipeline = try MetalSupport.makePipeline(
            device: device, library: postLib,
            vertex: "postVertex", fragment: "postFragment"
        )
        depthState = MetalSupport.makeDepthState(device: device)

        let cube = GLGeometry.coloredCube(size: 0.7)
        cubeVertexBuffer = MetalSupport.makeBuffer(device: device, cube.vertices)
        cubeIndexBuffer = MetalSupport.makeBuffer(device: device, cube.indices)

        let fullscreenVertices: [Float] = [
            -1, -1, 0,  0, 0,
             1, -1, 0,  1, 0,
             1,  1, 0,  1, 1,
            -1,  1, 0,  0, 1
        ]
        fullscreenBuffer = MetalSupport.makeBuffer(device: device, fullscreenVertices)
        fullscreenIndexBuffer = MetalSupport.makeBuffer(device: device, [UInt16(0), 1, 2, 2, 3, 0])
        sceneUniformBuffer = device.makeBuffer(length: MemoryLayout<SceneUniforms>.size, options: .storageModeShared)
        postUniformBuffer = device.makeBuffer(length: MemoryLayout<PostUniforms>.size, options: .storageModeShared)

        let sampler = MTLSamplerDescriptor()
        sampler.minFilter = .linear
        sampler.magFilter = .linear
        sampler.sAddressMode = .clampToEdge
        sampler.tAddressMode = .clampToEdge
        samplerState = device.makeSamplerState(descriptor: sampler)
    }

    func resize(width: Int, height: Int) {
        screenWidth = width
        screenHeight = height
        let w = max(1, width)
        let h = max(1, height)
        if w != offscreenWidth || h != offscreenHeight {
            recreateOffscreenTextures(width: w, height: h)
        }
    }

    private func recreateOffscreenTextures(width: Int, height: Int) {
        guard let device = cubeVertexBuffer?.device else { return }
        let colorDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        colorDesc.usage = [.renderTarget, .shaderRead]
        offscreenColor = device.makeTexture(descriptor: colorDesc)

        let depthDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float,
            width: width,
            height: height,
            mipmapped: false
        )
        depthDesc.usage = .renderTarget
        depthDesc.storageMode = .private
        offscreenDepth = device.makeTexture(descriptor: depthDesc)

        offscreenWidth = width
        offscreenHeight = height
    }

    func encode(
        in commandBuffer: MTLCommandBuffer,
        renderPassDescriptor: MTLRenderPassDescriptor,
        drawable: MTLDrawable,
        time: TimeInterval,
        aspect: Float
    ) {
        guard let scenePipeline, let postPipeline, let depthState,
              let cubeVertexBuffer, let cubeIndexBuffer, let fullscreenBuffer,
              let fullscreenIndexBuffer, let sceneUniformBuffer, let postUniformBuffer,
              let offscreenColor, let offscreenDepth else { return }

        let t = Float(time)

        // MARK: Pass 1 — 离屏纹理
        let pass1 = MTLRenderPassDescriptor()
        pass1.colorAttachments[0].texture = offscreenColor
        pass1.colorAttachments[0].loadAction = .clear
        pass1.colorAttachments[0].storeAction = .store
        pass1.colorAttachments[0].clearColor = MTLClearColor(red: 0.10, green: 0.14, blue: 0.24, alpha: 1)
        pass1.depthAttachment.texture = offscreenDepth
        pass1.depthAttachment.loadAction = .clear
        pass1.depthAttachment.storeAction = .dontCare
        pass1.depthAttachment.clearDepth = 1.0

        let model = simd_float4x4.rotation(
            angle: t * 0.75,
            axis: simd_normalize(SIMD3<Float>(1.0, 0.8, 0.35))
        )
        let sceneAspect = Float(offscreenWidth) / Float(offscreenHeight)
        let view = simd_float4x4.lookAt(eye: SIMD3<Float>(0, 0, 4.0), center: .zero, up: SIMD3<Float>(0, 1, 0))
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: sceneAspect, near: 0.1, far: 100)
        var sceneUniforms = SceneUniforms(mvp: projection * view * model)
        sceneUniformBuffer.contents().copyMemory(from: &sceneUniforms, byteCount: MemoryLayout<SceneUniforms>.size)

        let encoder1 = commandBuffer.makeRenderCommandEncoder(descriptor: pass1)!
        encoder1.setRenderPipelineState(scenePipeline)
        encoder1.setDepthStencilState(depthState)
        MetalSupport.configureRasterizer(encoder: encoder1, cullMode: .back, winding: .counterClockwise)
        encoder1.setVertexBuffer(cubeVertexBuffer, offset: 0, index: 0)
        encoder1.setVertexBuffer(sceneUniformBuffer, offset: 0, index: 1)
        encoder1.drawIndexedPrimitives(type: .triangle, indexCount: 36, indexType: .uint16, indexBuffer: cubeIndexBuffer, indexBufferOffset: 0)
        encoder1.endEncoding()

        // MARK: Pass 2 — 全屏后处理，采样 Pass 1 的颜色纹理
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        var postUniforms = PostUniforms(time: t)
        postUniformBuffer.contents().copyMemory(from: &postUniforms, byteCount: MemoryLayout<PostUniforms>.size)

        let encoder2 = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!
        encoder2.setRenderPipelineState(postPipeline)
        encoder2.setVertexBuffer(fullscreenBuffer, offset: 0, index: 0)
        encoder2.setFragmentTexture(offscreenColor, index: 0)
        encoder2.setFragmentSamplerState(samplerState, index: 0)
        encoder2.setFragmentBuffer(postUniformBuffer, offset: 0, index: 1)
        encoder2.drawIndexedPrimitives(
            type: .triangle, indexCount: 6, indexType: .uint16,
            indexBuffer: fullscreenIndexBuffer, indexBufferOffset: 0
        )
        encoder2.endEncoding()
    }

    func teardown() {
        scenePipeline = nil
        postPipeline = nil
        depthState = nil
        offscreenColor = nil
        offscreenDepth = nil
    }
}
#endif
