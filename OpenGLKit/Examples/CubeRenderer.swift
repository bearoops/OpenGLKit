//
//  CubeRenderer.swift
//  OpenGLKit
//
//  示例 4：3D 立方体 —— MVP 矩阵、深度测试、背面剔除、EBO 索引绘制
//

#if os(iOS)
import Foundation
import OpenGLES
import simd

final class CubeRenderer: GLExampleRenderer {
    private var program: GLShaderProgram?
    private var mesh: GLMesh?

    private static let vertexShader = """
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

    private static let fragmentShader = """
    #version 300 es
    precision mediump float;
    in vec3 vColor;
    out vec4 fragColor;
    void main() {
        fragColor = vec4(vColor, 1.0);
    }
    """

    func setup() throws {
        program = try GLShaderProgram(vertexSource: Self.vertexShader, fragmentSource: Self.fragmentShader)

        // 顶点布局：position(3) + color(3)，每个面 4 个独立顶点，共 24 顶点 / 36 索引
        let cube = GLGeometry.coloredCube(size: 0.7)
        mesh = GLMesh(
            vertices: cube.vertices,
            attributes: [
                GLVertexAttribute(location: 0, size: 3, normalized: false, offset: 0),
                GLVertexAttribute(location: 1, size: 3, normalized: false, offset: 3 * MemoryLayout<Float>.size)
            ],
            indices: cube.indices
        )
    }

    func draw(time: TimeInterval, aspect: Float, targetFramebuffer: GLuint) {
        guard let program, let mesh else { return }

        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), targetFramebuffer)
        glEnable(GLenum(GL_DEPTH_TEST))
        glDepthFunc(GLenum(GL_LESS))
        glDepthMask(GLboolean(GL_TRUE))
        glEnable(GLenum(GL_CULL_FACE))
        glCullFace(GLenum(GL_BACK))
        glFrontFace(GLenum(GL_CCW))
        glDisable(GLenum(GL_BLEND))
        glClearColor(0.07, 0.08, 0.12, 1.0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT) | GLbitfield(GL_DEPTH_BUFFER_BIT))

        let t = Float(time)
        // 绕倾斜轴旋转，任意时刻都能同时看到 2~3 个面
        let model = simd_float4x4.rotation(
            angle: t * 0.7,
            axis: simd_normalize(SIMD3<Float>(1.0, 0.8, 0.35))
        )
        // 竖屏 / 方形视口下把相机拉远，保证水平方向也能完整看到立方体
        let distance: Float = 4.0 / min(aspect, 1.0)
        let view = simd_float4x4.lookAt(eye: SIMD3<Float>(0, 0, distance), center: .zero, up: SIMD3<Float>(0, 1, 0))
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: aspect, near: 0.1, far: 100)

        program.use()
        program.setMat4("uMVP", projection * view * model)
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
