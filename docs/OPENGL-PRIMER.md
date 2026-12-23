# OpenGL 常识

> 面向 iOS 客户端 / 图形渲染方向的速查：先建立「上下文 → 状态机 → 管线 → 着色器 → 缓冲 / 纹理 → 帧缓冲」的概念框架，再看 iOS（OpenGL ES）集成、Metal 对比与面试高频追问。
> 版本基线：OpenGL 4.6（桌面）、OpenGL ES 3.2（移动）；iOS 自 iOS 12 起弃用 OpenGL ES（仍可运行），新项目用 Metal。

## 1. OpenGL 是什么

OpenGL（Open Graphics Library）是一套**跨平台的图形渲染 API 规范**，由 Khronos Group 维护。

- **它是规范，不是库**：规范只定义接口行为与语义；具体实现由 GPU 厂商的驱动提供（Apple 在 macOS / iOS 上提供实现）。OpenGL 的函数在运行时从驱动动态获取，所以 C/C++ 工程通常用 **GLAD / GLEW** 之类的加载器来拿到函数指针。
- **只画三角形**：OpenGL 不提供场景图、模型加载、相机等高层能力，只负责把顶点、纹理、着色器变成帧缓冲里的像素。UI 框架、游戏引擎、视频渲染器都建在它之上。
- **状态机**：绝大多数调用是「设置状态 / 绑定对象」，绘制时使用当前绑定的对象与状态；理解状态机是写对 OpenGL 的前提。

家族与版本：

| 名称 | 平台 | 说明 |
|---|---|---|
| OpenGL 1.x–2.x | 桌面 | 固定管线（`glBegin/glEnd`、内置光照）；已淘汰 |
| OpenGL 3.2+ Core Profile | 桌面（macOS 支持到 4.1） | 可编程管线，移除固定管线，GLSL 1.50+ |
| OpenGL 4.6 | 桌面（Windows / Linux） | 计算着色器、曲面细分、间接绘制等 |
| OpenGL ES 2.0 | 移动 / 嵌入式 | 可编程管线起点，GLSL ES 1.00，**无 VAO、无 3D 纹理、NPOT 纹理受限** |
| OpenGL ES 3.0 / 3.1 / 3.2 | 移动 / 嵌入式 | GLSL ES 3.00+、VAO、实例化、MRT、MSAA FBO、计算着色器（3.1） |
| WebGL 1 / 2 | 浏览器 | 分别基于 OpenGL ES 2.0 / 3.0 |
| OpenGL SC | 航电 / 车载安全关键 | 精简子集 |

**平台层**（创建上下文与窗口表面，OpenGL 本身不管窗口）：

| 平台 | 接口 |
|---|---|
| iOS / tvOS | EAGL（`EAGLContext` + `CAEAGLLayer`，已弃用） |
| macOS | CGL / NSOpenGL（已弃用） |
| Windows | WGL |
| Linux | GLX / EGL |
| Android | EGL |

**Apple 生态现状**：OpenGL ES 自 iOS 12 起标记弃用，macOS 自 10.14 起弃用 OpenGL，Apple 主推 **Metal**；OpenGL / OpenGL ES 代码目前仍能运行，但不再获得新特性与优化，新项目应选 Metal。存量项目/引擎（Cocos、Unity 旧管线、跨端渲染层）仍大量存在 OpenGL ES 代码，理解它依然是图形岗位的基本功。

## 2. 核心概念：上下文、对象、状态机

| 概念 | 说明 |
|---|---|
| Context（上下文） | 保存所有 OpenGL 状态与对象命名空间；**每个线程同一时刻只能绑定一个上下文**；上下文之间默认不共享资源，创建时可指定共享上下文 |
| Object（对象） | 用 `GLuint` 名称引用的 GPU 侧资源：缓冲、纹理、着色器、程序、帧缓冲、渲染缓冲、VAO 等 |
| Bind（绑定） | 把对象绑定到当前上下文的某个目标（target），后续调用作用于「当前绑定对象」 |
| State（状态） | 深度测试、混合、剔除、视口、清屏色、当前程序、当前纹理单元等；`glEnable/glDisable`、`glBlendFunc`、`glDepthFunc` 等修改 |
| Target（目标） | `GL_ARRAY_BUFFER`、`GL_TEXTURE_2D`、`GL_FRAMEBUFFER` 等，决定对象被当作什么用 |
| Draw Call | `glDrawArrays` / `glDrawElements` / 实例化版本，一次提交一批图元 |

要点：

- **OpenGL 不是线程安全的**：一个上下文只能在绑定它的线程上使用；多线程渲染要么每线程独立上下文，要么把 GL 调用收敛到渲染线程。
- **对象创建与释放**：`glGen*/glDelete*`；删除后名称可复用。删除正在绑定的对象会先解绑（纹理、缓冲），但别依赖这种隐式行为。
- **错误检查**：`glGetError()` 轮询（`GL_NO_ERROR` 为止）；调试期用 `glDebugMessageCallback`（4.3+ / ES 3.2 扩展）或 Xcode GPU Frame Capture（Metal 调试器可抓 OpenGL ES 帧，旧版用 OpenGL ES Frame Debugger）。

## 3. 渲染管线

```mermaid
flowchart LR
  A[顶点数据 VBO] --> B[顶点着色器]
  B --> C[图元装配]
  C --> D[裁剪 / 透视除法 / 视口变换]
  D --> E[光栅化]
  E --> F[片元着色器]
  F --> G[逐片元操作: 深度/模板/混合]
  G --> H[帧缓冲]
```

