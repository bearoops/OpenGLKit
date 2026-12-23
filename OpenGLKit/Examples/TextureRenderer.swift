//
//  TextureRenderer.swift
//  OpenGLKit
//
//  示例 3：纹理贴图 —— 程序化棋盘格纹理、mipmap、UV 翻转、旋转展示过滤效果
//

#if os(iOS)
import Foundation
import OpenGLES
import simd

final class TextureRenderer: GLExampleRenderer {
    private var program: GLShaderProgram?
    private var mesh: GLMesh?
    private var texture: GLTexture?

    private static let vertexShader = """
    #version 300 es
    layout(location = 0) in vec3 aPosition;
    layout(location = 1) in vec2 aTexCoord;
    uniform mat4 uMVP;
    out vec2 vTexCoord;
    void main() {
        vTexCoord = aTexCoord;
        gl_Position = uMVP * vec4(aPosition, 1.0);
    }
    """

    private static let fragmentShader = """
    #version 300 es
    precision mediump float;
    in vec2 vTexCoord;
    uniform sampler2D uTexture;
    out vec4 fragColor;
    void main() {
        fragColor = texture(uTexture, vTexCoord);
    }
    """

    func setup() throws {
        program = try GLShaderProgram(vertexSource: Self.vertexShader, fragmentSource: Self.fragmentShader)

        // 顶点布局：position(3) + texCoord(2)，stride = 20 字节
        // 图片像素原点在左上角、GL 纹理原点在左下角 → UV 的 v 取 1 - v 完成翻转
        let s: Float = 0.8
        let vertices: [Float] = [
            -s, -s, 0.0,  0.0, 1.0, // 左下
             s, -s, 0.0,  1.0, 1.0, // 右下
             s,  s, 0.0,  1.0, 0.0, // 右上
            -s,  s, 0.0,  0.0, 0.0  // 左上
        ]
        let indices: [UInt16] = [0, 1, 2, 2, 3, 0]
        mesh = GLMesh(
            vertices: vertices,
            attributes: [
                GLVertexAttribute(location: 0, size: 3, normalized: false, offset: 0),
                GLVertexAttribute(location: 1, size: 2, normalized: false, offset: 3 * MemoryLayout<Float>.size)
            ],
            indices: indices
        )

        let size = 256
        texture = GLTexture(width: size, height: size, pixels: Self.makeCheckerboard(size: size))
    }

    func draw(time: TimeInterval, aspect: Float, targetFramebuffer: GLuint) {
        guard let program, let mesh, let texture else { return }

        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), targetFramebuffer)
        glDisable(GLenum(GL_DEPTH_TEST))
        glDisable(GLenum(GL_BLEND))
        glDisable(GLenum(GL_CULL_FACE))
        glClearColor(0.07, 0.08, 0.12, 1.0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT))

        let t = Float(time)
        let model = simd_float4x4.rotationY(t * 0.75) * simd_float4x4.rotationX(sin(t * 0.45) * 0.28)
        let distance: Float = 3.0 / min(aspect, 1.0)
        let view = simd_float4x4.lookAt(eye: SIMD3<Float>(0, 0, distance), center: .zero, up: SIMD3<Float>(0, 1, 0))
        let projection = simd_float4x4.perspective(fovY: Float.pi / 4, aspect: aspect, near: 0.1, far: 50)

        program.use()
        program.setMat4("uMVP", projection * view * model)
        texture.bind(unit: 0)
        program.setInt("uTexture", 0)
        mesh.draw()
    }

    func teardown() {
        texture?.destroy()
        mesh?.destroy()
        program?.destroy()
        texture = nil
        mesh = nil
        program = nil
    }

    // MARK: - 程序化纹理

    /// 8×8 棋盘格 + 四角颜色标记（左上红 / 右上黄 / 左下青 / 右下绿）
    /// 像素按行优先、y = 0 为图片顶部生成。
    private static func makeCheckerboard(size: Int) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let cells = 8
        let cell = size / cells

        for y in 0..<size {
            for x in 0..<size {
                let cx = x / cell
                let cy = y / cell
                var r: Int
                var g: Int
                var b: Int
                if (cx + cy) % 2 == 0 {
                    (r, g, b) = (236, 238, 245)
                } else {
                    (r, g, b) = (62, 96, 170)
                }

                if x < cell && y < cell {
                    (r, g, b) = (232, 72, 72)       // 左上 红
                } else if x >= size - cell && y < cell {
                    (r, g, b) = (240, 196, 64)      // 右上 黄
                } else if x < cell && y >= size - cell {
                    (r, g, b) = (64, 196, 204)      // 左下 青
                } else if x >= size - cell && y >= size - cell {
                    (r, g, b) = (62, 190, 112)      // 右下 绿
                }

                let i = (y * size + x) * 4
                pixels[i] = UInt8(r)
                pixels[i + 1] = UInt8(g)
                pixels[i + 2] = UInt8(b)
                pixels[i + 3] = 255
            }
        }
        return pixels
    }
}
#endif
