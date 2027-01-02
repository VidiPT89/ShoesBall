import SpriteKit

/// What the scene draws on top of the players in one frame: markers, aiming aids and where the camera should look.
struct SceneOverlay {
    struct Marker {
        var player: Int
        var colour: RGB
        var label: String
        var charge: Double
    }

    var markers: [Marker] = []
    var receiver: Int?
    /// The team-mate a pass played now would go to.
    var passTarget: Int?
    /// The team-mate the switch button would select, shown while defending.
    var nextPlayer: Int?
    /// Where the player on the ball is pointing: from his feet, in pitch metres.
    var heading: (from: Vec2, direction: Vec2)?
    /// A set-piece target: where the ball is, and the point in the goal being aimed at.
    var aimFrom: Vec2?
    var aimTo: Vec3?
    /// Direction arrow for restarts played like open play.
    var aimDirection: Vec2?
    var offsideLineX: Double?
    var focus = Vec2.zero
    /// 1 is the camera's normal distance; smaller is closer.
    var zoom = 1.0
    var snapCamera = false
    var trail: RGB?
    var ballSpeed = 0.0
    /// Zones, gates and goal targets of a practice drill.
    var targets: [PracticeTarget] = []
}

struct SceneOptions: Equatable {
    var camera: CameraChoice = .broadcast
    var highContrast = false
    var largeIndicators = false
    var reduceFlashes = false
    var reduceMotion = false
}

final class PitchScene: SKScene {
    /// Called once per display frame with the time since the last one. Returns what to draw.
    var onFrame: ((Double) -> (RenderFrame, SceneOverlay)?)?
    var options = SceneOptions() {
        didSet {
            guard options != oldValue else { return }
            ball.texture = Textures.ball(highContrast: options.highContrast)
        }
    }

    private let look: GroundPainter.Look
    private var styles: [PlayerNode.Style]
    private let world = SKNode()
    private let cameraNode = SKCameraNode()
    private var playerNodes: [PlayerNode] = []
    private var coaches: [PlayerNode] = []
    private var coachStride: [Double] = [0, 0]
    private let ball = SKSpriteNode()
    private let ballShadow = SKSpriteNode(texture: Textures.softShadow)
    private let trail = SKShapeNode()
    private var trailPoints: [CGPoint] = []
    private var rings: [SKSpriteNode] = []
    private var pointers: [SKSpriteNode] = []
    private var labels: [SKLabelNode] = []
    private var chargeBars: [SKSpriteNode] = []
    private let receiverRing = SKSpriteNode(texture: Textures.ring)
    private var glows: [SKSpriteNode] = []
    private let passRing = SKSpriteNode(texture: Textures.ring)
    private let nextPointer = SKSpriteNode(texture: Textures.triangle)
    private let headingArrow = SKSpriteNode(texture: Textures.triangle)
    private let ballRim = SKSpriteNode(texture: Textures.disc)
    private let ballGlow = SKSpriteNode(texture: Textures.glow)
    private let vignette = SKSpriteNode(texture: Textures.vignette)
    private let effects = SKNode()
    private let aimLine = SKShapeNode()
    private let reticle = SKSpriteNode(texture: Textures.ring)
    private let offsideLine = SKShapeNode()
    private let targetLayer = SKNode()
    private var drawnTargets: [PracticeTarget] = []
    private var nets: [SKShapeNode] = []
    private let flash = SKSpriteNode(color: .white, size: CGSize(width: 10, height: 10))
    private var lastTime: TimeInterval = 0
    private var clock = 0.0
    private var cameraPoint = CGPoint.zero
    private var cameraScale: CGFloat = 1
    private var shake = 0.0
    private var punch = 0.0
    private var lastPuff = 0.0
    private var lastTwinkle = 0.0
    private var hasCamera = false

