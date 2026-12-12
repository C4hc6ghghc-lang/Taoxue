import Foundation

enum Pose: String, CaseIterable { case sit, read, write, walk, sleep, yawn, stretch, happy, held, party }

/// All transforms are relative to the bind pose. The animation clock uses seconds.
struct PetFrame: Encodable {
    var bends: [String: SIMD3<Float>] = [:]
    var offset = SIMD3<Float>.zero
    var closed: Float = 0
    var mouth = false
    var blush = false
    var book: Float = 0
    var quill: Float = 0
    var tilt: Float = 0
    var stroke: Float = 0
    var pencilX: Float = 0
}

struct PetMotion {
    private var mix = [Pose: Float]()
    private var previous: Double?
    mutating func frame(at time: Double, pose: Pose, since: Double) -> PetFrame {
        let elapsed = max(0, min(0.15, time - (previous ?? time - 1.0 / 30)))
        previous = time
        let blend = Float(1 - exp(-8.3 * elapsed))
        let t = Float(max(0, time - since))
        let clock = Float(time.truncatingRemainder(dividingBy: 314.159265))
        func weight(_ candidate: Pose) -> Float {
            let current = mix[candidate, default: 0]
            let target: Float = pose == candidate ? 1 : 0
            let next = current + (target - current) * blend
            mix[candidate] = next
            return next
        }
        let snooze = weight(.sleep)
        let stretch = weight(.stretch)
        let walk = weight(.walk)
        let held = weight(.held)
        let joy = weight(.happy) + weight(.party)
        let write = weight(.write)
        let busy = write + weight(.read)
        let yawn = weight(.yawn) * max(0, sin(min(.pi, t * 1.07)))
        let breath = sin(clock * 2.4)
        let step = walk * sin(clock * 9.6)
        let jump = joy * abs(sin(t * 6.2))
        let reach = stretch * (0.61 + 0.39 * sin(2 * t))
        let nod = busy * (0.26 + 0.046 * sin(clock * 3.8))
        var result = PetFrame()
        func bend(_ name: String, _ x: Float = 0, _ y: Float = 0, _ z: Float = 0) {
            result.bends[name] = SIMD3<Float>(x, y, z)
        }
        result.offset = SIMD3<Float>(
            walk * sin(clock * 1.2) * 0.32, jump * 0.34 + abs(step) * 0.048 + held * 0.1, 0)
        bend("root", 0, walk * cos(clock * 1.2) * 0.53, held * 0.12 * sin(clock * 6))
        bend("hip", reach * (-0.13), 0, step * 0.059)
        bend("spine", snooze * 0.57 + reach * 0.62 + walk * 0.42 + breath * 0.019, 0, 0.038 * jump)
        bend("neck", nod - yawn * 0.24 - reach * 0.41 - walk * 0.39 - snooze * 0.21, 0, 0.026 * breath)
        let look = 0.13 * sin(clock * 1.4) * (1 - snooze) + busy * 0.085 * sin(clock * 3.4)
        bend("head", snooze * 0.19 - yawn * 0.15 - joy * 0.073, look, -0.24 * snooze + 0.06 * sin(clock * 1.8))
        for (side, d) in [("L", Float(-1)), ("R", Float(1))] {
            let flick = max(0, sin(clock * 3.2 + d) - 0.92) * 2.8
            bend("ear" + side, -flick - snooze * 0.22, 0, -d * (flick * 0.67 + 0.14 * held))
            let stroke = d > 0 ? write * sin(clock * 10) * 0.093 : 0
            let lift = -busy * 0.38 - joy * 0.82 - reach * 0.83 + step * d * 0.41 + stroke
            let forward = lift - walk * 0.38 - snooze * 0.67
            let raised = max(0, -d * cos(clock * 9.6)) * walk
            bend("arm" + side, forward, 0, d * (0.19 * held + 0.28 * joy + 0.15 * busy))
            bend(
                "elbow" + side, -0.35 * busy - 0.45 * reach - 0.32 * joy - 0.57 * snooze - raised * 0.37, 0,
                -d * stroke)
            bend("paw" + side, 0.51 * busy + 0.4 * joy + stroke + raised * 0.31 + reach * 0.26, 0, 0)
            bend("thigh" + side, -d * step * 0.46, 0, 0.058 * d * held)
            bend("ankle" + side, 0.18 * step * d - 0.14 * held)
        }
        for i in 0...8 {
            let wave = sin(clock * 2.4 - Float(i) * 0.49) + joy * 0.64 * sin(clock * 7.2 - Float(i) * 0.57)
            bend(
                "tail" + String(i), 0.066 * wave, 0.072 * wave - 0.112 * snooze,
                (0.058 * wave - 0.10 * snooze) * Float(i) / 8)
        }
        let interval = clock.truncatingRemainder(dividingBy: 4.21)
        let blink = max(0, 1 - abs(interval - 0.17) / 0.102)
        let closed = max(blink, snooze, joy, yawn)
        result.closed = closed
        result.mouth = yawn >= 0.35 || joy >= 0.45
        result.blush = joy >= 0.38
        result.book = busy
        result.quill = write
        result.tilt = -0.14 + breath * 0.037
        result.stroke = sin(clock * 10) * 0.16
        result.pencilX = 0.36 + 0.081 * sin(clock * 6.8)
        return result
    }
}
