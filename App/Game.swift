import SceneKit
import SwiftUI

struct Spot {
    let x, z, r: Float
    let label: String
    let action: () -> Void
}

enum Phase { case menu, story, play, dead, choice, end }

final class Game: NSObject, ObservableObject {
    @Published var phase = Phase.menu
    @Published var card = ""
    @Published var goal = ""
    @Published var thought = ""
    @Published var prompt = ""
    @Published var health: Float = 100
    @Published var hunger: Float = 0
    @Published var humanity: Float = 100
    @Published var stamina: Float = 100
    @Published var flash = true
    @Published var redness: Double = 0
    @Published var canStrike = false
    var move = CGSize.zero
    var running = false
    var holding = false

    let view = SCNView()
    private let sound = Sound()
    private var world = World.yard()
    private let camera = SCNNode()
    private let torch = SCNNode()
    private var link: CADisplayLink?
    private var last = 0.0
    private var x: Float = 0, z: Float = 0, yaw: Float = 0, pitch: Float = 0
    private var level = 0
    private var spots: [Spot] = []
    private var current: Spot?
    private var cards: [String] = []
    private var after: (() -> Void)?
    private var walked: Float = 0
    private var clock: Float = 0
    private var thoughtLeft: Float = 0

    // враг
    private var enemy: SCNNode?
    private var path: [(Float, Float)] = []
    private var pathIndex = 0
    private var chase: Float = 0
    private var stun: Float = 0
    private var cooldown: Float = 0
    private var enemyHP = 3
    private var pills = 0
    private var shadow: SCNNode?

