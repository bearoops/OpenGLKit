# Metal 常识

> 面向 iOS 客户端 / 图形渲染方向的速查：先建立「设备 → 命令队列 → 命令缓冲 → 编码器 → 管线 → 资源 → 渲染通道」的概念框架，再看 iOS 集成、TBDR 性能优化与面试高频追问。
> 版本基线：Metal 4（Xcode 26 / iOS 26）；与 `OPENGL-PRIMER.md`（OpenGL 常识）、`MSL-PRIMER.md`（着色器语言）、`TECHNICAL-DOC.md`（本项目双后端实现）配套阅读。

## 1. Metal 是什么

Metal 是 Apple 自研的**底层图形与计算 API**，直接映射到 Apple GPU（A 系列 / M 系列）架构，iOS 11.3 / macOS 10.13 起提供。

- **不是规范，是 Apple 的具体 API**：与 OpenGL「规范 + 厂商驱动实现」不同，Metal 由 Apple 同时定义与实现，接口直接对应 Apple GPU 的 **TBDR（Tile-Based Deferred Rendering）** 架构，驱动开销低。
- **只画三角形 / 做并行计算**：不提供场景图、模型加载；负责把顶点、纹理、着色器经渲染管线变成 drawable 像素，另提供计算管线做通用 GPU 计算。
- **显式、对象化**：没有 OpenGL 那种全局隐式状态机；管线状态、深度状态、命令缓冲都是显式对象，可提前创建与复用，天然支持多线程并行编码。
- **职责边界**：Metal 不管窗口；iOS 上由 `MTKView`（MetalKit）或 `CAMetalLayer` 提供可呈现的 drawable，Metal 负责把命令提交到队列并呈现。

Apple 生态现状：OpenGL ES 自 iOS 12 起弃用、OpenGL 自 macOS 10.14 起弃用；**Metal 是 Apple 平台唯一推荐的现代图形 API**。

## 2. 核心概念：设备、命令与编码器

| 概念 | 说明 |
|---|---|
| `MTLDevice` | 一个 GPU 的抽象；通过 `MTLCreateSystemDefaultDevice()` 获取，几乎所有资源都由它创建 |
| `MTLCommandQueue` | 命令缓冲的有序队列，保证提交顺序；一个 device 通常建一条队列 |
| `MTLCommandBuffer` | 一帧（或一个阶段）要执行的命令集合；由 queue 创建，录制完 `commit()` 提交 |
| `MTLCommandEncoder` | 真正「录命令」的对象：渲染用 `MTLRenderCommandEncoder`，blit 用 `MTLBlitCommandEncoder`，计算用 `MTLComputeCommandEncoder` |
| `MTLDrawable` | 可上屏的表面（`MTKView.currentDrawable`）；`commandBuffer.present(drawable)` 后 `commit()` |

```mermaid
flowchart LR
  A[MTLDevice] --> B[MTLCommandQueue]
  B --> C[MTLCommandBuffer]
  C --> D[Render Encoder]
  C --> E[Blit Encoder]
  C --> F[Compute Encoder]
  D --> G[setPipelineState / setBuffer / draw]
  G --> H[commit → GPU 执行]
  H --> I[present drawable 上屏]
```

要点：

- **编码是延迟执行的**：`encoder.set*` / `draw*` 只是把命令写进 buffer，GPU 在 `commit()` 后才读取资源。因此同一 command buffer 内多次 draw 不能复用同一块 CPU 共享 uniform 内存（见 §10）。
- **encoder 必须 `endEncoding()`**：一个 command buffer 上可以顺序创建多个 encoder（如先 blit 生成 mipmap，再 render；或多 pass 渲染），前一个结束才能开始下一个。
- **资源与命令分离**：`MTLBuffer` / `MTLTexture` 由 `MTLDevice` 创建，被 encoder 通过 `setVertexBuffer` / `setFragmentTexture` 引用，ARC 管理生命周期（不像 OpenGL 要手动 `glDelete*`）。

## 3. 渲染管线

```mermaid
flowchart LR
  A[顶点缓冲 MTLBuffer] --> B[顶点函数 vertex]
  B --> C[图元装配 / 裁剪 / 视口变换]
  C --> D[光栅化 + varying 插值]
  D --> E[片元函数 fragment]
  E --> F[混合 / 深度模板测试]
  F --> G[颜色附件 drawable / 纹理]
```