| 阶段 | 做什么 | 可编程 |
|---|---|---|
| 顶点获取 | 按 `glVertexAttribPointer` 描述从 VBO 读顶点属性，可选索引缓冲 | 否 |
| 顶点着色器 | 逐顶点变换：MVP、法线、传递 varying、`gl_Position` | **是** |
| 图元装配 | 按绘制模式（点 / 线 / 三角形）组装图元 | 否 |
| 裁剪与透视除法 | 裁剪到裁剪空间；`gl_Position.xyz / w` 得 NDC；视口变换到像素 | 否 |
| 光栅化 | 把图元离散成片元，插值 varying / 深度 | 否 |
| 片元着色器 | 逐片元算颜色、采样纹理、光照、`discard` | **是** |
| 逐片元操作 | 裁剪测试、模板测试、深度测试、混合、写掩码 | 否（状态控制） |
| 帧缓冲 | 写入颜色 / 深度 / 模板附件，之后显示或作为纹理 | 否 |

桌面 OpenGL 在顶点着色器后还有**曲面细分着色器**与**几何着色器**（可选）；OpenGL ES 3.2 支持几何着色器与曲面细分。ES 3.1+ 另有独立于渲染管线的**计算着色器**（compute shader）。

### 3.1 坐标变换链

```text
模型空间（局部） --Model--> 世界空间 --View--> 相机/观察空间 --Projection--> 裁剪空间
   --÷ w--> NDC（x,y,z ∈ [-1,1]） --Viewport--> 屏幕像素坐标（原点在左下角）
```

- **MVP 矩阵**：`P × V × M × position`；矩阵按**列主序**存储，`glUniformMatrix4fv(loc, 1, GL_FALSE, m)` 的 `transpose` 传 `GL_FALSE`。
- **法线矩阵**：非均匀缩放时法线不能直接用模型矩阵变换，用 `transpose(inverse(mat3(model)))`（即法线矩阵）。
- **透视投影**：近大远小，产生 `w` 分量，透视除法后得到 NDC；**正交投影** `w = 1`，无近大远小（2D、UI、阴影贴图常用）。
- **NDC 差异**：OpenGL 的 NDC 深度是 `[-1, 1]`，Vulkan / D3D / Metal 是 `[0, 1]`，移植时投影矩阵要改。
- **深度精度**：深度缓冲非线性（透视投影下近处精度高、远处低）；`near/far` 拉得太开会导致远处 **z-fighting**。常见缓解：调大 near、缩小 far 范围、24bit 深度、按场景拆分、反向 Z（reversed-Z，需配合浮点深度与投影改造）。
- **视口与像素坐标**：`glViewport(x, y, w, h)` 决定 NDC 映射到窗口哪块区域；窗口像素坐标**原点在左下角**（与 iOS / UIKit 左上角不同，所以截图、`glReadPixels`、纹理坐标常要翻转 Y）。

## 4. 着色器（GLSL）

- **管线两件套**：顶点着色器（必选）+ 片元着色器（必选）；着色器用 GLSL 编写，运行时由驱动编译成 GPU 指令。
- **版本差异**：

| 特性 | OpenGL ES 2.0（GLSL ES 1.00） | OpenGL ES 3.0（GLSL ES 3.00） / 桌面 Core |
|---|---|---|
| 顶点输入 | `attribute` | `in` + `layout(location = N)` |
| 顶点输出 / 片元输入 | `varying` | `out` / `in` |
| 片元输出 | 内置 `gl_FragColor` | 自定义 `out vec4`（可 MRT） |
| 纹理采样 | `texture2D()` | `texture()` |
| 精度声明 | 片元着色器必须手写 `precision mediump float;` | 同样需声明（片元浮点无默认精度） |
| 版本声明 | 无需 / `#version 100` | 首行 `#version 300 es`（桌面如 `#version 330 core`） |
| 属性位置绑定 | 链接前 `glBindAttribLocation` | `layout(location = N)` 或链接前绑定 |

最小示例（ES 2.0）：

```glsl
// vertex shader
attribute vec3 aPosition;
attribute vec2 aTexCoord;
uniform mat4 uMVP;
varying vec2 vTexCoord;

void main() {
    vTexCoord = aTexCoord;
    gl_Position = uMVP * vec4(aPosition, 1.0);
}
```

```glsl
// fragment shader
precision mediump float;
varying vec2 vTexCoord;
uniform sampler2D uTexture;

void main() {
    gl_FragColor = texture2D(uTexture, vTexCoord);
}
```

同功能的 ES 3.0 写法：

```glsl
#version 300 es
layout(location = 0) in vec3 aPosition;
layout(location = 1) in vec2 aTexCoord;
uniform mat4 uMVP;
out vec2 vTexCoord;

void main() {
    vTexCoord = aTexCoord;
    gl_Position = uMVP * vec4(aPosition, 1.0);
}
```

```glsl
#version 300 es
precision mediump float;
in vec2 vTexCoord;
uniform sampler2D uTexture;
out vec4 fragColor;

void main() {
    fragColor = texture(uTexture, vTexCoord);
}
```

编译链接流程：

