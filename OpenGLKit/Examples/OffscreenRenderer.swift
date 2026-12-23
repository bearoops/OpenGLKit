//
//  OffscreenRenderer.swift
//  OpenGLKit
//
//  示例 7：离屏渲染与后处理
//  Pass 1：把旋转立方体渲染到 FBO 的颜色纹理（深度用 renderbuffer）
//  Pass 2：切回默认帧缓冲，用全屏四边形采样该纹理做灰度 + 暗角后处理
//

#if os(iOS)
import Foundation
import OpenGLES
import simd

final class OffscreenRenderer: GLExampleRenderer {
    private var sceneProgram: GLShaderProgram?
    private var postProgram: GLShaderProgram?
    private var cubeMesh: GLMesh?
    private var fullscreenMesh: GLMesh?

    // 离屏 FBO 资源
    private var fbo: GLuint = 0
    private var colorTexture: GLuint = 0
    private var depthRenderbuffer: GLuint = 0
    private var fboWidth: GLsizei = 0
    private var fboHeight: GLsizei = 0

    // 屏幕（默认帧缓冲）尺寸，用于 Pass 2 恢复视口
    private var screenWidth: GLsizei = 0
    private var screenHeight: GLsizei = 0

    private static let sceneVertexShader = """
    #version 300 es
    layout(location = 0) in vec3 aPosition;
    layout(location = 1) in vec3 aColor;
    uniform mat4 uMVP;
    out vec3 vColor;
    void main() {
        vColor = aColor;
        gl_Position = uMVP * vec4(aPosition, 1.0);
    }
    """

    private static let sceneFragmentShader = """
    #version 300 es
    precision mediump float;
    in vec3 vColor;
    out vec4 fragColor;
    void main() {
        fragColor = vec4(vColor, 1.0);
    }
    """

    private static let postVertexShader = """
    #version 300 es
    layout(location = 0) in vec3 aPosition;
    layout(location = 1) in vec2 aTexCoord;
    out vec2 vTexCoord;
    void main() {
        vTexCoord = aTexCoord;
        gl_Position = vec4(aPosition, 1.0);
    }
    """

    private static let postFragmentShader = """
    #version 300 es
    precision mediump float;
    in vec2 vTexCoord;
    uniform sampler2D uScene;
    uniform float uTime;
    out vec4 fragColor;
    void main() {
        vec3 color = texture(uScene, vTexCoord).rgb;

        // 彩色 ↔ 灰度缓慢切换，展示后处理效果
        float luma = dot(color, vec3(0.299, 0.587, 0.114));
        float mixAmount = (0.5 + 0.5 * sin(uTime * 1.2)) * 0.85;
        color = mix(color, vec3(luma), mixAmount);

        // 暗角：距离中心越远越暗
        float dist = length(vTexCoord - vec2(0.5));
        float vignette = 1.0 - smoothstep(0.30, 0.78, dist);
        color *= mix(0.45, 1.0, vignette);

        fragColor = vec4(color, 1.0);
    }
    """

    func setup() throws {
        sceneProgram = try GLShaderProgram(vertexSource: Self.sceneVertexShader, fragmentSource: Self.sceneFragmentShader)
        postProgram = try GLShaderProgram(vertexSource: Self.postVertexShader, fragmentSource: Self.postFragmentShader)

        // Pass 1 几何体：彩色立方体（position + color）
        let cube = GLGeometry.coloredCube(size: 0.7)
        cubeMesh = GLMesh(
            vertices: cube.vertices,
            attributes: [
                GLVertexAttribute(location: 0, size: 3, normalized: false, offset: 0),
                GLVertexAttribute(location: 1, size: 3, normalized: false, offset: 3 * MemoryLayout<Float>.size)
            ],
            indices: cube.indices
        )

        // Pass 2 几何体：全屏四边形（NDC 位置 + UV，UV 原点在左下角，与 FBO 纹理方向一致）
        let fullscreenVertices: [Float] = [
            -1, -1, 0,  0, 0,
             1, -1, 0,  1, 0,
             1,  1, 0,  1, 1,
            -1,  1, 0,  0, 1
        ]
        let fullscreenIndices: [UInt16] = [0, 1, 2, 2, 3, 0]
        fullscreenMesh = GLMesh(
            vertices: fullscreenVertices,
            attributes: [
                GLVertexAttribute(location: 0, size: 3, normalized: false, offset: 0),
                GLVertexAttribute(location: 1, size: 2, normalized: false, offset: 3 * MemoryLayout<Float>.size)
            ],
            indices: fullscreenIndices
        )
    }

    func resize(width: GLsizei, height: GLsizei) {
        screenWidth = width
        screenHeight = height
        guard width > 0, height > 0 else { return }
        if width != fboWidth || height != fboHeight {
            recreateFramebuffer(width: width, height: height)
        }
    }