| 阶段 | 做什么 | 可编程 |
|---|---|---|
| 顶点获取 | 按 `[[buffer(n)]]` / 顶点描述符读顶点属性 | 否 |
| 顶点函数 | 变换到裁剪空间、输出 varying | **是**（MSL `vertex`） |
| 图元装配 / 裁剪 / 视口 | `MTLRenderCommandEncoder` 设置 `setViewport` | 否 |
| 光栅化 | 离散成片元，插值 `[[stage_in]]` | 否 |
| 片元函数 | 采样纹理、光照、`discard_fragment()` | **是**（MSL `fragment`） |
| 逐片元操作 | 混合（在 pipeline 中）、深度模板（在 `MTLDepthStencilState` 中） | 状态对象控制 |
| 颜色附件 | 写入 drawable 或离屏纹理 | 否 |

管线状态由 `MTLRenderPipelineDescriptor` 一次性描述，经 `device.makeRenderPipelineState(descriptor:)` 创建 `MTLRenderPipelineState`：

```swift
let descriptor = MTLRenderPipelineDescriptor()
descriptor.vertexFunction = library.makeFunction(name: "vertexMain")
descriptor.fragmentFunction = library.makeFunction(name: "fragmentMain")
descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
descriptor.depthAttachmentPixelFormat = .depth32Float
descriptor.colorAttachments[0].isBlendingEnabled = true
descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
```

要点：

- **管线不可变、可预创建**：混合因子与附件格式固化在 pipeline 中，切换材质/混合模式要切换 pipeline；因此启动或加载阶段预编译常用 pipeline，避免首帧卡顿。
- **深度与剔除分离**：`MTLDepthStencilState` 控制深度比较函数与写入开关（`setDepthStencilState`），`setCullMode` / `setFrontFacing` 控制剔除，都在 encoder 上设置。
- **附件格式必须匹配**：pipeline 的 `depthAttachmentPixelFormat` 必须与 render pass 深度附件的像素格式一致，否则 Metal Validation 断言失败（见 §10）。
- **坐标约定**：NDC 深度 `[0, 1]`（OpenGL 是 `[-1, 1]`）；帧缓冲与纹理原点在**左上角**（OpenGL 是左下角）。

## 4. 资源

| 对象 | 作用 | OpenGL 对应 | 创建方式 |
|---|---|---|---|
| `MTLBuffer` | 顶点、索引、实例、uniform 数据 | VBO / EBO / UBO | `device.makeBuffer(bytes:length:options:)` |
| `MTLTexture` | 1D/2D/3D/立方体/数组纹理、渲染目标 | 纹理 / FBO 颜色附件 | `device.makeTexture(descriptor:)` |
| `MTLSamplerState` | 过滤与环绕模式（独立于纹理） | `glTexParameteri` | `device.makeSamplerState(descriptor:)` |
| `MTLDepthStencilState` | 深度/模板比较与写入 | `glDepthFunc` / `glDepthMask` / `glStencil*` | `device.makeDepthStencilState(descriptor:)` |
| `MTLLibrary` | 编译后的着色器函数集合 | program / shader | `device.makeLibrary(source:)` 或加载 `.metallib` |
| `MTLRenderPipelineState` | 渲染管线状态 | program + 一堆 `glEnable` | `device.makeRenderPipelineState(descriptor:)` |
| `MTLHeap` | 手动管理一批资源的内存（高级） | 无直接对应 | `device.makeHeap(descriptor:)` |

### 4.1 存储模式（Storage Mode）

Apple 统一内存架构下，CPU 与 GPU 共享物理内存，但可见性与缓存策略需显式声明：

| 模式 | 平台 | 说明 |
|---|---|---|
| `.shared` | iOS / tvOS / macOS | CPU 与 GPU 共享一份内存，零拷贝；CPU 共享 buffer 常用 |
| `.private` | 全部 | 仅 GPU 可见，适合渲染目标 / 深度纹理，带宽与缓存更优 |
| `.memoryless` | iOS / tvOS（tile 内存） | 只存在于片上 tile memory，pass 结束即丢弃，用于不需要跨 pass 保存的 MSAA / 深度附件，最省带宽 |
| `.managed` | macOS (Intel) | CPU/GPU 各自副本，需 `didModifyRange` 同步 |

纹理用法由 `MTLTextureDescriptor.usage` 声明（`.shaderRead` / `.shaderWrite` / `.renderTarget` / `.pixelFormatView`），越界使用会触发验证失败。

### 4.2 mipmap 与纹理上传

Metal 没有 `glGenerateMipmap`：上传基级后用 `MTLBlitCommandEncoder.generateMipmaps(for:)` 生成 mip 链；采样前确保 `minFilter`/`mipFilter` 与完整 mip 链匹配，否则显示全黑。

