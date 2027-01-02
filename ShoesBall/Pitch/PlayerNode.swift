import SpriteKit

/// One footballer, built from tinted shapes and posed every frame from what he is doing in the match.
final class PlayerNode: SKNode {
    struct Style: Hashable {
        var kit: Kit
        var appearance: Appearance
        var bootPrimary: RGB
        var bootSecondary: RGB
        var keeper: Bool
    }

    private let u = Projection.ppm * Projection.figureScale
    private let shadow = SKSpriteNode(texture: Textures.softShadow)
    /// Leans and falls happen here, in screen space.
    private let rig = SKNode()
    /// Mirrors the figure so that it faces left or right.
    private let flip = SKNode()

    private let torso = SKSpriteNode()
    private let shorts = SKSpriteNode(texture: Textures.capsule)
    private let head = SKSpriteNode(texture: Textures.disc)
    private let hairNode = SKSpriteNode()
    private let backHair = SKSpriteNode(texture: Textures.disc)
    /// A dark edge behind the shirt, the shorts and the head, so that a figure stands off the grass whatever he wears.
    private let torsoEdge = SKSpriteNode()
    private let shortsEdge = SKSpriteNode(texture: Textures.capsule)
    private let headEdge = SKSpriteNode(texture: Textures.disc)
    private var thighs: [SKSpriteNode] = []
    private var shins: [SKSpriteNode] = []
    private var boots: [SKSpriteNode] = []
    private var upperArms: [SKSpriteNode] = []
    private var forearms: [SKSpriteNode] = []

    private var side: CGFloat = 1
    // What the joints were last frame: poses are eased into, never snapped to.
    private var eased: [CGFloat] = Array(repeating: 0, count: 11)
    private var easedReady = false
    private let celebration = Int.random(in: 0..<3)
    private var lastTime = 0.0
    private var lastFacing = 0.0
    private var turn: CGFloat = 0
    private var buildScale: CGFloat = 1
    private var heightScale: CGFloat = 1
    private(set) var style: Style

    // Body measurements in metres.
    private let thighLength: CGFloat = 0.45
    private let shinLength: CGFloat = 0.43
    private let hipHeight: CGFloat = 0.86
    private let shoulderHeight: CGFloat = 1.42

    /// Shadows thrown along the grass: one from the sun, two fainter ones from the floodlights at night.
    private var casts: [SKSpriteNode] = []