    init(look: GroundPainter.Look, styles: [PlayerNode.Style], options: SceneOptions) {
        self.look = look
        self.styles = styles
        self.options = options
        super.init(size: CGSize(width: 1280, height: 720))
        scaleMode = .resizeFill
        backgroundColor = PlatformColor(hex: 0x06060A)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Building

    private func build() {
        addChild(world)
        addChild(cameraNode)
        camera = cameraNode

        if let image = GroundPainter.paint(look) {
            let texture = SKTexture(cgImage: image)
            let ground = SKSpriteNode(texture: texture)
            ground.size = CGSize(width: CGFloat(GroundPainter.worldWidth) * Projection.ppm,
                                 height: CGFloat(GroundPainter.worldHeight) * Projection.ppm * Projection.tilt)
            ground.zPosition = -100
            world.addChild(ground)
        }

        buildGoals()
        buildFlags()

        offsideLine.strokeColor = PlatformColor(hex: 0xFCBB00, alpha: 0.9)
        offsideLine.lineWidth = 2
        offsideLine.zPosition = -50
        offsideLine.isHidden = true
        world.addChild(offsideLine)
        targetLayer.zPosition = -40
        world.addChild(targetLayer)

        receiverRing.colorBlendFactor = 1
        receiverRing.color = PlatformColor(hex: 0xF7F3EA)
        receiverRing.alpha = 0.7
        receiverRing.zPosition = -40
        receiverRing.isHidden = true
        world.addChild(receiverRing)

        passRing.colorBlendFactor = 1
        passRing.color = PlatformColor(hex: 0xFCBB00)
        passRing.zPosition = -38
        passRing.isHidden = true
        world.addChild(passRing)
        nextPointer.colorBlendFactor = 1
        nextPointer.color = PlatformColor(hex: look.weather == .snow ? 0x12121F : 0xF7F3EA)
        nextPointer.alpha = 0.55
        nextPointer.zPosition = 8999
        nextPointer.isHidden = true
        world.addChild(nextPointer)
        headingArrow.colorBlendFactor = 1
        headingArrow.color = PlatformColor(hex: 0xFCBB00)
        headingArrow.zPosition = -37
        headingArrow.isHidden = true
        world.addChild(headingArrow)
        effects.zPosition = 0
        world.addChild(effects)

        aimLine.strokeColor = PlatformColor(hex: 0xFCBB00, alpha: 0.85)
        aimLine.lineWidth = 2.5
        aimLine.lineCap = .round
        aimLine.zPosition = 9100
        aimLine.isHidden = true
        world.addChild(aimLine)
        reticle.colorBlendFactor = 1
        reticle.color = PlatformColor(hex: 0xFCBB00)
        reticle.size = CGSize(width: 14, height: 14)
        reticle.zPosition = 9101
        reticle.isHidden = true
        world.addChild(reticle)

        trail.lineCap = .round
        trail.lineWidth = 3
        trail.zPosition = 8990
        trail.isHidden = true
        world.addChild(trail)

        ballShadow.zPosition = -30
        world.addChild(ballShadow)
        // A faint light on the grass under the ball: it is the one thing on the pitch that must never be lost.
        ballGlow.colorBlendFactor = 1
        ballGlow.color = PlatformColor(hex: 0xFFFFFF)
        ballGlow.blendMode = .add
        ballGlow.zPosition = -31
        world.addChild(ballGlow)
        ball.texture = Textures.ball(highContrast: options.highContrast)
        ball.size = CGSize(width: PitchScene.ballSize * Projection.ppm, height: PitchScene.ballSize * Projection.ppm)
        if look.weather == .snow, !options.highContrast {
            // In the snow they bring out the orange ball.
            ball.color = PlatformColor(hex: 0xFF7A00)
            ball.colorBlendFactor = 0.8
        }
        world.addChild(ball)
        ballRim.colorBlendFactor = 1
        ballRim.color = PlatformColor(hex: 0x05070A)
        ballRim.alpha = 0.55
        ballRim.size = ball.size
        ballRim.setScale(1.2)
        ballRim.zPosition = -0.2
        ball.addChild(ballRim)

        for style in styles {
            let node = PlayerNode(style: style, light: look.time)
            node.isHidden = true
            world.addChild(node)
            playerNodes.append(node)
        }

        // A coach in front of each dugout, in a dark coat.
        for team in [0, 1, 0, 1] where styles.count > 22 {
            let coat = Kit(pattern: .plain, primary: RGB(0x1B1F2A), secondary: RGB(0x1B1F2A), shorts: RGB(0x14161D), socks: RGB(0x14161D))
            let look = Appearance(skinTone: (team * 3 + styles.count + coaches.count) % 6, hairStyle: (1 + team + coaches.count) % 6,
                                  hairColour: (4 - team * 2 + coaches.count) % 6, heightCm: 180, build: coaches.count < 2 ? 2 : 1)
            let node = PlayerNode(style: PlayerNode.Style(kit: coat, appearance: look, bootPrimary: RGB(0x0A0A0F), bootSecondary: RGB(0x0A0A0F), keeper: false),
                                  light: self.look.time)
            world.addChild(node)
            coaches.append(node)
        }

        buildAtmosphere()

        vignette.size = size
        vignette.zPosition = 11000
        vignette.alpha = look.time == .night ? 1 : 0.6
        cameraNode.addChild(vignette)

        flash.alpha = 0
        flash.zPosition = 20000
        cameraNode.addChild(flash)
    }

    /// The ball is drawn larger than life, like the players, so it reads at match distance.
    private static let ballSize: CGFloat = 0.6

    private func makeMarker() {
        let ring = SKSpriteNode(texture: Textures.ring)
        ring.colorBlendFactor = 1
        ring.zPosition = -35
        world.addChild(ring)
        rings.append(ring)
        let glow = SKSpriteNode(texture: Textures.glow)
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.zPosition = -36
        world.addChild(glow)
        glows.append(glow)
        let pointer = SKSpriteNode(texture: Textures.triangle)
        pointer.colorBlendFactor = 1
        pointer.zPosition = 9000
        world.addChild(pointer)
        pointers.append(pointer)
        let label = SKLabelNode(fontNamed: nil)
        label.fontName = PitchScene.roundedFontName
        label.fontSize = 22
        // Pale letters vanish on a white pitch.
        label.fontColor = PlatformColor(hex: look.weather == .snow ? 0x12121F : 0xF7F3EA)
        label.verticalAlignmentMode = .top
        label.zPosition = 9000
        world.addChild(label)
        labels.append(label)
        let bar = SKSpriteNode(texture: Textures.square)
        bar.colorBlendFactor = 1
        bar.anchorPoint = CGPoint(x: 0, y: 0.5)
        bar.zPosition = 9001
        world.addChild(bar)
        chargeBars.append(bar)
    }

    private static let roundedFontName: String = {
        #if os(macOS)
        let base = NSFont.systemFont(ofSize: 20, weight: .heavy)
        if let descriptor = base.fontDescriptor.withDesign(.rounded), let font = NSFont(descriptor: descriptor, size: 20) { return font.fontName }
        return base.fontName
        #else
        let base = UIFont.systemFont(ofSize: 20, weight: .heavy)
        if let descriptor = base.fontDescriptor.withDesign(.rounded) { return UIFont(descriptor: descriptor, size: 20).fontName }
        return base.fontName
        #endif
    }()

    private func buildGoals() {
        let w = Pitch.goalHalfWidth, h = Pitch.goalHeight, d = Pitch.goalDepth
        for side in [-1.0, 1.0] {
            let x0 = side * Pitch.halfLength, x1 = x0 + side * d
            func p(_ x: Double, _ y: Double, _ z: Double) -> CGPoint { Projection.point(Vec2(x, y), height: z) }

            // Net panels, as a mesh of lines.
            func mesh(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ e: CGPoint, columns: Int, rows: Int) -> CGPath {
                let path = CGMutablePath()
                func mix(_ p: CGPoint, _ q: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t) }
                for i in 0...columns {
                    let t = CGFloat(i) / CGFloat(columns)
                    path.move(to: mix(a, b, t))
                    path.addLine(to: mix(e, c, t))
                }
                for j in 0...rows {
                    let t = CGFloat(j) / CGFloat(rows)
                    path.move(to: mix(a, e, t))
                    path.addLine(to: mix(b, c, t))
                }
                return path
            }
            let backHeight = h * 0.72
            let farPath = CGMutablePath()
            farPath.addPath(mesh(p(x0, w, 0), p(x1, w, 0), p(x1, w, backHeight), p(x0, w, h), columns: 4, rows: 5))
            farPath.addPath(mesh(p(x1, -w, 0), p(x1, w, 0), p(x1, w, backHeight), p(x1, -w, backHeight), columns: 12, rows: 5))
            // The goal's shadow on the grass and a faint sheet behind the mesh, so the net reads as a surface.
            let shade = CGMutablePath()
            shade.addLines(between: [p(x0, -w, 0), p(x0, w, 0), p(x1, w, 0), p(x1, -w, 0)])
            shade.closeSubpath()
            let shadeNode = SKShapeNode(path: shade)
            shadeNode.fillColor = PlatformColor(hex: 0x000000, alpha: 0.14)
            shadeNode.strokeColor = .clear
            shadeNode.zPosition = -45
            world.addChild(shadeNode)
            let sheet = CGMutablePath()
            sheet.addLines(between: [p(x1, -w, 0), p(x1, w, 0), p(x1, w, backHeight), p(x1, -w, backHeight)])
            sheet.closeSubpath()
            let sheetNode = SKShapeNode(path: sheet)
            sheetNode.fillColor = PlatformColor(hex: 0xFFFFFF, alpha: 0.1)
            sheetNode.strokeColor = .clear
            sheetNode.zPosition = Projection.depth(w) - 3
            world.addChild(sheetNode)

            let far = SKShapeNode(path: farPath)
            far.strokeColor = PlatformColor(hex: 0xFFFFFF, alpha: 0.5)
            far.lineWidth = 0.9
            far.zPosition = Projection.depth(w) - 2
            world.addChild(far)
            nets.append(far)

            let nearPath = CGMutablePath()
            nearPath.addPath(mesh(p(x0, -w, 0), p(x1, -w, 0), p(x1, -w, backHeight), p(x0, -w, h), columns: 4, rows: 5))
            nearPath.addPath(mesh(p(x0, -w, h), p(x0, w, h), p(x1, w, backHeight), p(x1, -w, backHeight), columns: 12, rows: 3))
            let near = SKShapeNode(path: nearPath)
            near.strokeColor = PlatformColor(hex: 0xFFFFFF, alpha: 0.4)
            near.lineWidth = 0.9
            near.zPosition = Projection.depth(-w) + 2
            world.addChild(near)
            nets.append(near)

            func bar(_ a: CGPoint, _ b: CGPoint, depth: CGFloat) {
                let path = CGMutablePath()
                path.move(to: a)
                path.addLine(to: b)
                // A dark edge under the white, so the frame stands off grass and net alike.
                let edge = SKShapeNode(path: path)
                edge.strokeColor = PlatformColor(hex: 0x05070A, alpha: 0.55)
                edge.lineWidth = 5.4
                edge.lineCap = .round
                edge.zPosition = depth - 0.1
                world.addChild(edge)
                let node = SKShapeNode(path: path)
                node.strokeColor = PlatformColor(hex: 0xFFFFFF)
                node.lineWidth = 3.4
                node.lineCap = .round
                node.zPosition = depth
                world.addChild(node)
            }
            bar(p(x0, w, 0), p(x0, w, h), depth: Projection.depth(w) - 1)
            bar(p(x0, -w, 0), p(x0, -w, h), depth: Projection.depth(-w) + 3)
            bar(p(x0, -w, h), p(x0, w, h), depth: Projection.depth(-w) + 3)
        }
    }

