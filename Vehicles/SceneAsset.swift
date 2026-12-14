import SceneKit
import UIKit

// Static scene import. Node transforms are baked; PBR color factors are converted to our vertex format.
enum SceneAsset {
    static func load(_ basename: String) -> Mesh? {
        for ext in ["usdz", "scn"] {
            guard let url = Bundle.main.url(forResource: basename, withExtension: ext),
                let scene = try? SCNScene(url: url, options: [.convertToYUp: true])
            else { continue }
            let m = Mesh()
            scene.rootNode.enumerateChildNodes { node, _ in
                guard let g = node.geometry, let source = g.sources(for: .vertex).first,
                    source.usesFloatComponents, source.bytesPerComponent == 4, source.componentsPerVector >= 3
                else { return }
                let transform = node.simdWorldTransform
                let points: [V3] = source.data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> [V3] in
                    var result = [V3]()
                    for i in 0..<source.vectorCount {
                        let j = source.dataOffset + source.dataStride * i
                        guard j + 12 <= bytes.count else { break }
                        let x = bytes.loadUnaligned(fromByteOffset: j, as: Float.self)
                        let y = bytes.loadUnaligned(fromByteOffset: j + 4, as: Float.self)
                        let z = bytes.loadUnaligned(fromByteOffset: j + 8, as: Float.self)
                        result.append((transform * V4(x, y, z, 1)).xyz)
                    }
                    return result
                }
                for (i, e) in g.elements.enumerated() where e.primitiveType == .triangles {
                    let mat = g.materials.isEmpty ? nil : g.materials[i % g.materials.count]
                    var red: CGFloat = 0.46, green: CGFloat = 0.5, blue: CGFloat = 0.55
                    (mat?.diffuse.contents as? UIColor)?.getRed(&red, green: &green, blue: &blue, alpha: nil)
                    let color = (Int(red * 255) << 16) | (Int(green * 255) << 8) | Int(blue * 255)
                    let surface = Surface(
                        color, (mat?.roughness.contents as? NSNumber)?.floatValue ?? 0.44,
                        (mat?.metalness.contents as? NSNumber)?.floatValue ?? 0.13)
                    let width = e.bytesPerIndex
                    guard [1, 2, 4].contains(width) else { continue }
                    e.data.withUnsafeBytes { (data: UnsafeRawBufferPointer) in
                        func index(_ i: Int) -> Int {
                            if width == 4 {
                                return Int(data.loadUnaligned(fromByteOffset: i * 4, as: UInt32.self))
                            }
                            if width == 2 {
                                return Int(data.loadUnaligned(fromByteOffset: i * 2, as: UInt16.self))
                            }
                            return Int(data[i])
                        }
                        for j in 0..<min(e.primitiveCount, data.count / (3 * width)) {
                            let a = index(j * 3), b = index(j * 3 + 1), c = index(j * 3 + 2)
                            if max(a, b, c) >= points.count { continue }
                            let n = unit(cross(points[b] - points[a], points[c] - points[a]))
                            for k in [a, b, c] { m.v.append(surface.vertex(points[k], n)) }
                        }
                    }
                }
            }
            if !m.v.isEmpty { return m }
        }
        return nil
    }
}
