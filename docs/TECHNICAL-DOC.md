# OpenGL ES 与 Metal 双后端技术文档

> 面向 iOS 客户端 / 图形渲染方向的工程实现说明。与 `OPENGL-PRIMER.md`（OpenGL 常识）、`METAL-PRIMER.md`（Metal 常识）、`MSL-PRIMER.md`（MSL 解说）配套：前三份讲语言与概念，本文讲「本项目如何用 OpenGL ES 3.0 与 Metal 实现同一批渲染效果，以及两套后端差在哪」。
> 代码基线：Xcode 26.2 / iOS 26.2，`OpenGLKit` 工程；所有示例在 iOS 模拟器（iPhone 17）Metal API Validation 开启下验证通过。

## 1. 项目概览

`OpenGLKit` 是一个 SwiftUI 错题/示例集 App：9 个经典渲染示例，**每个都提供 OpenGL ES 3.0 与 Metal 两套完整实现**，共用同一份几何数据与矩阵数学。详情页可一键切换后端，下方逐项列出两套 API 的代码对照；目录顶部另有 10 个维度的整体对比页。

| 分类 | 示例 id | OpenGL 渲染器 | Metal 渲染器 | 核心知识点 |
|---|---|---|---|---|
| 基础管线 | `triangle` | `TriangleRenderer` | `MetalTriangleRenderer` | 清屏、着色器编译链接、VBO/VAO、`glDrawArrays` / `drawPrimitives` |
| 基础管线 | `colorQuad` | `ColorInterpolationRenderer` | `MetalColorQuadRenderer` | 交错顶点布局、EBO 索引、`varying` 插值 |
| 基础管线 | `texture` | `TextureRenderer` | `MetalTextureRenderer` | 纹理上传、mipmap、UV 翻转、采样器 |
| 几何与光照 | `cube` | `CubeRenderer` | `MetalCubeRenderer` | MVP、深度测试、背面剔除、EBO |
| 几何与光照 | `lighting` | `LightingRenderer` | `MetalLightingRenderer` | 世界空间法线、法线矩阵、Blinn-Phong |
| 混合与后处理 | `blending` | `BlendingRenderer` | `MetalBlendingRenderer` | Alpha 混合、关闭深度写入、由远到近排序 |
| 混合与后处理 | `offscreen` | `OffscreenRenderer` | `MetalOffscreenRenderer` | FBO / 多 pass、渲染到纹理、灰度与暗角后处理 |
| 批量与粒子 | `instancing` | `InstancingRenderer` | `MetalInstancingRenderer` | 实例化绘制、每实例模型矩阵 |
| 批量与粒子 | `points` | `PointSpritesRenderer` | `MetalPointSpritesRenderer` | 点精灵、`gl_PointSize` / `[[point_size]]`、加色混合 |

### 目录结构

```text
OpenGLKit/
├── README.md                     # 项目说明与文档索引
├── LICENSE                       # MIT
├── docs/                         # 技术文档
│   ├── OPENGL-PRIMER.md          # OpenGL 常识速查（概念 / 管线 / 面试问答）
│   ├── METAL-PRIMER.md           # Metal 常识速查（设备 / 命令 / TBDR / 面试问答）
│   ├── MSL-PRIMER.md             # MSL 解说（语法 / 与 GLSL 对照 / 踩坑）
│   └── TECHNICAL-DOC.md          # 本文：双后端工程实现说明
├── OpenGLKitApp.swift            # App 入口
├── ContentView.swift             # 示例目录 + 整体对比入口
├── Rendering/                    # OpenGL 侧基础设施
│   ├── GLCanvasView.swift        # CAEAGLLayer + EAGLContext + CADisplayLink
│   ├── GLExampleRenderer.swift   # OpenGL 渲染器协议
│   ├── GLShaderProgram.swift     # 着色器编译 / 链接 / uniform 缓存
│   ├── GLMesh.swift              # VAO + VBO + EBO 封装
│   ├── GLTexture.swift           # 2D 纹理 + mipmap + 采样参数
│   ├── GLGeometry.swift          # 程序化几何体（两套后端共用）
│   └── GLMath.swift              # simd 矩阵与颜色工具（两套后端共用）
├── Metal/                        # Metal 侧基础设施与渲染器
│   ├── MetalCanvasView.swift     # MTKView + MTLDevice + MTLCommandQueue
│   ├── MetalExampleRenderer.swift# Metal 渲染器协议
│   ├── MetalSupport.swift        # MSL 编译 / pipeline / depth / buffer
│   └── Metal*Renderer.swift      # 9 个 Metal 渲染器
├── Examples/                     # 9 个 OpenGL 渲染器 + GLExample 元数据目录
└── Views/
    ├── ExampleDetailView.swift   # 详情：后端切换 + 渲染画布 + API 对照
    └── ComparisonOverviewView.swift # 10 维度整体对比
```

