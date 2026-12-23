//
//  ContentView.swift
//  OpenGLKit
//
//  示例目录：按主题分组展示所有 OpenGL ES 常用示例。
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("OpenGL ES 3.0 常用示例")
                            .font(.headline)
                        Text("EAGL + CADisplayLink 驱动的可运行示例，点击查看渲染效果、关键知识点与常用 API。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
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
                Text(example.title)
                    .font(.headline)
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
