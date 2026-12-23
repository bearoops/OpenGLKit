# Metal Shading Language (MSL) 解说

> 面向 iOS 客户端 / 图形渲染方向的速查：先建立「语言定位 → 类型与地址空间 → 函数限定符与属性 → 缓冲 / 纹理 / 采样 → 与 GLSL ES 3.00 对照 → 编译与管线 → 踩坑」的概念框架，再看本项目中的真实 MSL 与面试高频追问。
> 版本基线：MSL 3.x（Xcode 26 / iOS 26），C++14 子集；与 `OPENGL-PRIMER.md`（OpenGL 常识）、`TECHNICAL-DOC.md`（双后端工程实现）配套阅读。

## 1. MSL 是什么

MSL（Metal Shading Language）是 Apple 为 Metal 设计的着色器语言，用来编写顶点、片元、计算等着色器。

- **它是语言，不是 API**：Metal 负责创建设备、管线、缓冲、纹理与命令编码；MSL 只描述「GPU 上每个顶点 / 片元 / 线程怎么算」。两者关系类似 OpenGL 与 GLSL。
- **C++14 子集**：支持 `struct`、构造函数、函数重载、模板、`switch`、命名空间、运算符重载等；不支持异常、RTTI、虚函数、`new/delete`、递归、标准库等。写起来比 GLSL 更接近常规 C++。
- **编译形态**：源码写在 `.metal` 文件由 Xcode 预编译进 `.metallib`，也可用 `device.makeLibrary(source:options:)` 在运行时编译字符串（本项目采用后者，方便与 OpenGL 的 GLSL 源码一一对照）。
- **三类着色器函数**：

| 函数限定符 | 运行阶段 | 典型输入 / 输出 | 对应 OpenGL |
|---|---|---|---|
| `vertex` | 顶点着色器 | 顶点属性 → `[[position]]` + varying | 顶点着色器 |
| `fragment` | 片元着色器 | `[[stage_in]]` / 纹理 → 颜色 | 片元着色器 |
| `kernel` | 计算着色器 | 线程 / 线程组缓冲 → 无返回值 | ES 3.1+ compute shader |

最小可运行 MSL（对应本项目 `MetalTriangleRenderer.swift`）：

```cpp
#include <metal_stdlib>
using namespace metal;

struct VertexOut {
    float4 position [[position]];
};

vertex VertexOut vertexMain(
    constant float3 *positions [[buffer(0)]],
    constant Params &params [[buffer(1)]],
    uint vid [[vertex_id]]
) {
    VertexOut out;
    float3 p = positions[vid];
    out.position = float4(p.x * params.invAspect, p.y, p.z, 1.0);
    return out;
}

fragment float4 fragmentMain(constant Params &params [[buffer(1)]]) {
    return float4(params.hue, 0.4, 0.8, 1.0);
}
```

## 2. 语言基础：类型与运算符

### 2.1 标量、向量、矩阵

| 类别 | 类型 | 说明 |
|---|---|---|
| 标量 | `bool` / `char` / `short` / `int` / `uint` / `half` / `float` / `size_t` | `half` 为 16 位浮点，移动端省带宽与功耗 |
| 向量 | `float2` / `float3` / `float4`、`half2..4`、`uint4`、`bool4` | 分量访问 `.x .y .z .w`、`.r .g .b .a`、`.s..`，支持 swizzle 如 `color.rgb`、`p.xy` |
| 矩阵 | `float2x2` ~ `float4x4`、`half4x4` | **列主序**，`m[col][row]`，与 `simd_float4x4` 内存布局一致 |
| 紧凑向量 | `packed_float3` 等 | 4 字节对齐、12 字节大小；`float3` 则为 16 字节对齐 |
| 纹理 / 采样器 | `texture2d<float>`、`texturecube<float>`、`sampler` | 只作函数参数，通过 `[[texture(n)]]` / `[[sampler(n)]]` 绑定 |

构造与运算与 GLSL 接近：`float4(p, 1.0)`、`float3(0.0)`、`mix(a, b, t)`、`normalize(N)`、`dot(N, L)`、`cross(f, up)`、`smoothstep(e0, e1, x)`、`pow(x, 64.0)`、`fract(x)`、`sin/cos`、`length(v)`、`tex.sample(samp, uv)`。

