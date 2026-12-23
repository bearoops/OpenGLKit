//
//  ExampleDetailView.swift
//  OpenGLKit
//
//  示例详情：上方为实时渲染画布，下方为简介、关键知识点与常用 API。
//

import SwiftUI

struct ExampleDetailView: View {
    let example: GLExample
    @State private var isPaused = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                canvas

                Text(example.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                infoCard(title: "关键知识点", systemImage: "lightbulb.fill", tint: example.tint) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(example.keyPoints.enumerated()), id: \.offset) { index, point in
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(index + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(example.tint)
                                    .frame(width: 18, height: 18)
                                    .background(example.tint.opacity(0.16), in: Circle())
                                Text(point)
                                    .font(.footnote)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }

                infoCard(title: "常用 API", systemImage: "chevron.left.forwardslash.chevron.right", tint: .gray) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(example.apis, id: \.self) { api in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("▸")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(api)
                                    .font(.system(.footnote, design: .monospaced))
                                    .foregroundStyle(.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle(example.title)
        .modifier(InlineNavigationTitleModifier())
    }

    private var canvas: some View {
        GLExampleCanvas(example: example, isPaused: $isPaused)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(alignment: .topLeading) {
                Text("OpenGL ES 3.0")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.45), in: Capsule())
                    .padding(10)
            }
            .overlay(alignment: .bottomTrailing) {
                Button {
                    isPaused.toggle()
                } label: {
                    Image(systemName: isPaused ? "play.fill" : "pause.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(.black.opacity(0.45), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPaused ? "继续" : "暂停")
                .padding(10)
            }
    }

    private func infoCard<Content: View>(
        title: String,
        systemImage: String,
        tint: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            Color.gray.opacity(0.09),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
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
        ExampleDetailView(example: GLExampleCatalog.examples[0])
    }
}
