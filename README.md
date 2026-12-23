# OpenGLKit

一个面向 iOS 客户端 / 图形渲染方向的**双后端渲染示例集**：9 个经典 OpenGL ES 3.0 示例，每个都配有一一对应的 Metal 实现，共用同一份几何数据与矩阵数学，可在 App 内一键切换后端并逐项对照两套 API 的写法。

## 特性

- **9 个常用渲染示例**，覆盖从最小管线到实例化 / 后处理的完整链路
- **同一效果、两套实现**：OpenGL ES 3.0（GLSL ES 3.00 + EAGL）与 Metal（MSL + MTKView）严格对照
- **实时切换**：详情页用分段控件切换后端，画布即时重绘，下方给出逐项 API 代码对照
- **整体对比页**：10 个维度横向对比 OpenGL ES 与 Metal
- **配套文档**：概念速查、MSL 解说、工程实现说明一应俱全

## 示例列表

| 分类 | 示例 | 核心知识点 |
|---|---|---|
| 基础管线 | Hello Triangle | 着色器编译链接、VBO/VAO、`glDrawArrays` / `drawPrimitives` |
| 基础管线 | 顶点颜色与插值 | 交错 VBO、EBO 索引、`varying` / `[[stage_in]]` 插值 |
| 基础管线 | 纹理贴图 | 纹理上传、mipmap、UV 翻转、采样器 |
| 几何与光照 | 3D 立方体：MVP 与深度测试 | 透视投影、深度测试、背面剔除、EBO |
| 几何与光照 | Phong 光照 | 世界空间法线、法线矩阵、Blinn-Phong |
| 混合与后处理 | 混合与半透明 | Alpha 混合、关闭深度写入、由远到近排序 |
| 混合与后处理 | 离屏渲染与后处理 | FBO / 多 pass、渲染到纹理、灰度与暗角 |
| 批量与粒子 | 实例化绘制 | divisor / `[[instance_id]]`、一次 Draw Call 绘制 256 个立方体 |
| 批量与粒子 | 点精灵粒子 | `gl_PointSize` / `[[point_size]]`、加色混合 |

## 运行

- 环境：Xcode 26.2+，iOS 26.2+（OpenGL ES 自 iOS 12 起弃用但仍可运行，Metal 需支持 Metal 的设备 / 模拟器）
- 打开 `OpenGLKit.xcodeproj`，选择 `OpenGLKit` scheme，在 iOS 模拟器或真机运行
- 首页点选示例 → 详情页用顶部分段控件切换 **OpenGL ES / Metal**，右下角按钮可暂停/继续动画
- 首页顶部「OpenGL ES vs Metal 整体对比」可查看 10 维度对照表

> macOS 目标也可编译；OpenGL / Metal 画布在 macOS 上显示占位说明，示例面向 iOS 运行。

## 目录结构

```text
OpenGLKit/
├── README.md                     # 本文
├── LICENSE                       # MIT
├── docs/                         # 技术文档
│   ├── OPENGL-PRIMER.md          # OpenGL 常识速查（概念 / 管线 / 面试问答）
│   ├── METAL-PRIMER.md           # Metal 常识速查（设备 / 命令 / TBDR / 面试问答）
│   ├── MSL-PRIMER.md             # Metal Shading Language 解说 + 与 GLSL 对照
│   └── TECHNICAL-DOC.md          # 双后端工程实现说明（架构 / 逐示例对照 / 踩坑）
├── OpenGLKitApp.swift            # App 入口
├── ContentView.swift             # 示例目录 + 整体对比入口
├── Rendering/                    # OpenGL 侧基础设施（GLCanvasView / GLShaderProgram / GLMesh / GLTexture / GLGeometry / GLMath）
├── Metal/                        # Metal 侧基础设施与 9 个 Metal*Renderer
├── Examples/                     # 9 个 OpenGL 渲染器 + GLExample 目录元数据
└── Views/                        # 示例详情页（后端切换 + API 对照）与对比总览页
```

## 文档索引

| 文档 | 适合场景 |
|---|---|
| [docs/OPENGL-PRIMER.md](docs/OPENGL-PRIMER.md) | 建立 OpenGL 概念框架、复习管线与面试高频问答 |
| [docs/METAL-PRIMER.md](docs/METAL-PRIMER.md) | 建立 Metal 概念框架、理解命令模型与 TBDR 优化 |
| [docs/MSL-PRIMER.md](docs/MSL-PRIMER.md) | 学习 MSL 语法、地址空间、`[[...]]` 属性及与 GLSL ES 3.00 的逐项对照 |
| [docs/TECHNICAL-DOC.md](docs/TECHNICAL-DOC.md) | 阅读本项目源码：架构、9 个示例双后端实现细节与踩坑记录 |

## 命令行构建（可选）

本机沙箱命令行构建需绕开 `swift-plugin-server` 的 `sandbox-exec` 限制（Xcode 内直接运行无需此参数）：

```bash
xcodebuild -project OpenGLKit.xcodeproj -scheme OpenGLKit \
  -sdk iphonesimulator -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/openglkit-dd \
  CODE_SIGNING_ALLOWED=NO \
  OTHER_SWIFT_FLAGS="-Xfrontend -disable-sandbox" build
```

打开 Metal API Validation 校验管线与资源绑定：

```bash
SIMCTL_CHILD_MTL_DEBUG_LAYER=1 xcrun simctl launch <device> com.bear.tools.OpenGLKit
```

## License

MIT，见 [LICENSE](LICENSE)。