**与 GLSL 的关键差别**：MSL 类型检查更严格，`float + int` 不会像 GLSL 那样宽松隐式提升，需要显式 `float(i)`；`int i = int(h)` 这类转换要写清楚。

### 2.2 矩阵与坐标约定

- `float4x4` 列主序存储，与 CPU 侧 `simd_float4x4`、`glUniformMatrix4fv(..., GL_FALSE, ...)` 完全一致，因此本项目的 `GLMath` 矩阵可直接传给 MSL。
- **NDC 深度范围**：Metal 为 `[0, 1]`，OpenGL 为 `[-1, 1]`。本项目两套后端共用 GLSL 习惯的透视矩阵（`near=0.1, far=100`），场景几何距相机足够远、投影后 NDC z 落在 `[0, 1]` 内，故两边都能正常裁剪；正式 Metal 工程应按 `[0, 1]` 约定构造投影矩阵。
- **帧缓冲原点**：Metal 左上角 `(0,0)`，OpenGL 左下角 `(0,0)`。

## 3. 地址空间（Address Space）—— MSL 的核心概念

地址空间描述「一块内存住在哪里、谁可读谁可写」，是 MSL 区别于 GLSL 最显著的设计。指针参数**必须显式带地址空间限定符**，否则编译器直接报错 `pointer type must have explicit address space qualifier`。

| 地址空间 | 位置与权限 | 典型用途 | 对应 GLSL |
|---|---|---|---|
| `device` | 设备内存（显存 / 统一内存），可读可写，容量大 | 顶点缓冲、实例缓冲、粒子种子、计算输出 | `buffer` / `in` / `out` |
| `constant` | 只读，驱动可放进高速常量缓存，要求 16 字节对齐 | uniform 参数（矩阵、光照参数、时间） | `uniform` |
| `thread` | 单个线程私有（函数局部变量的默认空间） | 临时变量、返回值 | 局部变量 |
| `threadgroup` | 线程组共享内存，仅 `kernel` 可用 | 计算着色器组内归约、tile 缓存 | `shared` |
| `threadgroup_imageblock` | 线程组图像块内存（图像块相关计算） | 高级 tile 着色 | — |

```cpp
// 顶点数据：可读可写的大块缓冲 → device
vertex VertexOut vertexMain(
    const device float4 *seeds [[buffer(0)]],
    // uniform：只读、16 字节对齐 → constant
    constant Uniforms &u [[buffer(1)]],
    uint vid [[vertex_id]]
) { ... }
```

- 规则记忆：**「顶点 / 实例 / 粒子等逐顶点数据用 `device`，每帧统一的 uniform 用 `constant`」**。
- `constant` 引用要求传入的 struct 满足 16 字节对齐；本项目所有 `Uniforms` / `Params` 都用 `simd_float4x4` / `SIMD4<Float>` 字段或补齐 `pad` 字段来保证对齐（见 §5）。

## 4. 函数限定符与属性 `[[...]]`

MSL 用双方括号属性把着色器参数与 Metal 的资源槽位、内置变量关联起来。

### 4.1 资源绑定属性

| 属性 | 绑定对象 | Swift 侧 API |
|---|---|---|
| `[[buffer(n)]]` | `MTLBuffer` 槽位 n | `setVertexBuffer` / `setFragmentBuffer(_:offset:index: n)` |
| `[[texture(n)]]` | `MTLTexture` 槽位 n | `setFragmentTexture(_:index: n)` |
| `[[sampler(n)]]` | `MTLSamplerState` 槽位 n | `setFragmentSamplerState(_:index: n)` |
| `[[threadgroup(n)]]` | 线程组内存（kernel） | `setThreadgroupMemoryLength` |

### 4.2 内置变量属性

