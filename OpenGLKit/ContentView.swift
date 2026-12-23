//
//  ContentView.swift
//  OpenGLKit
//
//  示例目录：按主题分组展示所有 OpenGL ES / Metal 双后端示例。
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("OpenGL ES 3.0 / Metal 常用示例")
                            .font(.headline)
                        Text("9 个渲染示例，每个都提供 OpenGL ES 与 Metal 两套实现，可在详情页一键切换并查看逐项 API 对照。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)

                    NavigationLink {
                        ComparisonOverviewView()
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("OpenGL ES vs Metal 整体对比")
                                    .font(.subheadline.weight(.semibold))
                                Text("定位、状态管理、资源、多线程、坐标原点等 10 个维度")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "arrow.left.arrow.right")
                                .foregroundStyle(.blue)
                        }
                    }
                }

                ForEach(GLExampleCatalog.categories, id: \.self) { category in
                    Section(category) {
                        ForEach(GLExampleCatalog.examples(in: category)) { example in
                            NavigationLink(value: example) {
                                ExampleRow(example: example)
                            }
                        }
                    }
                }
            }
            .modifier(PlatformListStyle())
            .navigationTitle("OpenGLKit")
            .navigationDestination(for: GLExample.self) { example in
                ExampleDetailView(example: example)
            }
        }
    }
}

private struct PlatformListStyle: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.listStyle(.insetGrouped)
        #else
        content.listStyle(.inset)
        #endif
    }
}

private struct ExampleRow: View {
    let example: GLExample

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: example.symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(
                    example.tint.gradient,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(example.title)
                        .font(.headline)
                    Text("双后端")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.blue)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.blue.opacity(0.12), in: Capsule())
                }
                Text(example.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(example.tags.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    ContentView()
}
