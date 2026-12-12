import SpriteKit
import SwiftUI
import UIKit

enum BurstKind { case gather, scatter, hearts }
struct BurstView: View {
    let point: CGPoint
    let kind: BurstKind
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40)) { tick in
            Canvas { context, size in
                let t = min(1, max(0, tick.date.timeIntervalSince(start) / (kind == .hearts ? 2.4 : 0.82)))
                guard t < 1 else { return }
                let colors: [Color] = [.white, .mint, .yellow, .cyan, .pink, .orange]
                for i in 0..<80 {
                    let k = Double(i)
                    let a = k * 2.4
                    let r = (kind == .gather ? pow(1 - t, 2) : 1 - pow(1 - t, 2)) * (40 + Double(i % 15) * 7)
                    let x = size.width * point.x + r * cos(a + t)
                    let y = size.height * point.y + r * sin(a + t) - (kind == .hearts ? t * 70 : 0)
                    let s = (2 + Double(i % 4)) * sin(.pi * t)
                    if kind == .hearts {
                        if i % 3 == 0 {
                            context.opacity = sin(.pi * t)
                            context.draw(
                                Text("♥").font(.system(size: 19)).foregroundColor(i % 2 == 0 ? .pink : .red),
                                at: CGPoint(x: x, y: y))
                        }
                    } else {
                        context.fill(
                            Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)), with: .color(colors[i % 6]))
                    }
                }
            }
        }
    }
    @State private var start = Date()
}

