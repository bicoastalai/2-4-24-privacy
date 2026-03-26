import SwiftUI
import SceneKit
import TwoFourTwentyFour

/// SceneKit 3D dice view with a flat-token staging area.
///
/// Layout (nearly overhead camera, Z maps to screen Y):
///   Staging row  z = -3.5   ← flat tile tokens for kept dice
///                              slot 0 "2" · slot 1 "4" · slots 2-5 scoring
///   Rolling back z = -1.10  ← un-kept dice, back row
///   Rolling front z = +1.10 ← un-kept dice, front row
///
/// When kept:  rolling die hides (opacity → 0); its slot tile shows the face.
/// When tapped in staging: tile returns the die (opacity → 1, tile resets).
///
/// Blank dice (pre-roll, value == 0) show a ghost pip pattern so users
/// know they're looking at dice.
struct DiceSceneView: UIViewRepresentable {
    let dice: [Die]
    let rollCount: Int
    let onDieTapped: (Int) -> Void

    // MARK: - UIViewRepresentable

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.scene = buildScene()
        scnView.backgroundColor = .clear
        scnView.allowsCameraControl = false
        scnView.antialiasingMode = .multisampling4X
        scnView.isUserInteractionEnabled = true
        scnView.preferredFramesPerSecond = 60
        scnView.autoenablesDefaultLighting = false

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        scnView.addGestureRecognizer(tap)
        context.coordinator.scnView = scnView
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        let prev          = context.coordinator.dice
        let prevRollCount = context.coordinator.rollCount
        context.coordinator.dice      = dice
        context.coordinator.rollCount = rollCount
        guard let scene = uiView.scene else { return }

        let didRoll    = rollCount > prevRollCount
        let anyChanged = didRoll || zip(dice, prev).contains {
            $0.value != $1.value || $0.kept != $1.kept
        }
        guard anyChanged else { return }

        // ── Rolling dice ──────────────────────────────────────────────────
        for (i, die) in dice.enumerated() {
            guard let node = scene.rootNode.childNode(
                    withName: "die-\(i)", recursively: false) else { continue }

            let prevDie      = i < prev.count ? prev[i] : nil
            let valueChanged = prevDie?.value != die.value
            let keptChanged  = prevDie?.kept  != die.kept

            if valueChanged || keptChanged {
                if let box = node.geometry as? SCNBox {
                    box.materials = faceMaterials(for: die)
                }
            }

            // Hide rolling die when kept; un-hide when released
            if keptChanged {
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.20
                node.opacity = die.kept ? 0.0 : 1.0
                SCNTransaction.commit()
            }

            if didRoll && !die.kept && die.value > 0 {
                triggerRollAnimation(on: node, index: i)
            }
        }

