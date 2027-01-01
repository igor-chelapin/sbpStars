import SceneKit
import UIKit

struct Box2 {
    let x0, x1, z0, z1: Float
    func hits(_ x: Float, _ z: Float, _ r: Float) -> Bool { x > x0 - r && x < x1 + r && z > z0 - r && z < z1 + r }
}

enum Tex {
    static func noise(_ base: UIColor, lines: Bool = false) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256)).image { c in
            base.setFill(); c.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            for _ in 0..<1800 {
                UIColor(white: .random(in: 0...1), alpha: 0.07).setFill()
                c.fill(CGRect(x: .random(in: 0...255), y: .random(in: 0...255), width: .random(in: 1...6), height: .random(in: 1...6)))
            }
            if lines {
                UIColor(white: 0, alpha: 0.35).setFill()
                for y in stride(from: 0, to: 256, by: 32) {
                    c.fill(CGRect(x: 0, y: y, width: 256, height: 2))
                    for x in stride(from: (y / 32 % 2) * 32, to: 256, by: 64) { c.fill(CGRect(x: x, y: y, width: 2, height: 32)) }
                }
            }
        }
    }
}

final class World {
    let scene = SCNScene()
    var walls: [Box2] = []

    init(fog: CGFloat, ambient: CGFloat) {
        scene.background.contents = UIColor(red: 0.015, green: 0.015, blue: 0.03, alpha: 1)
        scene.fogColor = UIColor(red: 0.015, green: 0.015, blue: 0.03, alpha: 1)
        scene.fogStartDistance = 3
        scene.fogEndDistance = fog
        let a = SCNLight(); a.type = .ambient; a.intensity = ambient; a.color = UIColor(red: 0.5, green: 0.6, blue: 0.9, alpha: 1)
        let n = SCNNode(); n.light = a; scene.rootNode.addChildNode(n)
    }