工程启用了 `PBXFileSystemSynchronizedRootGroup`，新增 `.swift` 文件会被自动纳入 target，无需修改 `project.pbxproj`；同时启用了 `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`（每个跨模块类型需显式 `import`）与 `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`。

## 2. 整体架构

```mermaid
flowchart TB
  UI[SwiftUI 目录 / 详情页] -->|backend = .opengl| GLView[GLRendererViewRepresentable]
  UI -->|backend = .metal| MTLView[MetalRendererViewRepresentable]
  GLView --> GLCanvas[GLRenderView: CAEAGLLayer + EAGLContext + CADisplayLink]
  MTLView --> MTLCanvas[MetalRenderView: MTKView + MTLCommandQueue]
  GLCanvas --> GLProto[GLExampleRenderer]
  MTLCanvas --> MTLProto[MetalExampleRenderer]
  GLProto --> GLImpl[9 个 OpenGL 渲染器]
  MTLProto --> MTLImpl[9 个 Metal 渲染器]
  GLImpl --> Shared[GLGeometry / GLMath 共用层]
  MTLImpl --> Shared
```

### 2.1 两套渲染器协议对照

| 生命周期 | OpenGL 侧 `GLExampleRenderer` | Metal 侧 `MetalExampleRenderer` |
|---|---|---|
| 初始化 | `setup() throws`（当前上下文已 setCurrent） | `setup(device: MTLDevice) throws` |
| 尺寸变化 | `resize(width: GLsizei, height: GLsizei)` | `resize(width: Int, height: Int)` |
| 每帧 | `draw(time:aspect:targetFramebuffer:)` 直接发出 GL 调用 | `encode(in:renderPassDescriptor:drawable:time:aspect:)` 把命令编码进 command buffer |
| 销毁 | `teardown()`（`glDelete*` 释放 GPU 对象） | `teardown()`（置空引用，Metal 对象由 ARC 管理） |

关键区别：OpenGL 的 `draw` 是**即时执行**——调用 `glUniform*` / `glDraw*` 时状态立即生效；Metal 的 `encode` 只是**录制命令**，GPU 在 `commandBuffer.commit()` 后才读取 buffer 内容，因此不能在同一个 command buffer 内复用同一块 CPU 共享 uniform 内存做多次 draw（见 §8）。

### 2.2 画布与帧驱动对照