| 属性 | 含义 | 可用阶段 | GLSL 对应 |
|---|---|---|---|
| `[[vertex_id]]` | 顶点索引（索引绘制时为索引缓冲里的值） | vertex | `gl_VertexID` |
| `[[instance_id]]` | 实例索引 | vertex | `gl_InstanceID` |
| `[[position]]` | 顶点输出为裁剪空间坐标；片元输入为窗口像素坐标 | vertex 输出 / fragment 输入 | `gl_Position` / `gl_FragCoord` |
| `[[point_size]]` | 点图元大小（像素） | vertex 输出 | `gl_PointSize` |
| `[[point_coord]]` | 点内归一化坐标 `[0,1]²` | fragment 输入 | `gl_PointCoord` |
| `[[stage_in]]` | 接收光栅化插值后的顶点输出 | fragment 输入 | `in` / `varying` |
| `[[color(n)]]` | 颜色附件 n（MRT） | fragment 输出 | `out vec4` / `gl_FragData[n]` |
| `[[depth(...)]]` | 深度输出 | fragment 输出 | `gl_FragDepth` |
| `[[primitive_id]]` / `[[sample_id]]` | 图元 ID / 多重采样 ID | fragment | `gl_PrimitiveID` / `gl_SampleID` |

### 4.3 顶点 → 片元的数据流

顶点函数的返回值是一个结构体，其中 `[[position]]` 字段是必需的裁剪空间坐标，其余字段自动作为插值 varying 传给片元函数：

```cpp
struct VertexOut {
    float4 position [[position]];
    float3 color;              // 自动插值到片元
    float2 texCoord;
};

vertex VertexOut vertexMain(const device float *vertices [[buffer(0)]],
                            uint vid [[vertex_id]]) {
    int base = int(vid) * 5;   // 交错布局 position3 + texCoord2
    VertexOut out;
    out.position = float4(vertices[base + 0], vertices[base + 1], vertices[base + 2], 1.0);
    out.texCoord = float2(vertices[base + 3], vertices[base + 4]);
    return out;
}

fragment float4 fragmentMain(VertexOut in [[stage_in]]) {
    return float4(in.color, 1.0);
}
```

插值默认按透视校正中心采样；可在字段上加 `[[flat]]`（不插值，取激励顶点值）、`[[center]]`、`[[sample]]`、`[[no_perspective]]` 等限定符。

本项目 9 个渲染器中，`VertexOut` 既作为 `vertex` 的返回类型，又作为 `fragment` 的 `[[stage_in]]` 参数——这正是 MSL 的标准写法。

## 5. 缓冲与 uniform 布局

### 5.1 顶点输入的两种写法

| 写法 | MSL | Swift 侧 | 本项目 |
|---|---|---|---|
| `[[stage_in]]` + 顶点描述符 | 字段带 `[[attribute(n)]]`，由 `MTLVertexDescriptor` 描述 stride/offset | 配置 `descriptor.vertexDescriptor` | 未采用 |
| 手动按 stride 取 | `const device float *vertices [[buffer(0)]]`，`int base = int(vid) * 6` | 直接 `setVertexBuffer` | **全部采用** |

本项目刻意采用第二种：顶点数据与 OpenGL 侧 `GLGeometry` / `GLMesh` 的交错 float 数组**逐字节一致**（如 `position3 + color3` stride = 24 字节），两套后端共用同一份几何数据，便于严格对照。

### 5.2 uniform 的 16 字节对齐

`constant` 引用的 struct 必须 16 字节对齐。项目中的两种实际写法：

```cpp
// 1) 全 16 字节对齐字段（MetalLightingRenderer）
struct Uniforms {
    float4x4 model;
    float4x4 view;
    float4x4 projection;
    float4x4 normalMatrix;
    float4 viewPos;
    float4 lightPos;
    float4 baseColor;
};

// 2) 标量补齐 pad（MetalTriangleRenderer / MetalPointSpritesRenderer）
struct Params {
    float invAspect;
    float hue;
    float pad0;
    float pad1;
};
```

Swift 侧用 `simd_float4x4` / `SIMD4<Float>` 与 `copyMemory(from: &u, byteCount:)` 整块上传，布局天然对齐。

### 5.3 同一 command buffer 内多次 draw 的 uniform 陷阱

