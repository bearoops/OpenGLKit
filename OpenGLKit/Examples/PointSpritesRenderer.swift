//
//  PointSpritesRenderer.swift
//  OpenGLKit
//
//  示例 9：点精灵粒子 —— gl_PointSize / gl_PointCoord、加色混合
//  粒子位置与颜色全部在顶点着色器里由「种子 + 时间」程序化生成，CPU 零更新。
//

#if os(iOS)
import Foundation
import OpenGLES
import simd

final class PointSpritesRenderer: GLExampleRenderer {
    private let particleCount = 320
    private var program: GLShaderProgram?
    private var vao: GLuint = 0
    private var vbo: GLuint = 0

    private static let vertexShader = """
    #version 300 es
    layout(location = 0) in vec4 aSeed; // x,y: 随机相位  z: 速度因子  w: 大小因子
    uniform float uTime;
    uniform float uInvAspect;
    out vec4 vColor;
    void main() {
        float t = uTime * (0.35 + aSeed.z * 0.9);
        float angle = aSeed.x * 6.2831853 + t;
        float radius = 0.12 + aSeed.y * 0.78;
        vec3 pos = vec3(
            cos(angle) * radius,
            sin(angle) * radius * 0.82,
            sin(angle * 2.0 + aSeed.x * 12.0) * 0.25
        );

        gl_Position = vec4(pos.x * uInvAspect, pos.y, pos.z, 1.0);

        // 点的大小单位为像素
        float twinkle = 0.55 + 0.45 * sin(uTime * 2.2 + aSeed.x * 30.0);
        gl_PointSize = (10.0 + aSeed.w * 34.0) * twinkle;

        vColor = vec4(0.5 + 0.5 * cos(uTime * 0.6 + aSeed.xyz + vec3(0.0, 2.1, 4.2)), 1.0);
    }
    """

    private static let fragmentShader = """
    #version 300 es
    precision mediump float;
    in vec4 vColor;
    out vec4 fragColor;
    void main() {
        // gl_PointCoord 范围 [0,1]，(0.5, 0.5) 为点中心
        vec2 offset = gl_PointCoord - vec2(0.5);
        float dist = length(offset);
        if (dist > 0.5) discard;

        float glow = smoothstep(0.5, 0.0, dist);
        glow *= glow;
        // 预乘 alpha，配合 GL_ONE / GL_ONE 加色混合
        fragColor = vec4(vColor.rgb * glow, glow);
    }
    """

    func setup() throws {
        program = try GLShaderProgram(vertexSource: Self.vertexShader, fragmentSource: Self.fragmentShader)

        // 确定性伪随机种子（避免每次启动分布不同）
        var state: UInt64 = 0x9E3779B97F4A7C15
        func random() -> Float {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Float((state >> 33) & 0xFFFFFF) / Float(0xFFFFFF)
        }

        var seeds: [Float] = []
        seeds.reserveCapacity(particleCount * 4)
        for _ in 0..<particleCount {
            seeds.append(contentsOf: [random(), random(), random(), random()])
        }

        glGenVertexArrays(1, &vao)
        glBindVertexArray(vao)

        glGenBuffers(1, &vbo)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), vbo)
        seeds.withUnsafeBytes { raw in
            glBufferData(GLenum(GL_ARRAY_BUFFER), raw.count, raw.baseAddress, GLenum(GL_STATIC_DRAW))
        }
        glEnableVertexAttribArray(0)
        glVertexAttribPointer(0, 4, GLenum(GL_FLOAT), GLboolean(GL_FALSE), GLsizei(4 * MemoryLayout<Float>.size), nil)

        glBindVertexArray(0)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), 0)
    }

    func draw(time: TimeInterval, aspect: Float, targetFramebuffer: GLuint) {
        guard let program else { return }

        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), targetFramebuffer)
        glDisable(GLenum(GL_DEPTH_TEST))
        glDepthMask(GLboolean(GL_FALSE))
        glDisable(GLenum(GL_CULL_FACE))
        glEnable(GLenum(GL_BLEND))
        glBlendFunc(GLenum(GL_ONE), GLenum(GL_ONE)) // 加色混合：叠加越亮
        glClearColor(0.02, 0.025, 0.06, 1.0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT))

        program.use()
        program.setFloat("uTime", Float(time))
        program.setFloat("uInvAspect", 1.0 / max(aspect, 0.0001))

        glBindVertexArray(vao)
        glDrawArrays(GLenum(GL_POINTS), 0, GLsizei(particleCount))
        glBindVertexArray(0)

        glDisable(GLenum(GL_BLEND))
        glDepthMask(GLboolean(GL_TRUE))
    }

    func teardown() {
        if vbo != 0 {
            glDeleteBuffers(1, &vbo)
            vbo = 0
        }
        if vao != 0 {
            glDeleteVertexArrays(1, &vao)
            vao = 0
        }
        program?.destroy()
        program = nil
    }
}
#endif