| 维度 | OpenGL 侧 `GLRenderView` | Metal 侧 `MetalRenderView` |
|---|---|---|
| 承载视图 | `UIView`，`layerClass = CAEAGLLayer` | `MTKView`（`MetalKit`） |
| 设备/上下文 | `EAGLContext(api: .openGLES3)` + `EAGLContext.setCurrent` | `MTLCreateSystemDefaultDevice()` + `makeCommandQueue()` |
| 默认帧缓冲 | 自建 `glGenFramebuffers`，颜色 renderbuffer 由 `renderbufferStorage(_:from:)` 从图层分配，深度用 `GL_DEPTH_COMPONENT24` | `MTKView.currentRenderPassDescriptor` 提供 drawable color 与 `depth32Float` 深度附件 |
| 帧驱动 | `CADisplayLink` → `renderFrame()` | `MTKViewDelegate.draw(in:)`（60 FPS） |
| 物理像素 | `contentScaleFactor = window?.screen.scale`，`glViewport` 使用 backing 尺寸 | `drawableSizeWillChange` 回调，`drawableSize` 已含 scale |
| 上屏 | `glBindRenderbuffer` + `presentRenderbuffer` | `commandBuffer.present(drawable)` + `commit()` |
| 前后台 / 暂停 | 监听 `willResignActive` / `didBecomeActive`，`isPaused` 控制 displayLink | 同左，直接控制 `MTKView.isPaused` |
| 资源释放 | `dismantleUIView` → `cleanup()`（上下文 current 时 `teardown` + `glDelete*`） | `dismantleUIView` → `cleanup()` → `teardown()` |

两侧都在 `cleanup()` 中显式释放资源，而非依赖 `deinit`：因为 `glDelete*` 必须在对应上下文 current 时执行，而 `deinit` 不保证时机与上下文状态。

## 3. 共用层

### 3.1 GLMath（矩阵与颜色）

`simd_float4x4` 按**列主序**存储，与 GLSL / MSL 的 `float4x4` 内存布局一致，因此两套后端可以直接共用同一份矩阵计算：

- `perspective(fovY:aspect:near:far)`：右手系透视投影，产生 `w` 分量。OpenGL 的 NDC 深度范围是 `[-1, 1]`，Metal 是 `[0, 1]`；本项目两套后端共用同一个 GLSL 习惯的投影矩阵（`near=0.1, far=100`），所有几何体距相机均大于约 0.2、投影后 NDC z 落在 `[0, 1]` 内，因此两边都能正常裁剪与深度测试；正式 Metal 工程应按 `[0, 1]` 约定编写投影矩阵（或直接复用 `simd_float4x4` 的 Metal 专用版本）。
- `lookAt(eye:center:up)`、`translation` / `scale` / `rotation(angle:axis:)` 及 `rotationX/Y/Z`：Rodrigues 旋转公式，列主序组装。
- `normalMatrix`：`simd_transpose(simd_inverse(self))`，非均匀缩放（如 §6 的椭球）时法线必须用模型矩阵的逆转置变换。
- `columnMajorFloats` / `hsvToRGB`：实例矩阵批量上传、uniform 颜色动画。

上传差异：OpenGL 用 `glUniformMatrix4fv(loc, 1, GL_FALSE, m)`（`GL_FALSE` 表示不转置）；Metal 用 `uniformBuffer.contents().copyMemory(from: &u, ...)` 整块拷贝对齐后的 struct。

### 3.2 GLGeometry（顶点布局）

程序化生成 4 种几何体，返回 `[Float]` 交错数组 + `[UInt16]` 索引；顶点布局被 OpenGL 的 `glVertexAttribPointer` 与 Metal 的 MSL 按 stride 手动取字段**同时复用**：

| 几何体 | 生成器 | 顶点布局 | stride | 顶点 / 索引数 |
|---|---|---|---|---|
| 彩色立方体 | `coloredCube(size:)` | position3 + color3 | 24 B | 24 / 36 |
| 纯位置立方体 | `cubePositions(size:)` | position3 | 12 B | 24 / 36 |
| XY 四边形 | `quad(size:)` | position3 | 12 B | 4 / 6 |
| UV 球 | `sphere(radius:rings:sectors:)`（`rings=28, sectors=36`） | position3 + normal3 | 24 B | 1073 / 6048 |

