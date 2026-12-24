import SceneKit
import SwiftUI
import UIKit

extension SCNVector3 {
    fileprivate init(_ values: [Float]) { self.init(values[0], values[1], values[2]) }
}

@MainActor final class Sculpture {
    let root = SCNNode()
    private(set) var joints = [String: SCNNode]()
    private(set) var groups = [String: SCNNode]()
    private(set) var finishes = [String: SCNMaterial]()
    let lamps: [SCNVector3]
    init(_ name: String) throws {
        guard let asset = NSDataAsset(name: name) else { throw Failure.format }
        let mesh = try Mesh(data: asset.data)
        lamps = mesh.manifest.lamps.map { SCNVector3($0) }
        var bones = [SCNNode]()
        var inverse = [NSValue]()
        var origins = [String: SCNVector3]()
        for bone in mesh.manifest.bones {
            let node = SCNNode()
            let v = SCNVector3(bone.position)
            let parent = origins[bone.parent] ?? SCNVector3Zero
            node.name = bone.name
            node.position = SCNVector3(v.x - parent.x, v.y - parent.y, v.z - parent.z)
            (joints[bone.parent] ?? root).addChildNode(node)
            joints[bone.name] = node
            origins[bone.name] = v
            bones.append(node)
            inverse.append(NSValue(scnMatrix4: SCNMatrix4MakeTranslation(-v.x, -v.y, -v.z)))
        }
        for batch in mesh.batches {
            let info = batch.part
            func attribute(_ semantic: SCNGeometrySource.Semantic, _ width: Int, _ offset: Int)
                -> SCNGeometrySource
            {
                SCNGeometrySource(
                    data: batch.vertices, semantic: semantic, vectorCount: info.vertices,
                    usesFloatComponents: true, componentsPerVector: width, bytesPerComponent: 4,
                    dataOffset: offset, dataStride: 48)
            }
            let faces = SCNGeometryElement(
                data: batch.triangles, primitiveType: .triangles, primitiveCount: info.indices / 3,
                bytesPerIndex: 4)
            let geo = SCNGeometry(
                sources: [
                    attribute(.vertex, 3, 0), attribute(.normal, 3, 12), attribute(.texcoord, 2, 24),
                    attribute(.color, 4, 32),
                ], elements: [faces])
            let material = finishes[info.material] ?? Self.material(info.material)
            finishes[info.material] = material
            geo.materials = [material]
            let node = SCNNode(geometry: geo)
            node.name = info.material
            if info.skin {
                let weights = SCNGeometrySource(
                    data: batch.weights, semantic: .boneWeights, vectorCount: info.vertices,
                    usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0,
                    dataStride: 16)
                let indices = SCNGeometrySource(
                    data: batch.joints, semantic: .boneIndices, vectorCount: info.vertices,
                    usesFloatComponents: false, componentsPerVector: 4, bytesPerComponent: 2, dataOffset: 0,
                    dataStride: 8)
                let skin = SCNSkinner(
                    baseGeometry: geo, bones: bones, boneInverseBindTransforms: inverse, boneWeights: weights,
                    boneIndices: indices)
                skin.skeleton = bones.first
                node.skinner = skin
                root.addChildNode(node)
            } else {
                let key = info.name
                if groups[key] == nil {
                    let group = SCNNode()
                    group.name = key
                    if let head = joints["head"], let origin = origins["head"], key != "book" && key != "quill" {
                        let c = SCNVector3(0, 2.08, 0.91)
                        group.pivot = SCNMatrix4MakeTranslation(c.x, c.y, c.z)
                        group.position = SCNVector3(c.x - origin.x, c.y - origin.y, c.z - origin.z)
                        head.addChildNode(group)
                    } else {
                        if key == "quill" || key == "book" {
                            let p = key == "quill" ? SCNVector3(0.36, 0.7, 1.1) : SCNVector3(0, 0.4, 1)
                            group.pivot = SCNMatrix4MakeTranslation(p.x, p.y, p.z)
                            group.position = p
                        }
                        root.addChildNode(group)
                    }
                    group.isHidden = ["lids", "happy", "yawn", "book", "quill"].contains(key)
                    groups[key] = group
                }
                groups[key]?.addChildNode(node)
            }
        }
    }
    private static func material(_ key: String) -> SCNMaterial {
        let mat = SCNMaterial()
        mat.name = key
        mat.isDoubleSided = true
        mat.lightingModel = .blinn
        mat.locksAmbientWithDiffuse = true
        let label = key.hasSuffix("Title") || key.hasSuffix("Seal")
        if label || ["Clay", "Brick", "Fleece", "Leaves", "Ripple"].contains(key) {
            mat.diffuse.contents = UIImage(named: key)
            mat.diffuse.wrapS = label ? .clamp : .repeat
            mat.diffuse.wrapT = label ? .clamp : .repeat
            mat.diffuse.magnificationFilter = label || key == "Fleece" ? .linear : .nearest
            mat.diffuse.minificationFilter = .linear
            mat.diffuse.mipFilter = .linear
            if label {
                mat.transparencyMode = .aOne
                mat.writesToDepthBuffer = false
            }
        } else {
            mat.diffuse.contents = UIColor.white
        }
        if key == "Eye" || key == "Ripple" || key == "Window" {
            mat.specular.contents = UIColor(white: key == "Eye" ? 0.63 : 0.36, alpha: 1)
            mat.shininess = key == "Ripple" ? 0.28 : 0.81
        }
        return mat
    }
}