    private func buildFlags() {
        for sx in [-1.0, 1.0] {
            for sy in [-1.0, 1.0] {
                let base = Projection.point(Vec2(sx * Pitch.halfLength, sy * Pitch.halfWidth))
                let top = Projection.point(Vec2(sx * Pitch.halfLength, sy * Pitch.halfWidth), height: 1.5)
                let pole = CGMutablePath()
                pole.move(to: base)
                pole.addLine(to: top)
                let poleNode = SKShapeNode(path: pole)
                poleNode.strokeColor = PlatformColor(hex: 0xF7F3EA)
                poleNode.lineWidth = 1.2
                poleNode.zPosition = Projection.depth(sy * Pitch.halfWidth)
                world.addChild(poleNode)
                let flag = SKSpriteNode(texture: Textures.triangle)
                flag.colorBlendFactor = 1
                flag.color = PlatformColor(hex: 0xF99C00)
                flag.size = CGSize(width: 7, height: 6)
                flag.anchorPoint = CGPoint(x: 0, y: 0.5)
                flag.zRotation = -.pi / 2
                flag.position = CGPoint(x: top.x, y: top.y - 1)
                flag.zPosition = poleNode.zPosition
                flag.run(.repeatForever(.sequence([.scaleX(to: 0.8, duration: 0.5), .scaleX(to: 1, duration: 0.5)])))
                world.addChild(flag)
            }
        }
    }