```c
GLuint vs = glCreateShader(GL_VERTEX_SHADER);
glShaderSource(vs, 1, &vsrc, NULL);
glCompileShader(vs);
GLint ok = 0;
glGetShaderiv(vs, GL_COMPILE_STATUS, &ok);
if (!ok) {
    GLchar log[1024];
    glGetShaderInfoLog(vs, sizeof(log), NULL, log);   // 必须检查，否则黑屏只能猜
}

GLuint fs = glCreateShader(GL_FRAGMENT_SHADER);
// ... 同上

GLuint program = glCreateProgram();
glAttachShader(program, vs);
glAttachShader(program, fs);
// ES 2.0：在链接前 glBindAttribLocation(program, 0, "aPosition");
glLinkProgram(program);
glGetProgramiv(program, GL_LINK_STATUS, &ok);
if (!ok) { /* glGetProgramInfoLog */ }
glUseProgram(program);
glDeleteShader(vs);   // 链接后即可标记删除，程序仍持有引用
glDeleteShader(fs);
```

Uniform 与纹理单元：

```c
GLint loc = glGetUniformLocation(program, "uMVP");      // 找不到返回 -1
glUniformMatrix4fv(loc, 1, GL_FALSE, mvp);              // 列主序，不转置

glUseProgram(program);
glActiveTexture(GL_TEXTURE0);                           // 先选纹理单元
glBindTexture(GL_TEXTURE_2D, tex);
glUniform1i(glGetUniformLocation(program, "uTexture"), 0); // sampler 绑定到单元 0
```

- `uniform` 是每次 draw 可变的全局量；`varying / in-out` 是顶点到片元的插值量；常量写死在着色器里。
- **uniform 位置缓存**：每帧 `glGetUniformLocation` 是浪费，初始化时查一次存表。
- 片元着色器里 `discard` 会禁用该 draw 的 early-z 优化，移动端 TBDR 上代价更高，能不用就不用（用 alpha test 替代方案要评估）。

## 5. 缓冲与顶点数据

| 对象 | 作用 |
|---|---|
| **VBO**（Vertex Buffer Object） | GPU 显存里的顶点数据缓冲，`GL_ARRAY_BUFFER`；`glBufferData` 分配并上传，`glBufferSubData` 更新子区域 |
| **EBO / IBO**（Element Buffer） | 索引缓冲，`GL_ELEMENT_ARRAY_BUFFER`，配合 `glDrawElements` 复用顶点、减少顶点数 |
| **VAO**（Vertex Array Object） | 记录「属性指针配置 + 绑定的 VBO + 绑定的 EBO」，绘制时一次 `glBindVertexArray` 恢复；**ES 2.0 没有 VAO**（扩展 `OES_vertex_array_object`），ES 3.0 / 桌面 Core 必备 |
| **UBO**（Uniform Buffer） | ES 3.0+，批量共享 uniform（每帧变换、光照参数），减少 `glUniform*` 调用 |
| **PBO**（Pixel Buffer） | 异步纹理上传 / 回读，避免 `glTexImage2D` / `glReadPixels` 阻塞 |

交错顶点布局（position 3 float + uv 2 float，stride = 20 字节）：

```c
// ES 3.0：VAO 记录属性配置
glGenVertexArrays(1, &vao);
glBindVertexArray(vao);

glGenBuffers(1, &vbo);
glBindBuffer(GL_ARRAY_BUFFER, vbo);
glBufferData(GL_ARRAY_BUFFER, sizeof(vertices), vertices, GL_STATIC_DRAW);

glEnableVertexAttribArray(0);
glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, 5 * sizeof(float), (void *)0);
glEnableVertexAttribArray(1);
glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, 5 * sizeof(float), (void *)(3 * sizeof(float)));

glGenBuffers(1, &ebo);
glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, ebo);              // EBO 绑定也记录在 VAO 里
glBufferData(GL_ELEMENT_ARRAY_BUFFER, sizeof(indices), indices, GL_STATIC_DRAW);

// 之后每帧只需：
glBindVertexArray(vao);
glDrawElements(GL_TRIANGLES, indexCount, GL_UNSIGNED_SHORT, 0);
```

要点：

- `glVertexAttribPointer` 的最后一个参数在绑定 VBO 时是**字节偏移**（强转 `void *`），没绑 VBO 时才是客户端内存指针。
- `glVertexAttribPointer` 会把「当前绑定的 VBO」记进当前 VAO；绘制时不用再手动绑 VBO，但改数据时仍要绑。
- 用法提示：`GL_STATIC_DRAW`（几乎不变）、`GL_DYNAMIC_DRAW`（频繁更新）、`GL_STREAM_DRAW`（每帧变）。
- **实例化**（ES 3.0+）：`glVertexAttribDivisor` + `glDrawArraysInstanced / glDrawElementsInstanced`，一次 draw 画 N 个实例（草、粒子、UI 批量），矩阵用多个 attrib location 传。
- 顶点属性类型尽量用 `GL_FLOAT` 或归一化整型（`GL_UNSIGNED_BYTE` normalized 省带宽）；属性位置在着色器里显式 `layout(location = N)`，别依赖驱动自动分配。

## 6. 纹理

### 6.1 创建与上传

```c
glGenTextures(1, &tex);
glBindTexture(GL_TEXTURE_2D, tex);
glPixelStorei(GL_UNPACK_ALIGNMENT, 1);                 // 行不是 4 字节对齐时（如 RGB 宽 3 的倍数）必须设
glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
glGenerateMipmap(GL_TEXTURE_2D);

glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
```

