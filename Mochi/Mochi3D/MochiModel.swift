import Foundation
import SceneKit
import UIKit

/// Mochi's sizes, copied from the web app's SPEC (sparkParts.ts). Units: 1 is about body height.
enum Spec {
    static let bodyY0: Float = 0.13
    static let bodyYc: Float = 0.54
    static let bodyA: Float = 0.6
    static let bodyC: Float = 0.47
    static let bodyBt: Float = 0.56
    static let bodyBb: Float = 0.41
    static let bodyNh: Float = 3.0
    static let bodyMt: Float = 2.35
    static let bodyMb: Float = 3.2
    static let bodyTaper: Float = 0.07
    static let footX: Float = 0.26
    static let ankleY: Float = 0.15
    static let armX: Float = 0.565
    static let armY: Float = 0.5
    static let armZ: Float = 0.03
    static let eyeX: Float = 0.2
    static let eyeY: Float = 0.6
    static let mouthY: Float = 0.415
    static let headY: Float = 0.76
    static let stemY: Float = bodyYc + bodyBt - 0.008
    static let bodyTop: Float = bodyYc + bodyBt

    /// How much the Bulge morph swells the body at height y.
    static func bulgeAt(_ y: Float) -> Float {
        let yn = (y - bodyYc) / (y >= bodyYc ? bodyBt : bodyBb)
        let q = (yn + 0.25) / 0.6
        return 0.15 * exp(-(q * q))
    }

    /// Front surface of the body at (x, y), y measured from the ground at rest.
    static func bodySurfaceZ(_ x: Float, _ y: Float) -> Float {
        let top = y >= bodyYc
        let yn = (y - bodyYc) / (top ? bodyBt : bodyBb)
        let m = top ? bodyMt : bodyMb
        let rho = pow(max(0, 1 - pow(abs(yn), m)), 1 / m)
        let k = 1 - bodyTaper * yn
        let w = bodyA * k * rho
        if w <= 1e-6 || abs(x) >= w { return 0 }
        return bodyC * k * rho * pow(1 - pow(abs(x / w), bodyNh), 1 / bodyNh)
    }
}

enum Palette {
    static let orange = UIColor(red: 0xD9 / 255, green: 0x77 / 255, blue: 0x57 / 255, alpha: 1)
    static let deep = UIColor(red: 0xB9 / 255, green: 0x59 / 255, blue: 0x3A / 255, alpha: 1)
    static let bone = UIColor(red: 0xF3 / 255, green: 0xE9 / 255, blue: 0xDC / 255, alpha: 1)
    static let hot = UIColor(red: 0xFF / 255, green: 0xA4 / 255, blue: 0x5E / 255, alpha: 1)
    static let ink = UIColor(red: 0x1A / 255, green: 0x1A / 255, blue: 0x1A / 255, alpha: 1)
    static let ember = UIColor(red: 0xB5 / 255, green: 0x52 / 255, blue: 0x2C / 255, alpha: 1)
}

/// The meshes exported from the web app by tools/export-mochi.mjs.
struct MochiMeshes: @unchecked Sendable {
    struct Mesh {
        var sources: [SCNGeometrySource]
        var element: SCNGeometryElement
        var morphs: [SCNGeometry]
    }
    struct Node {
        var name: String
        var parent: String?
        var position: SCNVector3
        var orientation: SCNQuaternion
        var scale: SCNVector3
        var visible: Bool
        var mesh: Mesh?
    }
    var nodes: [Node]
    var heart: Mesh

    /// Parsed once and shared by every Mochi on screen.
    static let shared: MochiMeshes = {
        guard let url = Bundle.main.url(forResource: "mochi", withExtension: "bin"),
              let data = try? Data(contentsOf: url, options: .alwaysMapped),
              let meshes = try? MochiMeshes(data: data)
        else { fatalError("mochi.bin is missing from the app bundle") }
        return meshes
    }()

    private struct Header: Decodable {
        struct Geo: Decodable {
            struct Morph: Decodable { var position: Int; var normal: Int }
            var vertexCount: Int
            var indexCount: Int
            var position: Int
            var normal: Int
            var color: Int?
            var index: Int
            var morphs: [Morph]
        }
        struct N: Decodable {
            var name: String
            var parent: String?
            var position: [Float]
            var quaternion: [Float]
            var scale: [Float]
            var visible: Bool
            var geometry: Geo?
        }
        var nodes: [N]
        var heart: Geo
    }