## 5. 渲染通道与 MTKView

**渲染通道（Render Pass）** 由 `MTLRenderPassDescriptor` 描述：颜色附件、深度附件、模板附件，以及每个附件的 `loadAction` / `storeAction` / `clearColor` / `clearDepth`。

```swift
// 主 pass：由 MTKView 提供
guard let descriptor = view.currentRenderPassDescriptor,
      let drawable = view.currentDrawable,
      let commandBuffer = queue.makeCommandBuffer() else { return }
let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor)!
// ... setRenderPipelineState / setBuffer / draw ...
encoder.endEncoding()
commandBuffer.present(drawable)
commandBuffer.commit()
```

- **`MTKView`** 封装了 `CAMetalLayer`、drawable、depth texture 与渲染循环（`MTKViewDelegate.draw(in:)` 或 `draw(_:)`），设 `isPaused` / `enableSetNeedsDisplay` 控制按需或持续绘制。
- **离屏渲染**：自建 `MTLRenderPassDescriptor`，颜色附件挂一张 `usage = .renderTarget` 的 `MTLTexture`，深度挂 `.depth32Float` 纹理（`.private`），后续 pass 再采样该颜色纹理——对应 OpenGL 的 FBO。
- **`loadAction` / `storeAction` 是移动端性能关键**（见 §7）。

## 6. 同步与多线程

Metal 的多线程能力是它相对 OpenGL ES 的核心优势之一：

- **一条 `MTLCommandQueue` 可接收多条 `MTLCommandBuffer`**，多条线程可各自创建 command buffer 并行编码（每个 encoder 只属于一个线程 / buffer），再按需要的顺序提交到队列。
- **资源同步**：同一资源被多个 pass 读写时可用 `MTLRenderCommandEncoder` 的 barrier（`memoryBarrier` / `textureBarrier`），或 `MTLCommandBuffer` 的 `encodeWaitForEvent(_:value:)` / `encodeSignalEvent(_:value:)` 做跨队列同步。
- **CPU ↔ GPU 同步**：`MTLCommandBuffer.waitUntilCompleted()` 会阻塞 CPU 等 GPU 完成（性能杀手，仅调试或回读时用）；应优先用 `addCompletedHandler` 异步回调。
- **三缓冲**：Metal 管理多个 drawable 轮换呈现，CPU 可提前编码下一帧，避免等待 GPU。

对比 OpenGL ES：一个上下文同一时刻只能在一个线程 current，跨线程要用 sharegroup 重建上下文，资源也不能被两个上下文同时修改；Metal 的显式命令缓冲模型让并行编码成为常态。

## 7. TBDR 与性能优化清单（移动端）

Apple GPU 采用 **TBDR（Tile-Based Deferred Rendering）**：把屏幕切成小块（tile），在片上高速内存完成光栅化、深度测试与混合，最后才写回系统内存。理解 TBDR 是 Metal 性能优化的关键。

- **用对 `loadAction`**：确定整屏覆盖时颜色附件设 `.clear`（不要 `.load`，否则要把上一帧从系统内存读进 tile）；完全不用的附件设 `.dontCare`。
- **用对 `storeAction`**：中间 pass 的颜色附件若后续还会被覆盖、不需保留，设 `.dontCare`；临时深度 / MSAA 附件用 `.memoryless` 纹理，pass 结束直接丢弃，省掉写回带宽。
- **减少 render pass 切换**：每个 pass 都有 tile 加载 / 存储的固定开销，尽量合并 pass；后处理链用 ping-pong 纹理而非来回切主屏。
- **预创建管线与资源**：`makeRenderPipelineState` / 编译着色器开销大，在加载阶段预热，运行期不频繁创建销毁。
- **减少 draw call 与状态切换**：实例化（`[[instance_id]]` + `drawIndexedPrimitives(instanceCount:)`）、合批、纹理图集；按管线 / 纹理排序绘制。
- **避免 GPU 等待**：不在主线程 `waitUntilCompleted()`；CPU 共享 buffer 用双缓冲 / 三缓冲轮换，避免写覆盖 GPU 正在读的数据。
- **纹理与顶点精简**：压缩纹理（ASTC）、合适 mipmap、16 位索引、归一化字节属性、`half` 精度（着色器里位置仍用 `float`）。
- **避免 `discard_fragment()` 滥用**：破坏 early-z；用透明混合或裁剪几何替代。

## 8. 调试与工具