立方体六个面按 `(face.normal ± right ± up) * size` 生成，保证 `right × up = normal`、从外侧看逆时针（CCW）为正面；每个面 4 个独立顶点以携带不同的面颜色。UV 球按 `rings=28, sectors=36` 生成，索引 `[a, c, b, c, d, b]` 满足外向 CCW 绕序。

## 4. OpenGL ES 实现

### 4.1 画布与帧缓冲搭建（`GLCanvasView.swift`）

```text
didMoveToWindow → contentScaleFactor = screen.scale
layoutSubviews  → configureIfNeeded()（建 EAGLContext、设 CAEAGLLayer.drawableProperties、renderer.setup()）
               → createFramebuffers()
                   ├─ color renderbuffer: [ctx renderbufferStorage:GL_RENDERBUFFER fromDrawable:eaglLayer]
                   ├─ 查询 GL_RENDERBUFFER_WIDTH/HEIGHT（物理像素）
                   ├─ depth renderbuffer: glRenderbufferStorage(GL_DEPTH_COMPONENT24, w, h)
                   ├─ glFramebufferRenderbuffer(COLOR_ATTACHMENT0 / DEPTH_ATTACHMENT)
                   └─ glCheckFramebufferStatus == GL_FRAMEBUFFER_COMPLETE → renderer.resize()
```

每帧：`EAGLContext.setCurrent(ctx)` → 绑定自建 framebuffer → `glViewport(0, 0, backingW, backingH)` → `renderer.draw(...)` → `glBindRenderbuffer(colorRenderbuffer)` → `presentRenderbuffer`。窗口尺寸变化时 `rebuildFramebuffers()` 重建附件并通知渲染器。

### 4.2 渲染基础设施

- **`GLShaderProgram`**：`glCreateShader → glShaderSource → glCompileShader → glGetShaderiv(GL_COMPILE_STATUS)`，失败用 `glGetShaderInfoLog` 抛出带源码行号的 `GLProgramError`；链接后检查 `GL_LINK_STATUS` 并 `glDeleteShader`。uniform 位置按名称缓存，避免每帧 `glGetUniformLocation`；`setMat4` 用 `withMemoryRebound(to: GLfloat.self)` 把 `simd_float4x4` 直接上传。
- **`GLMesh`**：一个 VAO 记录「属性指针配置 + 绑定 VBO + 绑定 EBO」，`draw()` 按是否有索引选择 `glDrawElements` / `glDrawArrays`；`destroy()` 删除 EBO / VBO / VAO。
- **`GLTexture`**：`glPixelStorei(GL_UNPACK_ALIGNMENT, 1)` 后 `glTexImage2D(GL_RGBA8)`，`glGenerateMipmap`，`MIN_FILTER` 用 `GL_LINEAR_MIPMAP_LINEAR`（否则 mipmap 不完整会全黑），`WRAP_S/T` 可配；`bind(unit:)` 内部 `glActiveTexture(GL_TEXTURE0 + unit)`。

## 5. Metal 实现

### 5.1 画布与渲染循环（`MetalCanvasView.swift`）

`MetalRenderView` 继承 `MTKView`，设置：

- `colorPixelFormat = .bgra8Unorm`、`depthStencilPixelFormat = .depth32Float`
- `enableSetNeedsDisplay = false`、`preferredFramesPerSecond = 60`、`delegate = self`
- `init` 中创建 `MTLDevice`、`MTLCommandQueue`，并调用 `renderer.setup(device:)`

`MTKViewDelegate.draw(in:)` 每帧：

```swift
guard let descriptor = view.currentRenderPassDescriptor,
      let drawable = view.currentDrawable,
      let commandBuffer = commandQueue.makeCommandBuffer() else { return }
renderer.encode(in: commandBuffer, renderPassDescriptor: descriptor,
                drawable: drawable, time: ..., aspect: ...)
commandBuffer.present(drawable)
commandBuffer.commit()
```

### 5.2 渲染基础设施（`MetalSupport.swift`）

