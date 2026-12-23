//
//  MetalSupport.swift
//  OpenGLKit
//
//  Metal 通用工具：MSL 运行时编译、pipeline state 构建、buffer 创建、状态设置。
//  与 OpenGL 侧 GLShaderProgram / GLMesh 形成对照。
//

#if os(iOS)
import Foundation
import Metal

enum MetalSupportError: Error, CustomStringConvertible {
    case shaderCompile(String)

    var description: String {
        switch self {
        case let .shaderCompile(log):
            return "[MSL] 编译失败:\n\(log)"
        }
    }
}

enum MetalSupport {

    /// 运行时编译 MSL 源码（对应 OpenGL 的 glCreateShader / glCompileShader）
    static func makeLibrary(device: MTLDevice, source: String) throws -> MTLLibrary {
        do {
            return try device.makeLibrary(source: source, options: nil)
        } catch {
            throw MetalSupportError.shaderCompile(error.localizedDescription)
        }
    }

    /// 创建渲染管线状态（对应 OpenGL 的 glLinkProgram + glEnable(GL_BLEND) 等状态）
    /// - Note: MTKView 的 depthStencilPixelFormat 为 .depth32Float，因此所有提交到该
    ///   framebuffer 的 pipeline 都必须声明 .depth32Float，否则 Metal 校验会断言失败；
    ///   是否真正启用深度测试由 encoder 的 depthStencilState 决定（未设置即不测深度）。
    static func makePipeline(
        device: MTLDevice,
        library: MTLLibrary,
        vertex: String = "vertexMain",
        fragment: String = "fragmentMain",
        pixelFormat: MTLPixelFormat = .bgra8Unorm,
        depthEnabled: Bool = true,
        blending: Bool = false,
        additive: Bool = false
    ) throws -> MTLRenderPipelineState {
        guard let vertexFunction = library.makeFunction(name: vertex) else {
            throw MetalSupportError.shaderCompile("找不到顶点函数 \(vertex)")
        }
        guard let fragmentFunction = library.makeFunction(name: fragment) else {
            throw MetalSupportError.shaderCompile("找不到片元函数 \(fragment)")
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        descriptor.depthAttachmentPixelFormat = depthEnabled ? .depth32Float : .invalid

        if blending, let attachment = descriptor.colorAttachments[0] {
            attachment.isBlendingEnabled = true
            attachment.rgbBlendOperation = .add
            attachment.alphaBlendOperation = .add
            if additive {
                // 加色混合：GL_ONE, GL_ONE
                attachment.sourceRGBBlendFactor = .one
                attachment.destinationRGBBlendFactor = .one
                attachment.sourceAlphaBlendFactor = .one
                attachment.destinationAlphaBlendFactor = .one
            } else {
                // 普通 Alpha：GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA
                attachment.sourceRGBBlendFactor = .sourceAlpha
                attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
                attachment.sourceAlphaBlendFactor = .one
                attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
        }

        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// 创建深度状态（对应 glEnable(GL_DEPTH_TEST) / glDepthMask / glDepthFunc）
    static func makeDepthState(
        device: MTLDevice,
        compare: MTLCompareFunction = .less,
        writeEnabled: Bool = true
    ) -> MTLDepthStencilState {
        let descriptor = MTLDepthStencilDescriptor()
        descriptor.depthCompareFunction = compare
        descriptor.isDepthWriteEnabled = writeEnabled
        return device.makeDepthStencilState(descriptor: descriptor)!
    }

    /// 在 encoder 上设置光栅化状态（Metal 显式状态，对应 glEnable(GL_CULL_FACE) / glFrontFace）
    static func configureRasterizer(
        encoder: MTLRenderCommandEncoder,
        cullMode: MTLCullMode = .none,
        winding: MTLWinding = .counterClockwise
    ) {
        encoder.setCullMode(cullMode)
        encoder.setFrontFacing(winding)
    }

    /// 上传数据到 MTLBuffer（对应 glGenBuffers + glBufferData）
    static func makeBuffer<T>(
        device: MTLDevice,
        _ values: [T],
        options: MTLResourceOptions = .storageModeShared
    ) -> MTLBuffer {
        let bytes = values.count * MemoryLayout<T>.stride
        return device.makeBuffer(bytes: values, length: bytes, options: options)!
    }
}
#endif
