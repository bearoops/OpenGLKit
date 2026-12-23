//
//  MetalExampleRenderer.swift
//  OpenGLKit
//
//  Metal 示例渲染器协议，与 GLExampleRenderer 一一对应。
//  由 MetalRenderView 在 MTKViewDelegate 回调中驱动。
//

#if os(iOS)
import Foundation
import Metal

protocol MetalExampleRenderer: AnyObject {
    /// 创建 pipeline state、buffer、texture 等 GPU 资源
    func setup(device: MTLDevice) throws
    /// 绘制尺寸变化时调用
    func resize(width: Int, height: Int)
    /// 编码一帧的渲染命令；主 pass 的 descriptor 与 drawable 由画布提供
    /// 离屏示例可自行创建额外的 render pass descriptor
    func encode(
        in commandBuffer: MTLCommandBuffer,
        renderPassDescriptor: MTLRenderPassDescriptor,
        drawable: MTLDrawable,
        time: TimeInterval,
        aspect: Float
    )
    /// 释放资源（Metal 对象由 ARC 管理，这里主要清空引用）
    func teardown()
}

extension MetalExampleRenderer {
    func resize(width: Int, height: Int) {}
    func teardown() {}
}
#endif