    override init() {
        super.init()
        let cam = SCNCamera(); cam.fieldOfView = 70; cam.zNear = 0.1; cam.zFar = 60
        cam.vignettingPower = 1.2; cam.vignettingIntensity = 0.9
        camera.camera = cam
        let l = SCNLight(); l.type = .spot; l.intensity = 900; l.spotInnerAngle = 18; l.spotOuterAngle = 55
        l.attenuationStartDistance = 2; l.attenuationEndDistance = 18; l.castsShadow = true
        l.color = UIColor(red: 1, green: 0.96, blue: 0.85, alpha: 1)
        torch.light = l
        camera.addChildNode(torch)
        view.antialiasingMode = .multisampling2X
        view.backgroundColor = .black
        view.rendersContinuously = true
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    // MARK: сюжет
    func newGame() {
        sound.start()
        humanity = 100; hunger = 0
        story(["Тамбов. Ноябрь. 02:14.",
               "Смена кончилась поздно. Последний автобус ушёл без тебя.",
               "Во дворе опять не горит половина фонарей. Дойти бы до подъезда."]) { self.load(1) }
    }

    private func story(_ lines: [String], then: @escaping () -> Void) {
        cards = lines; after = then; phase = .story
        card = cards.removeFirst()
        move = .zero; running = false; holding = false
    }

    func next() {
        if cards.isEmpty { after?() } else { card = cards.removeFirst() }
    }

    func retry() { load(level) }

    private func say(_ s: String, _ seconds: Float = 4) { thought = s; thoughtLeft = seconds }

    func load(_ n: Int) {
        level = n
        phase = .play
        health = 100; stamina = 100; redness = 0
        enemy = nil; shadow = nil; chase = 0; stun = 0; cooldown = 0; canStrike = false
        spots = []; current = nil; prompt = ""; thought = ""
        move = .zero; running = false; holding = false
        world = n == 2 ? World.flat() : World.yard()
        pitch = 0; yaw = 0
        switch n {
        case 1:
            x = 0; z = 25
            goal = "Дойди до своего подъезда"
            let s = World.figure(coat: UIColor(white: 0.02, alpha: 1), eyes: true, hair: true)
            s.position = SCNVector3(-5, 0, 4)
            world.scene.rootNode.addChildNode(s); shadow = s
            spots = [Spot(x: 0, z: -29, r: 2.5, label: "Открыть дверь") { [weak self] in self?.bite() }]
            say("Тихо. Слишком тихо для пятницы.")
        case 2:
            x = -2; z = 2; yaw = -0.6
            hunger = 45
            goal = "Приди в себя. Поешь"
            say("Голова... Это был сон? Конечно, сон.")
            var ate = false, looked = false
            spots = [
                Spot(x: 4.4, z: -2.4, r: 1.6, label: "Открыть холодильник") { [weak self] in
                    guard let self else { return }
                    ate = true; self.sound.thud(); self.hunger = min(100, self.hunger + 20); self.redness = 0.5
                    self.say("Пельмени на вкус как мыло с железом. Вырвало. Отравление. Просто отравление.", 6)
                    self.goal = "Посмотри в зеркало"
                },
                Spot(x: -4.5, z: -1, r: 1.6, label: "Посмотреть в зеркало") { [weak self] in
                    guard let self else { return }
                    looked = true; self.sound.shriek(); self.redness = 0.6
                    self.say("Левый глаз чёрный с красным. Лопнул сосуд. Это лопнул сосуд!", 6)
                },
                Spot(x: 0, z: 3.4, r: 1.5, label: "Выйти в аптеку") { [weak self] in
                    guard let self else { return }
                    if !(ate && looked) { self.say("Сначала холодильник и зеркало. Надо убедиться, что всё нормально."); return }
                    self.story(["Тебе нужны таблетки. Таблетки всё исправят.",
                                "Три упаковки лежат в аптечке, которую ты выронил во дворе.",
                                "Если станет невмоготу, стой и держи кнопку «Я ЧЕЛОВЕК».",
                                "Во дворе кто-то ходит. Он чует тебя. Фонарик выдаёт."]) { self.load(3) }
                }
            ]
        default:
            x = 0; z = -26; yaw = .pi
            hunger = 50; pills = 0; enemyHP = 3
            goal = "Найди таблетки: 0 из 3"
            let e = World.figure(coat: UIColor(red: 0.12, green: 0.02, blue: 0.03, alpha: 1), eyes: true)
            e.scale = SCNVector3(1.15, 1.15, 1.15)
            e.position = SCNVector3(0, 0, 18)
            world.scene.rootNode.addChildNode(e); enemy = e
            path = [(0, 20), (14, 12), (15, -12), (2, -8), (-14, -18), (-15, 16)]; pathIndex = 0
            for (i, p) in [(Float(-15), Float(8)), (15, -18), (10, 22)].enumerated() {
                let node = world.box(p.0, 0.25, p.1, 0.35, 0.25, 0.25, UIColor(red: 0.6, green: 1, blue: 0.9, alpha: 1), solid: false, glow: true)
                node.name = "pill\(i)"
                spots.append(Spot(x: p.0, z: p.1, r: 1.6, label: "Взять таблетки") { [weak self, weak node] in
                    guard let self, let node, node.parent != nil else { return }
                    node.removeFromParentNode()
                    self.pills += 1; self.hunger = max(0, self.hunger - 12)
                    self.goal = self.pills < 3 ? "Найди таблетки: \(self.pills) из 3" : "Вернись в подъезд"
                    self.say(["Горько. Но я их чувствую. Значит, человек.", "Не помогает. Почему не помогает?", "Хватит врать себе. Домой."][self.pills - 1])
                })
            }
            spots.append(Spot(x: 0, z: -29, r: 2.2, label: "Войти в подъезд") { [weak self] in
                guard let self else { return }
                if self.pills < 3 { self.say("Без таблеток нельзя."); return }
                self.phase = .choice
            })
        }
        world.scene.rootNode.addChildNode(camera)
        view.scene = world.scene
        view.pointOfView = camera
    }

    private func bite() {
        sound.shriek(); sound.thud()
        story(["— Ты тоже не спишь? — спрашивает девушка на ступеньках.",
               "Она улыбается. Потом ты видишь её глаза.",
               "Зубы входят в плечо. Тебе не дают даже закричать.",
               "...",
               "Ты просыпаешься дома. На плече ни одной царапины."]) { self.load(2) }
    }

    func choose(eat: Bool) {
        let human = !eat && humanity >= 60
        let text: [String]
        if eat { text = ["За дверью пахнет так, что темнеет в глазах.", "Ты больше не споришь с собой.", "КОНЦОВКА: ГОЛОД"] }
        else if human { text = ["Ты запираешься и глотаешь все таблетки разом.", "До утра ты повторяешь своё имя.", "КОНЦОВКА: ПОКА ЧЕЛОВЕК"] }
        else { text = ["Ты говоришь себе, что ты человек.", "В отражении подъездного окна кто-то улыбается. Это не ты.", "КОНЦОВКА: ПОЗДНО"] }
        story(text + ["Конец демо."]) { self.phase = .menu }
    }

    // MARK: действия
    func use() { current?.action() }

    func look(_ dx: CGFloat, _ dy: CGFloat) {
        yaw -= Float(dx) * 0.006
        pitch = max(-1, min(1, pitch - Float(dy) * 0.005))
    }

    func strike() {
        guard let e = enemy, cooldown <= 0 else { return }
        cooldown = 0.9; sound.thud(); redness = 0.5
        humanity = max(0, humanity - 12)
        let dx = e.position.x - x, dz = e.position.z - z
        if dx * dx + dz * dz < 7 {
            enemyHP -= 1; stun = 2.5; sound.shriek()
            if enemyHP <= 0 {
                e.removeFromParentNode(); enemy = nil; canStrike = false
                say("Что это выросло у меня из спины?.. Нет. Показалось.", 6)
            }
        }
    }

    private func blocked(_ px: Float, _ pz: Float, _ r: Float) -> Bool { world.walls.contains { $0.hits(px, pz, r) } }

    private func sees(_ ax: Float, _ az: Float) -> Bool {
        for i in 1..<20 {
            let t = Float(i) / 20
            if blocked(ax + (x - ax) * t, az + (z - az) * t, 0) { return false }
        }
        return true
    }

    // MARK: цикл
    @objc private func tick(_ l: CADisplayLink) {
        let dt = Float(min(0.05, last == 0 ? 0.016 : l.timestamp - last))
        last = l.timestamp
        guard phase == .play else { sound.danger = phase == .menu ? 0 : 0.2; return }
        clock += dt
        if cooldown > 0 { cooldown -= dt }
        if thoughtLeft > 0 { thoughtLeft -= dt; if thoughtLeft <= 0 { thought = "" } }

        // движение
        let mx = Float(move.width), my = Float(move.height)
        let moving = !holding && mx * mx + my * my > 0.02
        let sprint = running && stamina > 1 && moving
        stamina = max(0, min(100, stamina + (sprint ? -28 : 14) * dt))
        if moving {
            let speed: Float = sprint ? 4.6 : 2.5
            let vx = (cos(yaw) * mx + sin(yaw) * my) * speed * dt
            let vz = (-sin(yaw) * mx + cos(yaw) * my) * speed * dt
            if !blocked(x + vx, z, 0.35) { x += vx }
            if !blocked(x, z + vz, 0.35) { z += vz }
            walked += speed * dt
            if walked > 1.5 { walked = 0; sound.footstep() }
        }
        let bob = moving ? sin(clock * (sprint ? 13 : 8)) * 0.05 : 0
        let shake: Float = hunger > 80 ? Float.random(in: -0.012...0.012) : 0
        camera.position = SCNVector3(x, 1.65 + bob, z)
        camera.eulerAngles = SCNVector3(pitch + shake, yaw + shake, 0)
        torch.isHidden = !flash

        // силуэт в первой главе
        if let s = shadow {
            s.eulerAngles.y = atan2(x - s.position.x, z - s.position.z)
            let dx = s.position.x - x, dz = s.position.z - z
            if dx * dx + dz * dz < 64 {
                s.removeFromParentNode(); shadow = nil; sound.shriek()
                say("Кто здесь?.. Там только что стояла девушка.")
            }
        }

        var danger: Float = 0
        if let e = enemy { danger = enemyStep(e, dt) }

        // голод и отрицание
        if level == 3 {
            if holding {
                hunger = max(0, hunger - 9 * dt)
                humanity = min(100, humanity + 1.5 * dt)
                thought = "Я человек. Я человек. Я человек..."; thoughtLeft = 0.3
            } else {
                hunger = min(100, hunger + 1.1 * dt)
            }
            if hunger >= 100 {
                humanity = max(0, humanity - 3 * dt)
                if thoughtLeft <= 0 { say("Есть. Есть. ЕСТЬ.", 2) }
            }
            canStrike = enemy != nil && hunger >= 60
        }
        sound.danger = max(danger, hunger > 70 ? (hunger - 70) / 30 : 0)
        let pulse = hunger > 75 ? Double((sin(clock * 5) + 1) / 2) * 0.25 : 0
        redness = max(pulse, redness - Double(dt) * 0.6)

        current = spots.first { s in (x - s.x) * (x - s.x) + (z - s.z) * (z - s.z) < s.r * s.r }
        if current?.label == "Взять таблетки", !world.scene.rootNode.childNodes.contains(where: { n in
            (n.name?.hasPrefix("pill") ?? false) && abs(n.position.x - current!.x) < 0.1 && abs(n.position.z - current!.z) < 0.1
        }) { current = nil }
        prompt = current?.label ?? ""
    }

    private func enemyStep(_ e: SCNNode, _ dt: Float) -> Float {
        var ex = e.position.x, ez = e.position.z
        let dx = x - ex, dz = z - ez
        let dist = max(0.01, (dx * dx + dz * dz).squareRoot())
        if stun > 0 { stun -= dt; return 0.6 }
        let reach: Float = flash ? 14 : 6
        if dist < reach && sees(ex, ez) {
            if chase <= 0 { sound.shriek(); say("Он меня увидел!", 2) }
            chase = 4
        } else { chase -= dt }
        var tx = path[pathIndex].0, tz = path[pathIndex].1
        if chase > 0 { tx = x; tz = z }
        else if abs(tx - ex) < 1 && abs(tz - ez) < 1 { pathIndex = (pathIndex + 1) % path.count }
        let len = max(0.01, ((tx - ex) * (tx - ex) + (tz - ez) * (tz - ez)).squareRoot())
        let speed: Float = chase > 0 ? 3.1 : 1.4
        let vx = (tx - ex) / len * speed * dt, vz = (tz - ez) / len * speed * dt
        var moved = false
        if !blocked(ex + vx, ez, 0.35) { ex += vx; moved = abs(vx) > speed * dt * 0.2 }
        if !blocked(ex, ez + vz, 0.35) { ez += vz; moved = moved || abs(vz) > speed * dt * 0.2 }
        if !moved {
            // застрял: обходим препятствие боком
            let sx = -vz * 1.5, sz = vx * 1.5
            if !blocked(ex + sx, ez + sz, 0.35) { ex += sx; ez += sz }
            else if !blocked(ex - sx, ez - sz, 0.35) { ex -= sx; ez -= sz }
            if chase <= 0 { pathIndex = (pathIndex + 1) % path.count }
        }
        e.position = SCNVector3(ex, abs(sin(clock * speed * 3)) * 0.06, ez)
        e.eulerAngles.y = atan2(tx - ex, tz - ez)
        if dist < 1.2 && cooldown <= 0 {
            cooldown = 1.4; health -= 34; redness = 0.8; sound.thud(); sound.shriek()
            if health <= 0 { phase = .dead }
        }
        return chase > 0 ? max(0.5, 1 - dist / 14) : max(0, 0.5 - dist / 30)
    }
}
