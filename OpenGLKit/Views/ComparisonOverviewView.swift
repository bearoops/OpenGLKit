//
//  ComparisonOverviewView.swift
//  OpenGLKit
//
//  OpenGL ES 与 Metal 的整体对照：定位、状态管理、着色器、资源、多线程与性能。
//

import SwiftUI

struct ComparisonOverviewView: View {
    private struct Row: Identifiable {
        let id: String
        let dimension: String
        let opengl: String
        let metal: String
    }

    private let rows: [Row] = [
        Row(id: "api", dimension: "定位",
            opengl: "Khronos 跨平台图形 API 规范，由驱动实现，iOS 上为 OpenGL ES 子集",
            metal: "Apple 自研底层图形 API，直接对应 Apple GPU 架构（TBDR）"),
        Row(id: "status", dimension: "状态管理",
            opengl: "全局状态机，glEnable / glBind* 隐式修改，易出现状态泄漏",
            metal: "显式对象：pipeline state、depth state、command encoder，状态可预创建与复用"),
        Row(id: "setup", dimension: "上下文与表面",
            opengl: "EAGLContext + CAEAGLLayer + 默认帧缓冲（renderbuffer）",
            metal: "MTLDevice + MTLCommandQueue + MTKView（drawable + depth texture）"),
        Row(id: "shader", dimension: "着色器语言",
            opengl: "GLSL ES 3.00，运行时 glCompileShader / glLinkProgram",
            metal: "MSL（C++14 子集），可运行时编译或预编译为 .metallib"),
        Row(id: "resource", dimension: "资源对象",
            opengl: "GLuint 名称引用，glGen* / glDelete* 手动管理",
            metal: "MTLBuffer / MTLTexture / MTLSamplerState 等 Objective-C 对象（ARC）"),
        Row(id: "submit", dimension: "命令提交",
            opengl: "即时模式，调用即进入驱动，presentRenderbuffer 上屏",
            metal: "显式 MTLCommandBuffer 编码 → commit → present，可批量与调度"),
        Row(id: "thread", dimension: "多线程",
            opengl: "上下文同一时刻只能在一个线程 current，共享资源需 sharegroup",
            metal: "多个线程可并行编码各自的 command buffer，再提交到同一队列"),
        Row(id: "origin", dimension: "坐标与纹理原点",
            opengl: "NDC 深度 [-1,1]；纹理原点左下角，图片需翻转 V",
            metal: "NDC 深度 [0,1]；纹理原点左上角，与图片一致"),
        Row(id: "debug", dimension: "调试工具",
            opengl: "Xcode GPU Frame Capture（老旧 OpenGL ES 调试器）",
            metal: "Xcode Metal Debugger / GPU Frame Capture / 性能计数器完整支持"),
        Row(id: "present", dimension: "现状",
            opengl: "iOS 12 起弃用，存量项目与跨端引擎常见",
            metal: "Apple 平台唯一推荐的现代图形 API")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("OpenGL ES 3.0 vs Metal")
                        .font(.title3.weight(.semibold))
                    Text("同一套 9 个渲染示例，点击任意示例可在详情页切换 OpenGL ES / Metal 后端并查看逐项 API 对照。两者矩阵数学与顶点数据完全共用，差异集中在 API 组织方式与状态管理。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(row.dimension)
                            .font(.subheadline.weight(.semibold))
                        HStack(alignment: .top, spacing: 8) {
                            cell(title: "OpenGL ES", text: row.opengl, tint: .orange)
                            cell(title: "Metal", text: row.metal, tint: .blue)
                        }
                    }
                    .padding(12)
                    .background(Color.gray.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(16)
        }
        .navigationTitle("双后端对比")
        .modifier(InlineNavigationTitleModifier())
    }

    private func cell(title: String, text: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct InlineNavigationTitleModifier: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.navigationBarTitleDisplayMode(.inline)
        #else
        content
        #endif
    }
}

#Preview {
    NavigationStack {
        ComparisonOverviewView()
    }
}