- **采样参数**：`GL_NEAREST`（像素风、精确取样）、`GL_LINEAR`（线性插值）；缩小过滤选 `GL_NEAREST` / `GL_LINEAR` 且没开 mipmap 的纹理会显示不全黑（mipmap 不完整），必须设置 `MIN_FILTER` 为 `*_MIPMAP_*` 或提供完整 mip 链。
- **环绕模式**：`GL_REPEAT`、`GL_CLAMP_TO_EDGE`、`GL_MIRRORED_REPEAT`；ES 2.0 下 NPOT 纹理只能用 `CLAMP_TO_EDGE` 且不能带 mipmap，ES 3.0 起解除限制。
- **纹理坐标原点**：OpenGL 纹理原点在**左下角** `(0,0)`，图片文件（PNG / JPEG）通常原点在左上角 → 上传后画面上下颠倒，需要 `v = 1 - v` 或翻转像素数据。
- **纹理单元**：至少 8 个（ES 2.0 保证 8 个），`glActiveTexture(GL_TEXTURE0 + i)` 选择，sampler uniform 绑定单元号；多张纹理合批靠切换单元而不是反复绑同一单元。
- **格式**：内部格式（GPU 存储，如 `GL_RGBA8`、`GL_RGB565`、`GL_SRGB8_ALPHA8`）与外部格式（源数据，如 `GL_RGBA`、`GL_BGRA`）；iOS 相机 / CoreVideo 像素缓冲常用 `GL_BGRA` + `GL_UNSIGNED_INT_8_8_8_8_REV` 直接上传。`GL_UNSIGNED_SHORT_5_6_5` / `GL_UNSIGNED_SHORT_4_4_4_4` 省带宽。
- **压缩纹理**：iOS 常用 **PVRTC**（PowerVR 时代，4bpp）、**ETC2**（ES 3.0 标配）、**ASTC**（A8 起支持，画质/压缩率更好）；压缩纹理省内存与带宽，加载快，但不能运行时生成，需离线工具压。
- **sRGB**：纹理内容若是 sRGB 颜色，用 `GL_SRGB8_ALPHA8` 内部格式让硬件解码到线性空间；帧缓冲输出 sRGB 时注意 `GL_FRAMEBUFFER_SRGB`，否则光照计算颜色会偏。
- **各向异性过滤**：`GL_EXT_texture_filter_anisotropic`，斜视角地面 / 路面清晰度提升明显。
- **Mipmap**：缩小采样时用合适层级避免闪烁与摩尔纹，代价是约 1/3 额外显存；`glGenerateMipmap` 生成或离线生成。

### 6.2 纹理的其他形态

- **立方体贴图**（`GL_TEXTURE_CUBE_MAP`）：6 个面，天空盒 / 环境反射。
- **3D 纹理 / 2D 数组纹理**（ES 3.0+）：体积数据、UI 图集分层。
- **纹理附件（Render Target）**：把纹理挂到 FBO 上渲染，结果可直接作为下一 pass 的输入纹理（离屏渲染 / 后处理 / 相机预览）。

## 7. 帧缓冲（Framebuffer）与离屏渲染

帧缓冲不是内存，是一组附件的集合：颜色附件（`GL_COLOR_ATTACHMENT0..n`）、深度附件、模板附件。**默认帧缓冲**（0 号）对应窗口表面；**FBO** 是应用创建的离屏帧缓冲。

```c
// ES 3.0：离屏 FBO + 颜色纹理 + 深度 renderbuffer
glGenFramebuffers(1, &fbo);
glBindFramebuffer(GL_FRAMEBUFFER, fbo);

glGenTextures(1, &colorTex);
glBindTexture(GL_TEXTURE_2D, colorTex);
glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, colorTex, 0);

glGenRenderbuffers(1, &depthRbo);
glBindRenderbuffer(GL_RENDERBUFFER, depthRbo);
glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH_COMPONENT24, w, h);
glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, depthRbo);

if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
    // 附件格式不匹配 / 尺寸不一致 / 没挂附件
}
```

- **Renderbuffer vs Texture 附件**：纹理附件能被着色器采样（做后处理、UI 合成）；renderbuffer 不能被采样，但更适合深度 / 模板附件（省带宽、无需采样）。深度也可以挂纹理（阴影贴图、深度预 pass）。
- **MRT（Multiple Render Targets）**：ES 3.0+ 一次片元着色器输出多个颜色附件（`layout(location = 0) out vec4`…，`glDrawBuffers` 声明），延迟渲染 / G-Buffer 用。
- **MSAA**：默认帧缓冲开多重采样；离屏 FBO 要用 `glRenderbufferStorageMultisample` 建多重采样 renderbuffer，再 `glBlitFramebuffer` 解析（resolve）到普通纹理；iOS 另有 `EXT_multisampled_render_to_texture` 让纹理附件带 MSAA，省一次 resolve。
- **离屏渲染为什么贵**：切换 FBO 会打断当前渲染 pass；移动 GPU（尤其 Apple 的 **TBDR**，Tile-Based Deferred Rendering）把整个屏幕分块在片上 tile memory 渲染，FBO 切换 / `glReadPixels` / `discard` 不当会强制把 tile 写回系统内存再读回来，带宽与功耗飙升。所以「避免不必要的离屏渲染、合批、用 `glClear` 代替 `discard`、减少 FBO 切换」是移动端性能优化的核心。
- **`glReadPixels` 是同步点**：会等 GPU 画完并拷回 CPU，主线程上调用可能卡顿；截图 / 录像用 PBO 异步回读或双缓冲。
- **`glFinish` / `glFlush`**：`glFlush` 提交命令到驱动、不保证完成；`glFinish` 阻塞等 GPU 全部完成（性能杀手，调试才用）；`SwapBuffers` / `presentRenderbuffer` 隐含 flush。
- **双缓冲 / 三缓冲与 vsync**：默认帧缓冲绘制在后台缓冲，交换后上屏；避免撕裂靠同步上屏节奏——EGL 平台用 `eglSwapInterval`，iOS 上由 `CADisplayLink` 回调驱动渲染并在帧末 `presentRenderbuffer`，代价是最多约一帧延迟。