    private func buildAtmosphere() {
        if !calm {
            // The boards along the far touchline are lit: a bright band runs down them, over and over.
            let far = Pitch.halfWidth + 7.85
            let from = Projection.point(Vec2(-Pitch.halfLength + 2, far))
            let to = Projection.point(Vec2(Pitch.halfLength - 2, far))
            let sweep = SKSpriteNode(texture: Textures.glow)
            sweep.colorBlendFactor = 1
            sweep.color = .white
            sweep.blendMode = .add
            sweep.alpha = look.time == .night ? 0.5 : 0.3
            sweep.size = CGSize(width: 16 * Projection.ppm, height: 1.5 * Projection.ppm * Projection.tilt)
            let level = sweep.alpha
            sweep.alpha = 0
            sweep.position = from
            sweep.zPosition = -50
            world.addChild(sweep)
            sweep.run(.repeatForever(.sequence([
                .fadeAlpha(to: level, duration: 0.6), .move(to: to, duration: 7), .fadeOut(withDuration: 0.6),
                .wait(forDuration: 2.5), .move(to: from, duration: 0),
            ])))
        }
        if look.time == .night {
            // Floodlight pools at the four corners.
            for sx in [-1.0, 1.0] {
                for sy in [-1.0, 1.0] {
                    let glow = SKSpriteNode(texture: Textures.glow)
                    glow.colorBlendFactor = 1
                    glow.color = PlatformColor(hex: 0xFFF3C4)
                    glow.alpha = 0.16
                    glow.blendMode = .add
                    glow.size = CGSize(width: 1100, height: 700)
                    glow.position = Projection.point(Vec2(sx * 40, sy * 26))
                    glow.zPosition = 10000
                    world.addChild(glow)
                }
            }
        }
        switch look.weather {
        case .clear:
            break
        case .rain:
            let rain = SKEmitterNode()
            rain.particleTexture = Textures.streak
            rain.particleBirthRate = 420
            rain.particleLifetime = 0.7
            rain.particleSpeed = 1500
            rain.particleSpeedRange = 300
            rain.emissionAngle = -.pi / 2 - 0.22
            rain.particlePositionRange = CGVector(dx: 2600, dy: 0)
            rain.position = CGPoint(x: 150, y: 900)
            rain.particleAlpha = 0.45
            rain.particleAlphaRange = 0.2
            rain.particleScale = 0.55
            rain.particleScaleRange = 0.2
            rain.particleRotation = -0.22
            rain.particleColor = PlatformColor(hex: 0xCFE6FF)
            rain.particleColorBlendFactor = 1
            rain.zPosition = 12000
            rain.advanceSimulationTime(1)
            cameraNode.addChild(rain)
            let wet = SKSpriteNode(color: PlatformColor(hex: 0x0B1B33, alpha: 0.16), size: CGSize(width: 6000, height: 6000))
            wet.zPosition = 11500
            cameraNode.addChild(wet)
        case .snow:
            let snow = SKEmitterNode()
            snow.particleTexture = Textures.disc
            snow.particleBirthRate = 150
            snow.particleLifetime = 5
            snow.particleSpeed = 190
            snow.particleSpeedRange = 80
            snow.emissionAngle = -.pi / 2 - 0.3
            snow.emissionAngleRange = 0.5
            snow.particlePositionRange = CGVector(dx: 2800, dy: 0)
            snow.position = CGPoint(x: 150, y: 800)
            snow.particleAlpha = 0.9
            snow.particleScale = 0.09
            snow.particleScaleRange = 0.05
            snow.particleColor = .white
            snow.particleColorBlendFactor = 1
            snow.zPosition = 12000
            snow.advanceSimulationTime(5)
            cameraNode.addChild(snow)
        case .fog:
            let veil = SKSpriteNode(color: PlatformColor(hex: 0xDDE3EA, alpha: 0.2), size: CGSize(width: 6000, height: 6000))
            veil.zPosition = 11500
            cameraNode.addChild(veil)
            for i in 0..<7 {
                let bank = SKSpriteNode(texture: Textures.glow)
                bank.colorBlendFactor = 1
                bank.color = PlatformColor(hex: 0xE8EDF2)
                bank.alpha = 0.2
                bank.size = CGSize(width: 900, height: 420)
                bank.position = CGPoint(x: CGFloat(i - 3) * 330, y: CGFloat((i * 37) % 5 - 2) * 150)
                bank.zPosition = 10500
                let drift = SKAction.sequence([.moveBy(x: 240, y: 0, duration: 14 + Double(i)), .moveBy(x: -240, y: 0, duration: 14 + Double(i))])
                bank.run(.repeatForever(drift))
                world.addChild(bank)
            }
        }
    }

    // MARK: - Effects called by the match

    /// The camera jumps in a touch on a thumping strike and eases back out.
    func punchCamera(_ amount: Double) {
        guard !options.reduceMotion else { return }
        punch = max(punch, amount)
    }

    func shakeCamera(_ amount: Double) {
        guard !options.reduceFlashes else { return }
        shake = max(shake, amount)
    }

    func flashScreen() {
        guard !options.reduceFlashes else { return }
        flash.removeAllActions()
        flash.alpha = 0.5
        flash.run(.fadeOut(withDuration: 0.45))
    }

    /// Paper in the scorers' colours, thrown from the top of the view. Not shown with reduced flashes or motion.
    func throwConfetti(_ colours: [SKColor]) {
        guard !options.reduceFlashes, !options.reduceMotion, let camera, !colours.isEmpty else { return }
        let width = size.width, height = size.height
        for index in 0..<70 {
            let piece = SKSpriteNode(color: colours[index % colours.count], size: CGSize(width: 7, height: 11))
            piece.zPosition = 900
            piece.position = CGPoint(x: CGFloat.random(in: -width / 2...width / 2), y: height / 2 + CGFloat.random(in: 10...120))
            piece.zRotation = CGFloat.random(in: 0...(.pi * 2))
            camera.addChild(piece)
            let seconds = Double.random(in: 1.4...2.6)
            let fall = SKAction.moveBy(x: CGFloat.random(in: -60...60), y: -height - 160, duration: seconds)
            let spin = SKAction.rotate(byAngle: CGFloat.random(in: -8...8), duration: seconds)
            piece.run(.sequence([.group([fall, spin, .sequence([.wait(forDuration: seconds * 0.7), .fadeOut(withDuration: seconds * 0.3)])]),
                                 .removeFromParent()]))
        }
    }

    // Small things thrown up by the play. Each is a handful of sprites that remove themselves.

    private var calm: Bool { options.reduceMotion }