Metal 的命令是**先录制、后执行**：GPU 在 `commandBuffer.commit()` 时才读取 buffer 内容。因此像 `MetalBlendingRenderer` 那样在一个 encoder 里画 4 次（1 块不透明 + 3 块半透明），若 4 次 draw 共用同一块 CPU 共享 uniform 内存并反复 `copyMemory`，所有 draw 都会读到最后一次写入的值。

做法：预先分配足够大的 buffer，为每个 draw 分配独立偏移（本项目按 256 字节对齐，`slot * 256`），每次 `setVertexBuffer(_:offset:index:)` 与 `setFragmentBuffer(_:offset:index:)` 传入各自 slot 的 offset。

## 6. 纹理与采样器

MSL 把「纹理数据」与「采样方式」拆成两个对象，与 OpenGL 把过滤/环绕参数设在纹理对象上不同：

```cpp
fragment float4 fragmentMain(
    VertexOut in [[stage_in]],
    texture2d<float> tex [[texture(0)]],
    sampler samp [[sampler(0)]]
) {
    return tex.sample(samp, in.texCoord);
}
```

Swift 侧对应（`MetalTextureRenderer.swift`）：

```swift
let desc = MTLTextureDescriptor.texture2DDescriptor(
    pixelFormat: .rgba8Unorm, width: size, height: size, mipmapped: true)
desc.usage = .shaderRead
let tex = device.makeTexture(descriptor: desc)
texture.replace(region: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0,
                withBytes: pixels, bytesPerRow: size * 4)

let sd = MTLSamplerDescriptor()
sd.minFilter = .linear; sd.magFilter = .linear; sd.mipFilter = .linear
sd.sAddressMode = .repeat; sd.tAddressMode = .repeat
let samp = device.makeSamplerState(descriptor: sd)
```

- **mipmap**：Metal 没有 `glGenerateMipmap`，用 `MTLBlitCommandEncoder.generateMipmaps(for:)` 生成；未生成完整 mip 链而 `minFilter` 选了 mipmap 过滤会得到全黑。
- **原点**：Metal 纹理原点在左上角，与图片像素一致，无需像 OpenGL 那样翻转 V。
- **常用像素格式**：`.rgba8Unorm`、`.bgra8Unorm`（`MTKView` 默认 drawable 格式）、`.depth32Float`（深度附件）。离屏深度纹理须设 `storageMode = .private`。

## 7. 与 GLSL ES 3.00 逐项对照

| 主题 | GLSL ES 3.00 | MSL |
|---|---|---|
| 版本 / 头文件 | 首行 `#version 300 es` | `#include <metal_stdlib>` + `using namespace metal;` |
| 基础语言 | C 风格 | C++14 子集（struct / 重载 / 模板 / switch） |
| 类型隐式转换 | 较宽松 | 严格，需显式 `float(i)` |
| 顶点输入 | `layout(location=0) in vec3 aPosition;` | `const device float *v [[buffer(0)]]` + `[[vertex_id]]` 或 `[[stage_in]]` |
| 顶点输出 | `gl_Position = ...` + `out` 变量 | 返回 `VertexOut`，`[[position]]` + 普通字段 |
| 片元输入 | `in vec3 vColor;` | `VertexOut in [[stage_in]]` |
| 片元输出 | `out vec4 fragColor;` | `fragment float4 fragmentMain(...)` 直接返回；MRT 用 `[[color(n)]]` |
| uniform | `uniform mat4 uMVP;` + `glUniform*` | `constant Uniforms &u [[buffer(n)]]` + `MTLBuffer` |
| 纹理采样 | `texture(uTex, uv)` | `tex.sample(samp, uv)` |
| 采样器参数 | `glTexParameteri(...)` 绑在纹理上 | 独立 `MTLSamplerState` |
| 丢弃片元 | `discard;` | `discard_fragment();` |
| 点精灵 | `gl_PointSize` / `gl_PointCoord` | `[[point_size]]` / `[[point_coord]]` |
| 实例 ID | `gl_InstanceID` | `[[instance_id]]` |
| 矩阵乘法 | `uMVP * vec4(pos, 1.0)` | `u.mvp * float4(pos, 1.0)`（均列主序） |
| 编译方式 | `glCompileShader` + `glLinkProgram` | `device.makeLibrary(source:)` → `makeFunction` → `makeRenderPipelineState` |
| NDC 深度 | `[-1, 1]` | `[0, 1]` |
| 纹理原点 | 左下角 | 左上角 |

