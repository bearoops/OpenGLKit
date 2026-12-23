//
//  GLMesh.swift
//  OpenGLKit
//
//  VAO + VBO + EBO 封装。顶点按 float 交错布局，属性 offset 单位为字节。
//

#if os(iOS)
import Foundation
import OpenGLES

struct GLVertexAttribute {
    let location: GLuint
    let size: GLint
    let normalized: Bool
    /// 字节偏移
    let offset: Int
}

final class GLMesh {
    private let vao: GLuint
    private let vbo: GLuint
    private let ebo: GLuint
    let vertexCount: Int
    let indexCount: Int
    let primitive: GLenum

    /// - Parameters:
    ///   - vertices: 交错排列的 float 顶点数据
    ///   - attributes: 每个属性的 location / 分量数 / 字节偏移
    ///   - indices: 索引数据；为 nil 时使用 glDrawArrays
    ///   - primitive: GL_TRIANGLES / GL_POINTS 等
    init(
        vertices: [Float],
        attributes: [GLVertexAttribute],
        indices: [UInt16]? = nil,
        primitive: GLenum = GLenum(GL_TRIANGLES)
    ) {
        self.primitive = primitive
        let stride = attributes.map { $0.offset + Int($0.size) * MemoryLayout<Float>.size }.max() ?? 0
        let floatsPerVertex = max(stride / MemoryLayout<Float>.size, 1)
        self.vertexCount = vertices.count / floatsPerVertex

        var vao: GLuint = 0
        glGenVertexArrays(1, &vao)
        glBindVertexArray(vao)

        var vbo: GLuint = 0
        glGenBuffers(1, &vbo)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), vbo)
        vertices.withUnsafeBytes { raw in
            glBufferData(GLenum(GL_ARRAY_BUFFER), raw.count, raw.baseAddress, GLenum(GL_STATIC_DRAW))
        }

        for attribute in attributes {
            glEnableVertexAttribArray(attribute.location)
            glVertexAttribPointer(
                attribute.location,
                attribute.size,
                GLenum(GL_FLOAT),
                attribute.normalized ? GLboolean(GL_TRUE) : GLboolean(GL_FALSE),
                GLsizei(stride),
                UnsafeRawPointer(bitPattern: attribute.offset)
            )
        }

        var ebo: GLuint = 0
        if let indices, !indices.isEmpty {
            glGenBuffers(1, &ebo)
            glBindBuffer(GLenum(GL_ELEMENT_ARRAY_BUFFER), ebo)
            indices.withUnsafeBytes { raw in
                glBufferData(GLenum(GL_ELEMENT_ARRAY_BUFFER), raw.count, raw.baseAddress, GLenum(GL_STATIC_DRAW))
            }
            self.indexCount = indices.count
        } else {
            self.indexCount = 0
        }

        glBindVertexArray(0)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), 0)

        self.vao = vao
        self.vbo = vbo
        self.ebo = ebo
    }

    func draw() {
        glBindVertexArray(vao)
        if indexCount > 0 {
            glDrawElements(primitive, GLsizei(indexCount), GLenum(GL_UNSIGNED_SHORT), nil)
        } else {
            glDrawArrays(primitive, 0, GLsizei(vertexCount))
        }
        glBindVertexArray(0)
    }

    func destroy() {
        if ebo != 0 {
            var buffer = ebo
            glDeleteBuffers(1, &buffer)
        }
        var vertexBuffer = vbo
        glDeleteBuffers(1, &vertexBuffer)
        var array = vao
        glDeleteVertexArrays(1, &array)
    }
}
#endif
