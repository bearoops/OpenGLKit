//
//  GLTexture.swift
//  OpenGLKit
//
//  2D 纹理创建与绑定：RGBA8 上传、mipmap、过滤与环绕参数。
//

#if os(iOS)
import Foundation
import OpenGLES

final class GLTexture {
    let id: GLuint
    let width: Int
    let height: Int

    /// - Parameters:
    ///   - pixels: RGBA8 像素数据，行优先，原点在左上角（上传到 GL 后左下角为 (0,0)）
    ///   - generateMipmap: 是否生成 mip 链
    ///   - wrap: GL_REPEAT / GL_CLAMP_TO_EDGE / GL_MIRRORED_REPEAT
    ///   - minFilter: 使用 mipmap 时必须选 GL_*_MIPMAP_*，否则纹理不完整会显示全黑
    init(
        width: Int,
        height: Int,
        pixels: [UInt8],
        generateMipmap: Bool = true,
        wrap: GLint = GL_REPEAT,
        minFilter: GLint = GL_LINEAR_MIPMAP_LINEAR,
        magFilter: GLint = GL_LINEAR
    ) {
        self.width = width
        self.height = height

        var texture: GLuint = 0
        glGenTextures(1, &texture)
        glBindTexture(GLenum(GL_TEXTURE_2D), texture)

        // 行不是 4 字节对齐时必须设置为 1
        glPixelStorei(GLenum(GL_UNPACK_ALIGNMENT), 1)
        pixels.withUnsafeBytes { raw in
            glTexImage2D(
                GLenum(GL_TEXTURE_2D),
                0,
                GL_RGBA8,
                GLsizei(width),
                GLsizei(height),
                0,
                GLenum(GL_RGBA),
                GLenum(GL_UNSIGNED_BYTE),
                raw.baseAddress
            )
        }
        if generateMipmap {
            glGenerateMipmap(GLenum(GL_TEXTURE_2D))
        }
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), minFilter)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), magFilter)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), wrap)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), wrap)
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)

        id = texture
    }

    /// 绑定到指定纹理单元
    func bind(unit: Int32 = 0) {
        glActiveTexture(GLenum(GL_TEXTURE0) + GLenum(unit))
        glBindTexture(GLenum(GL_TEXTURE_2D), id)
    }

    func destroy() {
        var texture = id
        glDeleteTextures(1, &texture)
    }
}
#endif