    init(style: Style, light: TimeOfDay = .afternoon) {
        self.style = style
        super.init()
        let throwsTo: [(angle: CGFloat, length: CGFloat, alpha: CGFloat)]
        switch light {
        case .afternoon: throwsTo = [(-0.5, 1.5, 0.34)]
        case .sunset: throwsTo = [(-0.16, 3.0, 0.38)]
        // Only the two that fall towards the camera: the others would lie across whoever stands behind.
        case .night: throwsTo = [(-0.62, 1.7, 0.22), (.pi + 0.62, 1.7, 0.22)]
        }
        for cast in throwsTo {
            let node = SKSpriteNode(texture: Textures.softShadow)
            node.anchorPoint = CGPoint(x: 0.12, y: 0.5)
            node.size = CGSize(width: cast.length * u, height: 0.42 * u)
            node.zRotation = cast.angle
            node.alpha = cast.alpha
            node.zPosition = -1.5
            addChild(node)
            casts.append(node)
        }
        build()
        apply(style)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func limb(length: CGFloat, width: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(texture: Textures.capsule)
        node.anchorPoint = CGPoint(x: 0.5, y: 0.96)
        node.size = CGSize(width: width * u, height: length * u)
        node.colorBlendFactor = 1
        return node
    }

    private func build() {
        shadow.size = CGSize(width: 1.1 * u, height: 0.5 * u)
        shadow.zPosition = -1
        addChild(shadow)
        addChild(rig)
        rig.addChild(flip)

        // Index 0 is the limb on the far side of the body, drawn first.
        for i in 0..<2 {
            let arm = limb(length: 0.3, width: 0.12)
            let forearm = limb(length: 0.31, width: 0.1)
            forearm.position = CGPoint(x: 0, y: -0.27 * u)
            arm.addChild(forearm)
            arm.position = CGPoint(x: 0, y: shoulderHeight * u)
            arm.zPosition = i == 0 ? 0 : 6
            upperArms.append(arm)
            forearms.append(forearm)

            let thigh = limb(length: thighLength, width: 0.17)
            let shin = limb(length: shinLength, width: 0.13)
            shin.position = CGPoint(x: 0, y: -(thighLength - 0.03) * u)
            let boot = SKSpriteNode(texture: Textures.capsule)
            boot.colorBlendFactor = 1
            boot.size = CGSize(width: 0.13 * u, height: 0.29 * u)
            boot.anchorPoint = CGPoint(x: 0.5, y: 0.25)
            boot.zRotation = -.pi / 2
            boot.position = CGPoint(x: 0, y: -(shinLength - 0.05) * u)
            shin.addChild(boot)
            thigh.addChild(shin)
            thigh.position = CGPoint(x: 0, y: hipHeight * u)
            thigh.zPosition = i == 0 ? 1 : 3
            thighs.append(thigh)
            shins.append(shin)
            boots.append(boot)
        }
        flip.addChild(upperArms[0])
        flip.addChild(thighs[0])

        shorts.colorBlendFactor = 1
        shorts.size = CGSize(width: 0.42 * u, height: 0.34 * u)
        shorts.position = CGPoint(x: 0, y: (hipHeight - 0.04) * u)
        shorts.zPosition = 4
        flip.addChild(thighs[1])
        flip.addChild(shorts)

        torso.size = CGSize(width: 0.44 * u, height: 0.6 * u)
        torso.position = CGPoint(x: 0, y: (hipHeight + 0.36) * u)
        torso.zPosition = 5
        flip.addChild(torso)
        flip.addChild(upperArms[1])


        head.colorBlendFactor = 1
        head.size = CGSize(width: 0.27 * u, height: 0.29 * u)
        head.position = CGPoint(x: 0.01 * u, y: (shoulderHeight + 0.2) * u)
        head.zPosition = 7
        flip.addChild(head)
        for (edge, part, grow) in [(torsoEdge, torso, CGFloat(1.16)), (shortsEdge, shorts, 1.16), (headEdge, head, 1.2)] {
            edge.color = PlatformColor(hex: 0x05070A)
            edge.colorBlendFactor = 1
            edge.alpha = 0.6
            edge.size = part.size
            edge.setScale(grow)
            // Behind the whole body, whichever part it belongs to.
            edge.zPosition = -0.5 - part.zPosition
            part.addChild(edge)
        }
        hairNode.colorBlendFactor = 1
        hairNode.size = CGSize(width: 0.3 * u, height: 0.37 * u)
        hairNode.position = CGPoint(x: -0.015 * u, y: (shoulderHeight + 0.22) * u)
        hairNode.zPosition = 8
        flip.addChild(hairNode)
        backHair.colorBlendFactor = 1
        backHair.size = CGSize(width: 0.285 * u, height: 0.3 * u)
        backHair.position = head.position
        backHair.zPosition = 9
        backHair.isHidden = true
        flip.addChild(backHair)
    }

    func apply(_ style: Style) {
        self.style = style
        let skin = PlatformColor(hex: Textures.skinTones[clamp(style.appearance.skinTone, 0, 5)])
        let hair = PlatformColor(hex: Textures.hairColours[clamp(style.appearance.hairColour, 0, 5)])
        torso.texture = Textures.shirt(style.kit)
        torsoEdge.texture = torso.texture
        shorts.color = PlatformColor(style.kit.shorts)
        head.color = skin
        let hairStyle = clamp(style.appearance.hairStyle, 0, 5)
        hairNode.texture = Textures.hair[hairStyle]
        hairNode.isHidden = Textures.hair[hairStyle] == nil
        hairNode.color = hair
        backHair.color = hairStyle == 0 ? skin : hair
        for i in 0..<2 {
            let far = i == 0
            // The far-side limbs are a touch darker so the figure has depth.
            let shade: Double = far ? 0.22 : 0
            upperArms[i].color = PlatformColor(style.kit.primary.mixed(with: RGB(0x000000), shade))
            forearms[i].color = style.keeper ? PlatformColor(hex: far ? 0xC9C4B8 : 0xF7F3EA)
                : PlatformColor(RGB(Textures.skinTones[clamp(style.appearance.skinTone, 0, 5)]).mixed(with: RGB(0x000000), shade))
            thighs[i].color = PlatformColor(RGB(Textures.skinTones[clamp(style.appearance.skinTone, 0, 5)]).mixed(with: RGB(0x000000), shade))
            shins[i].color = PlatformColor(style.kit.socks.mixed(with: RGB(0x000000), shade))
            boots[i].color = PlatformColor((far ? style.bootSecondary : style.bootPrimary))
        }
        heightScale = CGFloat(clamp(Double(style.appearance.heightCm), 162, 202)) / 181
        buildScale = [0.9, 1.0, 1.12][clamp(style.appearance.build, 0, 2)]
    }

    /// Poses the figure for this frame. `time` is the running scene clock, for idle and celebration motion.
    func pose(_ p: RenderPlayer, time: Double) {
        let hx = CGFloat(cos(p.facing)), hy = CGFloat(sin(p.facing))
        if hx > 0.12 { side = 1 } else if hx < -0.12 { side = -1 }
        let profile = abs(hx)
        let run = CGFloat(clamp(p.speed / 7.5, 0, 1))
        let phase = CGFloat(p.stride / 1.75) * 2 * .pi
        let prog = CGFloat(clamp(p.progress, 0, 1))

        var lean: CGFloat = -side * run * 0.13 * profile
        var drop: CGFloat = 0
        var bob = abs(sin(phase)) * 0.045 * run
        let reach = 0.25 + 0.7 * run
        let swing = sin(phase) * reach * (0.4 + 0.6 * profile)
        let bend = 0.15 + 1.05 * run
        var thigh: [CGFloat] = [-swing, swing]
        var knee: [CGFloat] = [-max(0, -cos(phase)) * bend, -max(0, cos(phase)) * bend]
        var arm: [CGFloat] = [swing * 0.85, -swing * 0.85]
        var elbow: [CGFloat] = [0.25 + 0.7 * run, 0.25 + 0.7 * run]
        var lift: [CGFloat] = [max(0, sin(phase)), max(0, -sin(phase))].map { 1 - 0.24 * run * (1 - profile) * $0 }
        var spin: CGFloat = 1

        switch p.action {
        case .none:
            if p.speed < 0.3 {
                // Standing: a slow breath and a shift of weight so nobody looks frozen.
                let breath = CGFloat(sin(time * 2.2 + p.pos.x))
                bob = breath * 0.01
                arm = [0.12 + breath * 0.04, -0.12 - breath * 0.04]
                elbow = [0.35, 0.35]
                lean += CGFloat(sin(time * 0.9 + p.pos.y)) * 0.02
            }
            if style.keeper, p.speed < 3 {
                // A keeper waits on his toes: knees bent, hands out in front of him.
                let ready = 1 - run
                thigh = [thigh[0] - 0.35 * ready, thigh[1] + 0.3 * ready]
                knee = [knee[0] - 0.55 * ready, knee[1] - 0.5 * ready]
                arm = [0.9 * ready + arm[0] * (1 - ready), 0.7 * ready + arm[1] * (1 - ready)]
                elbow = [0.8, 0.8]
                drop = 0.06 * ready
                bob += abs(CGFloat(sin(time * 5 + p.pos.y))) * 0.012 * ready
            } else if p.speed > 6.2 {
                // Flat out: the body goes forward and the arms pump.
                lean *= 1.35
                elbow = [1.25, 1.25]
                arm = [swing * 1.1, -swing * 1.1]
            }
        case .kick:
            let back = min(1, prog / 0.45)
            let through = clamp((prog - 0.45) / 0.3, 0, 1)
            thigh[1] = -1.05 * back + 2.25 * through
            knee[1] = -1.45 * back * (1 - through)
            // The standing leg gives a little as the weight goes through the ball.
            thigh[0] = 0.18 + 0.12 * through
            knee[0] = -0.12 - 0.25 * back * (1 - through)
            arm = [0.9 - 0.5 * through, -1.0 + 0.4 * through]
            elbow = [0.5, 0.7]
            lean = side * (0.16 * back - 0.34 * through) * profile
            drop = 0.03 * back * (1 - through)
        case .tackle:
            thigh[1] = 1.15
            knee[1] = 0
            thigh[0] = -0.5
            knee[0] = -0.5
            lean = -side * 0.3
            arm = [-0.6, 0.7]
        case .slide:
            let settle = min(1, prog / 0.15)
            lean = side * 1.18 * settle
            drop = 0.16 * settle
            thigh = [0.2, 0.55]
            knee = [-0.9, 0]
            arm = [-0.9, -0.4]
            elbow = [0.3, 0.3]
            lift = [1, 1]
            bob = 0
        case .down:
            lean = side * 1.45
            drop = 0.1
            thigh = [0.15, 0.4]
            knee = [-0.3, -0.7]
            arm = [-1.0, 0.4]
            lift = [1, 1]
            bob = 0
        case .recover:
            lean = side * 1.0 * (1 - prog)
            drop = 0.1 * (1 - prog)
            thigh = [0.2 * (1 - prog), 0.9 * (1 - prog)]
            knee = [-0.6 * (1 - prog), -1.2 * (1 - prog)]
            lift = [1, 1]
        case .stumble:
            lean = -side * 0.5 * sin(prog * .pi)
            arm = [1.2, -1.0]
        case .jump:
            arm = [2.3, 2.6]
            elbow = [0.3, 0.3]
            thigh = [0.3, -0.2]
            knee = [-0.7, -0.5]
            lift = [1, 1]
        case .dive:
            // The body stretches towards where the dive is going on screen.
            let dir = Projection.point(p.actionDirection)
            let aim = CGVector(dx: dir.x, dy: dir.y + Projection.ppm * 0.25)
            let stretch = min(1, prog / 0.2)
            lean = (atan2(aim.dy, aim.dx) - .pi / 2) * stretch
            arm = [3.0, 2.9]
            elbow = [0.1, 0.1]
            thigh = [0.25, -0.2]
            knee = [-0.4, -0.2]
            lift = [1, 1]
            bob = 0
        case .hold:
            arm = [1.3, 1.4]
            elbow = [0.9, 0.9]
        case .skill:
            spin = cos(prog * 2 * .pi)
            thigh[1] += 0.5 * sin(prog * .pi)
        case .shield:
            lean = side * 0.14
            arm = [-0.7, 0.9]
            thigh = [-0.35, 0.3]
            knee = [-0.2, -0.3]
        case .celebrate:
            let wave = CGFloat(sin(time * 9 + p.pos.x))
            // Not everyone celebrates alike: arms aloft, a pumped fist, or both arms out wide on the run.
            switch celebration {
            case 0:
                arm = [2.7 + wave * 0.25, 2.8 - wave * 0.25]
                elbow = [0.2, 0.2]
                bob += max(0, wave) * 0.14
            case 1:
                arm = [0.3, 2.5 + wave * 0.5]
                elbow = [0.4, 1.1 - wave * 0.4]
                bob += max(0, wave) * 0.09
            default:
                arm = [1.6 + wave * 0.12, 1.5 - wave * 0.12]
                elbow = [0.05, 0.05]
                bob += abs(wave) * 0.05
            }
        case .throwIn:
            arm = [3.0 - 1.4 * prog, 3.0 - 1.4 * prog]
            elbow = [-0.5 * (1 - prog), -0.5 * (1 - prog)]
            lean = side * 0.2 * (1 - 2 * prog)
        }

        if p.seated {
            // On the bench: thighs out in front, shins down, hands on the knees.
            // Seen from in front, a thigh pointing at the camera is only a short stub above the shin.
            thigh = [0, 0]
            knee = [0, 0]
            lift = [0.3, 0.3]
            arm = [0.1, -0.1]
            elbow = [0.25, 0.25]
            lean = 0
            bob = CGFloat(sin(time * 1.7 + p.pos.x)) * 0.006
            drop = thighLength * 0.7
        }

        // Ease every joint towards where this frame wants it. A new action still reads at once, because the
        // easing is quick; what it removes is the snap between one pose and the next.
        let dt = lastTime == 0 ? 1.0 / 60 : clamp(time - lastTime, 0, 0.1)
        lastTime = time
        let turned = CGFloat(angleDelta(lastFacing, p.facing)) / CGFloat(max(dt, 1.0 / 240))
        lastFacing = p.facing
        // Running through a turn he leans into it.
        let wantedTurn = max(-1, min(1, turned / 6)) * run
        turn += (wantedTurn - turn) * CGFloat(1 - exp(-dt * 8))
        lean += -turn * 0.16 * (1 - profile * 0.5)
        var wanted: [CGFloat] = thigh + knee + arm + elbow + [lean, drop, bob]
        let sudden = p.action == .dive || p.action == .slide || p.action == .tackle || p.action == .kick
        // The faster he runs the less the stride itself is held back: it is the change of pose that is eased.
        let ease = CGFloat(1 - exp(-dt * (sudden ? 34 : 20 + 50 * Double(run))))
        if !easedReady || dt > 0.09 {
            eased = wanted
            easedReady = true
        } else {
            for index in wanted.indices { eased[index] += (wanted[index] - eased[index]) * ease }
        }
        wanted = eased
        thigh = [wanted[0], wanted[1]]
        knee = [wanted[2], wanted[3]]
        arm = [wanted[4], wanted[5]]
        elbow = [wanted[6], wanted[7]]
        lean = wanted[8]
        drop = wanted[9]
        bob = wanted[10]

        let frontal = 1 - profile
        position = Projection.point(p.pos)
        zPosition = Projection.depth(p.pos.y)
        let lifted = CGFloat(p.height) * Projection.rise * Projection.ppm
        rig.position = CGPoint(x: 0, y: lifted + (bob - drop) * u)
        rig.zRotation = lean
        rig.setScale(heightScale)
        flip.xScale = side * (abs(spin) < 0.15 ? 0.15 * (spin < 0 ? -1 : 1) : spin)

        torso.xScale = (0.74 + 0.26 * frontal) * buildScale
        shorts.xScale = (0.8 + 0.2 * frontal) * buildScale
        backHair.isHidden = hy < 0.4
        for i in 0..<2 {
            let offset: CGFloat = i == 0 ? -1 : 1
            thighs[i].zRotation = thigh[i]
            thighs[i].yScale = lift[i]
            thighs[i].position.x = offset * 0.1 * frontal * u * buildScale
            shins[i].zRotation = knee[i]
            // The shin hangs from the thigh, so a foreshortened thigh must not shorten it too.
            shins[i].yScale = p.seated ? 1 / lift[i] : 1
            upperArms[i].zRotation = arm[i]
            upperArms[i].position.x = offset * (0.05 + 0.19 * frontal) * u * buildScale
            forearms[i].zRotation = elbow[i]
        }

        // The shadow stays on the grass and shrinks as he leaves it.
        let air = CGFloat(clamp(p.height / 2.5, 0, 1))
        shadow.setScale(1 - 0.4 * air)
        shadow.alpha = 0.75 - 0.4 * air
        let lying = min(1, abs(lean) / 1.2)
        shadow.xScale = (1 + 0.9 * lying) * (1 - 0.4 * air)
        shadow.position = CGPoint(x: -side * lying * 0.5 * u, y: 0)
        // A man off the ground, or flat on it, throws a shorter shadow.
        for cast in casts { cast.xScale = (1 - 0.5 * air) * (1 - 0.55 * lying) }
    }
}