        // ── Staging tiles (always at fixed positions, texture updates only) ─
        for slot in 0..<6 {
            guard let tile = scene.rootNode.childNode(
                    withName: "token-\(slot)", recursively: false) else { continue }
            let dieIdx = dieIndex(forSlot: slot, in: dice)
            if let box = tile.geometry as? SCNBox {
                if let idx = dieIdx {
                    box.materials = tokenMaterials(for: dice[idx], slot: slot)
                } else {
                    box.materials = emptyTileMaterials(slot: slot)
                }
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(dice: dice, rollCount: rollCount, onDieTapped: onDieTapped)
    }

    // MARK: - Scene

    private func buildScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear

        // Nearly overhead camera (87°). FOV = 52 on the longer dimension (height)
        // so the shorter horizontal dimension gives ~7.2 visible world units —
        // enough room for 6 compact tile tokens.
        let cam = SCNCamera()
        cam.fieldOfView = 52
        cam.zNear = 0.1; cam.zFar = 120; cam.wantsHDR = false
        let camNode = SCNNode()
        camNode.camera      = cam
        camNode.position    = SCNVector3(0, 16.0, 0.5)
        camNode.eulerAngles = SCNVector3(-1.51, 0, 0)
        scene.rootNode.addChildNode(camNode)

        // Key light — top-down, makes top face bright and readable
        scene.rootNode.addChildNode(makeLight(
            type: .directional, color: UIColor(white: 1, alpha: 1),
            intensity: 2000, euler: (-Float.pi / 2, 0, 0), shadow: true))
        // Cool side fill so pip shadows don't flatten
        scene.rootNode.addChildNode(makeLight(
            type: .directional, color: UIColor(red: 0.85, green: 0.92, blue: 1, alpha: 1),
            intensity: 480, euler: (-0.3, 0.6, 0)))
        // Generous ambient — every pip stays readable
        scene.rootNode.addChildNode(makeLight(
            type: .ambient, color: UIColor(white: 1, alpha: 1),
            intensity: 450, euler: (0, 0, 0)))

        // Staging tiles (6, always present — texture changes, position fixed)
        for s in 0..<6 {
            let tile = makeStagingTile(slot: s, die: nil)
            tile.name     = "token-\(s)"
            tile.position = SCNVector3(stagingSlotX[s], 0.0, stagingZ)
            scene.rootNode.addChildNode(tile)
        }

        // Rolling dice
        for (i, die) in dice.enumerated() {
            scene.rootNode.addChildNode(makeDieNode(index: i, die: die))
        }

        return scene
    }

    private func makeLight(type: SCNLight.LightType,
                           color: UIColor, intensity: CGFloat,
                           euler: (Float, Float, Float),
                           shadow: Bool = false) -> SCNNode {
        let l = SCNLight()
        l.type = type; l.color = color; l.intensity = intensity
        if shadow {
            l.castsShadow       = true
            l.shadowMode        = .deferred
            l.shadowColor       = UIColor(white: 0, alpha: 0.28)
            l.shadowRadius      = 3
            l.shadowSampleCount = 8
        }
        let n = SCNNode(); n.light = l
        n.eulerAngles = SCNVector3(euler.0, euler.1, euler.2)
        return n
    }

    // MARK: - Layout Constants

    /// X positions for 6 staging slots (center-to-center pitch 1.05, fits in ~7 world-unit viewport)
    private let stagingSlotX: [Float] = [-2.625, -1.575, -0.525, 0.525, 1.575, 2.625]
    /// Staging row Z — appears at top of overhead frame
    private let stagingZ:  Float = -3.50
    /// Rolling back row Z (upper half of rolling area)
    private let rollingBackZ:  Float = -1.10
    /// Rolling front row Z (lower half of rolling area)
    private let rollingFrontZ: Float =  1.10

    // MARK: - Rolling Die Node

    private func makeDieNode(index: Int, die: Die) -> SCNNode {
        let box = SCNBox(width: 1.50, height: 1.50, length: 1.50, chamferRadius: 0.22)
        box.materials = faceMaterials(for: die)
        let node = SCNNode(geometry: box)
        node.name     = "die-\(index)"
        node.position = SCNVector3(
            Float((index % 3) - 1) * 1.70,
            0.0,
            index < 3 ? rollingFrontZ : rollingBackZ
        )
        return node
    }

    // MARK: - Staging Tile Node
    //
    // Flat tiles (0.88 × 0.10 × 0.88) act as kept-die indicators.
    // They sit at fixed staging positions; only their texture updates.
    // With camera at 87° overhead the top face (index 4) is what players see.

    private func makeStagingTile(slot: Int, die: Die?) -> SCNNode {
        let box = SCNBox(width: 0.88, height: 0.10, length: 0.88, chamferRadius: 0.08)
        box.materials = die == nil ? emptyTileMaterials(slot: slot) : tokenMaterials(for: die!, slot: slot)
        return SCNNode(geometry: box)
    }

