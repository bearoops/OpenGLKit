//
//  GLExample.swift
//  OpenGLKit
//
//  示例元数据与目录：标题、简介、关键知识点、常用 API 与渲染器工厂。
//

import Foundation
import SwiftUI

struct GLExample: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let category: String
    let symbol: String
    let tint: Color
    let tags: [String]
    let summary: String
    let keyPoints: [String]
    let apis: [String]

    static func == (lhs: GLExample, rhs: GLExample) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

enum GLExampleCatalog {
    static let categories: [String] = [
        "基础管线",
        "几何与光照",
        "混合与后处理",
        "批量与粒子"
    ]

    static let examples: [GLExample] = [
        GLExample(
            id: "triangle",
            title: "Hello Triangle",
            subtitle: "最小渲染管线：着色器 + VBO + glDrawArrays",
            category: "基础管线",
            symbol: "triangle.fill",
            tint: .orange,
            tags: ["着色器", "VBO", "VAO"],
            summary: "OpenGL ES 3.0 的最小可运行渲染：EAGLContext + CAEAGLLayer 建立默认帧缓冲，编译链接着色器，上传 3 个顶点，用 glDrawArrays 画出第一个三角形，并通过 uniform 让颜色随时间变化。",
            keyPoints: [
                "EAGL 建立上下文与默认帧缓冲，CADisplayLink 每帧驱动 draw 并 presentRenderbuffer 上屏。",
                "顶点着色器直接把局部坐标输出到 NDC（乘 1/aspect 修正宽高比），片元着色器输出纯色。",
                "着色器编译 / 链接后必须检查 GL_COMPILE_STATUS / GL_LINK_STATUS，失败时打印 info log。",
                "VAO 记录属性指针配置，绘制时绑定 VAO + 程序后调用 glDrawArrays 即可。"
            ],
            apis: [
                "EAGLContext(api: .openGLES3)",
                "glCreateShader / glCompileShader",
                "glCreateProgram / glLinkProgram / glUseProgram",
                "glGenVertexArrays / glBindVertexArray",
                "glGenBuffers / glBufferData",
                "glVertexAttribPointer",
                "glDrawArrays"
            ]
        ),
        GLExample(
            id: "colorQuad",
            title: "顶点颜色与插值",
            subtitle: "交错 VBO、EBO 索引与 varying 插值",
            category: "基础管线",
            symbol: "paintpalette.fill",
            tint: .green,
            tags: ["VBO", "EBO", "varying"],
            summary: "一个四边形只上传 4 个顶点（位置 + 颜色交错存放），通过索引缓冲绘制 2 个三角形。顶点着色器输出到 varying 的颜色在光栅化阶段插值，形成四角渐变色。",
            keyPoints: [
                "交错顶点布局：position(3 float) + color(3 float)，stride = 24 字节，offset 传字节偏移。",
                "EBO 复用 4 个顶点绘制 2 个三角形：glDrawElements + GL_UNSIGNED_SHORT 索引。",
                "顶点着色器的 out 变量经光栅化插值后传入片元着色器（varying）。",
                "EBO 的绑定记录在当前 VAO 中，切换 VAO 即可恢复整套顶点输入配置。"
            ],
            apis: [
                "glVertexAttribPointer(..., stride, offset)",
                "glBufferData(GL_ELEMENT_ARRAY_BUFFER, ...)",
                "glDrawElements",
                "out vec3 vColor / in vec3 vColor"
            ]
        ),
        GLExample(
            id: "texture",
            title: "纹理贴图",
            subtitle: "纹理上传、mipmap、UV 翻转与过滤",
            category: "基础管线",
            symbol: "photo.fill",
            tint: .blue,
            tags: ["纹理", "mipmap", "采样"],
            summary: "程序化生成 256×256 的棋盘格纹理（四角带颜色标记），上传到 GPU 并生成 mipmap，贴在一个旋转的四边形上，观察 UV 方向与缩小过滤效果。",
            keyPoints: [
                "glTexImage2D 上传 RGBA8 像素，glGenerateMipmap 生成 mip 链；缩小过滤用 GL_LINEAR_MIPMAP_LINEAR，否则纹理不完整会显示全黑。",
                "OpenGL 纹理原点在左下角、图片像素原点在左上角 → UV 的 v 取 1 - v（或翻转像素数据）。画面左上应为红块、右下为绿块。",
                "采样器 uniform 绑定纹理单元：glActiveTexture(GL_TEXTURE0) + glUniform1i(uTexture, 0)。",
                "行宽不是 4 字节对齐时需要 glPixelStorei(GL_UNPACK_ALIGNMENT, 1)。"
            ],
            apis: [
                "glGenTextures / glBindTexture",
                "glTexImage2D",
                "glGenerateMipmap",
                "glTexParameteri(MIN/MAG_FILTER, WRAP_S/T)",
                "glActiveTexture / glUniform1i",
                "texture(uTexture, vTexCoord)"
            ]
        ),
        GLExample(
            id: "cube",
            title: "3D 立方体：MVP 与深度测试",
            subtitle: "透视投影、深度测试、背面剔除与 EBO",
            category: "几何与光照",
            symbol: "cube.fill",
            tint: .indigo,
            tags: ["MVP", "深度测试", "面剔除"],
            summary: "透视投影下的旋转彩色立方体：每个面 4 个独立顶点带各自颜色，共 24 顶点 / 36 索引。开启深度测试与背面剔除后，遮挡关系与背面剔除都正确工作。",
            keyPoints: [
                "MVP = Projection × View × Model，矩阵列主序上传，glUniformMatrix4fv 的 transpose 传 GL_FALSE。",
                "开启 GL_DEPTH_TEST（GL_LESS）解决前后遮挡；清屏时必须同时清 GL_DEPTH_BUFFER_BIT。",
                "开启 GL_CULL_FACE（GL_BACK、GL_CCW 为正面）剔除背面，减少约一半片元。",
                "透视投影产生 w 分量，除以 w 得到 NDC，OpenGL 的 NDC 深度范围是 [-1, 1]。"
            ],
            apis: [
                "simd_float4x4.perspective / lookAt",
                "glUniformMatrix4fv",
                "glEnable(GL_DEPTH_TEST) / glDepthFunc",
                "glEnable(GL_CULL_FACE) / glCullFace / glFrontFace",
                "glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT)"
            ]
        ),
        GLExample(
            id: "lighting",
            title: "Phong 光照",
            subtitle: "世界空间法线、法线矩阵与环境光 / 漫反射 / 高光",
            category: "几何与光照",
            symbol: "sun.max.fill",
            tint: .yellow,
            tags: ["光照", "法线矩阵", "Blinn-Phong"],
            summary: "一个做非均匀缩放（椭球）并旋转的球体，光源绕场景缓慢旋转。顶点着色器输出世界坐标与世界法线，片元着色器用 Blinn-Phong 模型计算环境光、漫反射与高光。",
            keyPoints: [
                "顶点着色器输出世界坐标与世界法线，片元着色器计算 ambient + diffuse + specular（半程向量 H = normalize(L + V)）。",
                "非均匀缩放时法线不能用模型矩阵直接变换，必须用模型矩阵的逆转置矩阵（法线矩阵）。",
                "法线在片元着色器中重新 normalize，高光指数（64）控制高光斑的大小与锐度。",
                "光源位置每帧变化，高光会随光线方向与视角移动。"
            ],
            apis: [
                "uNormalMatrix = transpose(inverse(model))",
                "normalize(dot(N, L)) / max(..., 0.0)",
                "pow(max(dot(N, H), 0.0), 64.0)",
                "uViewPos / uLightPos"
            ]
        ),
        GLExample(
            id: "blending",
            title: "混合与半透明",
            subtitle: "Alpha 混合、关闭深度写入与由远到近排序",
            category: "混合与后处理",
            symbol: "square.3.layers.3d",
            tint: .purple,
            tags: ["混合", "深度写入", "排序"],
            summary: "一块不透明背板加三块旋转的半透明彩色方块。先画不透明物体并写深度，再开启混合、关闭深度写入，按到相机的距离由远到近排序绘制半透明物体。",
            keyPoints: [
                "不透明物体先画、正常写深度；半透明物体开启 GL_BLEND、glDepthMask(GL_FALSE) 关闭深度写入，仍保留深度测试。",
                "半透明物体按观察空间 z 由远到近排序后绘制，否则混合结果依赖绘制顺序会出错。",
                "普通 Alpha 用 glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)；预乘 Alpha 用 GL_ONE, GL_ONE_MINUS_SRC_ALPHA。",
                "画完恢复 glDepthMask(GL_TRUE) 并关闭混合，避免状态泄漏到下一个 pass。"
            ],
            apis: [
                "glEnable(GL_BLEND)",
                "glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)",
                "glDepthMask(GL_FALSE)",
                "按观察空间 z 排序后逐个绘制"
            ]
        ),
        GLExample(
            id: "offscreen",
            title: "离屏渲染与后处理",
            subtitle: "FBO 渲染到纹理，再做全屏灰度 + 暗角后处理",
            category: "混合与后处理",
            symbol: "camera.filters",
            tint: .pink,
            tags: ["FBO", "后处理", "全屏四边形"],
            summary: "两趟渲染：Pass 1 把旋转立方体渲染到 FBO（颜色挂纹理、深度挂 renderbuffer）；Pass 2 切回默认帧缓冲，用一个全屏四边形采样离屏纹理，做灰度与暗角后处理。",
            keyPoints: [
                "Pass 1：绑定 FBO，颜色附件挂纹理（Pass 2 可采样），深度附件挂 renderbuffer（不可采样但更省带宽）。",
                "Pass 2：切回默认帧缓冲（EAGL 创建的 framebuffer），全屏四边形采样离屏纹理做后处理。",
                "创建后检查 glCheckFramebufferStatus == GL_FRAMEBUFFER_COMPLETE；尺寸变化时重建 FBO 附件。",
                "离屏纹理原点在左下角，与全屏四边形 UV 方向一致，不需要翻转。"
            ],
            apis: [
                "glGenFramebuffers / glBindFramebuffer",
                "glFramebufferTexture2D",
                "glGenRenderbuffers / glFramebufferRenderbuffer",
                "glDrawBuffers",
                "glCheckFramebufferStatus"
            ]
        ),
        GLExample(
            id: "instancing",
            title: "实例化绘制",
            subtitle: "一次 Draw Call 绘制 256 个立方体",
            category: "批量与粒子",
            symbol: "square.grid.3x3.fill",
            tint: .teal,
            tags: ["实例化", "divisor", "批量"],
            summary: "16×16 共 256 个起伏旋转的小立方体，每个实例有独立模型矩阵。用 4 个 vec4 顶点属性（divisor = 1）传实例矩阵，一次 glDrawElementsInstanced 提交全部实例。",
            keyPoints: [
                "glVertexAttribDivisor(location, 1)：该属性每个实例前进一次，而不是每个顶点前进一次。",
                "用 4 个 vec4 属性拼出每实例 mat4（stride = 64 字节），一次 glDrawElementsInstanced 提交全部实例。",
                "实例矩阵每帧在 CPU 计算后用 glBufferSubData 更新（GL_DYNAMIC_DRAW），避免逐个实例设置 uniform。",
                "实例化把变化数据放进属性缓冲，由 GPU 并行读取，显著减少 draw call 与状态切换。"
            ],
            apis: [
                "glVertexAttribDivisor",
                "glDrawElementsInstanced",
                "glBufferSubData",
                "layout(location = 1..4) in vec4 aModel0..3"
            ]
        ),
        GLExample(
            id: "points",
            title: "点精灵粒子",
            subtitle: "gl_PointSize / gl_PointCoord 与加色混合",
            category: "批量与粒子",
            symbol: "sparkles",
            tint: .red,
            tags: ["点精灵", "粒子", "加色混合"],
            summary: "320 个发光粒子绕中心缓慢旋转并闪烁。粒子位置、大小与颜色全部在顶点着色器里由随机种子 + 时间程序化生成，片元着色器用 gl_PointCoord 做圆形柔边。",
            keyPoints: [
                "顶点着色器设置 gl_PointSize（单位为像素）控制点的大小；片元着色器用 gl_PointCoord 做圆形裁剪与柔边光晕。",
                "加色混合 glBlendFunc(GL_ONE, GL_ONE) 让叠加的粒子越来越亮，适合光晕 / 火花效果。",
                "关闭深度测试与深度写入，粒子之间不需要遮挡关系。",
                "粒子位置、颜色、大小全部由「种子属性 + 时间 uniform」在 GPU 上计算，CPU 每帧零更新。"
            ],
            apis: [
                "glDrawArrays(GL_POINTS, 0, count)",
                "gl_PointSize",
                "gl_PointCoord",
                "glBlendFunc(GL_ONE, GL_ONE)",
                "discard"
            ]
        )
    ]

    static func examples(in category: String) -> [GLExample] {
        examples.filter { $0.category == category }
    }

    #if os(iOS)
    @MainActor
    static func makeRenderer(for example: GLExample) -> GLExampleRenderer {
        switch example.id {
        case "triangle": return TriangleRenderer()
        case "colorQuad": return ColorInterpolationRenderer()
        case "texture": return TextureRenderer()
        case "cube": return CubeRenderer()
        case "lighting": return LightingRenderer()
        case "blending": return BlendingRenderer()
        case "offscreen": return OffscreenRenderer()
        case "instancing": return InstancingRenderer()
        case "points": return PointSpritesRenderer()
        default: return TriangleRenderer()
        }
    }
    #endif
}