同功能 Blinn-Phong 片元对照（出自 `LightingRenderer` / `MetalLightingRenderer`）：

```glsl
// GLSL ES 3.00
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
    float diff = max(dot(N, L), 0.0);
    float spec = pow(max(dot(N, H), 0.0), 64.0);
    fragColor = vec4((0.16 + diff) * uBaseColor + spec * vec3(1.0, 0.95, 0.86) * 0.75, 1.0);
}
```

```cpp
// MSL
fragment float4 fragmentMain(
    VertexOut in [[stage_in]],
    constant Uniforms &u [[buffer(1)]]
) {
    float3 N = normalize(in.normal);
    float3 L = normalize(u.lightPos.xyz - in.worldPos);
    float3 V = normalize(u.viewPos.xyz - in.worldPos);
    float3 H = normalize(L + V);
    float diff = max(dot(N, L), 0.0);
    float spec = pow(max(dot(N, H), 0.0), 64.0);
    return float4((0.16 + diff) * u.baseColor.rgb
                  + spec * float3(1.0, 0.95, 0.86) * 0.75, 1.0);
}
```

可见光照算法几乎逐行对应，差异集中在「输入怎么进来（varying vs `[[stage_in]]`）」和「uniform 怎么传（location vs struct buffer）」。

## 8. 编译与管线集成

```mermaid
flowchart LR
  A[MSL 源码] -->|device.makeLibrary source| B[MTLLibrary]
  B -->|makeFunction name| C[vertex / fragment function]
  C --> D[MTLRenderPipelineDescriptor\nvertexFunction / fragmentFunction\ncolorAttachment pixelFormat\ndepthAttachmentPixelFormat\nblend factors]
  D -->|device.makeRenderPipelineState| E[MTLRenderPipelineState]
  E -->|encoder.setRenderPipelineState| F[MTLRenderCommandEncoder]
```

| 步骤 | Metal | OpenGL |
|---|---|---|
| 编译着色器 | `device.makeLibrary(source:options:)`（`MetalSupport.makeLibrary`） | `glCreateShader` / `glShaderSource` / `glCompileShader` |
| 取函数 | `library.makeFunction(name:)` | 链接后 `glGetUniformLocation` / 属性 location |
| 链接管线 | `device.makeRenderPipelineState(descriptor:)` | `glCreateProgram` / `glAttachShader` / `glLinkProgram` |
| 状态固化 | 混合因子、附件格式在 pipeline 中；深度 / 剔除在 `MTLDepthStencilState` 与 encoder 上 | `glEnable(GL_BLEND)` / `glBlendFunc` / `glDepthMask` 等全局状态 |
| 错误检查 | `makeLibrary` / `makeRenderPipelineState` 抛错并带日志 | `glGetShaderiv` / `glGetProgramiv` + `InfoLog` |

**校验模式**：运行时设 `MTL_DEBUG_LAYER=1` 打开 Metal API Validation，会对 pipeline 与 framebuffer 附件格式、资源绑定、地址空间等做严格断言，是排查 MSL / 管线配置问题的利器（本项目 §10 的多数问题都是用它发现的）。

## 9. 项目中的 MSL 实例索引

| 示例 | MSL 文件 | 用到的关键 MSL 特性 |
|---|---|---|
| Hello Triangle | `MetalTriangleRenderer.swift` | `[[buffer(0/1)]]`、`[[vertex_id]]`、`[[position]]`、constant 参数 + pad 对齐 |
| 顶点颜色与插值 | `MetalColorQuadRenderer.swift` | 交错 float 手动按 stride 取、`VertexOut` varying、`drawIndexedPrimitives` |
| 纹理贴图 | `MetalTextureRenderer.swift` | `texture2d<float>` / `sampler`、`tex.sample`、`float4x4 mvp` |
| 3D 立方体 | `MetalCubeRenderer.swift` | `[[position]]` + 颜色 varying、深度 pipeline、encoder 剔除设置 |
| Phong 光照 | `MetalLightingRenderer.swift` | 16 字节对齐 `Uniforms` struct、vertex + fragment 均读 `[[buffer(1)]]` |
| 混合与半透明 | `MetalBlendingRenderer.swift` | 混合因子 pipeline、256 字节 offset slot、同一 encoder 多次 draw |
| 离屏与后处理 | `MetalOffscreenRenderer.swift` | 两套 MSL（场景 + 全屏后处理）、采样离屏纹理、灰度 / 暗角 |
| 实例化绘制 | `MetalInstancingRenderer.swift` | `[[instance_id]]`、`constant float4x4 *instanceModels` |
| 点精灵粒子 | `MetalPointSpritesRenderer.swift` | `[[point_size]]`、`[[point_coord]]`、`discard_fragment()`、加色混合 |

