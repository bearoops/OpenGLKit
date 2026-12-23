//
//  MetalCanvasView.swift
//  OpenGLKit
//
//  SwiftUI 画布：MTKView + MTLDevice + MTLCommandQueue 驱动 MetalExampleRenderer。
//  与 GLCanvasView（CAEAGLLayer + EAGLContext）形成对照。
//

import SwiftUI

#if os(iOS)
import MetalKit

struct MetalRendererViewRepresentable: UIViewRepresentable {
    let example: GLExample
    @Binding var isPaused: Bool

    func makeUIView(context: Context) -> MetalRenderView {
        let view = MetalRenderView(renderer: GLExampleCatalog.makeMetalRenderer(for: example))
        view.userPaused = isPaused
        view.isPaused = isPaused
        return view
    }

    func updateUIView(_ uiView: MetalRenderView, context: Context) {
        uiView.userPaused = isPaused
        uiView.isPaused = isPaused
    }

    static func dismantleUIView(_ uiView: MetalRenderView, coordinator: Void) {
        uiView.cleanup()
    }
}

/// 承载 Metal 渲染的 MTKView：自带 drawable、depth texture 与渲染循环。
final class MetalRenderView: MTKView {
    private let renderer: MetalExampleRenderer
    private let commandQueue: MTLCommandQueue
    private var startTime = CACurrentMediaTime()
    /// 用户通过暂停按钮设定的状态，用于从后台恢复时还原
    var userPaused: Bool = false

    init(renderer: MetalExampleRenderer) {
        self.renderer = renderer
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            fatalError("[OpenGLKit] 当前设备不支持 Metal")
        }
        self.commandQueue = queue
        super.init(frame: .zero, device: device)

        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .depth32Float
        clearColor = MTLClearColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 1.0)
        enableSetNeedsDisplay = false
        preferredFramesPerSecond = 60
        delegate = self

        do {
            try renderer.setup(device: device)
        } catch {
            print("[OpenGLKit] Metal 渲染器初始化失败: \(error)")
        }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            NotificationCenter.default.removeObserver(self)
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(appWillResignActive),
                name: UIApplication.willResignActiveNotification,
                object: nil
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(appDidBecomeActive),
                name: UIApplication.didBecomeActiveNotification,
                object: nil
            )
        } else {
            NotificationCenter.default.removeObserver(self)
        }
    }

    @objc private func appWillResignActive() {
        isPaused = true
    }

    @objc private func appDidBecomeActive() {
        isPaused = userPaused
    }

    func cleanup() {
        NotificationCenter.default.removeObserver(self)
        renderer.teardown()
    }
}

extension MetalRenderView: MTKViewDelegate {
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        renderer.resize(width: Int(size.width), height: Int(size.height))
    }

    func draw(in view: MTKView) {
        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer() else { return }

        let aspect = Float(drawableSize.width / max(drawableSize.height, 1))
        renderer.encode(
            in: commandBuffer,
            renderPassDescriptor: descriptor,
            drawable: drawable,
            time: CACurrentMediaTime() - startTime,
            aspect: aspect
        )

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
#endif
