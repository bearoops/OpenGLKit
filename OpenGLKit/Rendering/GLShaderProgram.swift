//
//  GLShaderProgram.swift
//  OpenGLKit
//
//  着色器编译 / 链接与 uniform 设置。编译、链接失败会抛出带 info log 的错误，
//  避免「黑屏只能猜」。uniform 位置按名称缓存，避免每帧 glGetUniformLocation。
//

#if os(iOS)
import Foundation
import OpenGLES
import simd

enum GLProgramError: Error, CustomStringConvertible {
    case shaderCompile(stage: String, log: String)
    case programLink(log: String)

    var description: String {
        switch self {
        case let .shaderCompile(stage, log):
            return "[\(stage) Shader] 编译失败:\n\(log)"
        case let .programLink(log):
            return "[Program] 链接失败:\n\(log)"
        }
    }
}

final class GLShaderProgram {
    let id: GLuint
    private var uniformLocations: [String: GLint] = [:]

    init(vertexSource: String, fragmentSource: String) throws {
        let vs = try Self.compile(source: vertexSource, type: GLenum(GL_VERTEX_SHADER), stageName: "Vertex")
        let fs: GLuint
        do {
            fs = try Self.compile(source: fragmentSource, type: GLenum(GL_FRAGMENT_SHADER), stageName: "Fragment")
        } catch {
            glDeleteShader(vs)
            throw error
        }

        let program = glCreateProgram()
        glAttachShader(program, vs)
        glAttachShader(program, fs)
        glLinkProgram(program)

        var status: GLint = 0
        glGetProgramiv(program, GLenum(GL_LINK_STATUS), &status)
        if status == GL_FALSE {
            let log = Self.infoLog(program: program)
            glDeleteShader(vs)
            glDeleteShader(fs)
            glDeleteProgram(program)
            throw GLProgramError.programLink(log: log)
        }

        glDetachShader(program, vs)
        glDetachShader(program, fs)
        glDeleteShader(vs)
        glDeleteShader(fs)
        id = program
    }

    func use() {
        glUseProgram(id)
    }

    func location(_ name: String) -> GLint {
        if let cached = uniformLocations[name] {
            return cached
        }
        let loc = glGetUniformLocation(id, name)
        uniformLocations[name] = loc
        return loc
    }

    func setInt(_ name: String, _ value: Int32) {
        let loc = location(name)
        guard loc >= 0 else { return }
        glUniform1i(loc, value)
    }

    func setFloat(_ name: String, _ value: Float) {
        let loc = location(name)
        guard loc >= 0 else { return }
        glUniform1f(loc, value)
    }

    func setVec2(_ name: String, _ x: Float, _ y: Float) {
        let loc = location(name)
        guard loc >= 0 else { return }
        glUniform2f(loc, x, y)
    }

    func setVec3(_ name: String, _ v: SIMD3<Float>) {
        let loc = location(name)
        guard loc >= 0 else { return }
        glUniform3f(loc, v.x, v.y, v.z)
    }

    func setVec4(_ name: String, _ v: SIMD4<Float>) {
        let loc = location(name)
        guard loc >= 0 else { return }
        glUniform4f(loc, v.x, v.y, v.z, v.w)
    }

    /// 上传列主序 4x4 矩阵（simd_float4x4 内存布局与 GLfloat[16] 一致）
    func setMat4(_ name: String, _ matrix: simd_float4x4) {
        let loc = location(name)
        guard loc >= 0 else { return }
        var copy = matrix
        withUnsafePointer(to: &copy) { pointer in
            pointer.withMemoryRebound(to: GLfloat.self, capacity: 16) { floats in
                glUniformMatrix4fv(loc, 1, GLboolean(GL_FALSE), floats)
            }
        }
    }

    func destroy() {
        var program = id
        glDeleteProgram(program)
    }

    // MARK: - Private

    private static func compile(source: String, type: GLenum, stageName: String) throws -> GLuint {
        let shader = glCreateShader(type)
        source.withCString { cString in
            var pointer: UnsafePointer<GLchar>? = cString
            glShaderSource(shader, 1, &pointer, nil)
        }
        glCompileShader(shader)

        var status: GLint = 0
        glGetShaderiv(shader, GLenum(GL_COMPILE_STATUS), &status)
        if status == GL_FALSE {
            let log = infoLog(shader: shader)
            glDeleteShader(shader)
            throw GLProgramError.shaderCompile(stage: stageName, log: log)
        }
        return shader
    }

    private static func infoLog(shader: GLuint) -> String {
        var length: GLint = 0
        glGetShaderiv(shader, GLenum(GL_INFO_LOG_LENGTH), &length)
        guard length > 1 else { return "" }
        var buffer = [GLchar](repeating: 0, count: Int(length))
        glGetShaderInfoLog(shader, length, nil, &buffer)
        return String(cString: buffer)
    }

    private static func infoLog(program: GLuint) -> String {
        var length: GLint = 0
        glGetProgramiv(program, GLenum(GL_INFO_LOG_LENGTH), &length)
        guard length > 1 else { return "" }
        var buffer = [GLchar](repeating: 0, count: Int(length))
        glGetProgramInfoLog(program, length, nil, &buffer)
        return String(cString: buffer)
    }
}
#endif