| 工具 | 作用 | 对应 OpenGL |
|---|---|---|
| `makeLibrary(device:source:)` | 运行时编译 MSL 源码，失败抛 `MetalSupportError.shaderCompile` | `glCreateShader` / `glCompileShader` |
| `makePipeline(...)` | 创建 `MTLRenderPipelineState`；配置顶点/片元函数、颜色与深度附件格式、混合因子 | `glLinkProgram` + `glEnable(GL_BLEND)` + `glBlendFunc` |
| `makeDepthState(...)` | 创建 `MTLDepthStencilState`（比较函数、深度写入开关） | `glEnable(GL_DEPTH_TEST)` / `glDepthFunc` / `glDepthMask` |
| `configureRasterizer(encoder:cullMode:winding:)` | 在 encoder 上设 `setCullMode` / `setFrontFacing` | `glEnable(GL_CULL_FACE)` / `glCullFace` / `glFrontFace` |
| `makeBuffer<T>(device:_:)` | 创建 `MTLBuffer` 并上传数组 | `glGenBuffers` + `glBufferData` |

**关键约束**：`makePipeline` 的 `depthEnabled` 默认 `true`。因为 `MTKView.depthStencilPixelFormat = .depth32Float`，主 framebuffer 始终带深度附件，所有提交到它的 pipeline 都必须声明 `depthAttachmentPixelFormat = .depth32Float`，否则 Metal API Validation 会断言失败（见 §8.1）；是否真正进行深度测试由 encoder 是否设置 `depthStencilState` 决定。

MSL 侧统一约定：顶点输入用 `const device float *vertices [[buffer(0)]]` 按 stride 手动取字段（对应 OpenGL 的交错属性布局），uniform 用 `constant T &u [[buffer(1)]]`，矩阵结构体均按 16 字节对齐。

## 6. 九个示例逐项技术对照

### 6.1 Hello Triangle

- **原理**：3 个 NDC 顶点，顶点着色器按 `1/aspect` 修正宽高比，片元输出随时间变化的 HSV 颜色。
- **OpenGL**：`glCreateShader/CompileShader/LinkProgram` → VAO + VBO → `glVertexAttribPointer(0, 3, GL_FLOAT, ...)` → `glUniform1f(uInvAspect)` / `glUniform3f(uColor)` → `glDrawArrays(GL_TRIANGLES, 0, 3)`。
- **Metal**：`makeLibrary` 编译 MSL → `makePipeline` → `setVertexBuffer` → `encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)`；颜色在 MSL 中用 `fract` 实现同样的 HSV 计算。

### 6.2 顶点颜色与插值

- **原理**：4 个 `position3 + color3` 交错顶点 + 6 个 `UInt16` 索引，四角渐变。
- **OpenGL**：`glVertexAttribPointer` 两个属性（stride 24，offset 0 / 12）→ EBO → `glDrawElements`。
- **Metal**：`setVertexBuffer` 绑定同一份交错数组，MSL 用 `int base = int(vid) * 6` 取字段 → `drawIndexedPrimitives`；`VertexOut` 结构体承担 `varying` 插值。

### 6.3 纹理贴图

- **原理**：程序化 256×256 棋盘格（四角红/黄/青/绿标记用于验证方向），贴在绕 Y 轴旋转的四边形上。像素数据 `y = 0` 为图片顶部，UV 的 `v` 取 `1 - v` 使 OpenGL 画面正向。
- **OpenGL**：`glTexImage2D` → `glGenerateMipmap` → `glTexParameteri` → `glActiveTexture(GL_TEXTURE0)` + `glUniform1i(uTexture, 0)` → `texture(uTexture, vTexCoord)`。
- **Metal**：`MTLTextureDescriptor(.rgba8Unorm, mipmapped: true)` + `texture.replace(...)`；mipmap 用 `MTLBlitCommandEncoder.generateMipmaps(for:)` 生成；`MTLSamplerDescriptor` 创建 `MTLSamplerState`；`setFragmentTexture(_:index:)` + `setFragmentSamplerState(_:index:)` → `tex.sample(samp, in.texCoord)`。
- **方向差异**：图片像素 `y = 0` 是顶部。OpenGL 的 `glTexImage2D` 把数据首行放到纹理 `t = 0`（左下角），因此顶点 UV 需 `v = 1 - v`（四边形顶部取 `v = 0`）才能正向；Metal 的 `texture.replace` 把数据首行放到纹理 `v = 0`（左上角），与顶点 UV 的「顶部取 `v = 0`」天然一致。两者共用同一份顶点 UV，画面都正向。