| 工具 | 用途 |
|---|---|
| **Metal API Validation** | 运行时校验资源绑定、附件格式、对齐等；Xcode Scheme 打开，或环境变量 `MTL_DEBUG_LAYER=1` |
| **Xcode GPU Frame Capture** | 抓取一帧，逐 pass / 逐 draw 查看管线状态、缓冲、纹理与渲染结果 |
| **Metal Debugger** | 单步调试着色器、查看依赖与内存带宽、Shader Profiler 定位热点 |
| **Instruments（Metal System Trace）** | 分析 CPU/GPU 时间线、编码器阻塞、带宽瓶颈 |

## 9. Metal vs OpenGL ES vs Vulkan

| 维度 | OpenGL ES | Metal | Vulkan |
|---|---|---|---|
| 定位 | 移动 / 嵌入式子集，Apple 已弃用 | Apple 平台原生 | 跨平台新一代底层 API |
| 状态管理 | 全局隐式状态机 | 显式对象（pipeline / encoder），可预创建 | 显式管线 / 命令缓冲，最繁琐 |
| 多线程 | 差（单上下文单线程，sharegroup） | 好（多线程并行编码 command buffer） | 很好 |
| 着色器 | GLSL ES | MSL（C++14 子集） | SPIR-V |
| 驱动开销 | 高 | 低（直接映射 Apple GPU） | 低但应用责任大 |
| 平台 | 移动（Apple 已弃用） | 仅 Apple | Android / Windows / Linux / 部分 Apple（MoltenVK） |
| 内存同步 | 隐式 | 存储模式 + barrier，较直观 | 显式 layout / barrier，最繁琐 |
| 现状 | 维护模式，存量代码多 | Apple 平台唯一推荐 | 移动图形新项目趋势 |

**iOS 选型口径**：新项目直接用 Metal；存量 OpenGL ES 引擎 / 跨端渲染层通过抽象层（RHI）隔离，逐步迁移。本项目正是把同一批渲染算法分别用两套 API 实现，便于对照学习。

## 10. 常见踩坑清单

- **pipeline 与 framebuffer 附件格式不匹配**：`MTKView.depthStencilPixelFormat = .depth32Float` 时，所有提交到该 framebuffer 的 pipeline 都必须声明 `.depth32Float`，否则报 `pipeline's pixelFormat (MTLPixelFormatInvalid) does not match the framebuffer's pixelFormat (MTLPixelFormatDepth32Float)`。
- **同一 command buffer 内复用 uniform buffer**：GPU 在 `commit()` 时才读，多次 draw 共用同一偏移会全部读到最后一次写入的值；按 256 字节对齐分配独立 offset。
- **片元侧的 buffer 没绑定**：vertex 与 fragment 都声明 `[[buffer(n)]]` 时，需分别 `setVertexBuffer` 与 `setFragmentBuffer`。
- **uniform struct 未 16 字节对齐**：`constant` 引用要求 16 字节对齐，用 `simd_float4x4` / `SIMD4<Float>` 或补齐 `pad`。
- **深度纹理用了 `.shared`**：iOS 上 `depth32Float` 纹理应设 `storageMode = .private`，否则断言失败。
- **全屏四边形按 6 个顶点直读**：4 顶点 + 6 索引须用 `drawIndexedPrimitives`，否则越界读到垃圾数据。
- **坐标系搞混**：Metal 深度 `[0,1]`、纹理与帧缓冲原点左上；移植 GLSL 时留意投影矩阵与 UV 的 V 方向。
- **MSL 语法照搬 GLSL**：指针要地址空间限定符、丢弃片元用 `discard_fragment()`、采样用 `tex.sample(samp, uv)`（详见 `MSL-PRIMER.md`）。
- **首帧卡顿**：运行期编译着色器 / 创建 pipeline；应预热。
- **忘记 `endEncoding()` / `commit()`**：encoder 未结束无法创建下一个，buffer 未提交不会执行。

## 11. 面试高频问答

**Q1：Metal 是什么？和 OpenGL、Metal 的关系？**
Metal 是 Apple 自研的底层图形与计算 API，直接映射 Apple GPU（TBDR），驱动开销低；OpenGL ES 是 Khronos 的跨平台规范在 Apple 上的实现，iOS 12 起已弃用。Metal 的状态显式化（pipeline / command buffer），支持多线程并行编码，是 Apple 平台唯一推荐方案。