    private func tokenMaterials(for die: Die, slot: Int) -> [SCNMaterial] {
        // Top face (+Y, index 4) — die pip face texture
        let topMat = SCNMaterial()
        topMat.diffuse.contents  = Self.faceTexture(value: die.value,
                                                    isQualifier: die.value == 2 || die.value == 4,
                                                    isKept: true)
        topMat.specular.contents = UIColor(white: 0.6, alpha: 1)
        topMat.shininess         = 60
        topMat.lightingModel     = .phong

        // Side faces — qualifier gold or neutral
        let sideMat = SCNMaterial()
        let isQualValue = die.value == 2 || die.value == 4
        sideMat.diffuse.contents  = isQualValue
            ? UIColor(red: 0.90, green: 0.68, blue: 0.10, alpha: 1)
            : UIColor(white: 0.78, alpha: 1)
        sideMat.lightingModel     = .phong
        sideMat.specular.contents = UIColor(white: 0.3, alpha: 1)
        sideMat.shininess         = 30

        // SCNBox material order: front(+Z), right(+X), back(-Z), left(-X), top(+Y), bottom(-Y)
        return [sideMat, sideMat, sideMat, sideMat, topMat, sideMat]
    }

    private func emptyTileMaterials(slot: Int) -> [SCNMaterial] {
        let isQualSlot = slot < 2
        let topMat = SCNMaterial()
        topMat.diffuse.contents  = Self.emptySlotTexture(slot: slot)
        topMat.lightingModel     = .constant   // unlit so faint label stays readable

        let sideMat = SCNMaterial()
        sideMat.diffuse.contents  = isQualSlot
            ? UIColor(red: 0.90, green: 0.68, blue: 0.10, alpha: 0.55)
            : UIColor(white: 0.55, alpha: 0.45)
        sideMat.lightingModel     = .constant

        return [sideMat, sideMat, sideMat, sideMat, topMat, sideMat]
    }

    // MARK: - Slot Assignment
    //
    //   Slot 0 → first kept die with value 2  (qualifier)
    //   Slot 1 → first kept die with value 4  (qualifier)
    //   Slots 2-5 → remaining kept dice in die-index order

    private func stagingSlot(for dieIndex: Int, in dice: [Die]) -> Int? {
        guard dice[dieIndex].kept else { return nil }
        let kept = dice.indices.filter { dice[$0].kept }
        let v    = dice[dieIndex].value

        if v == 2, let first = kept.first(where: { dice[$0].value == 2 }),
           first == dieIndex { return 0 }
        if v == 4, let first = kept.first(where: { dice[$0].value == 4 }),
           first == dieIndex { return 1 }

        let qualTwo  = kept.first(where: { dice[$0].value == 2 })
        let qualFour = kept.first(where: { dice[$0].value == 4 })
        let quals    = Set([qualTwo, qualFour].compactMap { $0 })
        let scoring  = kept.filter { !quals.contains($0) }.sorted()
        if let pos = scoring.firstIndex(of: dieIndex) { return 2 + pos }
        return nil
    }

    /// Reverse lookup: which die index (if any) occupies staging slot `slot`?
    private func dieIndex(forSlot slot: Int, in dice: [Die]) -> Int? {
        dice.indices.first { stagingSlot(for: $0, in: dice) == slot }
    }

    // MARK: - Face Materials (rolling dice)
    //
    // SCNBox material index:  0 Front(+Z)  1 Right(+X)  2 Back(-Z)
    //                         3 Left(-X)   4 Top(+Y)←value  5 Bottom(-Y)
    // die.value always goes to index 4 (top face) — what the overhead camera reads.