### 6.4 3D 立方体：MVP 与深度测试

- **原理**：绕倾斜轴 `(1, 0.8, 0.35)` 旋转的彩色立方体，开启深度测试与背面剔除。
- **OpenGL**：`glEnable(GL_DEPTH_TEST)` / `glDepthFunc(GL_LESS)` / `glEnable(GL_CULL_FACE)` / `glCullFace(GL_BACK)` / `glFrontFace(GL_CCW)`，`glUniformMatrix4fv` 传 `projection * view * model`，清屏带 `GL_DEPTH_BUFFER_BIT`。
- **Metal**：pipeline 声明 `.depth32Float` → `setDepthStencilState(depthState)` → `setCullMode(.back)` / `setFrontFacing(.counterClockwise)` → uniform 缓冲传 MVP → `drawIndexedPrimitives`。

### 6.5 Phong 光照

- **原理**：非均匀缩放 `(1.3, 0.85, 1.0)` 的旋转椭球，光源绕场景运动，片元计算 `ambient + diffuse + specular`（Blinn-Phong 半程向量 `H = normalize(L + V)`，高光指数 64）。
- **OpenGL**：顶点着色器输出世界坐标与世界法线（`uNormalMatrix * aNormal`），每帧用 `glUniformMatrix4fv` / `glUniform3f` 分别更新 8 个 uniform。
- **Metal**：把 `model / view / projection / normalMatrix / viewPos / lightPos / baseColor` 打包进一个 16 字节对齐的 `Uniforms` struct，一次 `copyMemory` 上传；**注意**片元着色器也读取 `buffer(1)`，必须额外调用 `encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 1)`，否则片元读到全 0 导致画面全黑。

### 6.6 混合与半透明

- **原理**：不透明背板 + 3 块旋转半透明方块；先画不透明写深度，再关闭深度写入、开启混合，按观察空间 z 由远到近排序绘制。
- **OpenGL**：`glEnable(GL_BLEND)` + `glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)`；`glDepthMask(GL_FALSE)` → 绘制 → `glDepthMask(GL_TRUE)` 恢复。
- **Metal**：混合因子固化在 pipeline（`isBlendingEnabled`、`sourceRGBBlendFactor = .sourceAlpha`、`destinationRGBBlendFactor = .oneMinusSourceAlpha`）；深度写入由两个 `MTLDepthStencilState`（writeEnabled true/false）切换；**每个 draw 使用独立的 256 字节对齐 uniform 偏移**（`slot * 256`），避免同一 command buffer 内多次 draw 读到最后一次写入的值。

### 6.7 离屏渲染与后处理

- **原理**：Pass 1 把旋转立方体渲染到离屏颜色纹理（深度挂 renderbuffer/深度纹理）；Pass 2 用全屏四边形采样该纹理，做灰度与暗角后处理（灰度比例随 `sin(time)` 缓变）。
- **OpenGL**：自建 FBO，`glFramebufferTexture2D` + `glFramebufferRenderbuffer` + `glDrawBuffers` + `glCheckFramebufferStatus`；Pass 2 绑定回目标 framebuffer。离屏纹理原点在左下角，与全屏四边形 UV 一致，无需翻转。
- **Metal**：为 Pass 1 创建独立 `MTLRenderPassDescriptor`（`colorAttachments[0].texture = offscreenColor`、`depthAttachment.texture = offscreenDepth`），创建 `encoder1` 并 `endEncoding()`；Pass 2 用主 `renderPassDescriptor` 创建 `encoder2` 做全屏后处理，两个 pass 编码进同一个 command buffer。离屏深度纹理需设 `storageMode = .private`（默认 `.shared` 在 iOS 设备上会断言失败）。全屏四边形用 `drawIndexedPrimitives`（4 顶点 + 6 索引），而非按 6 个顶点直读。

