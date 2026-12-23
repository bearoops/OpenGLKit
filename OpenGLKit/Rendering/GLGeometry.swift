//
//  GLGeometry.swift
//  OpenGLKit
//
//  示例用的程序化几何体：彩色立方体（pos3 + color3）、纯位置立方体（pos3）、
//  XY 平面四边形（pos3）与 UV 球（pos3 + normal3）。
//

#if os(iOS)
import Foundation
import simd

enum GLGeometry {

    struct CubeFace {
        let normal: SIMD3<Float>
        let right: SIMD3<Float>
        let up: SIMD3<Float>
        let color: SIMD3<Float>
    }

    /// 六个面：right × up = normal，保证从外侧看是逆时针（CCW）正面
    static let cubeFaces: [CubeFace] = [
        CubeFace(normal: [0, 0, 1],  right: [1, 0, 0],  up: [0, 1, 0],  color: [0.95, 0.42, 0.35]), // +Z 前
        CubeFace(normal: [0, 0, -1], right: [-1, 0, 0], up: [0, 1, 0],  color: [0.35, 0.72, 0.95]), // -Z 后
        CubeFace(normal: [1, 0, 0],  right: [0, 0, -1], up: [0, 1, 0],  color: [0.96, 0.76, 0.36]), // +X 右
        CubeFace(normal: [-1, 0, 0], right: [0, 0, 1],  up: [0, 1, 0],  color: [0.44, 0.84, 0.56]), // -X 左
        CubeFace(normal: [0, 1, 0],  right: [1, 0, 0],  up: [0, 0, -1], color: [0.72, 0.55, 0.95]), // +Y 上
        CubeFace(normal: [0, -1, 0], right: [1, 0, 0],  up: [0, 0, 1],  color: [0.95, 0.55, 0.74])  // -Y 下
    ]

    /// 彩色立方体：每个面 4 个独立顶点（不同颜色），共 24 顶点 / 36 索引
    /// 顶点布局：position(3) + color(3)，stride = 24 字节
    static func coloredCube(size: Float) -> (vertices: [Float], indices: [UInt16]) {
        var vertices: [Float] = []
        var indices: [UInt16] = []
        vertices.reserveCapacity(cubeFaces.count * 4 * 6)
        indices.reserveCapacity(36)

        for (faceIndex, face) in cubeFaces.enumerated() {
            let base = UInt16(faceIndex * 4)
            let corners: [SIMD3<Float>] = [
                (face.normal - face.right - face.up) * size,
                (face.normal + face.right - face.up) * size,
                (face.normal + face.right + face.up) * size,
                (face.normal - face.right + face.up) * size
            ]
            for corner in corners {
                vertices.append(contentsOf: [
                    corner.x, corner.y, corner.z,
                    face.color.x, face.color.y, face.color.z
                ])
            }
            indices.append(contentsOf: [base, base + 1, base + 2, base + 2, base + 3, base])
        }
        return (vertices, indices)
    }

    /// 纯位置立方体：24 顶点 / 36 索引，顶点布局 position(3)，stride = 12 字节
    static func cubePositions(size: Float) -> (vertices: [Float], indices: [UInt16]) {
        var vertices: [Float] = []
        var indices: [UInt16] = []
        vertices.reserveCapacity(cubeFaces.count * 4 * 3)
        indices.reserveCapacity(36)

        for (faceIndex, face) in cubeFaces.enumerated() {
            let base = UInt16(faceIndex * 4)
            let corners: [SIMD3<Float>] = [
                (face.normal - face.right - face.up) * size,
                (face.normal + face.right - face.up) * size,
                (face.normal + face.right + face.up) * size,
                (face.normal - face.right + face.up) * size
            ]
            for corner in corners {
                vertices.append(contentsOf: [corner.x, corner.y, corner.z])
            }
            indices.append(contentsOf: [base, base + 1, base + 2, base + 2, base + 3, base])
        }
        return (vertices, indices)
    }

    /// XY 平面上的四边形，朝 +Z，逆时针正面；顶点布局 position(3)
    static func quad(size: Float) -> (vertices: [Float], indices: [UInt16]) {
        let s = size
        let vertices: [Float] = [
            -s, -s, 0,
             s, -s, 0,
             s,  s, 0,
            -s,  s, 0
        ]
        let indices: [UInt16] = [0, 1, 2, 2, 3, 0]
        return (vertices, indices)
    }

    /// UV 球：顶点布局 position(3) + normal(3)，stride = 24 字节
    static func sphere(radius: Float, rings: Int, sectors: Int) -> (vertices: [Float], indices: [UInt16]) {
        var vertices: [Float] = []
        var indices: [UInt16] = []
        vertices.reserveCapacity((rings + 1) * (sectors + 1) * 6)
        indices.reserveCapacity(rings * sectors * 6)

        for ring in 0...rings {
            let phi = Float.pi * Float(ring) / Float(rings)
            let y = cos(phi)
            let r = sin(phi)
            for sector in 0...sectors {
                let theta = 2 * Float.pi * Float(sector) / Float(sectors)
                let x = r * cos(theta)
                let z = r * sin(theta)
                vertices.append(contentsOf: [
                    x * radius, y * radius, z * radius,
                    x, y, z
                ])
            }
        }

        let stride = sectors + 1
        for ring in 0..<rings {
            for sector in 0..<sectors {
                let a = UInt16(ring * stride + sector)
                let b = UInt16((ring + 1) * stride + sector)
                let c = a + 1
                let d = b + 1
                indices.append(contentsOf: [a, c, b, c, d, b])
            }
        }
        return (vertices, indices)
    }
}
#endif
