//
//  GLExample.swift
//  OpenGLKit
//
//  示例元数据与目录：标题、简介、关键知识点、常用 API、
//  OpenGL ES / Metal 对照要点与渲染器工厂。
//

import Foundation
import SwiftUI

/// 同一概念在 OpenGL ES 与 Metal 中的写法对照
struct APIComparison: Identifiable {
    var id: String { topic }
    let topic: String
    let opengl: String
    let metal: String
}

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
    /// 该示例的 OpenGL ES → Metal 对照要点
    let comparison: String
    let comparisons: [APIComparison]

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
            summary: "OpenGL ES 3.0 的最小可运行渲染：EAGLContext + CAEAGLLayer 建立默认帧缓冲，编译链接着色器，上传 3 个顶点，用 glDrawArrays 画出第一个三角形，并通过 uniform 让颜色随时间变化。可切换到 Metal 后端对比同一效果。",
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
            ],
            comparison: "Metal 把「上下文 + 默认帧缓冲 + 着色器程序 + 绘制状态」拆成显式的 MTLDevice / MTLCommandQueue / MTLRenderPipelineState / MTLCommandEncoder，渲染命令先编码进 command buffer 再一次性提交。",
            comparisons: [
                APIComparison(topic: "设备与上下文",
                              opengl: "EAGLContext(api: .openGLES3)\n[EAGLContext setCurrentContext:]\nCAEAGLLayer + color renderbuffer",
                              metal: "MTLCreateSystemDefaultDevice()\ndevice.makeCommandQueue()\nMTKView(device: device)"),
                APIComparison(topic: "着色器",
                              opengl: "#version 300 es\nGLSL ES 3.00，glCompileShader + glGetShaderInfoLog",
                              metal: "#include <metal_stdlib>\nMSL，device.makeLibrary(source:options:)"),
                APIComparison(topic: "绘制与提交",
                              opengl: "glUseProgram + glBindVertexArray\nglDrawArrays(...)\n[ctx presentRenderbuffer:]",
                              metal: "encoder.setRenderPipelineState(...)\nencoder.drawPrimitives(...)\ncommandBuffer.present(drawable); commit()")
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
            summary: "一个四边形只上传 4 个顶点（位置 + 颜色交错存放），通过索引缓冲绘制 2 个三角形。顶点着色器输出到 varying 的颜色在光栅化阶段插值，形成四角渐变色。可切换到 Metal 后端对比顶点输入的差异。",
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
            ],
            comparison: "Metal 没有 VAO / glVertexAttribPointer 这类绑定式状态：顶点布局在着色器里用属性索引约定，通过 setVertexBuffer(_:offset:index:) 绑定 buffer，再由 drawIndexedPrimitives 指定索引缓冲。",
            comparisons: [
                APIComparison(topic: "顶点属性布局",
                              opengl: "glEnableVertexAttribArray(0/1)\nglVertexAttribPointer(0, 3, ..., stride: 24, offset: 0)\nglVertexAttribPointer(1, 3, ..., stride: 24, offset: 12)",
                              metal: "MSL 中按 stride 取字段：\nint base = int(vid) * 6;\nfloat3 p = float3(v[base+0], ...)"),
                APIComparison(topic: "索引绘制",
                              opengl: "glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, ebo)\nglDrawElements(GL_TRIANGLES, 6, GL_UNSIGNED_SHORT, 0)",
                              metal: "encoder.drawIndexedPrimitives(\n  type: .triangle, indexCount: 6,\n  indexType: .uint16, indexBuffer: ebo, ...)"),
                APIComparison(topic: "插值变量",
                              opengl: "out vec3 vColor;  // vertex\nin vec3 vColor;   // fragment",
                              metal: "struct VertexOut { float4 position [[position]];\n                  float3 color; };")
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
            summary: "程序化生成 256×256 的棋盘格纹理（四角带颜色标记），上传到 GPU 并生成 mipmap，贴在一个旋转的四边形上，观察 UV 方向与缩小过滤效果。可切换到 Metal 后端对比纹理与采样器。",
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
            ],
            comparison: "Metal 把纹理（MTLTexture）与采样器（MTLSamplerState）拆成两个显式对象；没有 glGenerateMipmap，需要用 MTLBlitCommandEncoder.generateMipmaps(for:) 生成。Metal 纹理原点在左上角，与图片一致，不需要翻转 V。",
            comparisons: [
                APIComparison(topic: "纹理与上传",
                              opengl: "glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, ...)\nglGenerateMipmap(GL_TEXTURE_2D)",
                              metal: "device.makeTexture(descriptor:)\ntexture.replace(region:mipmapLevel:withBytes:bytesPerRow:)\nblit.generateMipmaps(for: texture)"),
                APIComparison(topic: "采样参数",
                              opengl: "glTexParameteri(GL_TEXTURE_MIN_FILTER, ...)\nglTexParameteri(GL_TEXTURE_WRAP_S, GL_REPEAT)",
                              metal: "MTLSamplerDescriptor()\nminFilter / mipFilter / sAddressMode\ndevice.makeSamplerState(descriptor:)"),
                APIComparison(topic: "绑定采样",
                              opengl: "glActiveTexture(GL_TEXTURE0)\nglUniform1i(uTexture, 0)\ntexture(uTexture, vTexCoord)",
                              metal: "encoder.setFragmentTexture(tex, index: 0)\nencoder.setFragmentSamplerState(samp, index: 0)\ntex.sample(samp, in.texCoord)")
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
            summary: "透视投影下的旋转彩色立方体：每个面 4 个独立顶点带各自颜色，共 24 顶点 / 36 索引。开启深度测试与背面剔除后，遮挡关系与背面剔除都正确工作。可切换到 Metal 后端对比状态管理。",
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
            ],
            comparison: "OpenGL 用 glEnable 全局开关深度与剔除；Metal 把深度格式写进 pipeline、深度比较与写入写进 MTLDepthStencilState、剔除模式设在 encoder 上，状态全部显式、可预编译。",
            comparisons: [
                APIComparison(topic: "深度能力",
                              opengl: "glEnable(GL_DEPTH_TEST)\nglDepthFunc(GL_LESS)\nglDepthMask(GL_TRUE)",
                              metal: "pipeline.depthAttachmentPixelFormat = .depth32Float\nlet s = MTLDepthStencilDescriptor()\ns.depthCompareFunction = .less; s.isDepthWriteEnabled = true\nencoder.setDepthStencilState(device.makeDepthStencilState(descriptor: s))"),
                APIComparison(topic: "背面剔除",
                              opengl: "glEnable(GL_CULL_FACE)\nglCullFace(GL_BACK)\nglFrontFace(GL_CCW)",
                              metal: "encoder.setCullMode(.back)\nencoder.setFrontFacingWinding(.counterClockwise)"),
                APIComparison(topic: "矩阵传递",
                              opengl: "glUniformMatrix4fv(loc, 1, GL_FALSE, mvp)",
                              metal: "uniformBuffer.contents().copyMemory(from: &u, ...)\nencoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)")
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
            summary: "一个做非均匀缩放（椭球）并旋转的球体，光源绕场景缓慢旋转。顶点着色器输出世界坐标与世界法线，片元着色器用 Blinn-Phong 模型计算环境光、漫反射与高光。可切换到 Metal 后端对比 MSL 与 GLSL。",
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
            ],
            comparison: "光照算法本身在 GLSL 与 MSL 中几乎逐行对应；主要差异在 uniform 传递方式：OpenGL 用 glUniform* 按 location 逐个设置，Metal 需把多个 uniform 打包进一个 16 字节对齐的 struct 并上传到 MTLBuffer。",
            comparisons: [
                APIComparison(topic: "着色器语言",
                              opengl: "#version 300 es\ngl_Position = uProjection * uView * world;",
                              metal: "#include <metal_stdlib>\nout.position = u.projection * u.view * world;"),
                APIComparison(topic: "多 uniform 传递",
                              opengl: "glUniformMatrix4fv(locModel, 1, GL_FALSE, ...)\nglUniformMatrix4fv(locView, ...)\nglUniform3f(locLightPos, ...)",
                              metal: "struct Uniforms { float4x4 model, view, projection, normalMatrix;\n  float4 viewPos, lightPos, baseColor; };\n一次 copyMemory 上传整个 struct"),
                APIComparison(topic: "片元输出",
                              opengl: "out vec4 fragColor;\nfragColor = vec4(color, 1.0);",
                              metal: "fragment float4 fragmentMain(...) -> float4\nreturn float4(color, 1.0);")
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
            summary: "一块不透明背板加三块旋转的半透明彩色方块。先画不透明物体并写深度，再开启混合、关闭深度写入，按到相机的距离由远到近排序绘制半透明物体。可切换到 Metal 后端对比混合状态。",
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
            ],
            comparison: "Metal 的混合因子编译进 pipeline state（不可运行中随意切换），深度写入由 MTLDepthStencilState 切换。另外同一 command buffer 内多次 draw 共用 CPU 共享 buffer 时，必须给每次 draw 分配独立偏移，否则所有 draw 都会读到最后一次写入的值。",
            comparisons: [
                APIComparison(topic: "混合因子",
                              opengl: "glEnable(GL_BLEND)\nglBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)",
                              metal: "descriptor.colorAttachments[0].isBlendingEnabled = true\nsourceRGBBlendFactor = .sourceAlpha\ndestinationRGBBlendFactor = .oneMinusSourceAlpha"),
                APIComparison(topic: "关闭深度写入",
                              opengl: "glDepthMask(GL_FALSE)\n... 绘制半透明 ...\nglDepthMask(GL_TRUE)",
                              metal: "encoder.setDepthStencilState(writeOff)\n... 绘制半透明 ..."),
                APIComparison(topic: "重复绘制的 uniform",
                              opengl: "每次 glUniformMatrix4fv 后立即 glDrawElements（状态立即生效）",
                              metal: "每个 draw 用不同 256 字节对齐的 buffer 偏移\nencoder.setVertexBuffer(buf, offset: slot*256, index: 1)")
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
            summary: "两趟渲染：Pass 1 把旋转立方体渲染到 FBO（颜色挂纹理、深度挂 renderbuffer）；Pass 2 切回默认帧缓冲，用一个全屏四边形采样离屏纹理，做灰度与暗角后处理。可切换到 Metal 后端对比多 pass 编码。",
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
            ],
            comparison: "Metal 没有 glBindFramebuffer 这种全局绑定：每个 pass 创建一个 MTLRenderPassDescriptor 并指定附件 texture，再创建对应的 MTLRenderCommandEncoder；两个 pass 的命令会被编码进同一个 command buffer。",
            comparisons: [
                APIComparison(topic: "离屏目标",
                              opengl: "glBindFramebuffer(GL_FRAMEBUFFER, fbo)\nglFramebufferTexture2D(..., colorTex, 0)\nglFramebufferRenderbuffer(..., depthRbo)",
                              metal: "let pass = MTLRenderPassDescriptor()\npass.colorAttachments[0].texture = colorTex\npass.depthAttachment.texture = depthTex"),
                APIComparison(topic: "附件分配",
                              opengl: "glTexImage2D(...) / glRenderbufferStorage(...)\nglCheckFramebufferStatus()",
                              metal: "device.makeTexture(descriptor: colorDesc)\ndevice.makeTexture(descriptor: depthDesc)"),
                APIComparison(topic: "多 pass 编码",
                              opengl: "绑定 FBO → 绘制 → 绑定默认帧缓冲 → 绘制（隐式切换）",
                              metal: "let e1 = commandBuffer.makeRenderCommandEncoder(descriptor: pass1)! ... e1.endEncoding()\nlet e2 = commandBuffer.makeRenderCommandEncoder(descriptor: mainPass)! ... e2.endEncoding()")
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
            summary: "16×16 共 256 个起伏旋转的小立方体，每个实例有独立模型矩阵。用 4 个 vec4 顶点属性（divisor = 1）传实例矩阵，一次 glDrawElementsInstanced 提交全部实例。可切换到 Metal 后端对比。",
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
            ],
            comparison: "Metal 直接用 [[instance_id]] 索引实例数据缓冲，不需要 divisor 概念；drawIndexedPrimitives 的 instanceCount 参数一次提交全部实例。",
            comparisons: [
                APIComparison(topic: "实例数据读取",
                              opengl: "layout(location=1..4) in vec4 aModel0..3\nglVertexAttribDivisor(loc, 1)",
                              metal: "constant float4x4 *models [[buffer(1)]]\nfloat4x4 model = models[iid];   // [[instance_id]]"),
                APIComparison(topic: "实例化绘制",
                              opengl: "glDrawElementsInstanced(GL_TRIANGLES, 36,\n  GL_UNSIGNED_SHORT, nil, 256)",
                              metal: "encoder.drawIndexedPrimitives(type: .triangle,\n  indexCount: 36, indexType: .uint16,\n  indexBuffer: ebo, indexBufferOffset: 0, instanceCount: 256)"),
                APIComparison(topic: "每帧更新",
                              opengl: "glBufferSubData(GL_ARRAY_BUFFER, 0, ..., matrices)",
                              metal: "instanceBuffer.contents().copyMemory(from: matrices, byteCount: ...)")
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
            summary: "320 个发光粒子绕中心缓慢旋转并闪烁。粒子位置、大小与颜色全部在顶点着色器里由随机种子 + 时间程序化生成，片元着色器用 gl_PointCoord 做圆形柔边。可切换到 Metal 后端对比点精灵语法。",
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
            ],
            comparison: "点精灵在两套 API 中几乎一一对应：gl_PointSize → [[point_size]]，gl_PointCoord → [[point_coord]]，加色混合从 glBlendFunc 调用变成 pipeline state 的 blend factor 配置。",
            comparisons: [
                APIComparison(topic: "点大小与坐标",
                              opengl: "gl_PointSize = size;\nfloat2 c = gl_PointCoord - vec2(0.5);",
                              metal: "out.pointSize [[point_size]] = size;\nfloat2 c = pointCoord [[point_coord]] - float2(0.5);"),
                APIComparison(topic: "点图元绘制",
                              opengl: "glDrawArrays(GL_POINTS, 0, count)",
                              metal: "encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: count)"),
                APIComparison(topic: "加色混合",
                              opengl: "glBlendFunc(GL_ONE, GL_ONE)",
                              metal: "sourceRGBBlendFactor = .one\ndestinationRGBBlendFactor = .one")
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

    @MainActor
    static func makeMetalRenderer(for example: GLExample) -> MetalExampleRenderer {
        switch example.id {
        case "triangle": return MetalTriangleRenderer()
        case "colorQuad": return MetalColorQuadRenderer()
        case "texture": return MetalTextureRenderer()
        case "cube": return MetalCubeRenderer()
        case "lighting": return MetalLightingRenderer()
        case "blending": return MetalBlendingRenderer()
        case "offscreen": return MetalOffscreenRenderer()
        case "instancing": return MetalInstancingRenderer()
        case "points": return MetalPointSpritesRenderer()
        default: return MetalTriangleRenderer()
        }
    }
    #endif
}