    func draw(time: TimeInterval, aspect: Float, targetFramebuffer: GLuint) {
        guard let sceneProgram, let postProgram, let cubeMesh, let fullscreenMesh else { return }
        guard fbo != 0, screenWidth > 0, screenHeight > 0 else { return }

        let t = Float(time)

        // MARK: Pass 1 — 离屏渲染到 FBO
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), fbo)
        glViewport(0, 0, fboWidth, fboHeight)
        glEnable(GLenum(GL_DEPTH_TEST))
        glDepthFunc(GLenum(GL_LESS))
        glDepthMask(GLboolean(GL_TRUE))
        glEnable(GLenum(GL_CULL_FACE))
        glCullFace(GLenum(GL_BACK))
        glFrontFace(GLenum(GL_CCW))
        glDisable(GLenum(GL_BLEND))
        glClearColor(0.10, 0.14, 0.24, 1.0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT) | GLbitfield(GL_DEPTH_BUFFER_BIT))

        let model = simd_float4x4.rotation(
            angle: t * 0.75,
            axis: simd_normalize(SIMD3<Float>(1.0, 0.8, 0.35))
        )
        let sceneAspect = Float(fboWidth) / Float(fboHeight)
        let view = simd_float4x4.lookAt(eye: SIMD3<Float>(0, 0, 4.0), center: .zero, up: SIMD3<Float>(0, 1, 0))
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: sceneAspect, near: 0.1, far: 100)

        sceneProgram.use()
        sceneProgram.setMat4("uMVP", projection * view * model)
        cubeMesh.draw()

        // MARK: Pass 2 — 切回默认帧缓冲，全屏后处理
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), targetFramebuffer)
        glViewport(0, 0, screenWidth, screenHeight)
        glDisable(GLenum(GL_DEPTH_TEST))
        glDisable(GLenum(GL_CULL_FACE))
        glDisable(GLenum(GL_BLEND))
        glDepthMask(GLboolean(GL_TRUE))
        glClearColor(0.0, 0.0, 0.0, 1.0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT))

        postProgram.use()
        glActiveTexture(GLenum(GL_TEXTURE0))
        glBindTexture(GLenum(GL_TEXTURE_2D), colorTexture)
        postProgram.setInt("uScene", 0)
        postProgram.setFloat("uTime", t)
        fullscreenMesh.draw()
    }

    func teardown() {
        destroyFramebuffer()
        fullscreenMesh?.destroy()
        cubeMesh?.destroy()
        postProgram?.destroy()
        sceneProgram?.destroy()
        fullscreenMesh = nil
        cubeMesh = nil
        postProgram = nil
        sceneProgram = nil
    }

    // MARK: - FBO

    private func recreateFramebuffer(width: GLsizei, height: GLsizei) {
        destroyFramebuffer()

        glGenFramebuffers(1, &fbo)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), fbo)

        // 颜色附件用纹理：Pass 2 可以采样它
        glGenTextures(1, &colorTexture)
        glBindTexture(GLenum(GL_TEXTURE_2D), colorTexture)
        glTexImage2D(
            GLenum(GL_TEXTURE_2D),
            0,
            GL_RGBA8,
            width,
            height,
            0,
            GLenum(GL_RGBA),
            GLenum(GL_UNSIGNED_BYTE),
            nil
        )
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), GL_CLAMP_TO_EDGE)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), GL_CLAMP_TO_EDGE)
        glFramebufferTexture2D(
            GLenum(GL_FRAMEBUFFER),
            GLenum(GL_COLOR_ATTACHMENT0),
            GLenum(GL_TEXTURE_2D),
            colorTexture,
            0
        )

        // 深度附件用 renderbuffer：不需要被采样，更省带宽
        glGenRenderbuffers(1, &depthRenderbuffer)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), depthRenderbuffer)
        glRenderbufferStorage(GLenum(GL_RENDERBUFFER), GLenum(GL_DEPTH_COMPONENT24), width, height)
        glFramebufferRenderbuffer(
            GLenum(GL_FRAMEBUFFER),
            GLenum(GL_DEPTH_ATTACHMENT),
            GLenum(GL_RENDERBUFFER),
            depthRenderbuffer
        )

        var attachment = GLenum(GL_COLOR_ATTACHMENT0)
        glDrawBuffers(1, &attachment)

        let status = glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER))
        if status != GLenum(GL_FRAMEBUFFER_COMPLETE) {
            print("[OpenGLKit] 离屏 FBO 不完整: 0x\(String(status, radix: 16))")
        }

        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), 0)
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), 0)

        fboWidth = width
        fboHeight = height
    }

    private func destroyFramebuffer() {
        if depthRenderbuffer != 0 {
            glDeleteRenderbuffers(1, &depthRenderbuffer)
            depthRenderbuffer = 0
        }
        if colorTexture != 0 {
            glDeleteTextures(1, &colorTexture)
            colorTexture = 0
        }
        if fbo != 0 {
            glDeleteFramebuffers(1, &fbo)
            fbo = 0
        }
        fboWidth = 0
        fboHeight = 0
    }
}
#endif
