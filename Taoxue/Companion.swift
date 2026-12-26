import SceneKit
import SwiftUI
import UIKit

enum BurstKind { case gather, scatter, hearts }
struct BurstView: View {
    let point: CGPoint
    let kind: BurstKind
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var start = Date()
    var body: some View {
        TimelineView(.animation(minimumInterval: Performance.constrained ? 1 / 20 : 1 / 60)) { tick in
            Canvas { context, size in
                let duration = kind == .hearts ? 2.4 : 0.82
                let time = tick.date.timeIntervalSince(start) / duration
                guard time >= 0 && time < 1 && !reduce else { return }
                let origin = CGPoint(x: size.width * point.x, y: size.height * point.y)
                paint(&context, origin, time)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private func paint(_ context: inout GraphicsContext, _ center: CGPoint, _ t: Double) {
        let colors: [Color] = [.white, .orange, .yellow, .pink, .white, .cyan]
        let hearts = kind == .hearts
        let extent = kind == .gather ? (1 - t) * (1 - t) : t * (2 - t)
        let r = 13 + extent * 72
        context.stroke(
            Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
            with: .color(Color.white.opacity(0.55 * sin(.pi * t))), lineWidth: 1.8)
        for i in 0..<(hearts ? 48 : 68) {
            let k = Double(i)
            let u = (t - Double(i % 9) * 0.024) / 0.80
            guard u > 0 && u < 1 else { continue }
            let v = kind == .gather ? 1 - u : u
            let angle = k * 2.39996 + v * 1.37
            let radius = (1 - pow(1 - v, 3)) * (33 + Double(i % 13) * 8)
            let x = center.x + cos(angle) * radius
            let y = center.y + sin(angle) * radius * 0.79 - (hearts ? u * 138 : u * 14)
            let dot = CGPoint(x: x, y: y)
            let edge = sin(u * .pi)
            let s = (2.3 + Double(i % 5)) * edge
            let hue = colors[i % colors.count]
            context.opacity = edge
            if hearts && i % 2 == 0 {
                context.draw(
                    Text("♥").font(.system(size: 10 + s * 2.4)).foregroundColor(i % 4 == 0 ? .pink : .red), at: dot
                )
            } else if i % 3 == 0 {
                let halo = CGRect(x: x - s * 1.8, y: y - s * 1.8, width: s * 3.6, height: s * 3.6)
                let fade = Gradient(colors: [hue.opacity(0.9), hue.opacity(0)])
                context.fill(
                    Path(ellipseIn: halo),
                    with: .radialGradient(fade, center: dot, startRadius: 0, endRadius: s * 1.8))
                var star = Path()
                for j in 0..<8 {
                    let a = Double(j) * Double.pi / 4 + u
                    let d = j % 2 == 0 ? s : s * 0.22
                    let p = CGPoint(x: x + d * cos(a), y: y + d * sin(a))
                    if j == 0 { star.move(to: p) } else { star.addLine(to: p) }
                }
                star.closeSubpath()
                context.fill(star, with: .color(.white))
            } else {
                let tail = CGPoint(x: x + sin(angle) * s * 1.45, y: y - cos(angle) * s * 1.45)
                var path = Path()
                path.move(to: tail)
                path.addLine(to: dot)
                context.stroke(
                    path,
                    with: .linearGradient(
                        Gradient(colors: [hue.opacity(0), hue]), startPoint: tail, endPoint: dot),
                    style: StrokeStyle(lineWidth: s * 0.56, lineCap: .round))
            }
        }
    }
}

@MainActor final class PetState: ObservableObject {
    var writing = false
    var studying = false
    fileprivate var pose = Pose.sit
    fileprivate var since = CACurrentMediaTime()
    fileprivate var until = CACurrentMediaTime() + 3
    fileprivate func play(_ next: Pose, _ duration: Double) {
        pose = next
        since = CACurrentMediaTime()
        until = since + duration
    }
    func react(held: Bool = false, party: Bool = false) {
        play(held ? .held : (party ? .party : .happy), held ? 90 : (party ? 6 : 1.8))
    }
    fileprivate func choose() {
        var choices: [Pose] = [.sit, .walk, .stretch, .yawn]
        choices += studying ? [.read, .read, .write] : [.sleep, .sit]
        if writing { choices += [.write, .write, .read] }
        let next = choices.randomElement() ?? .sit
        play(next, [.stretch, .yawn].contains(next) ? 3.1 : Double.random(in: 5...11))
    }
}

@MainActor final class OrangeStage: Stage {
    let state: PetState
    init(state: PetState) {
        self.state = state
        super.init(asset: "Orange")
        cameraNode.position = SCNVector3(-0.2, 2.51, 13.1)
        cameraNode.look(at: SCNVector3(0.08, 1.64, 0))
        object?.finishes["Glow"]?.emission.contents = UIColor(white: 0.6, alpha: 1)
        isUserInteractionEnabled = false
        animate(at: CACurrentMediaTime())
    }
    required init?(coder: NSCoder) { fatalError() }
    private var motion = PetMotion()
    override func animate(at time: Double) {
        guard let object else { return }
        if time >= state.until { state.choose() }
        let f = motion.frame(at: time, pose: state.pose, since: state.since)
        let parts = object.groups
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        object.root.simdPosition = f.offset
        for (name, angle) in f.bends { object.joints[name]?.simdEulerAngles = angle }
        let closed = f.closed
        let busy = f.book
        let write = f.quill
        parts["eyes"]?.scale.y = max(0.06, 1 - closed)
        parts["eyes"]?.isHidden = closed > 0.74
        parts["lids"]?.isHidden = closed <= 0.74
        parts["yawn"]?.isHidden = !f.mouth
        parts["happy"]?.isHidden = !f.blush
        parts["book"]?.isHidden = busy < 0.05
        parts["book"]?.opacity = CGFloat(busy)
        parts["book"]?.eulerAngles.x = f.tilt
        parts["quill"]?.isHidden = write < 0.05
        parts["quill"]?.opacity = CGFloat(write)
        parts["quill"]?.eulerAngles.z = f.stroke
        parts["quill"]?.position.x = f.pencilX
        SCNTransaction.commit()
        setNeedsDisplay()
    }
}
struct OrangeView: UIViewRepresentable {
    let state: PetState
    var visible = true
    var paused = false
    @Environment(\.scenePhase) private var phase
    func makeUIView(context: Context) -> OrangeStage { OrangeStage(state: state) }
    func updateUIView(_ view: OrangeStage, context: Context) {
        view.suspendFrames = paused
        view.active = visible && phase == .active
    }
    static func dismantleUIView(_ view: OrangeStage, coordinator: ()) { view.active = false }
}
struct Companion: View {
    @Binding var layout: Position
    var writing: Bool
    var paused = false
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
                            state.react(held: value)
                        }
                    }
                ) {
                    OrangeView(state: state, visible: writing || store.tab == .focus, paused: paused)
                        .frame(width: 124, height: 130)
                        .overlay { Color.clear.contentShape(Rectangle()).onTapGesture { state.react() } }
                        .accessibilityLabel("小橘").accessibilityAddTraits(.isButton)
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
                            state.writing = writing
                            state.studying = studying
                        }
                        .onChange(of: studying) { _, value in state.studying = value }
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
                state.react(party: store.hearts)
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