## 8. 状态与渲染顺序

每帧典型流程：

```c
glViewport(0, 0, backingWidth, backingHeight);
glEnable(GL_DEPTH_TEST);
glDepthFunc(GL_LESS);
glEnable(GL_CULL_FACE);
glCullFace(GL_BACK);
glFrontFace(GL_CCW);                     // 默认逆时针为正面
glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);

glUseProgram(program);
glUniformMatrix4fv(mvpLoc, 1, GL_FALSE, mvp);
glActiveTexture(GL_TEXTURE0);
glBindTexture(GL_TEXTURE_2D, tex);
glUniform1i(samplerLoc, 0);
glBindVertexArray(vao);
glDrawElements(GL_TRIANGLES, indexCount, GL_UNSIGNED_SHORT, 0);
```

**绘制顺序与半透明**：

1. 先画**不透明**物体（开深度测试、开深度写入，通常开背面剔除），尽量由近到远 → 利用 early-z 减少 overdraw。
2. 再画**半透明**物体（开 `GL_BLEND`、**关闭深度写入** `glDepthMask(GL_FALSE)`、仍开深度测试），按到相机距离**由远到近**排序，否则混合结果错乱。
3. 混合公式：普通 alpha `glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)`；**预乘 alpha**（Premultiplied Alpha，iOS 图层、视频、纹理常用）用 `glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA)`，避免边缘发黑/发白。
4. 画完恢复状态（深度写入、混合、剔除），防止状态泄漏到下一个 pass。

常见状态开关：

| 状态 | 作用 | 常见 API |
|---|---|---|
| 深度测试 | 遮挡关系 | `glEnable(GL_DEPTH_TEST)`、`glDepthFunc`、`glDepthMask` |
| 混合 | 半透明叠加 | `glEnable(GL_BLEND)`、`glBlendFunc` / `glBlendFuncSeparate` |
| 面剔除 | 去掉背面三角形 | `glEnable(GL_CULL_FACE)`、`glCullFace`、`glFrontFace` |
| 裁剪测试 / 模板测试 | 限定绘制区域 / 遮罩 | `GL_SCISSOR_TEST`、`GL_STENCIL_TEST` |
| 视口 | NDC 到像素的映射 | `glViewport` |
| 线框 / 填充 | 调试 | `glPolygonMode`（仅桌面，ES 无） |

## 9. iOS 集成实践（OpenGL ES）

### 9.1 上下文与绘制表面（EAGL，已弃用但存量项目常见）

```objc
// 1. 创建 ES 3 上下文（不支持则回退 ES 2）
EAGLContext *ctx = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES3];
if (!ctx) ctx = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
[EAGLContext setCurrentContext:ctx];

// 2. 配置 CAEAGLLayer
CAEAGLLayer *layer = (CAEAGLLayer *)self.view.layer;
layer.drawableProperties = @{
    kEAGLDrawablePropertyRetainedBacking: @NO,
    kEAGLDrawablePropertyColorFormat: kEAGLColorFormatRGBA8,
};

// 3. 创建默认帧缓冲的颜色 renderbuffer（尺寸由 layer 决定，Retina 自动 ×scale）
GLuint colorRB;
glGenRenderbuffers(1, &colorRB);
glBindRenderbuffer(GL_RENDERBUFFER, colorRB);
[ctx renderbufferStorage:GL_RENDERBUFFER fromDrawable:layer];

GLint backingWidth = 0, backingHeight = 0;
glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_WIDTH, &backingWidth);
glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_HEIGHT, &backingHeight);

glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, colorRB);
// 深度 renderbuffer 用 glRenderbufferStorage(..., GL_DEPTH_COMPONENT16/24, w, h) 单独建

// 4. 渲染后上屏
[ctx presentRenderbuffer:GL_RENDERBUFFER];
```

要点：