    private func faceMaterials(for die: Die) -> [SCNMaterial] {
        if die.value == 0 { return Array(repeating: blankMaterial(), count: 6) }

        let v = die.value
        let faceValues: [Int]
        switch v {
        case 1: faceValues = [2, 3, 5, 4, 1, 6]
        case 2: faceValues = [1, 3, 6, 4, 2, 5]
        case 3: faceValues = [2, 1, 5, 6, 3, 4]
        case 4: faceValues = [2, 6, 5, 1, 4, 3]
        case 5: faceValues = [1, 3, 6, 4, 5, 2]
        case 6: faceValues = [2, 3, 5, 4, 6, 1]
        default: faceValues = [2, 3, 5, 4, 1, 6]
        }

        return faceValues.map { faceVal in
            let mat     = SCNMaterial()
            let isTop   = (faceVal == v)
            let isQual  = die.isQualifier && isTop
            let qualKey = (v == 1) ? false : isQual
            mat.diffuse.contents  = Self.faceTexture(value: faceVal, isQualifier: qualKey, isKept: die.kept)
            mat.specular.contents = UIColor(white: 0.90, alpha: 1)
            mat.shininess         = 90
            mat.lightingModel     = .phong
            mat.fresnelExponent   = 1.2
            return mat
        }
    }

    private func blankMaterial() -> SCNMaterial {
        let mat = SCNMaterial()
        // Ghost pip pattern so players know these are dice before the first roll
        mat.diffuse.contents  = Self.blankFaceImage()
        mat.specular.contents = UIColor(white: 0.88, alpha: 1)
        mat.shininess = 90; mat.lightingModel = .phong
        return mat
    }

    // MARK: - Texture Generation (all cached)

    private static var textureCache:     [String: UIImage] = [:]
    private static var emptySlotCache:   [Int: UIImage]    = [:]
    private static var blankFaceCache:   UIImage?

    static func faceTexture(value: Int, isQualifier: Bool, isKept: Bool) -> UIImage {
        let qualKey = (value == 1) ? false : isQualifier
        let key     = "\(value)-\(qualKey)-\(isKept)"
        if let cached = textureCache[key] { return cached }
        let img = renderFace(value: value, isQualifier: qualKey, isKept: isKept)
        textureCache[key] = img
        return img
    }

    private static func blankFaceImage() -> UIImage {
        if let cached = blankFaceCache { return cached }
        let sz: CGFloat = 512
        let img = UIGraphicsImageRenderer(size: CGSize(width: sz, height: sz)).image { _ in
            let ctx = UIGraphicsGetCurrentContext()!
            // White die face
            ctx.setFillColor(UIColor(red: 0.975, green: 0.975, blue: 0.975, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: sz, height: sz))
            // Ghost 6-pip positions — extremely faint so players know it's a die face
            let r: CGFloat = 44; let m: CGFloat = 102; let c = sz / 2
            let positions: [CGPoint] = [
                CGPoint(x: m, y: m), CGPoint(x: sz-m, y: m),
                CGPoint(x: m, y: c), CGPoint(x: sz-m, y: c),
                CGPoint(x: m, y: sz-m), CGPoint(x: sz-m, y: sz-m)
            ]
            ctx.setFillColor(UIColor(white: 0.55, alpha: 0.13).cgColor)
            for p in positions {
                ctx.fillEllipse(in: CGRect(x: p.x-r, y: p.y-r, width: r*2, height: r*2))
            }
        }
        blankFaceCache = img
        return img
    }