**Q2：讲一下 Metal 的渲染流程。**
`MTLDevice` 创建资源与 `MTLCommandQueue` → 每帧从 queue 拿 `MTLCommandBuffer` → 用 `MTLRenderPassDescriptor` 创建 `MTLRenderCommandEncoder` → 设置 `MTLRenderPipelineState` / `MTLDepthStencilState` / buffer / texture → 调用 `drawPrimitives` / `drawIndexedPrimitives` → `endEncoding()` → `present(drawable)` → `commit()`，由 queue 提交到 GPU 执行。

**Q3：`MTLDevice`、`MTLCommandQueue`、`MTLCommandBuffer`、`MTLCommandEncoder` 的区别？**
Device 是 GPU 抽象、负责建资源；Queue 保证命令缓冲的提交顺序；Buffer 是一帧命令的容器；Encoder 是真正录制某类命令（渲染 / blit / 计算）的对象，一个 buffer 上可顺序有多个 encoder。

**Q4：Metal 为什么比 OpenGL ES 快 / 更适合多线程？**
Metal 贴合 Apple GPU 的 TBDR 架构，隐含开销低；状态封装在不可变 pipeline 与显式命令缓冲里，驱动无需在每次 draw 时做大量状态校验；多个线程可各自编码 command buffer 再提交同一 queue，而 OpenGL ES 上下文单线程限制严重。

**Q5：什么是 TBDR？对 Metal 优化有什么指导意义？**
Tile-Based Deferred Rendering：屏幕分块在片上 tile memory 内完成光栅化与深度/混合，最后统一写回。因此要用 `.clear` / `.dontCare` 配好 `loadAction` / `storeAction`，临时附件用 `.memoryless`，减少 pass 切换与系统内存读写，这是移动端带宽与功耗优化的核心。

**Q6：Metal 的 `loadAction` / `storeAction` 怎么选？**
`loadAction` 决定 pass 开始时附件内容：整屏清屏用 `.clear`，需要保留上一帧内容才用 `.load`，不使用设 `.dontCare`。`storeAction` 决定结束时是否写回：最终结果 `.store`，后续会覆盖或不再需要设 `.dontCare`。

**Q7：`MTLStorageMode` 有哪些？怎么选？**
`.shared`（CPU/GPU 共享、零拷贝，iOS 常用）、`.private`（仅 GPU 可见，渲染目标 / 深度纹理）、`.memoryless`（仅 tile 内存，pass 结束丢弃，iOS 专用）、`.managed`（macOS Intel 双副本需同步）。顶点 / uniform buffer 用 `.shared`，离屏深度 / 颜色附件优先 `.private` / `.memoryless`。

**Q8：Metal 里怎么做离屏渲染与后处理？**
自建 `MTLRenderPassDescriptor`，颜色附件挂 `.renderTarget` 纹理、深度挂 `depth32Float` 纹理，第一个 encoder 渲染场景；再切回主 pass 创建第二个 encoder，用全屏四边形采样该离屏纹理做后处理。两个 pass 可编码进同一个 command buffer。

**Q9：Metal 如何做实例化？**
把每实例数据（如模型矩阵）放进一个 `MTLBuffer`，MSL 用 `[[instance_id]]` 索引，调用 `drawIndexedPrimitives(..., instanceCount: N)` 或 `drawPrimitives(..., instanceCount: N)` 一次提交 N 个实例，不需要 OpenGL 的 `glVertexAttribDivisor`。

**Q10：Metal 里怎么同步 CPU 与 GPU / 多线程？**
CPU 不等 GPU：用 `addCompletedHandler` 异步回调，避免 `waitUntilCompleted()`；多 pass 依赖用 encoder 的 barrier 或 command buffer 的 event；多线程各自编码 command buffer 提交同一 queue；CPU 共享 buffer 用多缓冲轮换避免写覆盖。

## 12. 面试怎么讲（收尾）

- 先定位：**「Metal 是 Apple 自研的底层图形 API，直接映射 Apple GPU 的 TBDR 架构，用显式对象（device / command queue / command buffer / pipeline state）取代 OpenGL 的全局状态机。」**
- 一条主线：**device 建资源 → queue 建 buffer → encoder 设 pipeline 并录 draw → commit 上屏**，配一句 TBDR 与 `loadAction` / `storeAction` / `memoryless` 的移动端优化。
- 落到工程：**状态显式且可预编译、多线程并行编码、避免 GPU 等待、附件格式与 pipeline 一致、用 Metal API Validation 与 GPU Frame Capture 排查**。
- 最后讲取舍：**新项目 Metal；老项目 OpenGL ES 用抽象层隔离、逐步迁移；算法层（MVP、光照、混合、后处理）两套 API 几乎逐行对应**。
