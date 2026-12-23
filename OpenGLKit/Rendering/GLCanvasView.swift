//
//  GLCanvasView.swift
//  OpenGLKit
//
//  SwiftUI 画布：GLRenderView（CAEAGLLayer + EAGLContext + CADisplayLink）
//  驱动 GLExampleRenderer 的完整生命周期。
//

import SwiftUI

/// 跨平台画布入口：iOS 上运行 OpenGL ES 渲染，其他平台显示占位说明
struct GLExampleCanvas: View {
    let example: GLExample
    @Binding var isPaused: Bool

    var body: some View {
        #if os(iOS)
        GLRendererViewRepresentable(example: example, isPaused: $isPaused)
            .background(Color.black)
        #else
        ZStack {
            Color.black
            VStack(spacing: 8) {
                Image(systemName: "cube.transparent")
                    .font(.largeTitle)
                Text("OpenGL ES 示例请在 iOS 模拟器或真机运行")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
            .foregroundStyle(.white.opacity(0.8))
        }
        #endif
    }
}

#if os(iOS)
import UIKit
import QuartzCore
import OpenGLES

struct GLRendererViewRepresentable: UIViewRepresentable {
    let example: GLExample
    @Binding var isPaused: Bool

    func makeUIView(context: Context) -> GLRenderView {
        let view = GLRenderView(renderer: GLExampleCatalog.makeRenderer(for: example))
        view.isPaused = isPaused
        return view
    }

    func updateUIView(_ uiView: GLRenderView, context: Context) {
        uiView.isPaused = isPaused
    }

    static func dismantleUIView(_ uiView: GLRenderView, coordinator: Void) {
        uiView.cleanup()
    }
}

/// 承载 OpenGL ES 渲染的 UIView：layer 是 CAEAGLLayer。
final class GLRenderView: UIView {
    private let renderer: GLExampleRenderer

    private var context: EAGLContext?
    private var framebuffer: GLuint = 0
    private var colorRenderbuffer: GLuint = 0
    private var depthRenderbuffer: GLuint = 0

    private var displayLink: CADisplayLink?
    private var startTime: CFTimeInterval = 0
    private var backingSize = CGSize.zero
    private var isConfigured = false

    var isPaused: Bool = false {
        didSet {
            displayLink?.isPaused = isPaused
        }
    }

    override class var layerClass: AnyClass { CAEAGLLayer.self }

    init(renderer: GLExampleRenderer) {
        self.renderer = renderer
        super.init(frame: .zero)
        isOpaque = true
        backgroundColor = .black
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        displayLink?.invalidate()
    }

    // MARK: - 生命周期

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            // Retina 下用物理像素，否则只画左下角 1/4 或模糊
            contentScaleFactor = window?.screen.scale ?? contentScaleFactor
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
            startDisplayLinkIfNeeded()
            setNeedsLayout()
        } else {
            stopDisplayLink()
            NotificationCenter.default.removeObserver(self)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, window != nil else { return }

        configureIfNeeded()
        guard isConfigured else { return }

        let scale = contentScaleFactor
        let pixelSize = CGSize(
            width: max(1, (bounds.width * scale).rounded()),
            height: max(1, (bounds.height * scale).rounded())
        )
        if pixelSize != backingSize {
            rebuildFramebuffers()
        }
    }

    // MARK: - 配置与帧缓冲

    private func configureIfNeeded() {
        guard !isConfigured else { return }

        guard let ctx = EAGLContext(api: .openGLES3) else {
            print("[OpenGLKit] 当前设备不支持 OpenGL ES 3.0")
            return
        }
        guard EAGLContext.setCurrent(ctx) else { return }
        context = ctx

        let eaglLayer = layer as! CAEAGLLayer
        eaglLayer.isOpaque = true
        eaglLayer.drawableProperties = [
            kEAGLDrawablePropertyRetainedBacking: false,
            kEAGLDrawablePropertyColorFormat: kEAGLColorFormatRGBA8
        ]

        do {
            try renderer.setup()
        } catch {
            print("[OpenGLKit] 初始化渲染器失败: \(error)")
            return
        }

        isConfigured = true
        startTime = CACurrentMediaTime()
        createFramebuffers()
    }

