//
//  TriangleRenderer.swift
//  OpenGLKit
//
//  示例 1：Hello Triangle —— 最小渲染管线
//  清屏 → 编译链接着色器 → 上传 VBO → glDrawArrays 画一个三角形。
//

#if os(iOS)
import Foundation
import OpenGLES
import simd

final class TriangleRenderer: GLExampleRenderer {
    private var program: GLShaderProgram?
    private var mesh: GLMesh?

    private static let vertexShader = """
    #version 300 es
    layout(location = 0) in vec3 aPosition;
    uniform float uInvAspect;
    void main() {
        // 乘以 1/aspect 修正宽高比，让三角形在方形/竖屏视口里不变形
        gl_Position = vec4(aPosition.x * uInvAspect, aPosition.y, aPosition.z, 1.0);
    }
    """

    private static let fragmentShader = """
    #version 300 es
    precision mediump float;
    uniform vec3 uColor;
    out vec4 fragColor;
    void main() {
        fragColor = vec4(uColor, 1.0);
    }
    """

    func setup() throws {
        program = try GLShaderProgram(vertexSource: Self.vertexShader, fragmentSource: Self.fragmentShader)
        let vertices: [Float] = [
             0.00,  0.42, 0.0,
            -0.30, -0.32, 0.0,
             0.30, -0.32, 0.0
        ]
        mesh = GLMesh(
            vertices: vertices,
            attributes: [GLVertexAttribute(location: 0, size: 3, normalized: false, offset: 0)]
        )
    }

    func draw(time: TimeInterval, aspect: Float, targetFramebuffer: GLuint) {
        guard let program, let mesh else { return }

        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), targetFramebuffer)
        glDisable(GLenum(GL_DEPTH_TEST))
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_CULL_FACE))
        glClearColor(0.07, 0.08, 0.12, 1.0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT))

        program.use()
        program.setFloat("uInvAspect", 1.0 / max(aspect, 0.0001))
        let hue = Float(time * 0.18).truncatingRemainder(dividingBy: 1)
        program.setVec3("uColor", hsvToRGB(h: hue, s: 0.62, v: 1.0))
        mesh.draw()
    }

    func teardown() {
        mesh?.destroy()
        program?.destroy()
        mesh = nil
        program = nil
    }
}
#endif
