//
//  LightingRenderer.swift
//  OpenGLKit
//
//  示例 5：Phong 光照 —— 世界空间法线、法线矩阵（逆转置）、
//  环境光 + 漫反射 + Blinn-Phong 高光
//

#if os(iOS)
import Foundation
import OpenGLES
import simd

final class LightingRenderer: GLExampleRenderer {
    private var program: GLShaderProgram?
    private var mesh: GLMesh?

    private static let vertexShader = """
    #version 300 es
    layout(location = 0) in vec3 aPosition;
    layout(location = 1) in vec3 aNormal;
    uniform mat4 uModel;
    uniform mat4 uView;
    uniform mat4 uProjection;
    uniform mat4 uNormalMatrix;
    out vec3 vWorldPos;
    out vec3 vNormal;
    void main() {
        vec4 world = uModel * vec4(aPosition, 1.0);
        vWorldPos = world.xyz;
        // 非均匀缩放时法线必须用模型矩阵的逆转置矩阵变换
        vNormal = mat3(uNormalMatrix) * aNormal;
        gl_Position = uProjection * uView * world;
    }
    """

    private static let fragmentShader = """
    #version 300 es
    precision mediump float;
    in vec3 vWorldPos;
    in vec3 vNormal;
    uniform vec3 uViewPos;
    uniform vec3 uLightPos;
    uniform vec3 uBaseColor;
    out vec4 fragColor;
    void main() {
        vec3 N = normalize(vNormal);
        vec3 L = normalize(uLightPos - vWorldPos);
        vec3 V = normalize(uViewPos - vWorldPos);
        vec3 H = normalize(L + V);

        float ambient = 0.16;
        float diffuse = max(dot(N, L), 0.0);
        float specular = pow(max(dot(N, H), 0.0), 64.0);

        vec3 color = (ambient + diffuse) * uBaseColor
                   + specular * vec3(1.0, 0.95, 0.86) * 0.75;
        fragColor = vec4(color, 1.0);
    }
    """

    func setup() throws {
        program = try GLShaderProgram(vertexSource: Self.vertexShader, fragmentSource: Self.fragmentShader)

        // 顶点布局：position(3) + normal(3)
        let sphere = GLGeometry.sphere(radius: 1.0, rings: 28, sectors: 36)
        mesh = GLMesh(
            vertices: sphere.vertices,
            attributes: [
                GLVertexAttribute(location: 0, size: 3, normalized: false, offset: 0),
                GLVertexAttribute(location: 1, size: 3, normalized: false, offset: 3 * MemoryLayout<Float>.size)
            ],
            indices: sphere.indices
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
        glClearColor(0.05, 0.06, 0.09, 1.0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT) | GLbitfield(GL_DEPTH_BUFFER_BIT))

        let t = Float(time)
        // 故意使用非均匀缩放（椭球），验证法线矩阵的必要性
        let model = simd_float4x4.rotationY(t * 0.45)
            * simd_float4x4.rotationX(0.35)
            * simd_float4x4.scale(SIMD3<Float>(1.3, 0.85, 1.0))

        let distance: Float = 4.6 / min(aspect, 1.0)
        let eye = SIMD3<Float>(0, 0, distance)
        let view = simd_float4x4.lookAt(eye: eye, center: .zero, up: SIMD3<Float>(0, 1, 0))
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: aspect, near: 0.1, far: 100)

        // 光源绕场景缓慢旋转
        let lightPos = SIMD3<Float>(3.2 * cos(t * 0.8), 2.6, 3.2 * sin(t * 0.8))

        program.use()
        program.setMat4("uModel", model)
        program.setMat4("uView", view)
        program.setMat4("uProjection", projection)
        program.setMat4("uNormalMatrix", model.normalMatrix)
        program.setVec3("uViewPos", eye)
        program.setVec3("uLightPos", lightPos)
        program.setVec3("uBaseColor", SIMD3<Float>(0.95, 0.62, 0.28))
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