    /// Texture for an empty staging slot tile top face.
    private static func emptySlotTexture(slot: Int) -> UIImage {
        if let cached = emptySlotCache[slot] { return cached }
        let sz: CGFloat = 256
        let img = UIGraphicsImageRenderer(size: CGSize(width: sz, height: sz)).image { _ in
            let ctx = UIGraphicsGetCurrentContext()!
            let isQual = slot < 2
            // Background
            let bg: UIColor = isQual
                ? UIColor(red: 0.96, green: 0.78, blue: 0.18, alpha: 0.65)
                : UIColor(white: 0.78, alpha: 0.30)
            ctx.setFillColor(bg.cgColor)
            let path = UIBezierPath(roundedRect: CGRect(x: 4, y: 4, width: sz-8, height: sz-8), cornerRadius: 18)
            ctx.addPath(path.cgPath); ctx.fillPath()
            // Qualifier label
            if isQual {
                let label = slot == 0 ? "2" : "4"
                let font  = UIFont.systemFont(ofSize: 96, weight: .black)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font, .foregroundColor: UIColor(white: 0.2, alpha: 0.5)
                ]
                let ts = (label as NSString).size(withAttributes: attrs)
                (label as NSString).draw(
                    at: CGPoint(x: (sz-ts.width)/2, y: (sz-ts.height)/2 + 4),
                    withAttributes: attrs)
            } else {
                // Subtle center dot
                ctx.setFillColor(UIColor(white: 0.6, alpha: 0.18).cgColor)
                let r: CGFloat = 16
                ctx.fillEllipse(in: CGRect(x: sz/2-r, y: sz/2-r, width: r*2, height: r*2))
            }
        }
        emptySlotCache[slot] = img
        return img
    }

    private static func renderFace(value: Int, isQualifier: Bool, isKept: Bool) -> UIImage {
        let sz: CGFloat = 512
        return UIGraphicsImageRenderer(size: CGSize(width: sz, height: sz)).image { _ in
            let ctx = UIGraphicsGetCurrentContext()!
            let bg: UIColor = isQualifier
                ? UIColor(red: 1.00, green: 0.96, blue: 0.84, alpha: 1)
                : UIColor(red: 0.975, green: 0.975, blue: 0.975, alpha: 1)
            ctx.setFillColor(bg.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: sz, height: sz))

            let pipColor: UIColor
            if value == 1 {
                pipColor = UIColor(red: 0.82, green: 0.07, blue: 0.07, alpha: 1)
            } else if isQualifier {
                pipColor = UIColor(red: 0.06, green: 0.36, blue: 0.92, alpha: 1)
            } else {
                pipColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1)
            }

            let r: CGFloat = 46; let m: CGFloat = 102; let c: CGFloat = sz / 2
            let positions: [CGPoint]
            switch value {
            case 1: positions = [CGPoint(x: c, y: c)]
            case 2: positions = [CGPoint(x: m, y: m), CGPoint(x: sz-m, y: sz-m)]
            case 3: positions = [CGPoint(x: m, y: m), CGPoint(x: c, y: c), CGPoint(x: sz-m, y: sz-m)]
            case 4: positions = [CGPoint(x: m, y: m), CGPoint(x: sz-m, y: m),
                                 CGPoint(x: m, y: sz-m), CGPoint(x: sz-m, y: sz-m)]
            case 5: positions = [CGPoint(x: m, y: m), CGPoint(x: sz-m, y: m),
                                 CGPoint(x: c, y: c),
                                 CGPoint(x: m, y: sz-m), CGPoint(x: sz-m, y: sz-m)]
            case 6: positions = [CGPoint(x: m, y: m), CGPoint(x: sz-m, y: m),
                                 CGPoint(x: m, y: c), CGPoint(x: sz-m, y: c),
                                 CGPoint(x: m, y: sz-m), CGPoint(x: sz-m, y: sz-m)]
            default: positions = []
            }
            for p in positions {
                ctx.setFillColor(UIColor(white: 0, alpha: 0.13).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x-r+2, y: p.y-r+4, width: r*2, height: r*2))
                ctx.setFillColor(pipColor.cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x-r, y: p.y-r, width: r*2, height: r*2))
                ctx.setFillColor(UIColor(white: 1, alpha: 0.20).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x-r*0.38, y: p.y-r*0.52,
                                           width: r*0.55, height: r*0.38))
            }
        }
    }

    // MARK: - Roll Animation

    private func triggerRollAnimation(on node: SCNNode, index: Int) {
        node.removeAllActions()
        let rx = CGFloat(Float.random(in: .pi * 5 ... .pi * 10))
        let ry = CGFloat(Float.random(in: .pi * 5 ... .pi * 10))
        let rz = CGFloat(Float.random(in: .pi * 3 ... .pi * 6))
        let spin = SCNAction.rotateBy(x: rx, y: ry, z: rz, duration: 0.55)
        spin.timingMode = .easeOut
        let liftH = CGFloat(Float.random(in: 1.8 ... 2.8))
        let up    = SCNAction.moveBy(x: 0, y: liftH, z: 0, duration: 0.24)
        let down  = SCNAction.moveBy(x: 0, y: -liftH, z: 0, duration: 0.31)
        up.timingMode = .easeOut; down.timingMode = .easeIn
        // Direct Euler reset guarantees +Y face is always upward after landing
        let snapFlat = SCNAction.run { n in n.eulerAngles = SCNVector3Zero }
        let squish   = SCNAction.scale(to: 1.12, duration: 0.06)
        let unsquish = SCNAction.scale(to: 1.00, duration: 0.18)
        squish.timingMode = .easeIn; unsquish.timingMode = .easeOut
        node.runAction(SCNAction.sequence([
            SCNAction.group([spin, SCNAction.sequence([up, down])]),
            snapFlat,
            SCNAction.sequence([squish, unsquish])
        ]))
    }

    // MARK: - Coordinator

    class Coordinator: NSObject {
        var dice: [Die]
        var rollCount: Int
        let onDieTapped: (Int) -> Void
        weak var scnView: SCNView?

        private let tapHaptic = UIImpactFeedbackGenerator(style: .medium)

        init(dice: [Die], rollCount: Int, onDieTapped: @escaping (Int) -> Void) {
            self.dice = dice; self.rollCount = rollCount; self.onDieTapped = onDieTapped
            tapHaptic.prepare()
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let scnView = gesture.view as? SCNView else { return }
            let hits = scnView.hitTest(gesture.location(in: scnView), options: [
                .searchMode: SCNHitTestSearchMode.all.rawValue,
                .boundingBoxOnly: false
            ])
            let root = scnView.scene?.rootNode
            for hit in hits {
                var node: SCNNode? = hit.node
                while let n = node, n.parent != root, n.parent != nil { node = n.parent }
                guard let name = node?.name else { continue }

                if name.hasPrefix("die-"),
                   let idx = Int(name.components(separatedBy: "-").last ?? "") {
                    // Only tappable when un-kept and has a value
                    guard !dice[idx].kept, dice[idx].value > 0 else { continue }
                    tapHaptic.impactOccurred()
                    onDieTapped(idx)
                    return
                }

                if name.hasPrefix("token-"),
                   let slot = Int(name.components(separatedBy: "-").last ?? "") {
                    // Find which die is in this staging slot and un-keep it
                    if let idx = dieIndexForSlot(slot) {
                        tapHaptic.impactOccurred()
                        onDieTapped(idx)
                    }
                    return
                }
            }
        }

        /// Which die index occupies `slot`? Mirrors DiceSceneView.stagingSlot(for:in:).
        func dieIndexForSlot(_ slot: Int) -> Int? {
            dice.indices.first { stagingSlot(for: $0) == slot }
        }

        private func stagingSlot(for dieIndex: Int) -> Int? {
            guard dice[dieIndex].kept else { return nil }
            let kept = dice.indices.filter { dice[$0].kept }
            let v    = dice[dieIndex].value
            if v == 2, let first = kept.first(where: { dice[$0].value == 2 }),
               first == dieIndex { return 0 }
            if v == 4, let first = kept.first(where: { dice[$0].value == 4 }),
               first == dieIndex { return 1 }
            let qualTwo  = kept.first(where: { dice[$0].value == 2 })
            let qualFour = kept.first(where: { dice[$0].value == 4 })
            let quals    = Set([qualTwo, qualFour].compactMap { $0 })
            let scoring  = kept.filter { !quals.contains($0) }.sorted()
            if let pos = scoring.firstIndex(of: dieIndex) { return 2 + pos }
            return nil
        }
    }
}