- **尺寸用 `backingWidth/Height`**（物理像素），不是 `bounds` 的点；Retina 下 `glViewport` 用错会只画左下角 1/4 或模糊。
- 绘制驱动用 `CADisplayLink`（回调里渲染一帧），或 `setNeedsDisplay` 按需刷新；不要把 GL 调用放主线程做重活。
- 渲染线程 / 后台线程：在后台线程 `[EAGLContext setCurrentContext:ctx]`，与主线程共享同一上下文是不行的（一个上下文同时只能在一个线程 current）；需要资源跨线程共享就创建 share group（`initWithAPI:sharegroup:`）。
- 进入后台 / 来电 / 锁屏：`applicationWillResignActive` 时停掉 display link、释放默认帧缓冲（layer 可能被系统回收），回来重建；上下文丢失（`EAGLContext` 失效）后需重建所有 GL 资源（纹理、缓冲、着色器）。
- **GLKit**（`GLKView`、`GLKTextureLoader`、`GLKMatrix4`）也随 OpenGL ES 一起在 iOS 12 弃用，老代码常见。
- 相机 / 视频帧上传：`CVPixelBufferRef`（BGRA 或 NV12）直接 `glTexImage2D` / `glTexSubImage2D`，或通过 `CVOpenGLESTextureCache` 零拷贝映射成纹理（CoreVideo 提供）；YUV 视频可用两/三张纹理在着色器里做 YUV→RGB（避免 CPU 转换）。
- **权限 / 审核**：OpenGL ES 无额外权限；别用私有 API；弃用 API 仍可过审，但新项目无理由不用 Metal。

### 9.2 OpenGL ES 2.0 与 3.0 的关键差别

| 能力 | ES 2.0 | ES 3.0 |
|---|---|---|
| VAO | 无（扩展 `OES_vertex_array_object`） | 核心 |
| GLSL | ES 1.00 | ES 3.00 |
| 纹理 NPOT | 受限（无 mipmap、CLAMP_TO_EDGE） | 完全支持 |
| 纹理格式 | 基础格式 + 扩展 | R8/RG8/RGB8/RGBA8、整数纹理、3D/数组纹理、阴影采样器 |
| MRT | 无 | 支持 |
| MSAA FBO | 扩展（`APPLE_framebuffer_multisample`） | 核心（renderbuffer + blit resolve） |
| 实例化 | 扩展 | 核心 |
| UBO / PBO | 无 | 支持 |
| 计算着色器 | 无 | ES 3.1+ |
| 浮点纹理 / 渲染 | 扩展（`OES_texture_half_float` 等） | 部分核心 + 扩展 |

### 9.3 性能优化清单（移动端）

- **减少 draw call**：合批（同材质合并 VBO）、实例化、纹理图集、UI 用一张大图 + 索引绘制；按材质 / 着色器 / 纹理排序状态，避免相邻 draw 反复切换。
- **避免状态冗余**：自己缓存当前 program / texture / blend / depth 状态，跳过无变化的 GL 调用；ES 2.0 每帧重绑 attrib 开销明显。
- **控制 overdraw**：不透明由近到远画、剔除不可见、UI 避免多层全屏叠加；半透明少叠。
- **减少 FBO 切换与回读**：合 pass、后处理链尽量在同一个 FBO 或 ping-pong 两纹理间做；避免每帧 `glReadPixels`。
- **纹理**：压缩纹理（ASTC/ETC2/PVRTC）、合适尺寸（不超屏幕所需）、mipmap 仅对会缩小的纹理开启、NPOT 尽量改 POT（老设备）。
- **顶点**：索引复用、精简属性（用 16bit 索引、归一化字节）、减少非必要的高精度（着色器里 `mediump` / `lowp` 能省带宽和功耗，但位置计算用 `highp`）。
- **同步与线程**：渲染在专用线程 / 串行队列，上传纹理与绘制解耦；避免每帧 `glFinish`。
- **上下文创建开销**：上下文首次创建、着色器首次编译会卡顿；启动时预热编译着色器（可在首帧前离屏画一次触发编译），运行期不频繁创建 / 销毁上下文。

## 10. OpenGL vs OpenGL ES vs Metal vs Vulkan

| 维度 | OpenGL | OpenGL ES | Metal | Vulkan |
|---|---|---|---|---|
| 定位 | 桌面跨平台 | 移动 / 嵌入式子集 | Apple 平台原生 | 跨平台新一代底层 API |
| 状态管理 | 全局状态机（隐式、易错） | 同左，更精简 | 对象化、显式 | 显式管线 / 命令缓冲，最繁琐 |
| 多线程 | 差（单上下文单线程） | 差 | 好（命令缓冲可多线程录制） | 很好 |
| 着色器语言 | GLSL | GLSL ES | MSL（C++14 子集） | SPIR-V |
| 驱动开销 | 高 | 高 | 低（直接映射 Apple GPU） | 低但应用责任大 |
| 平台 | 全平台（Apple 已弃用） | 移动（Apple 已弃用） | 仅 Apple | Android / Windows / Linux / 部分 Apple（MoltenVK 转译） |
| 学习曲线 | 入门友好，历史包袱多 | 最适合作图形入门 | 中等，Apple 文档完善 | 陡峭 |
| 现状 | 维护模式 | 维护模式，存量多 | iOS / macOS 唯一推荐 | 移动图形新项目趋势 |

**iOS 选型口径**：新项目直接用 Metal；需要兼容老引擎 / 跨端复用 OpenGL ES 代码时保留 OpenGL ES 渲染层，并用抽象层隔离（如引擎的 RHI），便于逐步迁移 Metal。

## 11. 常见踩坑清单