private enum Pose { case sit, read, write, walk, sleep, yawn, stretch, happy, held, party }
final class OrangeScene: SKScene {
    private let bodyNode = SKNode(), head = SKNode(), tail = SKNode()
    private let left = SKNode(), right = SKNode(), eyes = SKNode(), lids = SKNode()
    private let book = SKNode(), pencil = SKNode(), mouth = SKNode()
    private var pose = Pose.sit, nextPoseTime = 0.0, since = 0.0, time = 0.0
    private let orange = 0xFFAA47, cream = 0xFFF1CD, stripe = 0xD96D21, brown = 0x5E351C
    var writing = false, studying = false
    init(petSize: CGSize = CGSize(width: 200, height: 210)) {
        super.init(size: petSize)
        scaleMode = .aspectFit
        backgroundColor = .clear
        build()
    }
    required init?(coder: NSCoder) { fatalError() }
    @discardableResult private func oval(
        _ parent: SKNode, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ fill: Int, _ border: Double = 0
    ) -> SKShapeNode {
        let node = SKShapeNode(ellipseOf: CGSize(width: w, height: h))
        node.fillColor = UIColor(rgb: fill)
        node.strokeColor = UIColor(rgb: brown)
        node.lineWidth = border
        node.position = CGPoint(x: x, y: y)
        parent.addChild(node)
        return node
    }
    private func line(
        _ parent: SKNode, _ a: CGPoint, _ b: CGPoint, _ through: CGPoint, _ color: Int, _ width: Double
    ) {
        let path = CGMutablePath()
        path.move(to: a)
        path.addQuadCurve(to: b, control: through)
        let node = SKShapeNode(path: path)
        node.lineCap = .round
        node.strokeColor = UIColor(rgb: color)
        node.lineWidth = width
        parent.addChild(node)
    }
    private func ear(_ direction: Double, _ inner: Bool) {
        let path = CGMutablePath()
        let d = direction
        let inset = inner ? 7.0 : 0.0
        path.move(to: CGPoint(x: d * (13 + inset), y: 28))
        path.addQuadCurve(
            to: CGPoint(x: d * (45 - inset), y: 55 - inset), control: CGPoint(x: d * 39, y: 66 - inset))
        path.addQuadCurve(to: CGPoint(x: d * (50 - inset), y: 15), control: CGPoint(x: d * (53 - inset), y: 41))
        path.closeSubpath()
        let node = SKShapeNode(path: path)
        node.fillColor = UIColor(rgb: inner ? 0xFFAC9A : orange)
        node.lineWidth = inner ? 0 : 2.6
        node.strokeColor = UIColor(rgb: brown)
        head.addChild(node)
    }
    private func build() {
        oval(self, 100, 20, 133, 19, 0x442617).alpha = 0.18
        addChild(bodyNode)
        bodyNode.addChild(tail)
        tail.position = CGPoint(x: 28, y: 5)
        let a = CGPoint.zero
        let b = CGPoint(x: 38, y: 47)
        let c = CGPoint(x: 69, y: 2)
        line(tail, a, b, c, brown, 22)
        line(tail, a, b, c, orange, 17)
        oval(tail, 42, 17, 17, 8, stripe).zRotation = -0.7
        oval(tail, 45, 30, 17, 8, stripe)
        oval(tail, 38, 47, 17, 17, cream)
        oval(bodyNode, 0, 34, 82, 80, orange, 2.5)
        oval(bodyNode, 0, 29, 54, 59, cream)
        for d in [-1.0, 1.0] {
            oval(bodyNode, d * 28, 4, 32, 20, cream, 2.3)
            ear(d, false)
            ear(d, true)
        }
        bodyNode.addChild(head)
        oval(head, 0, 0, 113, 89, orange, 2.6)
        oval(head, 0, -18, 90, 50, cream)
        for d in [-1.0, 1.0] {
            oval(head, 16 * d, 33, 8, 17, stripe).zRotation = -d * 0.36
            oval(head, d * 35, -12, 19, 10, 0xFFAE88).alpha = 0.87
            oval(eyes, d * 22, 1, 16, 21, brown)
            oval(eyes, d * 22 - 2, 6, 6, 7, 0xFFFFFF)
            oval(eyes, d * 22 + 2, -4, 3, 3, 0xE6AC55)
            line(lids, CGPoint(x: d * 14, y: 0), CGPoint(x: d * 30, y: 1), CGPoint(x: d * 22, y: 10), brown, 3)
            for i in 0...1 {
                let y = -6.0 - Double(i) * 9
                line(
                    head, CGPoint(x: d * 45, y: y), CGPoint(x: d * 61, y: y + 3 - Double(i) * 6),
                    CGPoint(x: d * 55, y: y), brown, 1.6)
            }
            line(head, CGPoint(x: 0, y: -12), CGPoint(x: d * 9, y: -13), CGPoint(x: d * 4, y: -20), brown, 2.4)
        }
        head.addChild(eyes)
        head.addChild(lids)
        oval(head, 0, 34, 9, 21, stripe)
        oval(head, 0, -10, 10, 7, brown)
        head.addChild(mouth)
        oval(mouth, 0, -21, 14, 16, brown)
        oval(mouth, 0, -25, 9, 5, 0xFF8276)
        bodyNode.addChild(book)
        for d in [-1.0, 1.0] {
            let cover = SKShapeNode(rectOf: CGSize(width: 40, height: 31), cornerRadius: 4)
            cover.position = CGPoint(x: d * 19, y: 18)
            cover.zRotation = d * 0.21
            cover.fillColor = UIColor(rgb: 0x198E86)
            cover.strokeColor = UIColor(rgb: brown)
            cover.lineWidth = 2
            book.addChild(cover)
            line(cover, CGPoint(x: -15, y: 13), CGPoint(x: 15, y: 13), CGPoint(x: 0, y: 14), cream, 3)
            let paw = d < 0 ? left : right
            bodyNode.addChild(paw)
            oval(paw, 0, 0, 20, 23, cream, 2)
        }
        right.addChild(pencil)
        line(pencil, CGPoint(x: -9, y: -7), CGPoint(x: 12, y: 26), CGPoint(x: 3, y: 10), brown, 6)
        line(pencil, CGPoint(x: -6, y: -3), CGPoint(x: 12, y: 26), CGPoint(x: 4, y: 11), 0xFFD44D, 4)
    }
    private func play(_ new: Pose, _ seconds: Double) {
        pose = new
        since = time
        nextPoseTime = time + seconds
    }
    func react(held: Bool = false, party: Bool = false) {
        play(held ? .held : (party ? .party : .happy), held ? 90 : (party ? 6 : 1.8))
    }
    override func update(_ currentTime: TimeInterval) {
        if time == 0 && nextPoseTime > 0 {
            since = currentTime
            nextPoseTime += currentTime
        }
        time = currentTime
        if time >= nextPoseTime {
            var choices: [Pose] = [.sit, .walk, .yawn, .stretch]
            if studying { choices += [.read, .write, .read] } else { choices += [.sleep, .sit] }
            if writing { choices += [.write, .write] }
            let new = choices.randomElement() ?? .sit
            play(new, [.stretch, .yawn].contains(new) ? 2.6 : Double.random(in: 5...11))
        }
        let t = time - since
        let breath = sin(time * 2.5)
        let walk = pose == .walk
        let jump = pose == .party || pose == .happy
        let sleep = pose == .sleep
        let held = pose == .held
        let stretch = pose == .stretch
        let busy = pose == .read || pose == .write
        let stride = walk ? sin(t * 10) : 0
        bodyNode.position = CGPoint(
            x: 100 + (walk ? sin(t * 1.4) * 18 : 0), y: 25 + (jump ? abs(sin(t * 7)) * 22 : abs(stride) * 4))
        bodyNode.yScale = (sleep ? 0.69 : (stretch ? 0.88 : 1)) + breath * 0.018
        bodyNode.xScale = stretch ? 1.13 : 1
        bodyNode.zRotation = held ? sin(t * 7) * 0.17 : 0
        head.position = CGPoint(x: jump ? sin(t * 6) * 5 : 0, y: (sleep ? 52 : (busy ? 77 : 85)) + breath * 1.7)
        head.zRotation = sleep ? -0.21 : (busy ? sin(t * 2) * 0.07 : sin(t * 1.8) * 0.045)
        tail.zRotation = sin(time * (jump ? 9 : 2)) * 0.36
        eyes.isHidden = sleep || jump || pose == .yawn || time.truncatingRemainder(dividingBy: 4.4) < 0.15
        lids.isHidden = !eyes.isHidden
        mouth.isHidden = !(jump || pose == .yawn)
        mouth.yScale = pose == .yawn ? 1.2 : 0.87
        book.isHidden = !busy
        pencil.isHidden = pose != .write
        let x = held || stretch || jump ? 46.0 : (busy ? 34.0 : 19.0)
        let y = jump ? 55.0 : (held ? 3 : (stretch ? 0 : 20))
        left.position = CGPoint(x: -x, y: y + stride * 9)
        right.position = CGPoint(x: x + (pose == .write ? sin(t * 10) * 6 : 0), y: y - stride * 9)
        pencil.zRotation = sin(t * 8) * 0.24
    }
}
@MainActor final class PetState: ObservableObject {
    let scene = OrangeScene(petSize: CGSize(width: 200, height: 210))
}
struct Companion: View {
    @Binding var layout: Position
    var writing: Bool
    @EnvironmentObject var store: Store
    @StateObject private var state = PetState()
    @State private var effect: BurstKind?
    @State private var held = false
    private var studying: Bool { store.library.journal.active?.running == true }
    var body: some View {
        ZStack {
            if layout.visible || store.hearts {
                Floating(
                    layout: $layout,
                    onDrag: { value in
                        if held != value {
                            held = value
                            state.scene.react(held: value)
                        }
                    }
                ) {
                    SpriteView(scene: state.scene, preferredFramesPerSecond: 30, options: [.allowsTransparency])
                        .frame(width: 124, height: 130).allowsHitTesting(false)
                        .background(Color.clear.contentShape(Rectangle()).onTapGesture { state.scene.react() })
                        .overlay(alignment: .top) {
                            if !store.bubble.isEmpty {
                                Text(store.bubble).font(.caption.bold()).fixedSize(
                                    horizontal: false, vertical: true
                                )
                                .padding(8).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                                .offset(y: -18).allowsHitTesting(false)
                            }
                        }
                        .onAppear {
                            state.scene.writing = writing
                            state.scene.studying = studying
                        }
                        .onChange(of: studying) { _, value in state.scene.studying = value }
                }.transition(.scale.combined(with: .opacity))
            }
            if let effect {
                BurstView(point: CGPoint(x: layout.x, y: layout.y), kind: effect).id(effect).allowsHitTesting(
                    false)
            }
        }
        .animation(.spring(duration: 0.5), value: layout.visible)
        .onChange(of: layout.visible) { _, new in show(new ? .gather : .scatter) }
        .onChange(of: store.bubble) { _, text in
            if !text.isEmpty {
                state.scene.react(party: store.hearts)
                if store.hearts { show(.hearts) }
            }
        }
    }
    func show(_ kind: BurstKind) {
        effect = kind
        DispatchQueue.main.asyncAfter(deadline: .now() + (kind == .hearts ? 2.4 : 0.85)) {
            if effect == kind { effect = nil }
        }
    }
}