## 10. 常见踩坑（本项目实测）

1. **指针缺地址空间限定符**：写成 `const float *vertices` 会报 `pointer type must have explicit address space qualifier`，必须写 `const device float *vertices`。
2. **丢弃片元用 `discard_fragment()`**：不是 GLSL 的 `discard`；与 `discard` 一样会破坏 early-z，移动端审慎使用。
3. **片元侧的 buffer 要单独绑定**：vertex 与 fragment 都声明 `[[buffer(1)]]` 时，必须同时 `setVertexBuffer` 和 `setFragmentBuffer`，只设前者会让片元读到全 0（本项目光照示例曾因此全黑）。
4. **pipeline 深度格式须与 framebuffer 一致**：`MTKView.depthStencilPixelFormat = .depth32Float` 时，所有提交到该 framebuffer 的 pipeline 都要声明 `.depth32Float`，否则 Metal Validation 断言 `pipeline's pixelFormat (MTLPixelFormatInvalid) does not match the framebuffer's pixelFormat (MTLPixelFormatDepth32Float)`；是否真正测深度由 encoder 的 `depthStencilState` 决定。
5. **uniform 复用问题**：同一 command buffer 内多次 draw 不能复用同一 CPU 共享 buffer 偏移，需按 256 字节对齐分配独立 slot。
6. **16 字节对齐**：`constant` struct 的字段与 `pad` 要对齐全；Swift 侧用 `simd_float4x4` / `SIMD4<Float>` 天然满足。
7. **离屏深度纹理 storageMode**：`depth32Float` 纹理用 `.private`，默认 `.shared` 在 iOS 设备上会断言失败。
8. **全屏四边形用索引绘制**：4 顶点 + 6 索引须 `drawIndexedPrimitives`，按 `vertexCount: 6` 直读会越界读到垃圾数据。
9. **NDC 深度与纹理原点**：Metal 深度 `[0,1]`、纹理原点左上；跨平台移植 GLSL 着色器时留意投影矩阵与 UV V 方向。

## 11. 面试高频问答

**Q1：MSL 是什么？和 Metal、GLSL 什么关系？**
MSL 是 Metal 的着色器语言，基于 C++14 子集，用来写顶点 / 片元 / 计算着色器。Metal 是 Apple 的底层图形 API，负责设备、管线、资源与命令编码；MSL 只描述 GPU 计算逻辑，关系类似 OpenGL 与 GLSL。相比 GLSL，MSL 更接近 C++，类型更严格，且把状态显式化到 pipeline / encoder。

**Q2：MSL 的地址空间有哪些？`device` 和 `constant` 怎么选？**
`device`（设备内存，可读可写，放顶点/实例/粒子缓冲）、`constant`（只读，驱动可进常量缓存，要求 16 字节对齐，放 uniform）、`thread`（线程局部，默认）、`threadgroup`（计算着色器线程组共享）。逐顶点变化的大块数据用 `device`，每帧统一的少量参数用 `constant`。指针参数必须显式标注地址空间。

**Q3：顶点数据怎么传给 MSL？`[[stage_in]]` 和手动按 stride 取有什么区别？**
`[[stage_in]]` 配合 `MTLVertexDescriptor` 由驱动按属性格式自动提取；手动方式用 `const device float *vertices [[buffer(0)]]` + `[[vertex_id]]` 按 stride 自己算偏移。后者更贴近 OpenGL 的 `glVertexAttribPointer` 语义，便于共享同一份交错顶点缓冲，本项目即采用后者。

