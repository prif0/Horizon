import SceneKit
import SwiftUI

/// A small studio-lit weather sculpture. No downloaded textures or models.
struct SkyScene: UIViewRepresentable {
    let sky: Sky
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    final class Coordinator { var last = "" }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 30
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: SCNView, context: Context) {
        let key = "\(sky.code)-\(sky.daylight)-\(reduceMotion)"
        if context.coordinator.last != key {
            context.coordinator.last = key
            view.scene = sculpture()
        }
        view.scene?.isPaused = phase != .active || reduceMotion
        view.isPlaying = phase == .active && !reduceMotion
    }
    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        view.isPlaying = false
        view.scene = nil
    }
    func sculpture() -> SCNScene {
        let scene = SCNScene()
        let root = scene.rootNode
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 4.05
        camera.position = SCNVector3(0, 0, 14)
        root.addChildNode(camera)
        func light(_ type: SCNLight.LightType, _ intensity: CGFloat, _ xyz: SCNVector3, _ color: UIColor) {
            let node = SCNNode()
            let source = SCNLight()
            source.type = type
            source.intensity = intensity
            source.color = color
            node.light = source
            node.position = xyz
            root.addChildNode(node)
        }
        light(.ambient, 440, SCNVector3Zero, UIColor(red: 0.76, green: 0.81, blue: 1, alpha: 1))
        light(.omni, 920, SCNVector3(-4, 6, 5), UIColor(white: 1, alpha: 1))
        light(.omni, 520, SCNVector3(4, 1, -3), .systemOrange)
        func piece(_ parent: SCNNode, _ geometry: SCNGeometry, _ color: UIColor,
                   _ x: Float, _ y: Float, _ z: Float) -> SCNNode {
            let material = SCNMaterial()
            material.lightingModel = .blinn
            material.diffuse.contents = color
            material.specular.contents = UIColor(white: 0.32, alpha: 1)
            material.shininess = 0.38
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.position = SCNVector3(x, y, z)
            parent.addChildNode(node)
            return node
        }
        let sun = SCNNode()
        root.addChildNode(sun)
        if sky.code <= 2 {
            sun.position = sky.code == 2 ? SCNVector3(1.15, 1.13, -1) : SCNVector3Zero
            let warm = UIColor(red: 1, green: 0.62, blue: 0.035, alpha: 1)
            let orb = piece(sun, SCNSphere(radius: 1.92), sky.daylight ? warm : .white, 0, 0, 0)
            orb.geometry?.firstMaterial?.emission.contents = sky.daylight ? UIColor(red: 0.36, green: 0.09, blue: 0, alpha: 1) : UIColor(white: 0.13, alpha: 1)
            if sky.daylight {
                for i in 0..<12 {
                    let a = Float(i) * .pi / 6
                    let ray = piece(sun, SCNCapsule(capRadius: 0.22, height: 1.06), warm, -sin(a)*2.72, cos(a)*2.72, 0)
                    ray.eulerAngles.z = a
                }
                if !reduceMotion {
                    sun.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 2 * CGFloat.pi, duration: 58)))
                }
            } else {
                for (x,y,r) in [(-0.8,0.7,0.38),(0.5,-0.4,0.49),(-0.65,-0.8,0.22),(0.3,1.2,0.21)] {
                    let pit = piece(sun, SCNSphere(radius: CGFloat(r)), .lightGray, Float(x), Float(y), Float(sqrt(3.69-x*x-y*y)))
                    pit.scale.z = 0.22
                }
                for i in 0..<14 {
                    let angle = Float(i)*2.4
                    _ = piece(root, SCNSphere(radius: i.isMultiple(of: 2) ? 0.08 : 0.04), .white, 3*cos(angle), 3*sin(angle), -2)
                }
            }
            if sky.code == 2 { sun.scale = SCNVector3(0.72,0.72,0.72) }
        }
        if sky.code >= 2 {
            let cloud = SCNNode()
            root.addChildNode(cloud)
            cloud.position = SCNVector3(0, sky.code == 2 ? -1 : 0.55, 1)
            let tone: UIColor = sky.code >= 95 ? UIColor(red: 0.38, green: 0.41, blue: 0.53, alpha: 1) : .white
            for (x,y,z,r) in [(-1.8,-0.2,0.0,1.10),(-0.6,0.43,-0.1,1.52),(0.98,0.2,0.1,1.32),(1.99,-0.4,0.3,0.91),(-0.62,-0.55,0.53,1.02),(0.67,-0.51,0.6,1.0)] {
                _ = piece(cloud, SCNSphere(radius: CGFloat(r)), tone, Float(x), Float(y), Float(z))
            }
            if !reduceMotion {
                let sway = SCNAction.moveBy(x: 0.22, y: 0.13, z: 0, duration: 2.8)
                sway.timingMode = .easeInEaseOut
                cloud.runAction(.repeatForever(.sequence([sway,sway.reversed()])))
            }
            if sky.code == 45 || sky.code == 48 {
                for i in 0..<3 {
                    let bar = piece(root, SCNCapsule(capRadius: 0.13, height: CGFloat(5-i)), .white, 0, -1.4-Float(i)*0.5, 1)
                    bar.eulerAngles.z = .pi/2
                }
            } else if sky.code >= 51 {
                let snow = Sky.symbol(sky.code) == "cloud.snow.fill"
                for i in 0..<9 {
                    let x = Float(i%5)-2
                    let y = -1.33 - Float(i/5)*1.05
                    let drop = piece(root, SCNCapsule(capRadius: snow ? 0.15 : 0.09, height: snow ? 0.31 : 0.74),
                                     snow ? .white : .systemBlue, x, y, 0)
                    drop.eulerAngles.z = -0.28
                    if !reduceMotion {
                        let t = snow ? 2.1 : 0.8
                        let fall = SCNAction.moveBy(x: -0.65, y: -2.5, z: 0, duration: t)
                        fall.timingMode = .easeIn
                        let cycle = SCNAction.sequence([.move(to: SCNVector3(x,-0.6,0), duration: 0),
                            .fadeIn(duration: 0.06), .group([fall,.sequence([.wait(duration: t*0.7),.fadeOut(duration: t*0.3)])])])
                        drop.runAction(.sequence([.wait(duration: Double(i)*0.12),.repeatForever(cycle)]))
                    }
                }
            }
        }
        return scene
    }
}