### 6.8 实例化绘制

- **原理**：16×16 共 256 个起伏旋转的小立方体，每实例一个模型矩阵，一次 draw call 提交。
- **OpenGL**：4 个 `vec4` 属性（location 1..4）+ `glVertexAttribDivisor(loc, 1)` 组成每实例 mat4；每帧 `glBufferSubData` 更新；`glDrawElementsInstanced(GL_TRIANGLES, 36, GL_UNSIGNED_SHORT, nil, 256)`。
- **Metal**：直接 `constant float4x4 *instanceModels [[buffer(1)]]` 用 `[[instance_id]]` 索引，不需要 divisor；`drawIndexedPrimitives(..., instanceCount: 256)`；每帧 `instanceBuffer.contents().copyMemory(from: instanceMatrices, ...)` 更新。

### 6.9 点精灵粒子

- **原理**：320 个粒子由确定性伪随机种子 + 时间在 GPU 上程序化生成位置、大小、颜色，CPU 每帧零顶点更新；加色混合产生光晕。
- **OpenGL**：`gl_PointSize`、`gl_PointCoord` + `discard` 做圆形柔边，`glBlendFunc(GL_ONE, GL_ONE)`，`glDrawArrays(GL_POINTS, 0, 320)`，关闭深度测试与深度写入。
- **Metal**：`float4 pointSize [[point_size]]`、`float2 pointCoord [[point_coord]]`、圆形裁剪用 `discard_fragment()`；加色混合因子固化在 pipeline；`drawPrimitives(type: .point, vertexStart: 0, vertexCount: 320)`。

## 7. OpenGL ES vs Metal 系统性差异

| 维度 | OpenGL ES 3.0 | Metal |
|---|---|---|
| 定位 | Khronos 跨平台规范，驱动实现；iOS 12 起弃用 | Apple 自研底层 API，直接映射 Apple GPU（TBDR） |
| 状态管理 | 全局隐式状态机，`glEnable` / `glBind*` 易泄漏 | 显式对象（pipeline / depth state / encoder），可预创建复用 |
| 上下文与表面 | `EAGLContext` + `CAEAGLLayer` + 自建默认 FBO | `MTLDevice` + `MTLCommandQueue` + `MTKView` |
| 着色器 | GLSL ES 3.00，运行时编译 | MSL（C++14 子集），可运行时编译或预编译 `.metallib` |
| 资源对象 | `GLuint` 名称 + `glGen*` / `glDelete*` | `MTLBuffer` / `MTLTexture` / `MTLSamplerState`（ARC） |
| 命令提交 | 即时模式，调用即进入驱动 | 录制到 `MTLCommandBuffer`，`commit()` 后执行 |
| 多线程 | 单上下文单线程，跨线程共享需 sharegroup | 多线程并行编码各自 command buffer，提交同一队列 |
| 深度 / 纹理原点 | NDC 深度 `[-1,1]`；纹理原点左下 | NDC 深度 `[0,1]`；纹理原点左上 |
| 调试 | Xcode GPU Frame Capture（旧 OpenGL ES 调试器） | Xcode Metal Debugger / GPU Frame Capture / 性能计数器 |
| 选型 | 存量引擎 / 跨端复用代码 | Apple 平台新项目唯一推荐 |

## 8. 踩坑与调试记录

