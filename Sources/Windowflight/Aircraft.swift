import SceneKit
import SwiftUI

struct AircraftSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("The Alpine jet").font(.system(size: 27, design: .serif))
                    Text("The full aircraft. Drag to look around.").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(16)
            AircraftView()
                .accessibilityLabel("Interactive model of the Wayline jet")
        }
        .frame(width: 735, height: 485)
    }
}

private struct AircraftView: NSViewRepresentable {
    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = AircraftScene.make()
        view.allowsCameraControl = true
        view.antialiasingMode = .multisampling4X
        view.backgroundColor = NSColor(red: 0.078, green: 0.106, blue: 0.145, alpha: 1)
        view.preferredFramesPerSecond = 30
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {}
}

private enum AircraftScene {
    static let shell = material(NSColor(red: 0.83, green: 0.89, blue: 0.91, alpha: 1), metal: 0.16)
    static let red = material(NSColor(red: 0.52, green: 0.096, blue: 0.14, alpha: 1), metal: 0.28)
    static let steel = material(NSColor(white: 0.57, alpha: 1), metal: 0.68)
    static let glass = material(NSColor(red: 0.06, green: 0.15, blue: 0.20, alpha: 1), metal: 0.35)

    static func make() -> SCNScene {
        let scene = SCNScene()
        let jet = SCNNode()
        scene.rootNode.addChildNode(jet)
        let body: [(Float, Float)] = [
            (-5.65, 0.045), (-5.48, 0.22), (-5.15, 0.47), (-4.68, 0.65), (-4.14, 0.73),
            (-3.48, 0.77), (2.60, 0.77), (3.22, 0.72), (3.95, 0.55), (4.63, 0.35), (5.49, 0.09)
        ]
        jet.addChildNode(revolve(body, skin: shell))
        for side: Float in [-1, 1] {
            jet.addChildNode(foil([
                .init(side * 0.49, -0.18, -1.88), .init(side * 5.74, 0.22, 1.20),
                .init(side * 5.58, 0.22, 1.74), .init(side * 1.02, -0.22, 1.06)
            ], thickness: 0.17, skin: shell))
            jet.addChildNode(foil([
                .init(side * 5.60, 0.22, 1.23), .init(side * 5.96, 0.71, 1.55),
                .init(side * 5.88, 0.70, 1.85), .init(side * 5.61, 0.22, 1.74)
            ], thickness: 0.07, skin: red))
            jet.addChildNode(foil([
                .init(side * 0.25, 0.13, 3.24), .init(side * 2.33, 0.43, 4.93),
                .init(side * 2.23, 0.42, 5.13), .init(side * 0.41, 0.14, 4.64)
            ], thickness: 0.12, skin: shell))
            addEngine(to: jet, side: side)
            for i in 0..<25 {
                let window = SCNBox(width: 0.035, height: 0.092, length: 0.118, chamferRadius: 0.035)
                window.firstMaterial = glass
                let node = SCNNode(geometry: window)
                node.position = .init(side * 0.738, 0.225, -3.43 + Float(i) * 0.234)
                jet.addChildNode(node)
            }
            let windshield = SCNBox(width: 0.23, height: 0.123, length: 0.48, chamferRadius: 0.04)
            windshield.firstMaterial = glass
            let window = SCNNode(geometry: windshield)
            window.position = .init(side * 0.38, 0.526, -4.82)
            window.eulerAngles = .init(0.35, side * 0.48, side * 0.40)
            jet.addChildNode(window)
        }
        jet.addChildNode(foil([
            .init(0, 0.47, 2.46), .init(0, 2.53, 4.32),
            .init(0, 2.56, 4.95), .init(0, 0.19, 5.12)
        ], thickness: 0.15, skin: red))

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 36
        camera.camera?.wantsHDR = true
        camera.position = .init(12, 7.3, -11)
        camera.look(at: .init(0, 0, 0))
        scene.rootNode.addChildNode(camera)
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 1_250
        key.light?.color = NSColor(red: 1, green: 0.91, blue: 0.82, alpha: 1)
        key.position = .init(2, 7, -5)
        key.look(at: .init(0, 0, 0))
        scene.rootNode.addChildNode(key)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 520
        ambient.light?.color = NSColor(red: 0.67, green: 0.78, blue: 1, alpha: 1)
        scene.rootNode.addChildNode(ambient)
        return scene
    }

