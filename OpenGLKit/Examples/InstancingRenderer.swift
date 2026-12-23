//
//  InstancingRenderer.swift
//  OpenGLKit
//
//  示例 8：实例化绘制 —— 一次 Draw Call 绘制 256 个立方体
//  用 4 个 vec4 属性（divisor = 1）传每实例模型矩阵，glDrawElementsInstanced 提交。
//

#if os(iOS)
import Foundation
import OpenGLES
import simd

final class InstancingRenderer: GLExampleRenderer {
    private let gridSize = 16
    private let spacing: Float = 0.26
    private var instanceCount: Int { gridSize * gridSize }

    private var program: GLShaderProgram?
    private var vao: GLuint = 0
    private var vertexVBO: GLuint = 0
    private var indexEBO: GLuint = 0
    private var instanceVBO: GLuint = 0
    private var indexCount: Int = 0
    private var instanceMatrices: [Float] = []

    private static let vertexShader = """
    #version 300 es
    layout(location = 0) in vec3 aPosition;
    layout(location = 1) in vec4 aModel0;
    layout(location = 2) in vec4 aModel1;
    layout(location = 3) in vec4 aModel2;
    layout(location = 4) in vec4 aModel3;
    uniform mat4 uViewProjection;
    out vec3 vColor;
    void main() {
        mat4 model = mat4(aModel0, aModel1, aModel2, aModel3);
        vec4 world = model * vec4(aPosition, 1.0);

        // 用实例的世界坐标生成平滑配色
        vec3 offset = aModel3.xyz;
        vColor = vec3(
            0.55 + 0.45 * sin(offset.x * 1.9 + 0.4),
            0.55 + 0.45 * sin(offset.z * 1.7 + 2.2),
            0.70 + 0.30 * sin((offset.x + offset.z) * 1.1 + 4.0)
        );
        gl_Position = uViewProjection * world;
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

        let cube = GLGeometry.cubePositions(size: 0.5)
        indexCount = cube.indices.count
        instanceMatrices = [Float](repeating: 0, count: instanceCount * 16)

        // 手工组装 VAO：一个静态顶点 VBO + 索引 EBO + 一个动态实例矩阵 VBO
        glGenVertexArrays(1, &vao)
        glBindVertexArray(vao)

        glGenBuffers(1, &vertexVBO)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), vertexVBO)
        cube.vertices.withUnsafeBytes { raw in
            glBufferData(GLenum(GL_ARRAY_BUFFER), raw.count, raw.baseAddress, GLenum(GL_STATIC_DRAW))
        }
        glEnableVertexAttribArray(0)
        glVertexAttribPointer(0, 3, GLenum(GL_FLOAT), GLboolean(GL_FALSE), GLsizei(3 * MemoryLayout<Float>.size), nil)

        glGenBuffers(1, &indexEBO)
        glBindBuffer(GLenum(GL_ELEMENT_ARRAY_BUFFER), indexEBO)
        cube.indices.withUnsafeBytes { raw in
            glBufferData(GLenum(GL_ELEMENT_ARRAY_BUFFER), raw.count, raw.baseAddress, GLenum(GL_STATIC_DRAW))
        }

        // 实例数据：每实例 16 个 float（列主序 mat4），stride = 64 字节
        glGenBuffers(1, &instanceVBO)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), instanceVBO)
        instanceMatrices.withUnsafeBytes { raw in
            glBufferData(GLenum(GL_ARRAY_BUFFER), raw.count, raw.baseAddress, GLenum(GL_DYNAMIC_DRAW))
        }

        let matrixStride = GLsizei(16 * MemoryLayout<Float>.size)
        let columnBytes = 4 * MemoryLayout<Float>.size
        for column in 0..<4 {
            let location = GLuint(1 + column)
            glEnableVertexAttribArray(location)
            glVertexAttribPointer(
                location,
                4,
                GLenum(GL_FLOAT),
                GLboolean(GL_FALSE),
                matrixStride,
                UnsafeRawPointer(bitPattern: column * columnBytes)
            )
            // 关键：每个实例前进一次，而不是每个顶点前进一次
            glVertexAttribDivisor(location, 1)
        }

        glBindVertexArray(0)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), 0)
    }

    func draw(time: TimeInterval, aspect: Float, targetFramebuffer: GLuint) {
        guard let program else { return }

        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), targetFramebuffer)
        glEnable(GLenum(GL_DEPTH_TEST))
        glDepthFunc(GLenum(GL_LESS))
        glDepthMask(GLboolean(GL_TRUE))
        glEnable(GLenum(GL_CULL_FACE))
        glCullFace(GLenum(GL_BACK))
        glFrontFace(GLenum(GL_CCW))
        glDisable(GLenum(GL_BLEND))
        glClearColor(0.05, 0.06, 0.10, 1.0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT) | GLbitfield(GL_DEPTH_BUFFER_BIT))

        let t = Float(time)
        updateInstanceMatrices(time: t)

        // 每帧只更新实例缓冲，不需要逐个实例设置 uniform
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), instanceVBO)
        instanceMatrices.withUnsafeBytes { raw in
            glBufferSubData(GLenum(GL_ARRAY_BUFFER), 0, raw.count, raw.baseAddress)
        }

        let distance: Float = 6.2 / min(aspect, 1.0)
        let view = simd_float4x4.lookAt(
            eye: SIMD3<Float>(0, distance * 0.48, distance * 0.88),
            center: SIMD3<Float>(0, -0.05, 0),
            up: SIMD3<Float>(0, 1, 0)
        )
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: aspect, near: 0.1, far: 100)

        program.use()
        program.setMat4("uViewProjection", projection * view)

        glBindVertexArray(vao)
        glDrawElementsInstanced(
            GLenum(GL_TRIANGLES),
            GLsizei(indexCount),
            GLenum(GL_UNSIGNED_SHORT),
            nil,
            GLsizei(instanceCount)
        )
        glBindVertexArray(0)
    }

    func teardown() {
        if instanceVBO != 0 {
            glDeleteBuffers(1, &instanceVBO)
            instanceVBO = 0
        }
        if indexEBO != 0 {
            glDeleteBuffers(1, &indexEBO)
            indexEBO = 0
        }
        if vertexVBO != 0 {
            glDeleteBuffers(1, &vertexVBO)
            vertexVBO = 0
        }
        if vao != 0 {
            glDeleteVertexArrays(1, &vao)
            vao = 0
        }
        program?.destroy()
        program = nil
    }

    // MARK: - 实例矩阵

    private func updateInstanceMatrices(time: Float) {
        let half = Float(gridSize - 1) * 0.5
        let axis = simd_normalize(SIMD3<Float>(0.3, 1.0, 0.2))

        for row in 0..<gridSize {
            for column in 0..<gridSize {
                let index = row * gridSize + column
                let x = (Float(column) - half) * spacing
                let z = (Float(row) - half) * spacing
                // 起伏的波浪高度
                let y = sin(x * 1.3 + time * 1.2) * cos(z * 1.1 + time * 0.9) * 0.45
                let angle = time * (0.8 + (x + z) * 0.15) + x * 0.7 + z * 0.4

                let model = simd_float4x4.translation(SIMD3<Float>(x, y, z))
                    * simd_float4x4.rotation(angle: angle, axis: axis)
                    * simd_float4x4.scale(0.14)

                let base = index * 16
                let floats = model.columnMajorFloats
                for i in 0..<16 {
                    instanceMatrices[base + i] = floats[i]
                }
            }
        }
    }
}
#endif
