//
//  BlendingRenderer.swift
//  OpenGLKit
//
//  示例 6：混合与半透明 —— Alpha 混合、关闭深度写入、由远到近排序
//

#if os(iOS)
import Foundation
import OpenGLES
import simd

final class BlendingRenderer: GLExampleRenderer {
    private struct TranslucentQuad {
        let center: SIMD3<Float>
        let color: SIMD4<Float>
        let rotationSpeed: Float
        let baseAngle: Float
    }

    private var program: GLShaderProgram?
    private var mesh: GLMesh?

    /// 三块半透明方块：位置、颜色、自转速度与初始角度
    private let translucentQuads: [TranslucentQuad] = [
        TranslucentQuad(
            center: SIMD3<Float>(-0.42, 0.12, 0.00),
            color: SIMD4<Float>(0.98, 0.30, 0.30, 0.62),
            rotationSpeed: 0.55,
            baseAngle: 0.0
        ),
        TranslucentQuad(
            center: SIMD3<Float>(0.42, -0.05, -0.55),
            color: SIMD4<Float>(0.30, 0.90, 0.50, 0.62),
            rotationSpeed: -0.45,
            baseAngle: 0.7
        ),
        TranslucentQuad(
            center: SIMD3<Float>(0.00, 0.32, 0.55),
            color: SIMD4<Float>(0.35, 0.55, 1.00, 0.62),
            rotationSpeed: 0.40,
            baseAngle: 1.5
        )
    ]

    private static let vertexShader = """
    #version 300 es
    layout(location = 0) in vec3 aPosition;
    uniform mat4 uMVP;
    void main() {
        gl_Position = uMVP * vec4(aPosition, 1.0);
    }
    """

    private static let fragmentShader = """
    #version 300 es
    precision mediump float;
    uniform vec4 uColor;
    out vec4 fragColor;
    void main() {
        fragColor = uColor;
    }
    """

    func setup() throws {
        program = try GLShaderProgram(vertexSource: Self.vertexShader, fragmentSource: Self.fragmentShader)

        let quad = GLGeometry.quad(size: 0.65)
        mesh = GLMesh(
            vertices: quad.vertices,
            attributes: [GLVertexAttribute(location: 0, size: 3, normalized: false, offset: 0)],
            indices: quad.indices
        )
    }

    func draw(time: TimeInterval, aspect: Float, targetFramebuffer: GLuint) {
        guard let program, let mesh else { return }

        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), targetFramebuffer)
        glDisable(GLenum(GL_BLEND))
        glEnable(GLenum(GL_DEPTH_TEST))
        glDepthFunc(GLenum(GL_LESS))
        glDepthMask(GLboolean(GL_TRUE))
        glDisable(GLenum(GL_CULL_FACE))
        glClearColor(0.07, 0.08, 0.12, 1.0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT) | GLbitfield(GL_DEPTH_BUFFER_BIT))

        let t = Float(time)
        let distance: Float = 4.4 / min(aspect, 1.0)
        let view = simd_float4x4.lookAt(eye: SIMD3<Float>(0, 0, distance), center: .zero, up: SIMD3<Float>(0, 1, 0))
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: aspect, near: 0.1, far: 100)

        program.use()

        // 1. 不透明物体：正常写深度
        let backdropModel = simd_float4x4.translation(SIMD3<Float>(0, 0, -1.2))
            * simd_float4x4.scale(0.95)
        program.setMat4("uMVP", projection * view * backdropModel)
        program.setVec4("uColor", SIMD4<Float>(0.32, 0.36, 0.44, 1.0))
        mesh.draw()

        // 2. 半透明物体：计算每块的模型矩阵与观察空间 z，由远到近排序
        let items: [(model: simd_float4x4, color: SIMD4<Float>, viewZ: Float)] = translucentQuads.map { quad in
            let model = simd_float4x4.translation(quad.center)
                * simd_float4x4.rotationZ(quad.baseAngle + quad.rotationSpeed * t)
            let viewPosition = view * model * SIMD4<Float>(0, 0, 0, 1)
            return (model, quad.color, viewPosition.z)
        }.sorted { $0.viewZ < $1.viewZ } // 观察空间 z 越小（越负）离相机越远，先画

        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
        glDepthMask(GLboolean(GL_FALSE)) // 半透明不写深度，仍参与深度测试

        for item in items {
            program.setMat4("uMVP", projection * view * item.model)
            program.setVec4("uColor", item.color)
            mesh.draw()
        }

        // 3. 恢复状态，避免泄漏到下一个 pass
        glDepthMask(GLboolean(GL_TRUE))
        glDisable(GLenum(GL_BLEND))
    }

    func teardown() {
        mesh?.destroy()
        program?.destroy()
        mesh = nil
        program = nil
    }
}
#endif