- **画面全黑**：着色器编译 / 链接失败没检查 log；没 `glUseProgram`；没设 uniform；VBO 没数据或 `glVertexAttribPointer` 在 VAO 外配置；没清屏；视口为 0；深度 / 剔除状态把面剔掉了。
- **只显示左下角 1/4 / 模糊**：`glViewport` 用了点（points）而不是像素（backing size）；Retina 下没乘 `contentScaleFactor`。
- **纹理上下颠倒**：OpenGL 纹理原点左下、图片原点左上 → 翻转 V 或翻转数据；`glReadPixels` 结果同样倒置。
- **纹理显示不全黑**：`MIN_FILTER` 设了 mipmap 相关但没生成 mipmap；NPOT 纹理在 ES 2.0 用了 REPEAT / mipmap；行对齐 `GL_UNPACK_ALIGNMENT` 不对（RGB 宽度不是 4 倍数）。
- **透明物体黑边 / 发灰**：预乘 alpha 与混合公式不匹配（预乘要用 `GL_ONE, GL_ONE_MINUS_SRC_ALPHA`）；纹理过滤在透明边缘采到未预乘颜色。
- **透明物体互相遮挡**：没关深度写入（`glDepthMask(GL_FALSE)`）或没按由远到近排序。
- **三角形消失**：顶点绕序反了被背面剔除（检查 `glFrontFace` / 投影矩阵是否翻转了 Y）；或者透视矩阵 near/far 写反、z 全在裁剪范围外。
- **远处闪烁（z-fighting）**：near/far 范围过大导致深度精度不足；调大 near、缩小 far、用 24bit 深度、反向 Z。
- **画面撕裂**：没开 vsync；或渲染与上屏不同步。
- **内存暴涨 / 泄漏**：`glDeleteTextures/Buffers/Framebuffers/Renderbuffers/Shader/Program` 漏调；`CVPixelBuffer` 纹理缓存没释放；上下文重建后旧资源没清。
- **卡顿**：每帧编译着色器、频繁创建 FBO / 纹理、主线程 `glReadPixels` / `glFinish`、draw call 太多、状态切换太碎、过度离屏渲染。
- **多线程崩溃 / 花屏**：在非当前上下文线程调 GL；同一上下文跨线程使用；两个线程同时写同一上下文。
- **背景回来黑屏**：后台释放了 drawable / renderbuffer，回前台没重建；上下文丢失后没重建资源。
- **颜色偏暗 / 偏亮**：sRGB 纹理当线性用、或线性数据写入 sRGB 帧缓冲没开 `GL_FRAMEBUFFER_SRGB`；光照在 gamma 空间算。

## 12. 面试高频问答

**Q1：OpenGL 是什么？和 GPU、驱动、Metal 是什么关系？**
OpenGL 是 Khronos 制定的跨平台图形 API 规范，不是具体库。GPU 厂商（Apple）按规范实现驱动；应用调 OpenGL 函数 → 驱动转成 GPU 指令。Metal 是 Apple 自研的底层图形 API，直接对应 Apple GPU 架构、驱动开销更低；OpenGL ES 是 OpenGL 面向移动的精简子集，在 iOS 上已弃用但存量代码仍多。

**Q2：讲一下 OpenGL 渲染管线。**
顶点数据（VBO + 属性指针）→ 顶点着色器（MVP、`gl_Position`）→ 图元装配 → 裁剪 / 透视除法（`/w` 到 NDC）/ 视口变换 → 光栅化（片元 + 插值）→ 片元着色器（纹理、光照、`discard`）→ 逐片元操作（模板 / 深度 / 混合）→ 帧缓冲。桌面还有几何 / 曲面细分着色器，ES 3.1+ 有计算着色器。

**Q3：VBO、VAO、EBO 分别是什么？**
VBO 是显存里的顶点数据缓冲；EBO 是索引缓冲，配合 `glDrawElements` 复用顶点；VAO 是「顶点属性配置 + 绑定的 VBO + EBO」的打包状态，一次绑定恢复所有顶点输入配置。ES 2.0 没有 VAO，靠每次绘制重设 `glVertexAttribPointer`；ES 3.0 / 桌面 Core 必须用 VAO。

**Q4：着色器怎么编译链接？出错怎么排查？**
`glCreateShader → glShaderSource → glCompileShader → glGetShaderiv(GL_COMPILE_STATUS)` 检查并用 `glGetShaderInfoLog` 打日志；`glCreateProgram → glAttachShader →（可选 glBindAttribLocation）→ glLinkProgram → glGetProgramiv(GL_LINK_STATUS)` + `glGetProgramInfoLog`；`glUseProgram` 使用；链接后 `glDeleteShader` 标记删除。线上可用离线校验工具 / 单元测试编译所有着色器变体，避免运行到某设备才黑屏。

**Q5：uniform、attribute、varying 有什么区别？**
attribute（ES 3.0 的 `in`）是逐顶点输入，来自 VBO；varying（ES 3.0 的 `out/in`）是顶点着色器输出到片元着色器的插值数据；uniform 是每次 draw 前设置的全局只读常量（矩阵、采样器、光照参数），所有顶点 / 片元共享。

**Q6：MVP 矩阵和坐标空间怎么变换？**
局部坐标 × Model → 世界坐标 × View → 相机空间 × Projection → 裁剪空间，再除以 `w` 得 NDC（OpenGL 为 `[-1,1]`），经视口变换到屏幕像素。矩阵列主序存储，`glUniformMatrix4fv` 的 transpose 传 `GL_FALSE`；法线用模型矩阵的逆转置矩阵变换。