/// The view owns the display link. Removing it from a window stops all animation work.
@MainActor class Stage: SCNView {
    let cameraNode = SCNNode()
    let keyLight = SCNLight()
    let ambient = SCNLight()
    let sun = SCNNode()
    let object: Sculpture?
    let isPet: Bool
    private var display: CADisplayLink?
    var suspendFrames = false {
        didSet { if oldValue != suspendFrames { display?.isPaused = suspendFrames } }
    }
    var active = false { didSet { if active != oldValue { refresh() } } }
    var continuous = false { didSet { if oldValue != continuous { refresh() } } }
    var economize: Bool {
        let p = ProcessInfo.processInfo
        return Performance.constrained || (p.thermalState == .fair && Performance.current == .balanced)
    }
    init(asset: String) {
        isPet = asset == "Orange"
        object = try? Sculpture(asset)
        super.init(
            frame: .zero, options: [SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue])
        backgroundColor = .clear
        isOpaque = false
        scene = SCNScene()
        scene?.background.contents = UIColor.clear
        guard let object else {
            let message = UILabel()
            message.text = "无法加载三维模型"
            message.textAlignment = .center
            message.adjustsFontSizeToFitWidth = true
            message.frame = bounds
            message.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(message)
            return
        }
        scene?.rootNode.addChildNode(object.root)
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = isPet ? 18 : 25
        cameraNode.camera?.zNear = 0.1
        cameraNode.camera?.zFar = 320
        scene?.rootNode.addChildNode(cameraNode)
        pointOfView = cameraNode
        let sky = SCNNode()
        ambient.type = .ambient
        ambient.color = UIColor(rgb: 0xFFF2E8)
        ambient.intensity = 535
        sky.light = ambient
        scene?.rootNode.addChildNode(sky)
        keyLight.type = .directional
        keyLight.intensity = 965
        keyLight.color = UIColor(rgb: 0xFFF4D6)
        keyLight.automaticallyAdjustsShadowProjection = false
        keyLight.orthographicScale = isPet ? 4.7 : 37
        keyLight.zNear = 0.2
        keyLight.zFar = 85
        keyLight.shadowBias = isPet ? 0.004 : 0.035
        keyLight.shadowRadius = isPet ? 2 : 3.5
        keyLight.shadowColor = UIColor(red: 0.045, green: 0.081, blue: 0.18, alpha: 0.56)
        sun.light = keyLight
        sun.position = SCNVector3(-6, 9, 8)
        sun.look(at: SCNVector3Zero)
        scene?.rootNode.addChildNode(sun)
        NotificationCenter.default.addObserver(
            self, selector: #selector(systemChanged(_:)), name: Performance.changed, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(systemChanged(_:)), name: ProcessInfo.thermalStateDidChangeNotification,
            object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(systemChanged(_:)), name: .NSProcessInfoPowerStateDidChange, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(systemChanged(_:)),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        refresh()
    }
    @objc private func systemChanged(_ note: Notification) {
        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }
    private func refresh() {
        display?.invalidate()
        display = nil
        let enabled = active && window != nil && object != nil
        scene?.isPaused = !enabled
        isPlaying = enabled && continuous && !UIAccessibility.isReduceMotionEnabled
        guard enabled else { return }
        let scale = window?.screen.scale ?? 2
        contentScaleFactor = economize ? min(scale, 1.75) : scale
        let cheap = economize
        preferredFramesPerSecond =
            cheap ? (isPet ? 12 : 20) : (Performance.current == .quality ? (isPet ? 30 : 60) : (isPet ? 20 : 30))
        antialiasingMode = cheap ? .none : (isPet ? .multisampling2X : .multisampling4X)
        keyLight.castsShadow = !cheap || !isPet
        keyLight.shadowSampleCount = cheap ? 2 : 8
        let edge = CGFloat(isPet ? 512 : (cheap ? 1024 : 2048))
        keyLight.shadowMapSize = CGSize(width: edge, height: edge)
        if isPet && !UIAccessibility.isReduceMotionEnabled {
            let timer = CADisplayLink(target: self, selector: #selector(frameTick(_:)))
            timer.preferredFramesPerSecond = preferredFramesPerSecond
            timer.add(to: .main, forMode: .common)
            timer.isPaused = suspendFrames
            display = timer
        }
        setNeedsDisplay()
    }
    @objc private func frameTick(_ link: CADisplayLink) { animate(at: link.timestamp) }
    func animate(at time: Double) {}
}

@MainActor final class CampusStage: Stage {
    private var yaw: Float = -0.26
    private var pitch: Float = 0.375
    private var zoom: Float = 1
    private var lights = [SCNLight]()
    private let clouds = SCNNode()
    private var period: Light?
    private var sky: Weather?
    init(_ school: Campus) {
        super.init(asset: school.code + "Model")
        for p in object?.lamps ?? [] {
            let node = SCNNode()
            let light = SCNLight()
            node.position = p
            light.type = .omni
            light.color = UIColor(rgb: 0xFFB454)
            light.attenuationStartDistance = 0.6
            light.attenuationEndDistance = 4.5
            light.intensity = 0
            node.light = light
            scene?.rootNode.addChildNode(node)
            lights.append(light)
        }
        clouds.position = SCNVector3(0, 10, 0)
        scene?.rootNode.addChildNode(clouds)
        if let water = object?.finishes["Ripple"]?.diffuse {
            let motion = CABasicAnimation(keyPath: "contentsTransform")
            motion.fromValue = NSValue(scnMatrix4: SCNMatrix4Identity)
            motion.toValue = NSValue(scnMatrix4: SCNMatrix4MakeTranslation(1, 1, 0))
            motion.duration = 31
            motion.repeatCount = .infinity
            if !UIAccessibility.isReduceMotionEnabled {
                water.addAnimation(motion, forKey: "current")
            }
        }
        let pan = UIPanGestureRecognizer(target: self, action: #selector(orbit(_:)))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(scaleCamera(_:))))
        let tap = UITapGestureRecognizer(target: self, action: #selector(resetCamera))
        tap.numberOfTapsRequired = 2
        addGestureRecognizer(tap)
        accessibilityLabel = school.rawValue + "，单指旋转，双指缩放，轻点两下复位"
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        compose()
    }
    @objc private func orbit(_ g: UIPanGestureRecognizer) {
        let shift = g.translation(in: self)
        g.setTranslation(.zero, in: self)
        yaw = min(1.28, max(-1.28, yaw - Float(shift.x) * 0.006))
        pitch = min(1.02, max(0.09, pitch + Float(shift.y) * 0.004))
        compose()
    }
    @objc private func scaleCamera(_ g: UIPinchGestureRecognizer) {
        zoom = min(3.1, max(0.83, zoom * Float(g.scale)))
        g.scale = 1
        compose()
    }
    @objc private func resetCamera() {
        yaw = -0.26
        pitch = 0.375
        zoom = 1
        SCNTransaction.begin()
        SCNTransaction.animationDuration = UIAccessibility.isReduceMotionEnabled ? 0 : 0.4
        compose()
        SCNTransaction.commit()
    }
    private func compose() {
        guard bounds.width > 0 && bounds.height > 0 else { return }
        let height = max(Float(23), 34 * Float(bounds.height / bounds.width))
        let r = max(19, height / (2 * tan(Float.pi * 25 / 360) * zoom))
        let aim = SCNVector3(0, 2.46, 0)
        cameraNode.position = SCNVector3(
            sin(yaw) * cos(pitch) * r, aim.y + sin(pitch) * r, cos(yaw) * cos(pitch) * r)
        cameraNode.look(at: aim)
        setNeedsDisplay()
    }
    func apply(_ light: Light, _ weather: Weather) {
        guard period != light || sky != weather else { return }
        let settings: (SCNVector3, Int, Int, CGFloat, CGFloat)
        switch light {
        case .dawn: settings = (SCNVector3(24, 14, 15), 0xFFD598, 0xCFE2FF, 960, 485)
        case .day: settings = (SCNVector3(-14, 26, 17), 0xFFF3DA, 0xDBEDFF, 1120, 500)
        case .dusk: settings = (SCNVector3(-23, 11, 12), 0xFFAA61, 0xD3BDEB, 920, 410)
        case .night: settings = (SCNVector3(16, 21, -13), 0x8FBFFF, 0x8099DA, 510, 370)
        }
        let dark = light == .night || light == .dusk
        SCNTransaction.begin()
        SCNTransaction.animationDuration = period == nil || UIAccessibility.isReduceMotionEnabled ? 0 : 0.68
        sun.position = settings.0
        sun.look(at: SCNVector3Zero)
        keyLight.color = UIColor(rgb: settings.1)
        keyLight.intensity = settings.3 * (weather == .sun ? 1 : 0.52)
        ambient.color = UIColor(rgb: weather == .rain ? 0x92B2D8 : settings.2)
        ambient.intensity = settings.4 + (weather == .snow ? 165 : 0)
        for lamp in lights { lamp.intensity = dark ? 410 : 0 }
        object?.finishes["Glow"]?.emission.contents = dark ? UIColor(rgb: 0xFF9436) : UIColor.black
        object?.finishes["Window"]?.emission.contents = dark ? UIColor(rgb: 0xDE8936) : UIColor.black
        SCNTransaction.commit()
        if sky != weather { precipitate(weather) }
        period = light
        sky = weather
        continuous = weather != .sun || object?.finishes["Ripple"] != nil
        setNeedsDisplay()
    }
    private func precipitate(_ weather: Weather) {
        clouds.removeAllParticleSystems()
        guard weather != .sun else { return }
        let snow = weather == .snow
        let rain = SCNParticleSystem()
        rain.emitterShape = SCNBox(width: 26, height: 0.12, length: 19, chamferRadius: 0)
        rain.birthLocation = .volume
        rain.birthDirection = .constant
        rain.emittingDirection = SCNVector3(0, -1, 0)
        rain.birthRate = (snow ? 145 : 1120) * (economize ? 0.52 : 1)
        rain.particleVelocity = snow ? 1.48 : 15
        rain.particleVelocityVariation = snow ? 0.29 : 1
        rain.spreadingAngle = snow ? 12 : 2
        rain.particleLifeSpan = snow ? 6.5 : 0.66
        rain.acceleration = SCNVector3(snow ? 0.13 : -3.7, -0.15, 0.03)
        rain.particleSize = snow ? 0.092 : 0.029
        rain.particleSizeVariation = snow ? 0.045 : 0.011
        rain.stretchFactor = snow ? 0 : 0.025
        rain.particleColor = UIColor(white: 1, alpha: snow ? 0.93 : 0.52)
        rain.blendMode = .alpha
        rain.loops = true
        let tile = CGRect(x: 0, y: 0, width: 24, height: 24)
        rain.particleImage = UIGraphicsImageRenderer(size: tile.size).image { ctx in
            UIColor.white.setFill()
            ctx.cgContext.fillEllipse(in: tile.insetBy(dx: 2, dy: 2))
        }
        clouds.addParticleSystem(rain)
    }
}

struct Landscape: UIViewRepresentable {
    let campus: Campus
    let light: Light
    let weather: Weather
    var visible: Bool
    @Environment(\.scenePhase) private var phase
    func makeUIView(context: Context) -> CampusStage { CampusStage(campus) }
    func updateUIView(_ view: CampusStage, context: Context) {
        view.active = visible && phase == .active
        view.apply(light, weather)
    }
    static func dismantleUIView(_ view: CampusStage, coordinator: ()) { view.active = false }
}