**Q4：`[[position]]`、`[[stage_in]]`、`[[point_size]]` 分别是什么？**
`[[position]]` 在顶点函数标记裁剪空间输出、在片元函数表示窗口像素坐标；`[[stage_in]]` 让片元函数接收顶点输出结构并经光栅化插值；`[[point_size]]` / `[[point_coord]]` 对应点精灵大小与点内坐标，等价于 GLSL 的 `gl_PointSize` / `gl_PointCoord`。

**Q5：MSL 和 GLSL ES 3.00 在坐标与原点上有哪些差异？**
NDC 深度：Metal `[0,1]`、OpenGL `[-1,1]`；帧缓冲与纹理原点：Metal 左上、OpenGL 左下。因此移植 GLSL 到 MSL 时要检查投影矩阵、UV 的 V 方向，以及 `discard` → `discard_fragment()`、`texture()` → `tex.sample()` 等语法替换。

**Q6：为什么同一 command buffer 内多次 draw 不能复用同一块 uniform 内存？**
Metal 是延迟执行，命令先编码、提交时 GPU 才读 buffer。若反复覆盖同一块 CPU 共享内存，所有 draw 都会看到最后一次写入的值。要给每个 draw 分配独立偏移（通常 256 字节对齐）。

**Q7：MSL 是怎么编译成 GPU 可执行代码的？**
`device.makeLibrary(source:options:)` 编译源码得到 `MTLLibrary`，`makeFunction(name:)` 取出顶点 / 片元函数，填进 `MTLRenderPipelineDescriptor` 后 `device.makeRenderPipelineState` 链接成管线状态。也可在 Xcode 把 `.metal` 预编译进 `.metallib` 以减少运行时开销。

**Q8：MSL 里怎么做 mipmap 和纹理采样？**
纹理用 `texture2d<float>`、采样器用 `sampler`，通过 `tex.sample(samp, uv)` 采样；mipmap 在 Swift 侧用 `MTLBlitCommandEncoder.generateMipmaps(for:)` 生成，采样参数由 `MTLSamplerDescriptor` 决定（minFilter / mipFilter / sAddressMode 等）。

**Q9：`discard_fragment()` 有什么性能影响？**
它丢弃当前片元，会破坏 early-z / early-depth 优化；在移动端 TBDR 架构上代价更明显，应尽量用 alpha 混合或裁剪几何替代，或至少限制使用范围。

**Q10：如何调试 MSL 与 Metal 管线问题？**
打开 Metal API Validation（`MTL_DEBUG_LAYER=1` 或 Xcode Scheme 的 Metal API Validation），它会校验 pipeline 与附件格式、资源绑定、对齐等；配合 Xcode GPU Frame Capture / Metal Debugger 查看每帧的编码器状态与着色器执行。运行时编译失败要通过 `makeLibrary` / `makeRenderPipelineState` 的异常日志定位，不能忽略。

## 12. 面试怎么讲（收尾）

- 先定位：**「MSL 是 Metal 的着色器语言，基于 C++14 子集，用 `vertex` / `fragment` / `kernel` 三类函数描述 GPU 计算，通过 `[[buffer]]` / `[[texture]]` / `[[position]]` / `[[stage_in]]` 等属性与 Metal 资源绑定。」**
- 一条主线：**地址空间（`device` / `constant`）→ 函数限定符与属性 → 顶点输出 `VertexOut` 传 varying → 片元采样纹理输出颜色**，再补一句与 GLSL 的对照（`discard_fragment`、深度 `[0,1]`、纹理原点左上、显式地址空间）。
- 落到工程：**uniform 16 字节对齐、同一 command buffer 多次 draw 用独立 buffer 偏移、pipeline 与 framebuffer 附件格式一致、用 Metal API Validation 排查**。
- 最后讲取舍：**新项目用 Metal + MSL；存量 OpenGL ES / GLSL 代码靠抽象层隔离，逐步迁移，而 80% 的渲染算法（MVP、光照、混合、后处理）在两套语言里几乎逐行对应。**