    init(data: Data) throws {
        let headerLen = Int(data.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.littleEndian)
        let header = try JSONDecoder().decode(Header.self, from: data.subdata(in: 4 ..< 4 + headerLen))
        var base = 4 + headerLen
        base += (4 - base % 4) % 4
        let blob = data.subdata(in: base ..< data.count)

        func vec(_ offset: Int, _ count: Int, _ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource {
            SCNGeometrySource(data: blob.subdata(in: offset ..< offset + count * 12), semantic: semantic, vectorCount: count,
                              usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        }
        func mesh(_ g: Header.Geo) -> Mesh {
            var sources = [vec(g.position, g.vertexCount, .vertex), vec(g.normal, g.vertexCount, .normal)]
            if let c = g.color { sources.append(vec(c, g.vertexCount, .color)) }
            let element = SCNGeometryElement(data: blob.subdata(in: g.index ..< g.index + g.indexCount * 4), primitiveType: .triangles,
                                             primitiveCount: g.indexCount / 3, bytesPerIndex: 4)
            let morphs = g.morphs.map { m in
                SCNGeometry(sources: [vec(m.position, g.vertexCount, .vertex), vec(m.normal, g.vertexCount, .normal)], elements: [element])
            }
            return Mesh(sources: sources, element: element, morphs: morphs)
        }
        nodes = header.nodes.map { n in
            Node(name: n.name, parent: n.parent,
                 position: SCNVector3(n.position[0], n.position[1], n.position[2]),
                 orientation: SCNQuaternion(n.quaternion[0], n.quaternion[1], n.quaternion[2], n.quaternion[3]),
                 scale: SCNVector3(n.scale[0], n.scale[1], n.scale[2]),
                 visible: n.visible, mesh: n.geometry.map(mesh))
        }
        heart = mesh(header.heart)
    }
}

/// One Mochi's node tree, the same shape as the web app's SparkParts.
final class MochiParts: @unchecked Sendable {
    let root: SCNNode
    let body, footL, footR, armL, armR, eyeL, eyeR, mouth, sweat, stemA, stemB, flair, star, petals: SCNNode
    let glow: SCNMaterial
    let heart: SCNGeometry

    init(quality: MochiQuality) {
        let meshes = MochiMeshes.shared
        let materials = MochiMaterials(quality: quality)
        var byName: [String: SCNNode] = [:]
        var root: SCNNode?
        for n in meshes.nodes {
            let node = SCNNode()
            node.name = n.name
            node.position = n.position
            node.orientation = n.orientation
            node.scale = n.scale
            node.isHidden = !n.visible
            if let m = n.mesh {
                let g = SCNGeometry(sources: m.sources, elements: [m.element])
                g.materials = [materials.material(for: n.name)]
                node.geometry = g
                if !m.morphs.isEmpty {
                    let morpher = SCNMorpher()
                    morpher.targets = m.morphs
                    morpher.calculationMode = .normalized
                    node.morpher = morpher
                }
                let shadows = ["Body", "FootL", "FootR", "ArmL", "ArmR", "StemA", "StemB"].contains(n.name)
                node.castsShadow = shadows
            }
            byName[n.name] = node
            if let p = n.parent { byName[p]?.addChildNode(node) } else { root = node }
        }
        func get(_ s: String) -> SCNNode { byName[s]! }
        self.root = root!
        body = get("Body"); footL = get("FootL"); footR = get("FootR"); armL = get("ArmL"); armR = get("ArmR")
        eyeL = get("EyeL"); eyeR = get("EyeR"); mouth = get("Mouth"); sweat = get("Sweat")
        stemA = get("StemA"); stemB = get("StemB"); flair = get("Flair"); star = get("Star"); petals = get("StarPetals")
        glow = materials.glow
        heart = SCNGeometry(sources: meshes.heart.sources, elements: [meshes.heart.element])
        // the star should not be hit by the scene lights, only glow
        for n in [eyeL, eyeR, mouth, sweat, star, petals] { n.castsShadow = false }
    }
}

enum MochiQuality { case full, small }