    func material(_ img: Any, repeatX: Float = 1, repeatY: Float = 1, glow: Bool = false) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = img
        m.diffuse.wrapS = .repeat; m.diffuse.wrapT = .repeat
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(repeatX, repeatY, 1)
        m.lightingModel = .lambert
        if glow { m.emission.contents = img }
        return m
    }

    @discardableResult
    func box(_ x: Float, _ y: Float, _ z: Float, _ w: Float, _ h: Float, _ d: Float, _ img: Any, solid: Bool = true, glow: Bool = false) -> SCNNode {
        let g = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(d), chamferRadius: 0)
        g.materials = [material(img, repeatX: max(1, max(w, d) / 3), repeatY: max(1, h / 3), glow: glow)]
        let n = SCNNode(geometry: g)
        n.position = SCNVector3(x, y, z)
        scene.rootNode.addChildNode(n)
        if solid { walls.append(Box2(x0: x - w / 2, x1: x + w / 2, z0: z - d / 2, z1: z + d / 2)) }
        return n
    }

    func lamp(_ x: Float, _ z: Float) {
        box(x, 2, z, 0.15, 4, 0.15, UIColor.darkGray)
        box(x, 4.1, z, 0.4, 0.15, 0.4, UIColor(red: 1, green: 0.75, blue: 0.35, alpha: 1), solid: false, glow: true)
        let l = SCNLight(); l.type = .omni; l.intensity = 380
        l.color = UIColor(red: 1, green: 0.65, blue: 0.3, alpha: 1)
        l.attenuationStartDistance = 1; l.attenuationEndDistance = 12
        let n = SCNNode(); n.light = l; n.position = SCNVector3(x, 3.8, z)
        scene.rootNode.addChildNode(n)
        n.runAction(.repeatForever(.sequence([
            .wait(duration: 2.5, withRange: 4),
            .run { $0.light?.intensity = 30 }, .wait(duration: 0.08),
            .run { $0.light?.intensity = 380 }, .wait(duration: 0.1),
            .run { $0.light?.intensity = 60 }, .wait(duration: 0.15),
            .run { $0.light?.intensity = 380 }
        ])))
    }

    static func figure(coat: UIColor, eyes: Bool, hair: Bool = false) -> SCNNode {
        let root = SCNNode()
        func part(_ g: SCNGeometry, _ c: UIColor, _ p: SCNVector3, glow: Bool = false) {
            let m = SCNMaterial(); m.diffuse.contents = c; m.lightingModel = glow ? .constant : .lambert
            g.materials = [m]
            let n = SCNNode(geometry: g); n.position = p; root.addChildNode(n)
        }
        part(SCNCapsule(capRadius: 0.27, height: 1.05), coat, SCNVector3(0, 1.05, 0))
        part(SCNCapsule(capRadius: 0.1, height: 0.8), .black, SCNVector3(-0.13, 0.4, 0))
        part(SCNCapsule(capRadius: 0.1, height: 0.8), .black, SCNVector3(0.13, 0.4, 0))
        part(SCNCapsule(capRadius: 0.07, height: 0.85), coat, SCNVector3(-0.34, 1.05, 0))
        part(SCNCapsule(capRadius: 0.07, height: 0.85), coat, SCNVector3(0.34, 1.05, 0))
        part(SCNSphere(radius: 0.18), UIColor(red: 0.75, green: 0.68, blue: 0.66, alpha: 1), SCNVector3(0, 1.72, 0))
        if hair { part(SCNCapsule(capRadius: 0.19, height: 0.6), UIColor(white: 0.04, alpha: 1), SCNVector3(0, 1.64, -0.07)) }
        if eyes {
            part(SCNSphere(radius: 0.028), .red, SCNVector3(-0.065, 1.75, 0.165), glow: true)
            part(SCNSphere(radius: 0.028), .red, SCNVector3(0.065, 1.75, 0.165), glow: true)
        }
        return root
    }

    /// Двор между хрущёвками
    static func yard() -> World {
        let w = World(fog: 24, ambient: 130)
        let asphalt = Tex.noise(UIColor(white: 0.11, alpha: 1))
        let brick = Tex.noise(UIColor(red: 0.22, green: 0.13, blue: 0.11, alpha: 1), lines: true)
        let panel = Tex.noise(UIColor(white: 0.24, alpha: 1), lines: true)
        let rust = Tex.noise(UIColor(red: 0.2, green: 0.11, blue: 0.06, alpha: 1))
        w.box(0, -0.5, 0, 44, 1, 64, asphalt, solid: false)
        w.box(-21, 5, 0, 2, 10, 64, panel)
        w.box(21, 5, 0, 2, 10, 64, brick)
        w.box(0, 5, -31, 44, 10, 2, brick)
        w.box(0, 5, 31, 44, 10, 2, panel)
        for z in stride(from: Float(-24), through: 24, by: 6) {
            for y: Float in [2.5, 5.5, 8] {
                for x: Float in [-19.95, 19.95] {
                    let lit = Int.random(in: 0...9) == 0
                    w.box(x, y, z, 0.05, 1.3, 1.6, lit ? UIColor(red: 0.9, green: 0.7, blue: 0.3, alpha: 1) : UIColor(white: 0.03, alpha: 1), solid: false, glow: lit)
                }
            }
        }
        // гаражи и помойка
        for (x, z) in [(Float(-9), Float(10)), (-9, 6), (8, -4), (12, -4), (-6, -14), (7, 15)] { w.box(x, 1.3, z, 3.6, 2.6, 2.6, rust) }
        w.box(2, 0.7, 3, 1.8, 1.4, 1.2, UIColor(red: 0.05, green: 0.15, blue: 0.08, alpha: 1))
        w.box(-13, 0.6, -6, 3, 1.2, 0.3, UIColor(red: 0.35, green: 0.05, blue: 0.05, alpha: 1))
        // дверь подъезда
        w.box(0, 1.3, -29.9, 1.6, 2.6, 0.15, rust, solid: false)
        w.box(0, 2.9, -29.8, 0.5, 0.2, 0.2, UIColor(red: 0.6, green: 1, blue: 0.7, alpha: 1), solid: false, glow: true)
        for (x, z) in [(Float(-3), Float(18)), (4, 2), (-3, -12), (2, -27)] { w.lamp(x, z) }
        return w
    }

    static func flat() -> World {
        let w = World(fog: 18, ambient: 260)
        let floor = Tex.noise(UIColor(red: 0.18, green: 0.12, blue: 0.08, alpha: 1), lines: true)
        let paper = Tex.noise(UIColor(red: 0.24, green: 0.22, blue: 0.17, alpha: 1))
        w.box(0, -0.5, 0, 10, 1, 8, floor, solid: false)
        w.box(0, 3.25, 0, 10, 0.5, 8, paper, solid: false)
        w.box(-5.2, 1.5, 0, 0.4, 3, 8, paper); w.box(5.2, 1.5, 0, 0.4, 3, 8, paper)
        w.box(0, 1.5, -4.2, 10, 3, 0.4, paper); w.box(0, 1.5, 4.2, 10, 3, 0.4, paper)
        w.box(4.4, 1, -3.3, 1, 2, 1, UIColor(white: 0.7, alpha: 1))                       // холодильник
        w.box(-4.9, 1.6, -1, 0.08, 1.4, 0.9, UIColor(red: 0.25, green: 0.3, blue: 0.35, alpha: 1), solid: false) // зеркало
        w.box(-3.5, 0.3, 2.8, 2.6, 0.6, 1.4, UIColor(red: 0.2, green: 0.05, blue: 0.08, alpha: 1)) // диван
        w.box(1.5, 0.4, 0, 1.4, 0.8, 0.9, UIColor.brown)                                  // стол
        w.box(0, 1.2, 3.95, 1.2, 2.4, 0.1, UIColor(red: 0.15, green: 0.08, blue: 0.04, alpha: 1), solid: false) // дверь
        w.lamp(-4.4, -3.4)
        return w
    }
}