**Q7：深度测试和面剔除怎么工作？半透明怎么处理？**
深度测试把片元深度与深度缓冲比较（默认 `GL_LESS`），通过则写颜色并更新深度；深度缓冲默认关闭，要 `glEnable(GL_DEPTH_TEST)`。面剔除按顶点绕序剔除背面（默认逆时针为正面、剔除背面），减少约一半片元。半透明：先画不透明，再开混合、关深度写入（`glDepthMask(GL_FALSE)`）、保留深度测试，按由远到近排序；预乘 alpha 用 `GL_ONE, GL_ONE_MINUS_SRC_ALPHA`。

**Q8：纹理相关：为什么画面上下颠倒？mipmap 是什么？**
OpenGL 纹理坐标原点在左下角，图片文件原点在左上角，所以直接上传会上下颠倒，翻转 V 或数据即可。Mipmap 是纹理的 1/2、1/4… 多级缩小版本，缩小采样时按距离选合适层级，避免摩尔纹与闪烁；可用 `glGenerateMipmap` 或离线生成，代价约 1/3 显存。

**Q9：FBO 是什么？离屏渲染为什么慢？**
FBO 是应用创建的离屏帧缓冲，颜色附件可挂纹理（供后续采样），深度 / 模板常挂 renderbuffer。离屏渲染慢在于切换 FBO 打断渲染 pass；移动 GPU（Apple 的 TBDR）在片上 tile memory 渲染，FBO 切换 / 回读 / 不合适的 `discard` 会强制把 tile 写回系统内存再读回，带宽与功耗显著增加。优化：合并 pass、减少 FBO 切换、用 `glClear`、避免每帧 `glReadPixels`。

**Q10：`glFlush`、`glFinish`、`SwapBuffers` 有什么区别？**
`glFlush` 把命令提交给驱动、不保证 GPU 执行完；`glFinish` 阻塞到 GPU 全部完成（性能杀手，只用于调试 / 精确计时）；`SwapBuffers` / `presentRenderbuffer` 提交并交换前后缓冲上屏，隐含 flush，配合 vsync 防止撕裂。

**Q11：OpenGL ES 2.0 和 3.0 的主要区别？**
ES 3.0 增加 VAO、GLSL ES 3.00（`in/out`、自定义片元输出、`texture()`）、完整 NPOT 纹理、更多纹理格式、MRT、实例化、MSAA FBO、UBO / PBO、整数纹理、3D / 数组纹理；ES 3.1 增加计算着色器。ES 2.0 只有基础可编程管线，很多能力靠扩展。

**Q12：iOS 上 OpenGL ES 怎么和界面结合？为什么弃用？**
传统方式是 `EAGLContext` + `CAEAGLLayer`（layerClass 设为 `CAEAGLLayer`）+ 默认帧缓冲的 color renderbuffer，渲染后 `presentRenderbuffer` 上屏，用 `CADisplayLink` 驱动。iOS 12 起 Apple 弃用 OpenGL ES 并主推 Metal：Metal 更贴近 Apple GPU（TBDR）、显式资源与多线程命令录制、驱动开销更低、支持新特性（如更灵活的渲染通道、GPU 家族特性）；OpenGL ES 是通用抽象层，难以充分利用 Apple GPU，且驱动维护成本高。

**Q13：怎么优化 OpenGL 渲染性能？**
减少 draw call（合批、实例化、纹理图集）；按状态 / 材质排序减少切换并缓存状态；控制 overdraw（不透明由近到远、剔除、减少全屏叠加）；减少 FBO 切换与回读；纹理压缩与合理尺寸；顶点精简与索引复用；着色器降精度、避免 `discard` 破坏 early-z；渲染放独立线程、避免 `glFinish` / 主线程 `glReadPixels`。

**Q14：OpenGL 上下文能多线程用吗？**
不能。一个上下文同一时刻只能在一个线程 current，且不是线程安全的。多线程方案：① 所有 GL 调用收敛到一个渲染线程；② 每线程独立上下文，通过 share group 共享纹理 / 缓冲等资源（共享对象在不同上下文可见，但同一对象不能同时被两个上下文改）；③ 用队列 / 命令缓冲把任务投递到渲染线程。

**Q15：怎么在 OpenGL 里显示视频帧 / 相机画面？**
`CVPixelBuffer` 作为纹理上传（BGRA 直接 `glTexImage2D`，或 YUV 拆成 Y / UV 纹理在片元着色器里转 RGB），iOS 可用 `CVOpenGLESTextureCache` 零拷贝映射；用 `glTexSubImage2D` 每帧更新纹理，再画一个全屏四边形采样输出。注意上下文线程、像素缓冲锁、纹理尺寸与 `GL_UNPACK_ALIGNMENT`，以及视频帧的时间戳与上屏同步。

## 13. 面试怎么讲（收尾）

- 先定位：**「OpenGL 是跨平台图形 API 规范，核心是把顶点 / 纹理 / 着色器经可编程管线渲染到帧缓冲；iOS 上用它的移动子集 OpenGL ES，现已由 Metal 取代。」**
- 一条主线：**VBO / VAO → 顶点着色器 → 光栅化 → 片元着色器 → 深度 / 混合 → 帧缓冲**，配一句坐标变换链（MVP → NDC → 视口）。
- 落到工程：**状态机要缓存、透明要排序、移动端避免离屏渲染与回读、上下文单线程、Retina 用物理像素**。
- 最后讲取舍：**新项目选 Metal；老项目保留 OpenGL ES 并用抽象层隔离，逐步迁移**。
