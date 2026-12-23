//
//  GLExampleRenderer.swift
//  OpenGLKit
//
//  示例渲染器统一协议：由 GLRenderView 在 GL 上下文 current 时驱动生命周期。
//

#if os(iOS)
import Foundation
import OpenGLES

protocol GLExampleRenderer: AnyObject {
    /// GL 上下文就绪后调用一次：编译着色器、创建 VAO / VBO / 纹理等
    func setup() throws
    /// 绘制表面（backing）尺寸变化时调用
    func resize(width: GLsizei, height: GLsizei)
    /// 每帧调用；targetFramebuffer 是默认帧缓冲（EAGL 创建，不是 0）
    func draw(time: TimeInterval, aspect: Float, targetFramebuffer: GLuint)
    /// 释放所有 GL 资源
    func teardown()
}

extension GLExampleRenderer {
    func resize(width: GLsizei, height: GLsizei) {}
}
#endif
