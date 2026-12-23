//
//  ColorInterpolationRenderer.swift
//  OpenGLKit
//
//  示例 2：顶点颜色与插值 —— 交错 VBO + EBO 索引 + varying 插值
//

#if os(iOS)
import Foundation
import OpenGLES
import simd

final class ColorInterpolationRenderer: GLExampleRenderer {
    private var program: GLShaderProgram?
    private var mesh: GLMesh?

    private static let vertexShader = """
    #version 300 es
    layout(location = 0) in vec3 aPosition;
    layout(location = 1) in vec3 aColor;
    uniform float uInvAspect;
    uniform float uScale;
    out vec3 vColor;
    void main() {
        gl_Position = vec4(aPosition.x * uInvAspect * uScale, aPosition.y * uScale, aPosition.z, 1.0);
        vColor = aColor;
    }
    """

    private static let fragmentShader = """
    #version 300 es
    precision mediump float;
    in vec3 vColor;
    out vec4 fragColor;
    void main() {
        // vColor 由光栅化阶段从三个顶点插值得到
        fragColor = vec4(vColor, 1.0);
    }
    """

    func setup() throws {
        program = try GLShaderProgram(vertexSource: Self.vertexShader, fragmentSource: Self.fragmentShader)

        // 交错布局：position(3 float) + color(3 float)，stride = 24 字节
        let s: Float = 0.42
        let vertices: [Float] = [
            -s, -s, 0.0,  0.95, 0.25, 0.25, // 左下 红
             s, -s, 0.0,  0.30, 0.88, 0.45, // 右下 绿
             s,  s, 0.0,  0.25, 0.55, 0.95, // 右上 蓝
            -s,  s, 0.0,  0.95, 0.80, 0.25  // 左上 黄
        ]
        let indices: [UInt16] = [0, 1, 2, 2, 3, 0]
        mesh = GLMesh(
            vertices: vertices,
            attributes: [
                GLVertexAttribute(location: 0, size: 3, normalized: false, offset: 0),
                GLVertexAttribute(location: 1, size: 3, normalized: false, offset: 3 * MemoryLayout<Float>.size)
            ],
            indices: indices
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
        program.setFloat("uScale", 1.0 + 0.06 * sin(Float(time) * 1.5))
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