    private func scatter(at point: CGPoint, depth: CGFloat, colours: [UInt32], count: Int, speed: CGFloat, lift: CGFloat, size: CGFloat, seconds: Double) {
        guard !calm, effects.children.count < 220 else { return }
        for index in 0..<count {
            let bit = SKSpriteNode(texture: Textures.disc)
            bit.colorBlendFactor = 1
            bit.color = PlatformColor(hex: colours[index % colours.count])
            let s = size * CGFloat.random(in: 0.6...1.3)
            bit.size = CGSize(width: s, height: s)
            bit.position = point
            bit.zPosition = depth + 1
            effects.addChild(bit)
            let angle = CGFloat.random(in: 0...(2 * .pi))
            let reach = speed * CGFloat.random(in: 0.35...1)
            let life = seconds * Double.random(in: 0.7...1.1)
            let out = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach * Projection.tilt, duration: life)
            out.timingMode = .easeOut
            let up = SKAction.moveBy(x: 0, y: lift * CGFloat.random(in: 0.4...1), duration: life * 0.45)
            up.timingMode = .easeOut
            let down = up.reversed()
            down.timingMode = .easeIn
            bit.run(.sequence([.group([out, .sequence([up, down]), .sequence([.wait(forDuration: life * 0.6), .fadeOut(withDuration: life * 0.4)])]),
                               .removeFromParent()]))
        }
    }

    /// Grass and earth from under a boot or a bouncing ball; spray when the pitch is wet, powder when it is white.
    func kickUpTurf(at spot: Vec2, strength: Double) {
        let point = Projection.point(spot)
        let colours: [UInt32]
        switch look.weather {
        case .rain: colours = [0xDDEBFF, 0xB9D4F5, 0x3FAE5C]
        case .snow: colours = [0xFFFFFF, 0xE6EEF2]
        default: colours = [0x3FAE5C, 0x2C9A47, 0x6B5A34]
        }
        let k = CGFloat(clamp(strength, 0.2, 1))
        scatter(at: point, depth: Projection.depth(spot.y), colours: colours, count: Int(4 + 8 * k), speed: 10 + 20 * k, lift: 6 + 14 * k, size: 2.6, seconds: 0.5)
    }

    private func puff(at spot: Vec2) {
        guard !calm, effects.children.count < 220 else { return }
        let node = SKSpriteNode(texture: Textures.glow)
        node.colorBlendFactor = 1
        node.color = PlatformColor(hex: look.weather == .rain ? 0xCFE6FF : (look.weather == .snow ? 0xFFFFFF : 0xDDEFC4))
        node.size = CGSize(width: 7, height: 4.5)
        node.alpha = 0.42
        node.position = Projection.point(spot)
        node.zPosition = -33
        effects.addChild(node)
        node.run(.sequence([.group([.scale(to: 2.6, duration: 0.45), .fadeOut(withDuration: 0.45), .moveBy(x: 0, y: 3, duration: 0.45)]), .removeFromParent()]))
    }

    /// A bright burst where the ball met something hard: the woodwork, or a keeper's gloves.
    func sparkle(at spot: Vec2, height: Double) {
        guard !options.reduceFlashes else { return }
        let point = Projection.point(spot, height: height)
        scatter(at: point, depth: 9200, colours: [0xFFFFFF, 0xFFF3C4], count: 10, speed: 26, lift: 10, size: 2.8, seconds: 0.4)
    }

    /// A ring that spreads over the grass and fades.
    func shockwave(at spot: Vec2, colour: SKColor, metres: Double = 9) {
        guard !calm else { return }
        let ring = SKSpriteNode(texture: Textures.ring)
        ring.colorBlendFactor = 1
        ring.color = colour
        ring.position = Projection.point(spot)
        ring.zPosition = -34
        ring.size = CGSize(width: Projection.ppm, height: Projection.ppm * Projection.tilt)
        ring.alpha = 0.9
        effects.addChild(ring)
        let grow = SKAction.scale(to: CGFloat(metres), duration: 0.7)
        grow.timingMode = .easeOut
        ring.run(.sequence([.group([grow, .fadeOut(withDuration: 0.7)]), .removeFromParent()]))
    }

    /// Cameras going off in the stands after a goal.
    func crowdFlashes() {
        guard !options.reduceFlashes, !calm else { return }
        let hl = Pitch.halfLength, hw = Pitch.halfWidth
        for index in 0..<46 {
            let behindGoal = index % 4 == 0
            let spot = behindGoal
                ? Vec2((Bool.random() ? 1 : -1) * (hl + Double.random(in: 10...24)), Double.random(in: -hw...hw))
                : Vec2(Double.random(in: -hl...hl), (Bool.random() ? 1 : -1) * (hw + Double.random(in: 10...24)))
            let light = SKSpriteNode(texture: Textures.glow)
            light.colorBlendFactor = 1
            light.color = .white
            light.blendMode = .add
            light.size = CGSize(width: 26, height: 26)
            light.position = Projection.point(spot)
            light.zPosition = 9500
            light.alpha = 0
            effects.addChild(light)
            light.run(.sequence([.wait(forDuration: Double.random(in: 0...2.4)), .fadeAlpha(to: 0.95, duration: 0.04),
                                 .fadeOut(withDuration: 0.22), .removeFromParent()]))
        }
    }

    /// The fourth official's board at the halfway line: the number going off in red, the one coming on in green.
    func showSubstitutionBoard(off: Int, on: Int, place: Int = 0) {
        let board = SKNode()
        // A second change of the same stoppage stands beside the first.
        let shift = Double((place + 1) / 2) * 3.2 * (place % 2 == 0 ? 1 : -1)
        let foot = Projection.point(Vec2(shift, Pitch.halfWidth + 1.4))
        board.position = CGPoint(x: foot.x, y: foot.y + 2.1 * Projection.ppm * Projection.figureScale)
        board.zPosition = 9200
        let width = 2.6 * Projection.ppm, height = 1.15 * Projection.ppm
        let panel = SKShapeNode(rectOf: CGSize(width: width, height: height), cornerRadius: height * 0.12)
        panel.fillColor = PlatformColor(hex: 0x0A0A0F)
        panel.strokeColor = PlatformColor(hex: 0x3A3F4B)
        panel.lineWidth = 1.5
        board.addChild(panel)
        let pole = SKSpriteNode(color: PlatformColor(hex: 0x2A2E38), size: CGSize(width: 0.12 * Projection.ppm, height: 2.1 * Projection.ppm * Projection.figureScale))
        pole.position = CGPoint(x: 0, y: -pole.size.height / 2 - height / 2)
        board.addChild(pole)
        for (number, colour, x) in [(off, UInt32(0xFF3B30), -width * 0.24), (on, UInt32(0x34D058), width * 0.24)] {
            let label = SKLabelNode(fontNamed: PitchScene.roundedFontName)
            label.text = "\(number)"
            label.fontSize = height * 0.72
            label.fontColor = PlatformColor(hex: colour)
            label.verticalAlignmentMode = .center
            label.horizontalAlignmentMode = .center
            label.position = CGPoint(x: x, y: 0)
            board.addChild(label)
        }
        board.alpha = 0
        board.setScale(0.7)
        world.addChild(board)
        board.run(.sequence([.group([.fadeIn(withDuration: 0.25), .scale(to: 1, duration: 0.25)]), .wait(forDuration: 5),
                             .fadeOut(withDuration: 0.4), .removeFromParent()]))
    }

    func rippleNets() {
        for net in nets {
            net.removeAllActions()
            net.run(.sequence([.scaleX(to: 1.012, y: 1.03, duration: 0.07), .scaleX(to: 1, y: 1, duration: 0.5)]))
        }
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime == 0 ? 1.0 / 60 : min(0.1, currentTime - lastTime)
        lastTime = currentTime
        clock += dt
        guard let (frame, overlay) = onFrame?(dt) else { return }
        draw(frame, overlay, dt: dt)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        flash.size = CGSize(width: size.width * 4, height: size.height * 4)
        vignette.size = size
        hasCamera = false
    }

    private func draw(_ frame: RenderFrame, _ overlay: SceneOverlay, dt: Double) {
        drawTargets(overlay.targets)
        for (i, node) in playerNodes.enumerated() {
            guard frame.players.indices.contains(i), frame.players[i].onPitch else {
                node.isHidden = true
                continue
            }
            node.isHidden = false
            node.pose(frame.players[i], time: clock)
        }

        // The coaches walk their technical areas and never take their eyes off the ball.
        for (team, node) in coaches.enumerated() {
            let side: Double = team % 2 == 0 ? -1 : 1
            if team >= 2 {
                // His assistant keeps the near end of the bench.
                let joy = frame.rejoicing == team % 2
                node.pose(RenderPlayer(pos: Vec2(side * 7.6, Pitch.halfWidth + 4.9), facing: -.pi / 2, action: joy ? .celebrate : .none,
                                       onPitch: true, seated: !joy), time: clock)
                continue
            }
            let sway = sin(clock * 0.23 + Double(team) * 1.7)
            let pace = abs(cos(clock * 0.23 + Double(team) * 1.7)) * 0.23 * 2.6
            let spot = Vec2(side * 12 + sway * 2.6, Pitch.halfWidth + 2.7)
            coachStride[team] += pace * dt
            var coach = RenderPlayer(pos: spot, facing: (frame.ball.xy - spot).angle, speed: pace, stride: coachStride[team], onPitch: true)
            if pace < 0.3 { coach.speed = 0 }
            if frame.rejoicing == team {
                coach.speed = 0
                coach.facing = -.pi / 2
                coach.action = .celebrate
            }
            node.pose(coach, time: clock)
        }

        // Ball.
        let radius = Double(PitchScene.ballSize / 2 * Projection.ppm)
        let ground = Projection.point(frame.ball.xy)
        let lifted = Projection.point(frame.ball.xy, height: max(0, frame.ball.z - Pitch.ballRadius))
        ball.position = CGPoint(x: lifted.x, y: lifted.y + CGFloat(radius))
        ball.zPosition = Projection.depth(frame.ball.y) + 0.5
        ball.zRotation = CGFloat(-frame.ballRoll / 0.23)
        let air = clamp(frame.ball.z / 8, 0, 1)
        ball.setScale(CGFloat(1 + 0.25 * air))
        ballShadow.position = CGPoint(x: ground.x + CGFloat(frame.ball.z) * 1.2, y: ground.y)
        ballShadow.size = CGSize(width: (0.78 + 0.6 * air) * Double(Projection.ppm), height: (0.4 + 0.3 * air) * Double(Projection.ppm))
        ballShadow.alpha = CGFloat(0.85 - 0.5 * air)
        ballGlow.position = ground
        ballGlow.size = CGSize(width: 3.4 * Projection.ppm, height: 3.4 * Projection.ppm * Projection.tilt)
        ballGlow.alpha = options.highContrast ? 0.34 : 0.2

        // Trail behind a hard-hit ball, in the colour of the boots that struck it.
        if overlay.ballSpeed > 16, let colour = overlay.trail {
            trailPoints.append(ball.position)
            if trailPoints.count > 12 { trailPoints.removeFirst() }
            if trailPoints.count > 1 {
                let path = CGMutablePath()
                path.addLines(between: trailPoints)
                trail.path = path
                trail.strokeColor = PlatformColor(colour, alpha: 0.6)
                trail.lineWidth = CGFloat(3 + min(4, (overlay.ballSpeed - 16) * 0.35))
                trail.isHidden = false
            }
        } else if !trailPoints.isEmpty {
            trailPoints.removeFirst()
            if trailPoints.count < 2 {
                trailPoints.removeAll()
                trail.isHidden = true
            } else {
                let path = CGMutablePath()
                path.addLines(between: trailPoints)
                trail.path = path
            }
        }

        // The man running flat out with the ball leaves little puffs behind his heels.
        if let o = frame.owner, frame.players.indices.contains(o), frame.players[o].speed > 6.4, frame.players[o].height < 0.05,
           clock - lastPuff > 0.16 {
            lastPuff = clock
            puff(at: frame.players[o].pos)
        }

        // A full ground is never still: here and there in the stands somebody takes a picture.
        if look.time == .night, look.stadium.capacity > 6000, !options.reduceFlashes, !calm, clock - lastTwinkle > 0.5 {
            lastTwinkle = clock
            let hl = Pitch.halfLength, hw = Pitch.halfWidth
            let spot = Vec2(Double.random(in: -hl...hl), (Bool.random() ? 1 : -1) * (hw + Double.random(in: 11...24)))
            let light = SKSpriteNode(texture: Textures.glow)
            light.colorBlendFactor = 1
            light.color = .white
            light.blendMode = .add
            light.size = CGSize(width: 18, height: 18)
            light.position = Projection.point(spot)
            light.zPosition = 9500
            light.alpha = 0
            effects.addChild(light)
            light.run(.sequence([.fadeAlpha(to: 0.8, duration: 0.04), .fadeOut(withDuration: 0.2), .removeFromParent()]))
        }

        drawMarkers(frame, overlay)
        moveCamera(overlay, dt: dt)
    }

    private func drawMarkers(_ frame: RenderFrame, _ overlay: SceneOverlay) {
        while rings.count < overlay.markers.count { makeMarker() }
        let big: CGFloat = options.largeIndicators ? 1.5 : 1
        // Markers keep their size on screen whatever the zoom.
        let k = cameraScale
        for i in rings.indices {
            let visible = i < overlay.markers.count && frame.players.indices.contains(overlay.markers[i].player)
                && frame.players[overlay.markers[i].player].onPitch
            rings[i].isHidden = !visible
            pointers[i].isHidden = !visible
            glows[i].isHidden = !visible
            labels[i].isHidden = !visible
            chargeBars[i].isHidden = true
            guard visible else { continue }
            let marker = overlay.markers[i]
            let p = frame.players[marker.player]
            let feet = Projection.point(p.pos)
            let colour = PlatformColor(marker.colour)
            rings[i].color = colour
            rings[i].position = feet
            let pulse = 1 + (options.reduceMotion ? 0 : 0.07 * CGFloat(sin(clock * 6)))
            rings[i].size = CGSize(width: 1.9 * Projection.ppm * big * pulse, height: 1.9 * Projection.ppm * Projection.tilt * big * pulse)
            glows[i].color = colour
            glows[i].position = feet
            glows[i].alpha = 0.5
            glows[i].size = CGSize(width: 3.6 * Projection.ppm * big, height: 3.6 * Projection.ppm * Projection.tilt * big)
            let top = Projection.point(p.pos, height: p.height + 2.05 * Double(Projection.figureScale))
            let bob = CGFloat(sin(clock * 5)) * 1.5 * k
            pointers[i].color = colour
            pointers[i].size = CGSize(width: 16 * k * big, height: 14 * k * big)
            pointers[i].position = CGPoint(x: top.x, y: top.y + 10 * k * big + bob)
            labels[i].text = marker.label
            labels[i].setScale(k * 0.6 * big)
            labels[i].position = CGPoint(x: feet.x, y: feet.y - 9 * k)
            if marker.charge > 0.02 {
                chargeBars[i].isHidden = false
                chargeBars[i].color = PlatformColor(hex: marker.charge > 0.85 ? 0xEF4444 : 0xFCBB00)
                chargeBars[i].size = CGSize(width: CGFloat(marker.charge) * 46 * k, height: 6 * k)
                chargeBars[i].position = CGPoint(x: top.x - 23 * k, y: top.y + 26 * k * big)
            }
        }

        if let r = overlay.receiver, frame.players.indices.contains(r), frame.players[r].onPitch {
            receiverRing.isHidden = false
            receiverRing.position = Projection.point(frame.players[r].pos)
            receiverRing.size = CGSize(width: 1.2 * Projection.ppm, height: 1.2 * Projection.ppm * Projection.tilt)
        } else {
            receiverRing.isHidden = true
        }

        if let r = overlay.passTarget, frame.players.indices.contains(r), frame.players[r].onPitch {
            let pulse = 1 + (options.reduceMotion ? 0 : 0.12 * CGFloat(sin(clock * 7)))
            passRing.isHidden = false
            passRing.alpha = 0.75
            passRing.position = Projection.point(frame.players[r].pos)
            passRing.size = CGSize(width: 1.35 * Projection.ppm * big * pulse, height: 1.35 * Projection.ppm * Projection.tilt * big * pulse)
        } else {
            passRing.isHidden = true
        }
        if let n = overlay.nextPlayer, frame.players.indices.contains(n), frame.players[n].onPitch {
            let top = Projection.point(frame.players[n].pos, height: frame.players[n].height + 2.05 * Double(Projection.figureScale))
            nextPointer.isHidden = false
            nextPointer.size = CGSize(width: 11 * k * big, height: 9 * k * big)
            nextPointer.position = CGPoint(x: top.x, y: top.y + 8 * k * big)
        } else {
            nextPointer.isHidden = true
        }
        if let heading = overlay.heading {
            let tip = Projection.point(heading.from + heading.direction * 1.9)
            let base = Projection.point(heading.from)
            headingArrow.isHidden = false
            headingArrow.alpha = 0.8
            headingArrow.position = tip
            headingArrow.size = CGSize(width: 0.8 * Projection.ppm * big, height: 0.6 * Projection.ppm * big)
            // The triangle texture points down the screen.
            headingArrow.zRotation = atan2(tip.y - base.y, tip.x - base.x) + .pi / 2
        } else {
            headingArrow.isHidden = true
        }

        if let from = overlay.aimFrom, let to = overlay.aimTo {
            let path = CGMutablePath()
            let a = Projection.point(from), b = Projection.point(to)
            // A shallow arc suggests the flight.
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 + 40)
            path.move(to: a)
            path.addQuadCurve(to: b, control: mid)
            aimLine.path = path
            aimLine.lineWidth = 2.5 * k
            aimLine.isHidden = false
            reticle.isHidden = false
            reticle.position = b
            reticle.size = CGSize(width: 20 * k, height: 20 * k)
        } else if let from = overlay.aimFrom, let direction = overlay.aimDirection {
            let path = CGMutablePath()
            path.move(to: Projection.point(from + direction * 1.2))
            path.addLine(to: Projection.point(from + direction * 7))
            aimLine.path = path
            aimLine.lineWidth = 3 * k
            aimLine.isHidden = false
            reticle.isHidden = true
        } else {
            aimLine.isHidden = true
            reticle.isHidden = true
        }

        if let x = overlay.offsideLineX {
            let path = CGMutablePath()
            path.move(to: Projection.point(Vec2(x, -Pitch.halfWidth)))
            path.addLine(to: Projection.point(Vec2(x, Pitch.halfWidth)))
            offsideLine.path = path
            offsideLine.isHidden = false
        } else {
            offsideLine.isHidden = true
        }
    }

    /// Redraws the practice targets, but only when one of them changed.
    private func drawTargets(_ targets: [PracticeTarget]) {
        guard targets != drawnTargets else { return }
        drawnTargets = targets
        targetLayer.removeAllChildren()
        for target in targets {
            let live = PlatformColor(hex: 0xFCBB00, alpha: 1)
            let done = PlatformColor(hex: 0x22C55E, alpha: 1)
            let missed = PlatformColor(hex: 0xEF4444, alpha: 1)
            let colour = target.isHit ? done : (target.isMissed ? missed : live)
            let path = CGMutablePath()
            let shape = SKShapeNode()
            switch target.kind {
            case .zone, .area, .marker:
                // A circle on the grass, flattened by the camera angle.
                let centre = Projection.point(target.position)
                let rx = CGFloat(target.radius) * Projection.ppm, ry = rx * Projection.tilt
                path.addEllipse(in: CGRect(x: centre.x - rx, y: centre.y - ry, width: rx * 2, height: ry * 2))
                shape.fillColor = colour.withAlphaComponent(target.kind == .area ? 0.05 : 0.16)
                shape.lineWidth = target.kind == .area ? 1.5 : 3
            case .gate:
                for post in [target.posts.0, target.posts.1] {
                    let base = Projection.point(post)
                    path.move(to: CGPoint(x: base.x - 5, y: base.y))
                    path.addLine(to: CGPoint(x: base.x, y: base.y + 13))
                    path.addLine(to: CGPoint(x: base.x + 5, y: base.y))
                    path.closeSubpath()
                }
                shape.fillColor = colour
                shape.lineWidth = 1
            case .goalZone:
                // An upright rectangle in the goal mouth.
                let low = Projection.point(Vec2(target.position.x, target.position.y - target.radius), height: target.height - target.rise)
                let high = Projection.point(Vec2(target.position.x, target.position.y + target.radius), height: target.height + target.rise)
                let lowTop = Projection.point(Vec2(target.position.x, target.position.y - target.radius), height: target.height + target.rise)
                let highBottom = Projection.point(Vec2(target.position.x, target.position.y + target.radius), height: target.height - target.rise)
                path.move(to: low)
                path.addLine(to: lowTop)
                path.addLine(to: high)
                path.addLine(to: highBottom)
                path.closeSubpath()
                shape.fillColor = colour.withAlphaComponent(0.22)
                shape.lineWidth = 2
                shape.zPosition = 9000
            }
            shape.path = path
            shape.strokeColor = colour.withAlphaComponent(target.isActive || target.isHit || target.isMissed ? 0.95 : 0.4)
            shape.alpha = target.isActive || target.isHit || target.isMissed ? 1 : 0.55
            targetLayer.addChild(shape)
        }
    }

    private func moveCamera(_ overlay: SceneOverlay, dt: Double) {
        guard size.width > 10, size.height > 10 else { return }
        let metres: Double
        switch options.camera {
        case .broadcast: metres = 52
        case .tactical: metres = 84
        case .dynamic: metres = 42 + min(14, overlay.ballSpeed * 0.5)
        }
        // A squarer window already shows more of the pitch's depth, so it only widens the view a little:
        // on a tablet the footballers stay a comfortable size.
        let aspect = Double(size.width / size.height)
        let fit = max(1, (1.9 / aspect).squareRoot())
        // On a phone the same view would leave the footballers too small to read: it comes in closer.
        let pocket = size.height < 480 && options.camera != .tactical ? 0.87 : 1
        let targetScale = CGFloat(metres * overlay.zoom * fit * pocket * (1 - punch)) * Projection.ppm / size.width
        punch *= exp(-dt * 3.2)
        let target = Projection.point(overlay.focus)

        if !hasCamera || overlay.snapCamera {
            cameraPoint = target
            cameraScale = targetScale
            hasCamera = true
        } else {
            let follow = CGFloat(1 - exp(-dt * 4.2))
            cameraPoint.x += (target.x - cameraPoint.x) * follow
            cameraPoint.y += (target.y - cameraPoint.y) * follow
            cameraScale += (targetScale - cameraScale) * CGFloat(1 - exp(-dt * (punch > 0.01 ? 7 : 2.4)))
        }

        // Never show beyond the painted surroundings.
        let halfW = size.width * cameraScale / 2, halfH = size.height * cameraScale / 2
        let limitX = CGFloat(GroundPainter.worldWidth / 2 - 4) * Projection.ppm
        let limitY = CGFloat(GroundPainter.worldHeight / 2 - 4) * Projection.ppm * Projection.tilt
        var point = cameraPoint
        point.x = halfW >= limitX ? 0 : min(max(point.x, -limitX + halfW), limitX - halfW)
        point.y = halfH >= limitY ? 0 : min(max(point.y, -limitY + halfH), limitY - halfH)
        cameraPoint = point

        if shake > 0.01 {
            point.x += CGFloat(sin(clock * 71) * shake * 5) * cameraScale
            point.y += CGFloat(cos(clock * 53) * shake * 5) * cameraScale
            shake *= exp(-dt * 7)
        }
        cameraNode.position = point
        cameraNode.setScale(cameraScale)
    }
}