    private static func addEngine(to jet: SCNNode, side: Float) {
        let engine = SCNNode()
        engine.position = .init(side * 2.18, -0.74, -0.32)
        jet.addChildNode(engine)
        let cowling: [(Float, Float)] = [
            (-0.65, 0.42), (-0.72, 0.46), (-0.65, 0.54), (-0.41, 0.57),
            (0.47, 0.46), (0.73, 0.32), (0.65, 0.30), (-0.26, 0.39), (-0.65, 0.42)
        ]
        engine.addChildNode(revolve(cowling, skin: shell))
        let fan = SCNCylinder(radius: 0.40, height: 0.052)
        fan.firstMaterial = glass
        let disk = SCNNode(geometry: fan)
        disk.eulerAngles.x = .pi / 2
        disk.position.z = -0.38
        engine.addChildNode(disk)
        for i in 0..<18 {
            let blade = SCNBox(width: 0.027, height: 0.22, length: 0.022, chamferRadius: 0.007)
            blade.firstMaterial = steel
            let mount = SCNNode()
            mount.eulerAngles.z = CGFloat(i) * (2 * .pi / 18)
            let node = SCNNode(geometry: blade)
            node.position = .init(0, 0.252, -0.417)
            node.eulerAngles.z = 0.26
            mount.addChildNode(node)
            engine.addChildNode(mount)
        }
        let spinner = SCNSphere(radius: 0.116)
        spinner.firstMaterial = steel
        let hub = SCNNode(geometry: spinner)
        hub.position.z = -0.43
        engine.addChildNode(hub)
    }

    private static func revolve(_ profile: [(Float, Float)], skin: SCNMaterial) -> SCNNode {
        let count = 48
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indices: [Int32] = []
        for (index, point) in profile.enumerated() {
            let previous = profile[max(0, index - 1)]
            let next = profile[min(profile.count - 1, index + 1)]
            let path = SIMD2(next.0 - previous.0, next.1 - previous.1)
            let length = max(0.001, simd_length(path))
            for i in 0..<count {
                let angle = Float(i) * 2 * .pi / Float(count)
                vertices.append(.init(cos(angle) * point.1, sin(angle) * point.1, point.0))
                normals.append(.init(cos(angle) * path.x / length, sin(angle) * path.x / length, -path.y / length))
                if index < profile.count - 1 {
                    let a = Int32(index * count + i)
                    let b = Int32(index * count + (i + 1) % count)
                    indices += [a, b, b + Int32(count), a, b + Int32(count), a + Int32(count)]
                }
            }
        }
        return mesh(vertices, normals: normals, indices: indices, skin: skin)
    }

    private static func foil(_ outline: [SCNVector3], thickness: Float, skin: SCNMaterial) -> SCNNode {
        let vertical = abs(outline[0].x - outline[1].x) < 0.01
        let axis = vertical ? SIMD3<Float>(thickness / 2, 0, 0) : SIMD3<Float>(0, thickness / 2, 0)
        let points = [-axis, axis].flatMap { delta in
            outline.map { SIMD3<Float>(Float($0.x), Float($0.y), Float($0.z)) + delta }
        }
        let faces = [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indices: [Int32] = []
        for face in faces {
            let corners = face.map { points[$0] }
            let normal = simd_normalize(simd_cross(corners[1] - corners[0], corners[2] - corners[0]))
            let base = Int32(vertices.count)
            vertices += corners.map { .init($0.x, $0.y, $0.z) }
            normals += Array(repeating: .init(normal.x, normal.y, normal.z), count: 4)
            indices += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
        return mesh(vertices, normals: normals, indices: indices, skin: skin)
    }

    private static func mesh(_ vertices: [SCNVector3], normals: [SCNVector3],
                             indices: [Int32], skin: SCNMaterial) -> SCNNode {
        let geometry = SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals)],
                                   elements: [.init(indices: indices, primitiveType: .triangles)])
        geometry.firstMaterial = skin
        return SCNNode(geometry: geometry)
    }

    private static func material(_ color: NSColor, metal: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.metalness.contents = metal
        material.roughness.contents = 0.36
        material.isDoubleSided = true
        return material
    }
}