    private func createFramebuffers() {
        guard let ctx = context else { return }

        glGenFramebuffers(1, &framebuffer)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), framebuffer)

        // 颜色 renderbuffer：由图层分配存储（尺寸 = bounds × contentScaleFactor）
        glGenRenderbuffers(1, &colorRenderbuffer)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), colorRenderbuffer)
        guard let eaglLayer = layer as? CAEAGLLayer else { return }
        guard ctx.renderbufferStorage(Int(GL_RENDERBUFFER), from: eaglLayer) else {
            print("[OpenGLKit] 无法为图层分配渲染缓冲")
            return
        }
        glFramebufferRenderbuffer(
            GLenum(GL_FRAMEBUFFER),
            GLenum(GL_COLOR_ATTACHMENT0),
            GLenum(GL_RENDERBUFFER),
            colorRenderbuffer
        )

        var width: GLint = 0
        var height: GLint = 0
        glGetRenderbufferParameteriv(GLenum(GL_RENDERBUFFER), GLenum(GL_RENDERBUFFER_WIDTH), &width)
        glGetRenderbufferParameteriv(GLenum(GL_RENDERBUFFER), GLenum(GL_RENDERBUFFER_HEIGHT), &height)
        guard width > 0, height > 0 else { return }

        // 深度 renderbuffer
        glGenRenderbuffers(1, &depthRenderbuffer)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), depthRenderbuffer)
        glRenderbufferStorage(GLenum(GL_RENDERBUFFER), GLenum(GL_DEPTH_COMPONENT24), width, height)
        glFramebufferRenderbuffer(
            GLenum(GL_FRAMEBUFFER),
            GLenum(GL_DEPTH_ATTACHMENT),
            GLenum(GL_RENDERBUFFER),
            depthRenderbuffer
        )

        let status = glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER))
        if status != GLenum(GL_FRAMEBUFFER_COMPLETE) {
            print("[OpenGLKit] 默认帧缓冲不完整: 0x\(String(status, radix: 16))")
        }

        backingSize = CGSize(width: Int(width), height: Int(height))
        renderer.resize(width: width, height: height)
    }

    private func rebuildFramebuffers() {
        guard let ctx = context, EAGLContext.setCurrent(ctx) else { return }
        destroyFramebuffers()
        createFramebuffers()
    }

    private func destroyFramebuffers() {
        if depthRenderbuffer != 0 {
            glDeleteRenderbuffers(1, &depthRenderbuffer)
            depthRenderbuffer = 0
        }
        if colorRenderbuffer != 0 {
            glDeleteRenderbuffers(1, &colorRenderbuffer)
            colorRenderbuffer = 0
        }
        if framebuffer != 0 {
            glDeleteFramebuffers(1, &framebuffer)
            framebuffer = 0
        }
        backingSize = .zero
    }

    // MARK: - 渲染循环

    private func startDisplayLinkIfNeeded() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(handleDisplayLink(_:)))
        link.add(to: .main, forMode: .common)
        link.isPaused = isPaused
        displayLink = link
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func handleDisplayLink(_ link: CADisplayLink) {
        renderFrame()
    }

    @objc private func appWillResignActive() {
        displayLink?.isPaused = true
    }

    @objc private func appDidBecomeActive() {
        displayLink?.isPaused = isPaused
    }

    private func renderFrame() {
        guard let ctx = context, isConfigured else { return }
        guard backingSize.width > 0, backingSize.height > 0 else { return }
        guard EAGLContext.setCurrent(ctx) else { return }

        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), framebuffer)
        glViewport(0, 0, GLsizei(backingSize.width), GLsizei(backingSize.height))

        let aspect = Float(backingSize.width / backingSize.height)
        renderer.draw(
            time: CACurrentMediaTime() - startTime,
            aspect: aspect,
            targetFramebuffer: framebuffer
        )

        // presentRenderbuffer 上屏的是当前绑定的 GL_RENDERBUFFER
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), colorRenderbuffer)
        _ = ctx.presentRenderbuffer(Int(GL_RENDERBUFFER))
    }

    // MARK: - 清理

    /// 由 SwiftUI dismantleUIView 调用：在 GL 上下文 current 时释放所有资源
    func cleanup() {
        stopDisplayLink()
        NotificationCenter.default.removeObserver(self)

        guard let ctx = context, EAGLContext.setCurrent(ctx) else {
            context = nil
            isConfigured = false
            return
        }
        renderer.teardown()
        destroyFramebuffers()
        _ = EAGLContext.setCurrent(nil)
        context = nil
        isConfigured = false
    }
}
#endif