### 8.1 Metal pipeline 与 framebuffer 深度附件不匹配（已修复）

```text
-[MTLDebugRenderCommandEncoder setRenderPipelineState:]: failed assertion
For depth attachment, the render pipeline's pixelFormat (MTLPixelFormatInvalid)
does not match the framebuffer's pixelFormat (MTLPixelFormatDepth32Float).
```

**原因**：`MTKView.depthStencilPixelFormat = .depth32Float` 时主 framebuffer 始终有深度附件，而 `makePipeline` 默认 `depthEnabled = false`，导致不测深度的示例生成 `.invalid` 深度格式 pipeline。
**修复**：`makePipeline` 默认 `depthEnabled = true`，所有提交到主 framebuffer 的 pipeline 统一声明 `.depth32Float`；是否测深度由 encoder 的 `depthStencilState` 决定。

### 8.2 其他 Metal 侧要点

- **MSL 指针地址空间**：顶点缓冲参数必须写 `const device float *`，否则报 `pointer type must have explicit address space qualifier`。
- **丢弃片元**：MSL 用 `discard_fragment()`，不是 GLSL 的 `discard`。
- **同一 command buffer 内 uniform 复用**：GPU 在 commit 时才读取 buffer，多次 draw 共用同一偏移会全部读到最后一次写入的值；按 256 字节对齐分配独立 offset。
- **片元侧 buffer 单独绑定**：vertex 与 fragment 都声明 `[[buffer(n)]]` 时，两者需分别 `setVertexBuffer` 与 `setFragmentBuffer`。
- **深度纹理 storageMode**：离屏 `depth32Float` 纹理需 `.private`（`.shared` 在 iOS 设备断言失败）。
- **全屏四边形**：4 顶点 + 6 索引须用 `drawIndexedPrimitives`，按 6 顶点直读会越界读到垃圾数据。

### 8.3 OpenGL 侧要点

- 着色器编译 / 链接失败必须检查 `GL_COMPILE_STATUS` / `GL_LINK_STATUS` 并打印 info log，否则只能黑屏猜原因。
- `glViewport` 要用 `backingWidth/Height`（物理像素），不是 `bounds` 的点；Retina 下 `contentScaleFactor = screen.scale` 不可漏。
- `MIN_FILTER` 设为 mipmap 过滤时必须 `glGenerateMipmap`，否则纹理不完整显示全黑；行非 4 字节对齐设 `GL_UNPACK_ALIGNMENT = 1`。
- 半透明必须 `glDepthMask(GL_FALSE)` + 由远到近排序，画完恢复状态；清屏记得带 `GL_DEPTH_BUFFER_BIT`。
- 所有 `glDelete*` 必须在上下文 current 时调用，故统一放在 `cleanup()` 而非 `deinit`。

## 9. 构建与验证

常规在 Xcode 中打开 `OpenGLKit.xcodeproj` 直接运行即可（iOS 模拟器或真机）。本机沙箱命令行构建需绕开 `swift-plugin-server` 的 `sandbox-exec` 限制：

```bash
xcodebuild -project OpenGLKit.xcodeproj -scheme OpenGLKit \
  -sdk iphonesimulator -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/openglkit-dd \
  CODE_SIGNING_ALLOWED=NO \
  OTHER_SWIFT_FLAGS="-Xfrontend -disable-sandbox" build
```

打开 Metal API Validation 验证（对数 §8.1 这类断言）：

```bash
SIMCTL_CHILD_MTL_DEBUG_LAYER=1 xcrun simctl launch <device> com.bear.tools.OpenGLKit
```

日志出现 `Metal API Validation Enabled` 且无 `failed assertion` 即通过。已验证：9 个 Metal 示例 + 9 个 OpenGL 示例在 iOS 模拟器（iPhone 17 / iOS 26.2）均正常渲染，iOS 与 macOS 目标均可编译（macOS 上 GL 画布显示占位说明）。
