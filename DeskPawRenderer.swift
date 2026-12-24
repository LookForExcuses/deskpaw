import SwiftUI
import SceneKit
import AppKit

// MARK: - Passive / Orbit-Aware SCNView

final class DeskPawSCNView: SCNView {
    var allowOrbitDrag: Bool = false
    var onOrbitDelta: ((Double, Double) -> Void)?
    var onTapCat: (() -> Void)?

    private var dragStart: NSPoint = .zero
    private var moved: Bool = false

    override func hitTest(_ point: NSPoint) -> NSView? {
        allowOrbitDrag ? super.hitTest(point) : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        dragStart = event.locationInWindow
        moved = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard allowOrbitDrag else { return }
        let cur = event.locationInWindow
        let dx = Double(cur.x - dragStart.x)
        let dy = Double(cur.y - dragStart.y)
        if abs(dx) > 1.5 || abs(dy) > 1.5 {
            moved = true
        }
        dragStart = cur
        onOrbitDelta?(dx * 0.009, -dy * 0.007)
    }

    override func mouseUp(with event: NSEvent) {
        if !moved {
            onTapCat?()
        }
    }
}

// MARK: - SwiftUI Entry Point (3D SceneKit View)

public struct DeskPawSceneView: View {
    @ObservedObject public var prefs: DeskPawPreferences
    @ObservedObject public var engine: DeskPawStateEngine
    public var interactive: Bool
    public var previewScale: CGFloat
    public var allowOrbit: Bool

    public static let baseSize = CGSize(width: 340, height: 270)

    public init(
        prefs: DeskPawPreferences,
        engine: DeskPawStateEngine,
        interactive: Bool = true,
        previewScale: CGFloat = 1.0,
        allowOrbit: Bool = false
    ) {
        self.prefs = prefs
        self.engine = engine
        self.interactive = interactive
        self.previewScale = previewScale
        self.allowOrbit = allowOrbit
    }

    public var body: some View {
        ZStack {
            if prefs.greenScreenMode {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(red: 0.0, green: 0.72, blue: 0.25))
            }

            DeskPawSceneKitRepresentable(
                prefs: prefs,
                engine: engine,
                allowOrbit: allowOrbit
            )
        }
        .frame(
            width: Self.baseSize.width * previewScale,
            height: Self.baseSize.height * previewScale
        )
        .opacity(prefs.opacity)
    }
}

private struct DeskPawSceneKitRepresentable: NSViewRepresentable {
    @ObservedObject var prefs: DeskPawPreferences
    @ObservedObject var engine: DeskPawStateEngine
    var allowOrbit: Bool

    func makeCoordinator() -> DeskPaw3DCoordinator {
        DeskPaw3DCoordinator()
    }

    func makeNSView(context: Context) -> DeskPawSCNView {
        let view = DeskPawSCNView(frame: .zero, options: nil)
        view.wantsLayer = true
        view.layer?.isOpaque = false
        view.layer?.backgroundColor = NSColor.clear.cgColor
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        view.allowOrbitDrag = allowOrbit
        view.onOrbitDelta = { [weak prefs] dYaw, dPitch in
            guard let prefs else { return }
            prefs.cameraYaw = min(max(prefs.cameraYaw + dYaw, -0.75), 0.75)
            prefs.cameraPitch = min(max(prefs.cameraPitch + dPitch, -0.35), 0.45)
        }
        view.onTapCat = { [weak engine] in
            engine?.triggerHeadPat()
        }

        context.coordinator.buildSceneIfNeeded(on: view)
        context.coordinator.sync(prefs: prefs, engine: engine)
        return view
    }

    func updateNSView(_ nsView: DeskPawSCNView, context: Context) {
        nsView.allowOrbitDrag = allowOrbit
        context.coordinator.sync(prefs: prefs, engine: engine)
    }
}

// MARK: - Procedural 3D Geometries & Materials

private enum CatShaderModifiers {
    static let rimFragment = """
    #pragma arguments
    float4 rimColor;
    #pragma body
    float ndotv = clamp(dot(normalize(_surface.normal), normalize(_surface.view)), 0.0, 1.0);
    float rim = pow(1.0 - ndotv, 2.5);
    _output.color.rgb += rimColor.rgb * rim * 0.56;
    """

    static let outlineGeometry = """
    #pragma body
    _geometry.position.xyz += normalize(_geometry.normal) * 0.036;
    """
}

private enum Cat3DMaterials {
    static func furMaterial(
        texture: NSImage?,
        color: NSColor,
        rimColor: NSColor,
        roughness: CGFloat = 0.78
    ) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        if let texture {
            m.diffuse.contents = texture
        } else {
            m.diffuse.contents = color
        }
        m.specular.contents = NSColor(white: 0.08, alpha: 1.0)
        m.shininess = 0.08
        m.fresnelExponent = 1.8
        m.shaderModifiers = [.fragment: CatShaderModifiers.rimFragment]
        let vec = SCNVector4(rimColor.redComponent, rimColor.greenComponent, rimColor.blueComponent, 1.0)
        m.setValue(NSValue(scnVector4: vec), forKey: "rimColor")
        return m
    }

    static func stickerHullMaterial() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = NSColor.white
        m.cullMode = .front
        m.isDoubleSided = false
        m.shaderModifiers = [.geometry: CatShaderModifiers.outlineGeometry]
        return m
    }

    static func mattePlastic(_ color: NSColor, emission: NSColor? = nil) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = color
        m.specular.contents = NSColor(white: 0.32, alpha: 1.0)
        m.shininess = 0.28
        if let emission {
            m.emission.contents = emission
        }
        return m
    }

    static func glossy(_ color: NSColor, emission: NSColor? = nil) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = color
        m.specular.contents = NSColor.white
        m.shininess = 0.85
        if let emission {
            m.emission.contents = emission
        }
        return m
    }

    static func goldMetal() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = NSColor(calibratedRed: 0.96, green: 0.78, blue: 0.28, alpha: 1.0)
        m.specular.contents = NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.78, alpha: 1.0)
        m.shininess = 0.92
        return m
    }
}

private enum Cat3DShapes {
    static func catEarGeometry(width: CGFloat = 0.36, height: CGFloat = 0.42, depth: CGFloat = 0.14) -> SCNGeometry {
        let path = NSBezierPath()
        let hw = width * 0.5
        path.move(to: NSPoint(x: -hw, y: 0))
        path.curve(
            to: NSPoint(x: 0, y: height),
            controlPoint1: NSPoint(x: -hw * 0.92, y: height * 0.45),
            controlPoint2: NSPoint(x: -hw * 0.24, y: height)
        )
        path.curve(
            to: NSPoint(x: hw, y: 0),
            controlPoint1: NSPoint(x: hw * 0.24, y: height),
            controlPoint2: NSPoint(x: hw * 0.92, y: height * 0.45)
        )
        path.curve(
            to: NSPoint(x: -hw, y: 0),
            controlPoint1: NSPoint(x: hw * 0.4, y: -height * 0.08),
            controlPoint2: NSPoint(x: -hw * 0.4, y: -height * 0.08)
        )
        path.close()
        let shape = SCNShape(path: path, extrusionDepth: depth)
        shape.chamferRadius = 0.042
        return shape
    }

    static func noseGeometry() -> SCNGeometry {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: -0.055, y: 0.032))
        path.curve(
            to: NSPoint(x: 0.055, y: 0.032),
            controlPoint1: NSPoint(x: -0.02, y: 0.046),
            controlPoint2: NSPoint(x: 0.02, y: 0.046)
        )
        path.curve(
            to: NSPoint(x: 0, y: -0.038),
            controlPoint1: NSPoint(x: 0.055, y: -0.005),
            controlPoint2: NSPoint(x: 0.022, y: -0.038)
        )
        path.curve(
            to: NSPoint(x: -0.055, y: 0.032),
            controlPoint1: NSPoint(x: -0.022, y: -0.038),
            controlPoint2: NSPoint(x: -0.055, y: -0.005)
        )
        path.close()
        let shape = SCNShape(path: path, extrusionDepth: 0.045)
        shape.chamferRadius = 0.015
        return shape
    }

    static func heartGeometry(scale: CGFloat = 0.22) -> SCNGeometry {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 0, y: -0.52 * scale))
        path.curve(
            to: NSPoint(x: -0.60 * scale, y: 0.16 * scale),
            controlPoint1: NSPoint(x: -0.38 * scale, y: -0.26 * scale),
            controlPoint2: NSPoint(x: -0.62 * scale, y: -0.04 * scale)
        )
        path.curve(
            to: NSPoint(x: 0, y: 0.20 * scale),
            controlPoint1: NSPoint(x: -0.58 * scale, y: 0.58 * scale),
            controlPoint2: NSPoint(x: -0.14 * scale, y: 0.54 * scale)
        )
        path.curve(
            to: NSPoint(x: 0.60 * scale, y: 0.16 * scale),
            controlPoint1: NSPoint(x: 0.14 * scale, y: 0.54 * scale),
            controlPoint2: NSPoint(x: 0.58 * scale, y: 0.58 * scale)
        )
        path.curve(
            to: NSPoint(x: 0, y: -0.52 * scale),
            controlPoint1: NSPoint(x: 0.62 * scale, y: -0.04 * scale),
            controlPoint2: NSPoint(x: 0.38 * scale, y: -0.26 * scale)
        )
        path.close()
        let shape = SCNShape(path: path, extrusionDepth: 0.045)
        shape.chamferRadius = 0.008
        return shape
    }

    static func starGeometry(outer: CGFloat = 0.08, inner: CGFloat = 0.036, points: Int = 5) -> SCNGeometry {
        let path = NSBezierPath()
        let total = points * 2
        for i in 0..<total {
            let r = (i % 2 == 0) ? outer : inner
            let a = CGFloat(i) * .pi / CGFloat(points) - .pi * 0.5
            let pt = NSPoint(x: cos(a) * r, y: sin(a) * r)
            if i == 0 { path.move(to: pt) } else { path.line(to: pt) }
        }
        path.close()
        let shape = SCNShape(path: path, extrusionDepth: 0.025)
        shape.chamferRadius = 0.008
        return shape
    }

    static func shieldGeometry() -> SCNGeometry {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 0, y: 0.14))
        path.line(to: NSPoint(x: 0.11, y: 0.09))
        path.curve(
            to: NSPoint(x: 0, y: -0.14),
            controlPoint1: NSPoint(x: 0.11, y: -0.04),
            controlPoint2: NSPoint(x: 0.05, y: -0.11)
        )
        path.curve(
            to: NSPoint(x: -0.11, y: 0.09),
            controlPoint1: NSPoint(x: -0.05, y: -0.11),
            controlPoint2: NSPoint(x: -0.11, y: -0.04)
        )
        path.close()
        let shape = SCNShape(path: path, extrusionDepth: 0.035)
        shape.chamferRadius = 0.01
        return shape
    }
}

// MARK: - Procedural Fur & Keycap Texture Cache

private final class CatTextureCache {
    private var lastPalette: CatPalette?
    private var cachedHeadTex: NSImage?
    private var cachedTorsoTex: NSImage?
    private var keycapImages: [String: NSImage] = [:]
    private var zzzImage: NSImage?

    func headTexture(for pal: CatPalette) -> NSImage {
        if lastPalette == pal, let cachedHeadTex {
            return cachedHeadTex
        }
        rebuildCoatTextures(for: pal)
        return cachedHeadTex!
    }

    func torsoTexture(for pal: CatPalette) -> NSImage {
        if lastPalette == pal, let cachedTorsoTex {
            return cachedTorsoTex
        }
        rebuildCoatTextures(for: pal)
        return cachedTorsoTex!
    }

    private func rebuildCoatTextures(for pal: CatPalette) {
        lastPalette = pal
        cachedHeadTex = renderHeadTexture(pal: pal)
        cachedTorsoTex = renderTorsoTexture(pal: pal)
    }

    private func renderHeadTexture(pal: CatPalette) -> NSImage {
        let size = NSSize(width: 256, height: 128)
        let img = NSImage(size: size)
        img.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            img.unlockFocus()
            return img
        }
        let w = size.width
        let h = size.height

        // Base fur across spherical UV (u = 0.5 is front face!)
        ctx.setFillColor(pal.fur.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        let frontX = w * 0.5
        let midY = h * 0.5

        switch pal.pattern {
        case .pointed:
            // Soft radial mask centered at front face u=0.5, v=0.45
            let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [pal.accent.cgColor, pal.fur.cgColor] as CFArray,
                locations: [0.0, 1.0]
            )!
            ctx.drawRadialGradient(
                grad,
                startCenter: CGPoint(x: frontX, y: midY * 0.92),
                startRadius: 4,
                endCenter: CGPoint(x: frontX, y: midY * 0.92),
                endRadius: 44,
                options: []
            )
        case .tuxedo, .bicolor:
            // Cute white triangle blaze between eyes & lower cheeks
            ctx.setFillColor(pal.belly.cgColor)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: frontX, y: h * 0.62))
            path.addQuadCurve(to: CGPoint(x: frontX - 38, y: h * 0.14), control: CGPoint(x: frontX - 18, y: h * 0.42))
            path.addLine(to: CGPoint(x: frontX + 38, y: h * 0.14))
            path.addQuadCurve(to: CGPoint(x: frontX, y: h * 0.62), control: CGPoint(x: frontX + 18, y: h * 0.42))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.fillPath()
        case .tabby:
            // Classic forehead M-stripes + cheek stripes
            ctx.setStrokeColor(pal.accent.cgColor)
            ctx.setLineWidth(4.5)
            ctx.setLineCap(.round)
            for dx in [-14.0, 0.0, 14.0] {
                ctx.move(to: CGPoint(x: frontX + dx, y: h * 0.72))
                ctx.addLine(to: CGPoint(x: frontX + dx * 0.7, y: h * 0.88))
                ctx.strokePath()
            }
            for side in [-1.0, 1.0] {
                for row in [0.46, 0.36] {
                    ctx.move(to: CGPoint(x: frontX + side * 26, y: h * row))
                    ctx.addLine(to: CGPoint(x: frontX + side * 52, y: h * (row + 0.04)))
                    ctx.strokePath()
                }
            }
        case .calico:
            ctx.setFillColor(pal.accent.cgColor)
            ctx.fillEllipse(in: CGRect(x: frontX - 54, y: h * 0.48, width: 46, height: 42))
            ctx.setFillColor(NSColor(calibratedRed: 0.15, green: 0.14, blue: 0.17, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: frontX + 10, y: h * 0.52, width: 44, height: 38))
        case .tortoiseshell:
            ctx.setFillColor(pal.accent.cgColor)
            for (ox, oy, rw, rh) in [(-32.0, 0.52, 32.0, 26.0), (14.0, 0.40, 28.0, 22.0), (-8.0, 0.72, 24.0, 18.0)] {
                ctx.fillEllipse(in: CGRect(x: frontX + ox, y: h * oy, width: rw, height: rh))
            }
        case .shaded:
            let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [pal.accent.cgColor, pal.fur.cgColor] as CFArray,
                locations: [0.0, 1.0]
            )!
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: 0), options: [])
        default:
            break
        }

        // Soft rosy cheek blush on front UV
        ctx.setFillColor(pal.earInner.nsColor.withAlphaComponent(0.30).cgColor)
        ctx.fillEllipse(in: CGRect(x: frontX - 30, y: h * 0.35, width: 15, height: 9))
        ctx.fillEllipse(in: CGRect(x: frontX + 15, y: h * 0.35, width: 15, height: 9))

        img.unlockFocus()
        return img
    }

    private func renderTorsoTexture(pal: CatPalette) -> NSImage {
        let size = NSSize(width: 256, height: 128)
        let img = NSImage(size: size)
        img.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            img.unlockFocus()
            return img
        }
        let w = size.width
        let h = size.height
        ctx.setFillColor(pal.fur.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        let frontX = w * 0.5
        if pal.pattern == .tuxedo || pal.pattern == .bicolor || pal.pattern == .calico {
            ctx.setFillColor(pal.belly.cgColor)
            ctx.fillEllipse(in: CGRect(x: frontX - 36, y: h * 0.08, width: 72, height: h * 0.78))
        } else if pal.pattern == .tabby {
            ctx.setStrokeColor(pal.accent.cgColor)
            ctx.setLineWidth(6)
            ctx.setLineCap(.round)
            for xOff in stride(from: 24.0, through: w - 24.0, by: 28.0) {
                if abs(xOff - frontX) > 22 {
                    ctx.move(to: CGPoint(x: xOff, y: h * 0.2))
                    ctx.addLine(to: CGPoint(x: xOff + 8, y: h * 0.8))
                    ctx.strokePath()
                }
            }
        } else if pal.pattern == .tortoiseshell {
            ctx.setFillColor(pal.accent.cgColor)
            for i in 0..<8 {
                let x = CGFloat((i * 37) % 210) + 20
                let y = CGFloat((i * 23) % 70) + 18
                ctx.fillEllipse(in: CGRect(x: x, y: y, width: 26, height: 20))
            }
        }
        img.unlockFocus()
        return img
    }

    func keycapTopTexture(label: String, isAccent: Bool, accentColor: NSColor) -> NSImage {
        let key = "\(label)|\(isAccent)|\(accentColor.description)"
        if let hit = keycapImages[key] { return hit }

        let size = NSSize(width: 96, height: 96)
        let img = NSImage(size: size)
        img.lockFocus()
        let bg = isAccent ? accentColor : NSColor(calibratedRed: 0.14, green: 0.15, blue: 0.19, alpha: 1.0)
        bg.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 96, height: 96), xRadius: 16, yRadius: 16).fill()

        NSColor.white.withAlphaComponent(0.18).setStroke()
        let border = NSBezierPath(roundedRect: NSRect(x: 4, y: 4, width: 88, height: 88), xRadius: 14, yRadius: 14)
        border.lineWidth = 3
        border.stroke()

        let textColor = (isAccent && accentColor.brightnessComponent > 0.72) ? NSColor.black : NSColor.white
        let font = NSFont.monospacedSystemFont(ofSize: label.count > 1 ? 26 : 38, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor
        ]
        let str = NSAttributedString(string: label, attributes: attrs)
        let strSize = str.size()
        str.draw(at: NSPoint(x: (96 - strSize.width) * 0.5, y: (96 - strSize.height) * 0.5))
        img.unlockFocus()

        if keycapImages.count > 64 { keycapImages.removeAll() }
        keycapImages[key] = img
        return img
    }

    func sleepZzzTexture() -> NSImage {
        if let zzzImage { return zzzImage }
        let size = NSSize(width: 140, height: 80)
        let img = NSImage(size: size)
        img.lockFocus()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 36, weight: .heavy),
            .foregroundColor: NSColor(calibratedRed: 0.75, green: 0.85, blue: 1.0, alpha: 0.96)
        ]
        NSAttributedString(string: "Z z z", attributes: attrs).draw(at: NSPoint(x: 24, y: 18))
        img.unlockFocus()
        zzzImage = img
        return img
    }

    func drawingCanvasTexture(trail: [DrawPoint]) -> NSImage {
        let size = NSSize(width: 240, height: 150)
        let img = NSImage(size: size)
        img.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            img.unlockFocus()
            return img
        }
        ctx.setFillColor(NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.94).cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))

        // Subtle grid
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.08).cgColor)
        ctx.setLineWidth(1)
        for gx in stride(from: 24.0, through: 216.0, by: 24.0) {
            ctx.move(to: CGPoint(x: gx, y: 0))
            ctx.addLine(to: CGPoint(x: gx, y: size.height))
        }
        for gy in stride(from: 25.0, through: 125.0, by: 25.0) {
            ctx.move(to: CGPoint(x: 0, y: gy))
            ctx.addLine(to: CGPoint(x: size.width, y: gy))
        }
        ctx.strokePath()

        if trail.count >= 2 {
            ctx.setStrokeColor(NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.25, alpha: 1.0).cgColor)
            ctx.setLineWidth(4.5)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            for (idx, pt) in trail.enumerated() {
                let p = CGPoint(x: 16 + pt.x * (size.width - 32), y: 16 + (1.0 - pt.y) * (size.height - 32))
                if idx == 0 || pt.isBreak {
                    ctx.move(to: p)
                } else {
                    ctx.addLine(to: p)
                }
            }
            ctx.strokePath()
        }
        img.unlockFocus()
        return img
    }
}

// MARK: - 3D SceneKit Coordinator & Rig

@MainActor
private final class DeskPaw3DCoordinator {
    private let scene = SCNScene()
    private let texCache = CatTextureCache()

    // Camera Rig
    private let cameraOrbitPivot = SCNNode()
    private let cameraNode = SCNNode()

    // Root Cat Rig
    private let catRoot = SCNNode()
    private let torsoPivot = SCNNode()
    private let torsoNode = SCNNode()
    private let torsoLowerNode = SCNNode()
    private let bellyNode = SCNNode()

    // Head & Face
    private let neckPivot = SCNNode()
    private let headNode = SCNNode()
    private let muzzleL = SCNNode()
    private let muzzleR = SCNNode()
    private let noseNode = SCNNode()
    private var whiskerNodes: [SCNNode] = []

    // Ears
    private let leftEarPivot = SCNNode()
    private let rightEarPivot = SCNNode()
    private let leftEarOuter = SCNNode()
    private let rightEarOuter = SCNNode()
    private let leftEarInner = SCNNode()
    private let rightEarInner = SCNNode()
    private let leftEarTuft = SCNNode()
    private let rightEarTuft = SCNNode()
    private let leftFoldEar = SCNNode()
    private let rightFoldEar = SCNNode()

    // Eyes
    private let leftEyePivot = SCNNode()
    private let rightEyePivot = SCNNode()
    private let leftPupilGroup = SCNNode()
    private let rightPupilGroup = SCNNode()
    private let leftIrisNode = SCNNode()
    private let rightIrisNode = SCNNode()
    private let leftPupilCore = SCNNode()
    private let rightPupilCore = SCNNode()
    private let leftUpperLid = SCNNode()
    private let rightUpperLid = SCNNode()
    private let leftLowerLid = SCNNode()
    private let rightLowerLid = SCNNode()
    private let leftHappyArc = SCNNode()
    private let rightHappyArc = SCNNode()

    // Arms & Paws (Shoulder -> Forearm -> Paw)
    private let leftShoulderPivot = SCNNode()
    private let leftForearmNode = SCNNode()
    private let leftPawNode = SCNNode()
    private let leftPawTipNode = SCNNode()
    private let stylusNode = SCNNode()

    private let rightShoulderPivot = SCNNode()
    private let rightForearmNode = SCNNode()
    private let rightPawNode = SCNNode()
    private let rightPawTipNode = SCNNode()

    // 6-Segment Tail
    private var tailSegments: [SCNNode] = []
    private var tailGeometryNodes: [SCNNode] = []
    private let tailCharmRoot = SCNNode()
    private let bellNode = SCNNode()
    private let bowNode = SCNNode()
    private let starCharmNode = SCNNode()

    // Accessories
    private let scarfGroup = SCNNode()
    private let scarfRing = SCNNode()
    private let scarfTail1 = SCNNode()
    private let scarfTail2 = SCNNode()
    private let collarGroup = SCNNode()
    private let collarBell = SCNNode()
    private let crownNode = SCNNode()

    private let santaHatPivot = SCNNode()
    private let santaPomNode = SCNNode()
    private let antlersGroup = SCNNode()

    private let headphonesGroup = SCNNode()
    private let hpBandNode = SCNNode()
    private let hpCupL = SCNNode()
    private let hpCupR = SCNNode()
    private let hpRgbRingL = SCNNode()
    private let hpRgbRingR = SCNNode()

    // Sticker outline hull nodes
    private var hullPairs: [(source: SCNNode, hull: SCNNode)] = []

    // Desk & Peripherals
    private let deskGroup = SCNNode()
    private let keyboardGroup = SCNNode()
    private let kbChassisNode = SCNNode()
    private var keycapGrid: [[SCNNode]] = []
    private var keycapRowsMeta: [[(isAccent: Bool, width: CGFloat, col: Double)]] = []
    private let numpadGroup = SCNNode()

    private let mouseGroup = SCNNode()
    private let mouseBodyNode = SCNNode()
    private let mouseWheelNode = SCNNode()
    private let mouseRimNode = SCNNode()

    private let tabletGroup = SCNNode()
    private let tabletPreviewFrame = SCNNode()
    private let tabletPreviewCanvas = SCNNode()

    private let gamepadGroup = SCNNode()
    private let gpStickL = SCNNode()
    private let gpStickR = SCNNode()

    private let fairyLightsGroup = SCNNode()
    private var fairyBulbNodes: [SCNNode] = []

    private let yarnBallGroup = SCNNode()

    // FX Pools
    private var floatingKeyNodes: [SCNNode] = []
    private var purrHeartNodes: [SCNNode] = []
    private var ambientParticleNodes: [SCNNode] = []
    private let zzzPlaneNode = SCNNode()
    private let shieldNode = SCNNode()

    // Sync diff state
    private var isBuilt = false
    private var lastPalette: CatPalette?
    private var lastEarStyle: EarStyle?
    private var lastStickerOutline: Bool?
    private var lastKeyboardBody: RGBAColor?
    private var lastKeyboardAccent: RGBAColor?
    private var lastMouseColor: RGBAColor?
    private var lastHeadphones: HeadphoneStyle?
    private var lastTrailCount: Int = -1
    private var lastDeskSetup: DeskSetup?

    func buildSceneIfNeeded(on view: SCNView) {
        guard !isBuilt else { return }
        isBuilt = true

        scene.background.contents = NSColor.clear
        view.scene = scene

        setupLightsAndCamera()
        buildCatRig()
        buildAccessories()
        buildDeskAndPeripherals()
        buildFXPools()
        buildStickerHulls()
    }

    // MARK: - Studio Lighting & Camera

    private func setupLightsAndCamera() {
        cameraOrbitPivot.position = SCNVector3(0, -0.02, 0)
        scene.rootNode.addChildNode(cameraOrbitPivot)

        let cam = SCNCamera()
        cam.fieldOfView = 32
        cam.zNear = 0.2
        cam.zFar = 50
        cameraNode.camera = cam
        cameraNode.position = SCNVector3(0, 0.42, 6.25)
        cameraNode.look(at: SCNVector3(0, -0.06, 0.08))
        cameraOrbitPivot.addChildNode(cameraNode)

        // Key light (warm studio spotlight with soft shadow)
        let keyLight = SCNLight()
        keyLight.type = .spot
        keyLight.color = NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.92, alpha: 1.0)
        keyLight.intensity = 1080
        keyLight.castsShadow = true
        keyLight.shadowRadius = 4.5
        keyLight.shadowSampleCount = 8
        keyLight.shadowColor = NSColor.black.withAlphaComponent(0.32)
        keyLight.spotInnerAngle = 35
        keyLight.spotOuterAngle = 80
        let keyNode = SCNNode()
        keyNode.light = keyLight
        keyNode.position = SCNVector3(-2.6, 4.4, 4.6)
        keyNode.look(at: SCNVector3(0, -0.2, 0))
        scene.rootNode.addChildNode(keyNode)

        // Cool fill light from right
        let fillLight = SCNLight()
        fillLight.type = .omni
        fillLight.color = NSColor(calibratedRed: 0.78, green: 0.88, blue: 1.0, alpha: 1.0)
        fillLight.intensity = 420
        let fillNode = SCNNode()
        fillNode.light = fillLight
        fillNode.position = SCNVector3(3.4, 1.2, 3.8)
        scene.rootNode.addChildNode(fillNode)

        // Rim back light for 3D separation
        let rimLight = SCNLight()
        rimLight.type = .directional
        rimLight.color = NSColor(calibratedRed: 0.86, green: 0.92, blue: 1.0, alpha: 1.0)
        rimLight.intensity = 680
        let rimNode = SCNNode()
        rimNode.light = rimLight
        rimNode.position = SCNVector3(0.4, 2.8, -4.5)
        rimNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(rimNode)

        // Ambient base
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = NSColor(calibratedWhite: 0.92, alpha: 1.0)
        ambient.intensity = 340
        let ambNode = SCNNode()
        ambNode.light = ambient
        scene.rootNode.addChildNode(ambNode)
    }

    // MARK: - 3D Cat Skeleton & Anatomy

    private func buildCatRig() {
        catRoot.position = SCNVector3(0, 0.0, -0.18)
        scene.rootNode.addChildNode(catRoot)

        // Torso (unified smooth plush body)
        torsoPivot.position = SCNVector3(0, -0.44, -0.14)
        catRoot.addChildNode(torsoPivot)

        let upperGeo = SCNCapsule(capRadius: 0.44, height: 1.08)
        upperGeo.radialSegmentCount = 36
        upperGeo.capSegmentCount = 18
        torsoNode.geometry = upperGeo
        torsoNode.position = SCNVector3(0, 0.06, 0)
        torsoNode.scale = SCNVector3(1.10, 1.0, 0.92)
        torsoPivot.addChildNode(torsoNode)

        let lowerGeo = SCNSphere(radius: 0.48)
        lowerGeo.segmentCount = 32
        torsoLowerNode.geometry = lowerGeo
        torsoLowerNode.position = SCNVector3(0, -0.18, -0.02)
        torsoLowerNode.scale = SCNVector3(1.12, 0.78, 0.96)
        torsoPivot.addChildNode(torsoLowerNode)

        let bellyGeo = SCNSphere(radius: 0.30)
        bellyGeo.segmentCount = 28
        bellyNode.geometry = bellyGeo
        bellyNode.position = SCNVector3(0, 0.10, 0.24)
        bellyNode.scale = SCNVector3(0.95, 1.15, 0.50)
        torsoPivot.addChildNode(bellyNode)

        // Tail chain (6 articulated 3D capsule segments sweeping right)
        var parentTail: SCNNode = torsoPivot
        let segLengths: [CGFloat] = [0.22, 0.22, 0.21, 0.20, 0.18, 0.16]
        let segRadii: [CGFloat] = [0.092, 0.086, 0.078, 0.070, 0.062, 0.056]
        for i in 0..<6 {
            let joint = SCNNode()
            if i == 0 {
                joint.position = SCNVector3(0.32, -0.24, -0.28)
            } else {
                joint.position = SCNVector3(segLengths[i - 1], 0.0, 0.0)
            }
            parentTail.addChildNode(joint)
            tailSegments.append(joint)

            let cap = SCNCapsule(capRadius: segRadii[i], height: segLengths[i] + segRadii[i] * 1.4)
            cap.radialSegmentCount = 16
            let geomNode = SCNNode(geometry: cap)
            geomNode.eulerAngles = SCNVector3(0, 0, -CGFloat.pi * 0.5)
            geomNode.position = SCNVector3(segLengths[i] * 0.5, 0, 0)
            joint.addChildNode(geomNode)
            tailGeometryNodes.append(geomNode)

            parentTail = joint
        }
        tailCharmRoot.position = SCNVector3(0.14, 0, 0)
        parentTail.addChildNode(tailCharmRoot)

        // Neck + Head
        neckPivot.position = SCNVector3(0, 0.44, 0.04)
        torsoPivot.addChildNode(neckPivot)

        let headGeo = SCNSphere(radius: 0.55)
        headGeo.segmentCount = 44
        headNode.geometry = headGeo
        headNode.position = SCNVector3(0, 0.20, 0.02)
        headNode.scale = SCNVector3(1.16, 0.90, 0.98)
        neckPivot.addChildNode(headNode)

        // Muzzle / Cheeks (soft plush pillows)
        let cheekGeo = SCNSphere(radius: 0.095)
        cheekGeo.segmentCount = 24
        muzzleL.geometry = cheekGeo
        muzzleL.position = SCNVector3(-0.072, -0.095, 0.495)
        muzzleL.scale = SCNVector3(1.12, 0.72, 0.52)
        headNode.addChildNode(muzzleL)

        muzzleR.geometry = cheekGeo.copy() as? SCNGeometry
        muzzleR.position = SCNVector3(0.072, -0.095, 0.495)
        muzzleR.scale = SCNVector3(1.12, 0.72, 0.52)
        headNode.addChildNode(muzzleR)

        // 3D Nose
        noseNode.geometry = Cat3DShapes.noseGeometry()
        noseNode.position = SCNVector3(0, -0.035, 0.542)
        noseNode.materialOrCreate()
        headNode.addChildNode(noseNode)

        // Cute 3D Smile "w" curves
        let smileMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.75, green: 0.48, blue: 0.54, alpha: 0.85))
        for side in [-1.0, 1.0] {
            let arc = SCNTorus(ringRadius: 0.055, pipeRadius: 0.011)
            arc.firstMaterial = smileMat
            let arcNode = SCNNode(geometry: arc)
            arcNode.position = SCNVector3(side * 0.048, -0.115, 0.515)
            arcNode.scale = SCNVector3(1.0, 0.7, 0.5)
            headNode.addChildNode(arcNode)
        }

        // 6 Whiskers
        let whiskerMat = Cat3DMaterials.mattePlastic(NSColor(white: 0.82, alpha: 0.80))
        for side in [-1.0, 1.0] {
            for row in -1...1 {
                let wGeo = SCNCylinder(radius: 0.008, height: 0.44)
                wGeo.firstMaterial = whiskerMat
                let wNode = SCNNode(geometry: wGeo)
                wNode.position = SCNVector3(side * 0.46, -0.07 + Double(row) * 0.065, 0.34)
                wNode.eulerAngles = SCNVector3(0.08, side * -0.25, .pi * 0.5 + side * Double(row) * 0.14)
                headNode.addChildNode(wNode)
                whiskerNodes.append(wNode)
            }
        }

        // Ears (Left & Right Pivots)
        leftEarPivot.position = SCNVector3(-0.34, 0.32, -0.03)
        leftEarPivot.eulerAngles = SCNVector3(0.10, 0.14, 0.24)
        headNode.addChildNode(leftEarPivot)

        rightEarPivot.position = SCNVector3(0.34, 0.32, -0.03)
        rightEarPivot.eulerAngles = SCNVector3(0.10, -0.14, -0.24)
        headNode.addChildNode(rightEarPivot)

        let outerEarGeo = Cat3DShapes.catEarGeometry(width: 0.38, height: 0.44, depth: 0.12)
        let innerEarGeo = Cat3DShapes.catEarGeometry(width: 0.22, height: 0.27, depth: 0.06)

        leftEarOuter.geometry = outerEarGeo
        leftEarOuter.position = SCNVector3(0, 0.02, -0.06)
        leftEarPivot.addChildNode(leftEarOuter)

        leftEarInner.geometry = innerEarGeo
        leftEarInner.position = SCNVector3(0, 0.05, 0.02)
        leftEarPivot.addChildNode(leftEarInner)

        rightEarOuter.geometry = outerEarGeo.copy() as? SCNGeometry
        rightEarOuter.position = SCNVector3(0, 0.02, -0.06)
        rightEarPivot.addChildNode(rightEarOuter)

        rightEarInner.geometry = innerEarGeo.copy() as? SCNGeometry
        rightEarInner.position = SCNVector3(0, 0.05, 0.02)
        rightEarPivot.addChildNode(rightEarInner)

        // Lynx ear tufts
        let tuftGeo = SCNCone(topRadius: 0.004, bottomRadius: 0.045, height: 0.14)
        leftEarTuft.geometry = tuftGeo
        leftEarTuft.position = SCNVector3(0, 0.46, 0)
        leftEarPivot.addChildNode(leftEarTuft)

        rightEarTuft.geometry = tuftGeo.copy() as? SCNGeometry
        rightEarTuft.position = SCNVector3(0, 0.46, 0)
        rightEarPivot.addChildNode(rightEarTuft)

        // Folded ears (Scottish fold)
        let foldGeo = SCNSphere(radius: 0.17)
        leftFoldEar.geometry = foldGeo
        leftFoldEar.scale = SCNVector3(1.15, 0.65, 1.05)
        leftFoldEar.position = SCNVector3(-0.08, 0.08, 0.12)
        leftFoldEar.eulerAngles = SCNVector3(0.4, 0, 0.52)
        leftEarPivot.addChildNode(leftFoldEar)

        rightFoldEar.geometry = foldGeo.copy() as? SCNGeometry
        rightFoldEar.scale = SCNVector3(1.15, 0.65, 1.05)
        rightFoldEar.position = SCNVector3(0.08, 0.08, 0.12)
        rightFoldEar.eulerAngles = SCNVector3(0.4, 0, -0.52)
        rightEarPivot.addChildNode(rightFoldEar)

        // Eyes (Left & Right)
        buildEye(pivot: leftEyePivot, iris: leftIrisNode, pupilGroup: leftPupilGroup, pupilCore: leftPupilCore, upperLid: leftUpperLid, lowerLid: leftLowerLid, happyArc: leftHappyArc, xPos: -0.22)
        buildEye(pivot: rightEyePivot, iris: rightIrisNode, pupilGroup: rightPupilGroup, pupilCore: rightPupilCore, upperLid: rightUpperLid, lowerLid: rightLowerLid, happyArc: rightHappyArc, xPos: 0.22)

        // Arms & Paws (Left & Right 2-segment rigs)
        buildArm(
            shoulder: leftShoulderPivot,
            forearm: leftForearmNode,
            paw: leftPawNode,
            pawTip: leftPawTipNode,
            position: SCNVector3(-0.42, 0.10, 0.14),
            addStylus: false
        )
        buildArm(
            shoulder: rightShoulderPivot,
            forearm: rightForearmNode,
            paw: rightPawNode,
            pawTip: rightPawTipNode,
            position: SCNVector3(0.42, 0.10, 0.14),
            addStylus: true
        )
    }

    private func buildEye(
        pivot: SCNNode,
        iris: SCNNode,
        pupilGroup: SCNNode,
        pupilCore: SCNNode,
        upperLid: SCNNode,
        lowerLid: SCNNode,
        happyArc: SCNNode,
        xPos: CGFloat
    ) {
        pivot.position = SCNVector3(xPos, 0.04, 0.44)
        headNode.addChildNode(pivot)

        // Colored iris sphere slightly flattened on Z
        let irisGeo = SCNSphere(radius: 0.135)
        irisGeo.segmentCount = 28
        iris.geometry = irisGeo
        iris.scale = SCNVector3(1.02, 1.08, 0.65)
        pivot.addChildNode(iris)

        // Glossy outer cornea lens
        let corneaGeo = SCNSphere(radius: 0.142)
        corneaGeo.segmentCount = 24
        let corneaMat = SCNMaterial()
        corneaMat.lightingModel = .blinn
        corneaMat.diffuse.contents = NSColor(white: 1.0, alpha: 0.06)
        corneaMat.specular.contents = NSColor.white
        corneaMat.shininess = 0.98
        corneaMat.transparency = 0.22
        corneaGeo.firstMaterial = corneaMat
        let cornea = SCNNode(geometry: corneaGeo)
        cornea.scale = SCNVector3(1.02, 1.08, 0.68)
        pivot.addChildNode(cornea)

        // Moving pupil + 2 crisp white catchlights
        pivot.addChildNode(pupilGroup)
        let pupilGeo = SCNSphere(radius: 0.072)
        pupilGeo.segmentCount = 22
        pupilGeo.firstMaterial = Cat3DMaterials.glossy(NSColor(white: 0.03, alpha: 1.0))
        pupilCore.geometry = pupilGeo
        pupilCore.position = SCNVector3(0, 0, 0.062)
        pupilCore.scale = SCNVector3(0.82, 1.15, 0.55)
        pupilGroup.addChildNode(pupilCore)

        let glintMat = Cat3DMaterials.glossy(.white, emission: .white)
        let glint1 = SCNNode(geometry: SCNSphere(radius: 0.026))
        glint1.geometry?.firstMaterial = glintMat
        glint1.position = SCNVector3(-0.036, 0.042, 0.088)
        pupilGroup.addChildNode(glint1)

        let glint2 = SCNNode(geometry: SCNSphere(radius: 0.013))
        glint2.geometry?.firstMaterial = glintMat
        glint2.position = SCNVector3(0.034, -0.028, 0.088)
        pupilGroup.addChildNode(glint2)

        // Eyelids (flush eye-shell covers hidden when open)
        let lidGeo = SCNSphere(radius: 0.145)
        lidGeo.segmentCount = 24
        upperLid.geometry = lidGeo
        upperLid.scale = SCNVector3(1.04, 1.02, 0.70)
        upperLid.position = SCNVector3(0, 0.0, 0.008)
        upperLid.isHidden = true
        pivot.addChildNode(upperLid)

        lowerLid.geometry = lidGeo.copy() as? SCNGeometry
        lowerLid.scale = SCNVector3(1.02, 0.42, 0.70)
        lowerLid.position = SCNVector3(0, -0.09, 0.008)
        lowerLid.isHidden = true
        pivot.addChildNode(lowerLid)

        // Happy purring "^" 3D smooth curved arch
        let arcMat = Cat3DMaterials.glossy(.white, emission: NSColor(white: 0.45, alpha: 1))
        for i in 0..<5 {
            let t = CGFloat(i) / 4.0
            let ang = 0.25 * .pi + t * 0.5 * .pi
            let r: CGFloat = 0.088
            let seg = SCNNode(geometry: SCNCapsule(capRadius: 0.015, height: 0.056))
            seg.geometry?.firstMaterial = arcMat
            seg.position = SCNVector3(-cos(ang) * r, sin(ang) * r - 0.055, 0.118)
            seg.eulerAngles = SCNVector3(0, 0, ang - .pi * 0.5)
            happyArc.addChildNode(seg)
        }
        happyArc.isHidden = true
        pivot.addChildNode(happyArc)
    }

    private func buildArm(
        shoulder: SCNNode,
        forearm: SCNNode,
        paw: SCNNode,
        pawTip: SCNNode,
        position: SCNVector3,
        addStylus: Bool
    ) {
        shoulder.position = position
        torsoPivot.addChildNode(shoulder)

        let armCap = SCNCapsule(capRadius: 0.10, height: 0.52)
        armCap.radialSegmentCount = 20
        forearm.geometry = armCap
        forearm.position = SCNVector3(0, -0.18, 0.10)
        forearm.eulerAngles = SCNVector3(-0.35, 0, 0)
        shoulder.addChildNode(forearm)

        let pawSphere = SCNSphere(radius: 0.13)
        pawSphere.segmentCount = 24
        paw.geometry = pawSphere
        paw.position = SCNVector3(0, -0.22, 0.04)
        paw.scale = SCNVector3(1.08, 0.74, 1.24)
        paw.eulerAngles = SCNVector3(0.45, 0, 0)
        forearm.addChildNode(paw)

        let tipSphere = SCNSphere(radius: 0.112)
        tipSphere.segmentCount = 20
        pawTip.geometry = tipSphere
        pawTip.position = SCNVector3(0, -0.03, 0.055)
        pawTip.scale = SCNVector3(1.02, 0.72, 1.15)
        paw.addChildNode(pawTip)

        if addStylus {
            let pen = SCNCylinder(radius: 0.018, height: 0.44)
            pen.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.22, alpha: 1))
            let nib = SCNCone(topRadius: 0.002, bottomRadius: 0.018, height: 0.06)
            nib.firstMaterial = Cat3DMaterials.glossy(NSColor(calibratedRed: 0.96, green: 0.68, blue: 0.20, alpha: 1))
            let nibNode = SCNNode(geometry: nib)
            nibNode.position = SCNVector3(0, -0.24, 0)
            nibNode.eulerAngles = SCNVector3(CGFloat.pi, 0, 0)
            stylusNode.geometry = pen
            stylusNode.addChildNode(nibNode)
            stylusNode.position = SCNVector3(-0.04, -0.04, 0.08)
            stylusNode.eulerAngles = SCNVector3(0.45, 0.15, -0.35)
            stylusNode.isHidden = true
            paw.addChildNode(stylusNode)
        }
    }

    // MARK: - 3D Accessories

    private func buildAccessories() {
        // Tail Charms
        let bellGeo = SCNSphere(radius: 0.082)
        bellGeo.firstMaterial = Cat3DMaterials.goldMetal()
        bellNode.geometry = bellGeo
        bellNode.position = SCNVector3(0, -0.05, 0)
        tailCharmRoot.addChildNode(bellNode)

        let bowMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.88, green: 0.16, blue: 0.22, alpha: 1))
        let bowWing = SCNCone(topRadius: 0.015, bottomRadius: 0.072, height: 0.11)
        bowWing.firstMaterial = bowMat
        let b1 = SCNNode(geometry: bowWing)
        b1.eulerAngles = SCNVector3(0, 0, -CGFloat.pi * 0.5)
        b1.position = SCNVector3(-0.05, 0, 0)
        let b2 = SCNNode(geometry: bowWing)
        b2.eulerAngles = SCNVector3(0, 0, CGFloat.pi * 0.5)
        b2.position = SCNVector3(0.05, 0, 0)
        bowNode.addChildNode(b1)
        bowNode.addChildNode(b2)
        tailCharmRoot.addChildNode(bowNode)

        starCharmNode.geometry = Cat3DShapes.starGeometry(outer: 0.095, inner: 0.042)
        starCharmNode.geometry?.firstMaterial = Cat3DMaterials.goldMetal()
        tailCharmRoot.addChildNode(starCharmNode)

        // Neck Scarf
        neckPivot.addChildNode(scarfGroup)
        let scarfMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.85, green: 0.14, blue: 0.20, alpha: 1))
        let stripeMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.92, alpha: 1))
        let sTor = SCNTorus(ringRadius: 0.39, pipeRadius: 0.095)
        sTor.firstMaterial = scarfMat
        scarfRing.geometry = sTor
        scarfRing.position = SCNVector3(0, -0.05, 0.02)
        scarfRing.scale = SCNVector3(1.12, 1.0, 0.95)
        scarfGroup.addChildNode(scarfRing)

        let tailBox = SCNBox(width: 0.14, height: 0.38, length: 0.065, chamferRadius: 0.025)
        tailBox.firstMaterial = scarfMat
        scarfTail1.geometry = tailBox
        scarfTail1.position = SCNVector3(0.24, -0.24, 0.36)
        scarfTail1.eulerAngles = SCNVector3(-0.25, 0, 0.18)
        scarfGroup.addChildNode(scarfTail1)

        let tailBox2 = SCNBox(width: 0.13, height: 0.28, length: 0.06, chamferRadius: 0.022)
        tailBox2.firstMaterial = stripeMat
        scarfTail2.geometry = tailBox2
        scarfTail2.position = SCNVector3(0.14, -0.20, 0.39)
        scarfTail2.eulerAngles = SCNVector3(-0.25, 0, -0.10)
        scarfGroup.addChildNode(scarfTail2)

        // Neck Collar + Bell
        neckPivot.addChildNode(collarGroup)
        let cTor = SCNTorus(ringRadius: 0.36, pipeRadius: 0.036)
        cTor.firstMaterial = scarfMat
        let cRing = SCNNode(geometry: cTor)
        cRing.position = SCNVector3(0, -0.05, 0.04)
        collarGroup.addChildNode(cRing)

        let cBell = SCNNode(geometry: SCNSphere(radius: 0.075))
        cBell.geometry?.firstMaterial = Cat3DMaterials.goldMetal()
        cBell.position = SCNVector3(0, -0.09, 0.42)
        collarBell.addChildNode(cBell)
        collarGroup.addChildNode(collarBell)

        // Royal Gold Crown
        let crownBase = SCNCylinder(radius: 0.16, height: 0.11)
        crownBase.firstMaterial = Cat3DMaterials.goldMetal()
        crownNode.geometry = crownBase
        for i in 0..<5 {
            let a = CGFloat(i) * (.pi * 2 / 5)
            let spike = SCNNode(geometry: SCNCone(topRadius: 0.005, bottomRadius: 0.045, height: 0.11))
            spike.geometry?.firstMaterial = Cat3DMaterials.goldMetal()
            spike.position = SCNVector3(cos(a) * 0.125, 0.095, sin(a) * 0.125)
            crownNode.addChildNode(spike)
        }
        crownNode.position = SCNVector3(0, 0.54, 0.04)
        headNode.addChildNode(crownNode)

        // Santa Hat
        headNode.addChildNode(santaHatPivot)
        let hatRed = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.86, green: 0.13, blue: 0.18, alpha: 1))
        let hatWhite = Cat3DMaterials.mattePlastic(.white)
        let brim = SCNTorus(ringRadius: 0.24, pipeRadius: 0.068)
        brim.firstMaterial = hatWhite
        let brimNode = SCNNode(geometry: brim)
        santaHatPivot.addChildNode(brimNode)

        let cone = SCNCone(topRadius: 0.03, bottomRadius: 0.22, height: 0.44)
        cone.firstMaterial = hatRed
        let coneNode = SCNNode(geometry: cone)
        coneNode.position = SCNVector3(-0.04, 0.21, -0.02)
        coneNode.eulerAngles = SCNVector3(0, 0, 0.24)
        santaHatPivot.addChildNode(coneNode)

        santaPomNode.geometry = SCNSphere(radius: 0.075)
        santaPomNode.geometry?.firstMaterial = hatWhite
        santaPomNode.position = SCNVector3(-0.14, 0.43, -0.04)
        santaHatPivot.addChildNode(santaPomNode)

        // Reindeer Antlers
        headNode.addChildNode(antlersGroup)
        let antMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.52, green: 0.32, blue: 0.18, alpha: 1))
        for side in [-1.0, 1.0] {
            let mainStem = SCNNode(geometry: SCNCapsule(capRadius: 0.028, height: 0.42))
            mainStem.geometry?.firstMaterial = antMat
            mainStem.position = SCNVector3(side * 0.22, 0.56, 0.0)
            mainStem.eulerAngles = SCNVector3(0.08, 0, -side * 0.32)
            antlersGroup.addChildNode(mainStem)

            let branch = SCNNode(geometry: SCNCapsule(capRadius: 0.022, height: 0.20))
            branch.geometry?.firstMaterial = antMat
            branch.position = SCNVector3(side * 0.30, 0.62, 0.03)
            branch.eulerAngles = SCNVector3(0, 0, -side * 0.92)
            antlersGroup.addChildNode(branch)
        }

        // Headphones (Walkman / Studio / Gaming RGB) - solid smooth extruded arch
        headNode.addChildNode(headphonesGroup)
        let archPath = NSBezierPath()
        let outR: CGFloat = 0.655
        let inR: CGFloat = 0.585
        archPath.appendArc(withCenter: NSPoint(x: 0, y: 0.02), radius: outR, startAngle: 0, endAngle: 180, clockwise: false)
        archPath.appendArc(withCenter: NSPoint(x: 0, y: 0.02), radius: inR, startAngle: 180, endAngle: 0, clockwise: true)
        archPath.close()
        let bandShape = SCNShape(path: archPath, extrusionDepth: 0.075)
        bandShape.chamferRadius = 0.016
        hpBandNode.geometry = bandShape
        hpBandNode.position = SCNVector3(0, 0.02, -0.037)
        headphonesGroup.addChildNode(hpBandNode)

        let cupGeo = SCNCylinder(radius: 0.17, height: 0.10)
        hpCupL.geometry = cupGeo
        hpCupL.position = SCNVector3(-0.62, 0.02, 0.02)
        hpCupL.eulerAngles = SCNVector3(0, 0, .pi * 0.5)
        headphonesGroup.addChildNode(hpCupL)

        hpCupR.geometry = cupGeo.copy() as? SCNGeometry
        hpCupR.position = SCNVector3(0.62, 0.02, 0.02)
        hpCupR.eulerAngles = SCNVector3(0, 0, .pi * 0.5)
        headphonesGroup.addChildNode(hpCupR)

        let rgbRingGeo = SCNTorus(ringRadius: 0.13, pipeRadius: 0.018)
        hpRgbRingL.geometry = rgbRingGeo
        hpRgbRingL.position = SCNVector3(-0.675, 0.02, 0.02)
        hpRgbRingL.eulerAngles = SCNVector3(0, 0, .pi * 0.5)
        headphonesGroup.addChildNode(hpRgbRingL)

        hpRgbRingR.geometry = rgbRingGeo.copy() as? SCNGeometry
        hpRgbRingR.position = SCNVector3(0.675, 0.02, 0.02)
        hpRgbRingR.eulerAngles = SCNVector3(0, 0, .pi * 0.5)
        headphonesGroup.addChildNode(hpRgbRingR)
    }

    // MARK: - 3D Desk & Peripherals

    private func buildDeskAndPeripherals() {
        deskGroup.position = SCNVector3(0, -0.68, 0.48)
        deskGroup.eulerAngles = SCNVector3(0.28, 0, 0)
        scene.rootNode.addChildNode(deskGroup)

        // 1. 65% Mechanical 3D Keyboard
        deskGroup.addChildNode(keyboardGroup)
        let kbW: CGFloat = 2.04
        let kbD: CGFloat = 0.78
        let kbBox = SCNBox(width: kbW, height: 0.12, length: kbD, chamferRadius: 0.03)
        kbChassisNode.geometry = kbBox
        keyboardGroup.addChildNode(kbChassisNode)

        let rowLayouts: [[(width: CGFloat, accent: Bool, col: Double)]] = [
            // Row 0: Esc + 1..0 + - + = + Backspace
            [(1, true, 0)] + (1...12).map { (1, false, Double($0)) } + [(1.6, true, 13.3)],
            // Row 1: Tab + Q..P + [] + \
            [(1.35, false, 0.2)] + (1...12).map { (1, false, Double($0) + 0.4) } + [(1.25, false, 13.4)],
            // Row 2: Caps + A..; + ' + Enter
            [(1.55, false, 0.3)] + (1...11).map { (1, false, Double($0) + 0.6) } + [(2.05, true, 13.0)],
            // Row 3: Shift + Z../ + Up
            [(1.9, false, 0.5)] + (1...10).map { (1, false, Double($0) + 1.0) } + [(1.1, false, 12.1), (1.0, true, 13.2)],
            // Row 4: Ctrl Alt Cmd + Space + Arrows
            [(1.1, false, 0.2), (1.1, false, 1.3), (1.2, false, 2.5), (5.2, true, 6.2), (1.1, false, 10.6), (1.0, true, 11.7), (1.0, true, 12.7), (1.0, true, 13.7)]
        ]

        let totalUnitWidth: CGFloat = 15.0
        let usableW: CGFloat = kbW - 0.14
        let unitW = usableW / totalUnitWidth
        let startX = -usableW * 0.5
        let startZ = -kbD * 0.5 + 0.12
        let rowStepZ: CGFloat = (kbD - 0.18) / 4.4

        for (rIdx, row) in rowLayouts.enumerated() {
            var rowNodes: [SCNNode] = []
            var rowMeta: [(Bool, CGFloat, Double)] = []
            var cursorUnit: CGFloat = 0
            for keyDef in row {
                let w = keyDef.width * unitW - 0.015
                let kBox = SCNBox(width: w, height: 0.055, length: rowStepZ - 0.018, chamferRadius: 0.012)
                kBox.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedWhite: 0.16, alpha: 1))
                let kNode = SCNNode(geometry: kBox)
                let cx = startX + (cursorUnit + keyDef.width * 0.5) * unitW
                let cz = startZ + CGFloat(rIdx) * rowStepZ
                kNode.position = SCNVector3(cx, 0.075, cz)
                keyboardGroup.addChildNode(kNode)
                rowNodes.append(kNode)
                rowMeta.append((keyDef.accent, w, keyDef.col))
                cursorUnit += keyDef.width
            }
            keycapGrid.append(rowNodes)
            keycapRowsMeta.append(rowMeta)
        }

        // Fairy Lights along front keyboard edge
        keyboardGroup.addChildNode(fairyLightsGroup)
        for i in 0..<9 {
            let t = CGFloat(i) / 8.0 - 0.5
            let bulb = SCNNode(geometry: SCNSphere(radius: 0.032))
            bulb.geometry?.firstMaterial = Cat3DMaterials.glossy(.white, emission: .white)
            bulb.position = SCNVector3(t * (kbW - 0.18), 0.02 + abs(sin(t * 9.0)) * 0.025, kbD * 0.5 + 0.03)
            fairyLightsGroup.addChildNode(bulb)
            fairyBulbNodes.append(bulb)
        }

        // Optional 3D Numpad
        deskGroup.addChildNode(numpadGroup)
        let npBox = SCNBox(width: 0.48, height: 0.11, length: 0.72, chamferRadius: 0.025)
        let npChassis = SCNNode(geometry: npBox)
        numpadGroup.addChildNode(npChassis)
        for r in 0..<4 {
            for c in 0..<3 {
                let k = SCNNode(geometry: SCNBox(width: 0.11, height: 0.05, length: 0.13, chamferRadius: 0.01))
                k.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedWhite: 0.22, alpha: 1))
                k.position = SCNVector3(-0.13 + CGFloat(c) * 0.13, 0.07, -0.22 + CGFloat(r) * 0.15)
                numpadGroup.addChildNode(k)
            }
        }

        // 2. 3D Mouse
        deskGroup.addChildNode(mouseGroup)
        let mSphere = SCNSphere(radius: 0.22)
        mSphere.segmentCount = 24
        mouseBodyNode.geometry = mSphere
        mouseBodyNode.scale = SCNVector3(0.95, 0.55, 1.38)
        mouseBodyNode.position = SCNVector3(0, 0.06, 0)
        mouseGroup.addChildNode(mouseBodyNode)

        let wheel = SCNCylinder(radius: 0.042, height: 0.036)
        wheel.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.16, alpha: 1))
        mouseWheelNode.geometry = wheel
        mouseWheelNode.eulerAngles = SCNVector3(0, 0, .pi * 0.5)
        mouseWheelNode.position = SCNVector3(0, 0.145, -0.10)
        mouseGroup.addChildNode(mouseWheelNode)

        let mRim = SCNTorus(ringRadius: 0.21, pipeRadius: 0.012)
        mRim.firstMaterial = Cat3DMaterials.glossy(.cyan, emission: .cyan)
        mouseRimNode.geometry = mRim
        mouseRimNode.scale = SCNVector3(0.96, 1.0, 1.38)
        mouseRimNode.position = SCNVector3(0, 0.01, 0)
        mouseGroup.addChildNode(mouseRimNode)

        // 3. 3D Drawing Tablet + Floating Preview Glass
        deskGroup.addChildNode(tabletGroup)
        let tabBody = SCNNode(geometry: SCNBox(width: 1.50, height: 0.07, length: 0.92, chamferRadius: 0.025))
        tabBody.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.17, alpha: 1))
        tabletGroup.addChildNode(tabBody)

        let tabActive = SCNNode(geometry: SCNBox(width: 1.16, height: 0.015, length: 0.72, chamferRadius: 0.01))
        tabActive.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.07, green: 0.08, blue: 0.10, alpha: 1))
        tabActive.position = SCNVector3(0.10, 0.04, 0)
        tabletGroup.addChildNode(tabActive)

        // Holographic preview frame beside/above cat head
        scene.rootNode.addChildNode(tabletPreviewFrame)
        tabletPreviewFrame.position = SCNVector3(-1.05, 0.72, -0.15)
        tabletPreviewFrame.eulerAngles = SCNVector3(0, 0.16, 0)
        let frameBox = SCNNode(geometry: SCNBox(width: 1.06, height: 0.66, length: 0.035, chamferRadius: 0.02))
        frameBox.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.14, green: 0.16, blue: 0.20, alpha: 0.92))
        tabletPreviewFrame.addChildNode(frameBox)

        let canvasPlane = SCNPlane(width: 0.98, height: 0.58)
        canvasPlane.cornerRadius = 0.03
        tabletPreviewCanvas.geometry = canvasPlane
        tabletPreviewCanvas.position = SCNVector3(0, 0, 0.022)
        tabletPreviewFrame.addChildNode(tabletPreviewCanvas)

        // 4. 3D Gamepad
        deskGroup.addChildNode(gamepadGroup)
        let gpCenter = SCNNode(geometry: SCNBox(width: 0.98, height: 0.16, length: 0.50, chamferRadius: 0.07))
        gpCenter.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.14, green: 0.15, blue: 0.19, alpha: 1))
        gamepadGroup.addChildNode(gpCenter)

        for side in [-1.0, 1.0] {
            let grip = SCNNode(geometry: SCNCapsule(capRadius: 0.13, height: 0.44))
            grip.geometry?.firstMaterial = gpCenter.geometry?.firstMaterial
            grip.position = SCNVector3(side * 0.46, -0.02, 0.16)
            grip.eulerAngles = SCNVector3(.pi * 0.36, 0, side * 0.28)
            gamepadGroup.addChildNode(grip)
        }
        let stickGeo = SCNCylinder(radius: 0.075, height: 0.09)
        stickGeo.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedWhite: 0.26, alpha: 1))
        gpStickL.geometry = stickGeo
        gpStickL.position = SCNVector3(-0.24, 0.11, 0.04)
        gamepadGroup.addChildNode(gpStickL)

        gpStickR.geometry = stickGeo.copy() as? SCNGeometry
        gpStickR.position = SCNVector3(0.18, 0.11, 0.06)
        gamepadGroup.addChildNode(gpStickR)

        let btnColors: [(CGFloat, CGFloat, NSColor)] = [
            (0.32, -0.04, NSColor(calibratedRed: 0.34, green: 0.85, blue: 0.46, alpha: 1)),
            (0.38, -0.09, NSColor(calibratedRed: 0.95, green: 0.35, blue: 0.38, alpha: 1)),
            (0.26, -0.09, NSColor(calibratedRed: 0.35, green: 0.65, blue: 0.98, alpha: 1)),
            (0.32, -0.14, NSColor(calibratedRed: 0.98, green: 0.78, blue: 0.28, alpha: 1))
        ]
        for (bx, bz, col) in btnColors {
            let b = SCNNode(geometry: SCNCylinder(radius: 0.028, height: 0.04))
            b.geometry?.firstMaterial = Cat3DMaterials.glossy(col, emission: col.withAlphaComponent(0.25))
            b.position = SCNVector3(bx, 0.095, bz)
            gamepadGroup.addChildNode(b)
        }

        // 5. 3D Pink Yarn Ball Toy
        deskGroup.addChildNode(yarnBallGroup)
        yarnBallGroup.position = SCNVector3(-1.35, 0.14, 0.18)
        let ySphere = SCNNode(geometry: SCNSphere(radius: 0.18))
        ySphere.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.96, green: 0.56, blue: 0.72, alpha: 1))
        yarnBallGroup.addChildNode(ySphere)
        let wrapMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.86, green: 0.38, blue: 0.56, alpha: 1))
        for rot in [SCNVector3(0.4, 0.2, 0), SCNVector3(1.1, 0.9, 0.5), SCNVector3(-0.6, 1.4, 0.3)] {
            let wrap = SCNNode(geometry: SCNTorus(ringRadius: 0.178, pipeRadius: 0.016))
            wrap.geometry?.firstMaterial = wrapMat
            wrap.eulerAngles = rot
            yarnBallGroup.addChildNode(wrap)
        }
    }

    // MARK: - 3D Effects Pools

    private func buildFXPools() {
        // 12 3D Floating Keycap Cubes
        for _ in 0..<12 {
            let cube = SCNBox(width: 0.22, height: 0.08, length: 0.22, chamferRadius: 0.03)
            let node = SCNNode(geometry: cube)
            node.isHidden = true
            scene.rootNode.addChildNode(node)
            floatingKeyNodes.append(node)
        }

        // 10 3D Purr Hearts
        let heartGeo = Cat3DShapes.heartGeometry(scale: 0.16)
        heartGeo.firstMaterial = Cat3DMaterials.glossy(
            NSColor(calibratedRed: 1.0, green: 0.36, blue: 0.52, alpha: 1.0),
            emission: NSColor(calibratedRed: 0.65, green: 0.10, blue: 0.22, alpha: 1.0)
        )
        for _ in 0..<10 {
            let node = SCNNode(geometry: heartGeo)
            node.isHidden = true
            scene.rootNode.addChildNode(node)
            purrHeartNodes.append(node)
        }

        // 18 Ambient 3D Snow / Starlight nodes
        let snowGeo = SCNSphere(radius: 0.028)
        snowGeo.firstMaterial = Cat3DMaterials.glossy(.white, emission: NSColor(white: 0.85, alpha: 1))
        let starGeo = Cat3DShapes.starGeometry(outer: 0.06, inner: 0.026)
        starGeo.firstMaterial = Cat3DMaterials.glossy(
            NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.36, alpha: 1),
            emission: NSColor(calibratedRed: 0.9, green: 0.65, blue: 0.1, alpha: 1)
        )
        for i in 0..<18 {
            let node = SCNNode(geometry: (i % 3 == 0) ? starGeo : snowGeo)
            node.isHidden = true
            scene.rootNode.addChildNode(node)
            ambientParticleNodes.append(node)
        }

        // Sleep Zzz floating billboard
        let zPlane = SCNPlane(width: 0.64, height: 0.36)
        let zMat = SCNMaterial()
        zMat.lightingModel = .constant
        zMat.diffuse.contents = texCache.sleepZzzTexture()
        zMat.isDoubleSided = true
        zPlane.firstMaterial = zMat
        zzzPlaneNode.geometry = zPlane
        zzzPlaneNode.position = SCNVector3(0.68, 0.92, 0.2)
        zzzPlaneNode.isHidden = true
        scene.rootNode.addChildNode(zzzPlaneNode)

        // Password Shield 3D badge
        let shGeo = Cat3DShapes.shieldGeometry()
        shGeo.firstMaterial = Cat3DMaterials.glossy(
            NSColor(calibratedRed: 0.22, green: 0.82, blue: 0.56, alpha: 1),
            emission: NSColor(calibratedRed: 0.08, green: 0.35, blue: 0.20, alpha: 1)
        )
        shieldNode.geometry = shGeo
        shieldNode.position = SCNVector3(0, 0.16, 0.72)
        shieldNode.isHidden = true
        headNode.addChildNode(shieldNode)
    }

    private func buildStickerHulls() {
        let hullMat = Cat3DMaterials.stickerHullMaterial()
        let targets = [torsoNode, torsoLowerNode, headNode, leftEarOuter, rightEarOuter, leftFoldEar, rightFoldEar] + tailGeometryNodes + [leftForearmNode, leftPawNode, rightForearmNode, rightPawNode]
        for src in targets {
            guard let geo = src.geometry?.copy() as? SCNGeometry else { continue }
            geo.firstMaterial = hullMat
            let hull = SCNNode(geometry: geo)
            hull.isHidden = true
            src.addChildNode(hull)
            hullPairs.append((src, hull))
        }
    }

    // MARK: - Live State Synchronization (60 fps)

    func sync(prefs: DeskPawPreferences, engine: DeskPawStateEngine) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0

        let pal = prefs.customPalette
        let mood = engine.mood

        // 1. Camera Orbit + Mouse Parallax
        let parallaxYaw = prefs.cameraParallax ? engine.eyeOffsetX * 0.09 : 0.0
        let parallaxPitch = prefs.cameraParallax ? -engine.eyeOffsetY * 0.05 : 0.0
        cameraOrbitPivot.eulerAngles = SCNVector3(
            -(prefs.cameraPitch + parallaxPitch),
            -(prefs.cameraYaw + parallaxYaw),
            0
        )

        // 2. Materials & Coat Textures (only when palette changes)
        if lastPalette != pal {
            lastPalette = pal
            syncCoatMaterials(pal: pal)
        }

        // 3. Ear style visibility
        if lastEarStyle != prefs.earStyle {
            lastEarStyle = prefs.earStyle
            let isFolded = prefs.earStyle == .folded
            leftEarOuter.isHidden = isFolded
            rightEarOuter.isHidden = isFolded
            leftEarInner.isHidden = isFolded
            rightEarInner.isHidden = isFolded
            leftFoldEar.isHidden = !isFolded
            rightFoldEar.isHidden = !isFolded
            leftEarTuft.isHidden = true
            rightEarTuft.isHidden = true
            leftEarPivot.scale = (prefs.earStyle == .clipped) ? SCNVector3(0.95, 0.82, 1.0) : SCNVector3(1, 1, 1)
        }

        // 4. Sticker Outline Toggle
        if lastStickerOutline != prefs.stickerOutline {
            lastStickerOutline = prefs.stickerOutline
            for pair in hullPairs {
                pair.hull.isHidden = !prefs.stickerOutline || pair.source.isHidden
            }
        }

        // 5. Breathing, Lifting, Head Bob/Tilt, Purr, Ears
        let breathe = sin(engine.breathePhase)
        let liftOffset: Double = (mood == .lifted) ? 0.24 : 0.0
        let danceBounce: Double = (mood == .dancing) ? abs(sin(engine.dancePhase)) * 0.08 : 0.0
        catRoot.position = SCNVector3(0, liftOffset + danceBounce, -0.18)

        torsoNode.scale = SCNVector3(
            1.06 + breathe * 0.015,
            1.08 - breathe * 0.015,
            0.88 + breathe * 0.015
        )
        torsoPivot.eulerAngles = SCNVector3(
            mood == .napping ? 0.14 : 0.0,
            0,
            mood == .lifted ? sin(engine.breathePhase * 3.0) * 0.08 : 0.0
        )

        neckPivot.eulerAngles = SCNVector3(
            (mood == .napping ? 0.18 : 0.04) + engine.eyeOffsetY * 0.10,
            engine.eyeOffsetX * 0.16,
            engine.headTilt * 1.4
        )
        headNode.position = SCNVector3(0, 0.20 - engine.headBob * 0.012, 0.02)

        // Ear subtle twitch when purring or typing
        let earTwitch = (mood == .purring) ? sin(engine.breathePhase * 6.0) * 0.09 : sin(engine.breathePhase * 1.4) * 0.02
        leftEarPivot.eulerAngles = SCNVector3(0.10, 0.14, 0.24 + earTwitch)
        rightEarPivot.eulerAngles = SCNVector3(0.10, -0.14, -0.24 - earTwitch)

        // 6. 3D Eye Tracking, Blinking, Happy Arcs & Password Shield
        syncEyes(engine: engine, mood: mood)

        // 7. 6-Segment 3D Tail Wave
        let swayAmp = (mood == .purring || mood == .playingYarn) ? 0.22 : 0.11
        for (idx, seg) in tailSegments.enumerated() {
            let phase = engine.tailPhase - Double(idx) * 0.58
            let yaw = (idx == 0 ? 0.35 : 0.0) + sin(phase) * swayAmp
            let pitch = (idx < 2 ? 0.26 : 0.10) + cos(phase * 0.8) * swayAmp * 0.55
            seg.eulerAngles = SCNVector3(pitch, yaw * 0.45, yaw)
        }
        bellNode.isHidden = prefs.tailCharm != .goldBell
        bowNode.isHidden = prefs.tailCharm != .redBow
        starCharmNode.isHidden = true
        tailCharmRoot.isHidden = prefs.tailCharm == .none

        // 8. Peripherals Visibility & Keycaps + Arms IK
        syncPeripheralsAndPaws(prefs: prefs, engine: engine, mood: mood)

        // 9. Wardrobe & Seasonal Accessories
        syncAccessories(prefs: prefs, engine: engine)

        // 10. Floating Keycaps, Purr Hearts, Particles, Zzz, Shield
        syncFX(prefs: prefs, engine: engine, mood: mood)

        SCNTransaction.commit()
    }

    private func syncCoatMaterials(pal: CatPalette) {
        let rim = pal.rimHighlight.nsColor
        let headTex = texCache.headTexture(for: pal)
        let torsoTex = texCache.torsoTexture(for: pal)

        let headMat = Cat3DMaterials.furMaterial(texture: headTex, color: pal.fur.nsColor, rimColor: rim)
        let torsoMat = Cat3DMaterials.furMaterial(texture: torsoTex, color: pal.fur.nsColor, rimColor: rim)
        let solidFurMat = Cat3DMaterials.furMaterial(texture: nil, color: pal.fur.nsColor, rimColor: rim)
        let earAccentMat = Cat3DMaterials.furMaterial(texture: nil, color: pal.pattern == .pointed ? pal.accent.nsColor : pal.fur.nsColor, rimColor: rim)
        let pawMat = Cat3DMaterials.furMaterial(texture: nil, color: pal.pawTip.nsColor, rimColor: rim)
        let bellyMat = Cat3DMaterials.furMaterial(texture: nil, color: (pal.pattern == .tuxedo || pal.pattern == .bicolor) ? pal.belly.nsColor : pal.fur.nsColor, rimColor: rim)
        let innerEarMat = Cat3DMaterials.mattePlastic(pal.earInner.nsColor)
        let noseMat = Cat3DMaterials.glossy(pal.earInner.nsColor)
        let muzzleColor: NSColor
        if pal.pattern == .tuxedo || pal.pattern == .bicolor {
            muzzleColor = pal.belly.nsColor
        } else if pal.pattern == .pointed {
            muzzleColor = pal.accent.nsColor
        } else {
            muzzleColor = pal.fur.nsColor
        }
        let muzzleMat = Cat3DMaterials.furMaterial(
            texture: nil,
            color: muzzleColor,
            rimColor: rim
        )
        let eyeMat = Cat3DMaterials.glossy(
            pal.eye.nsColor,
            emission: pal.eye.nsColor.withAlphaComponent(0.24)
        )

        headNode.geometry?.firstMaterial = headMat
        torsoNode.geometry?.firstMaterial = torsoMat
        torsoLowerNode.geometry?.firstMaterial = torsoMat
        bellyNode.geometry?.firstMaterial = bellyMat
        bellyNode.isHidden = (pal.pattern != .tuxedo && pal.pattern != .bicolor && pal.pattern != .calico)

        muzzleL.geometry?.firstMaterial = muzzleMat
        muzzleR.geometry?.firstMaterial = muzzleMat
        noseNode.geometry?.firstMaterial = noseMat

        leftEarOuter.geometry?.firstMaterial = earAccentMat
        rightEarOuter.geometry?.firstMaterial = earAccentMat
        leftFoldEar.geometry?.firstMaterial = earAccentMat
        rightFoldEar.geometry?.firstMaterial = earAccentMat
        leftEarTuft.geometry?.firstMaterial = earAccentMat
        rightEarTuft.geometry?.firstMaterial = earAccentMat
        leftEarInner.geometry?.firstMaterial = innerEarMat
        rightEarInner.geometry?.firstMaterial = innerEarMat

        leftIrisNode.geometry?.firstMaterial = eyeMat
        rightIrisNode.geometry?.firstMaterial = eyeMat
        let arcCol: NSColor = (pal.fur.luminance < 0.45 || pal.pattern == .pointed)
            ? NSColor(calibratedRed: 1.0, green: 0.90, blue: 0.55, alpha: 1.0)
            : NSColor(calibratedRed: 0.16, green: 0.13, blue: 0.15, alpha: 1.0)
        let arcMat = Cat3DMaterials.glossy(arcCol, emission: arcCol.withAlphaComponent(0.35))
        for child in leftHappyArc.childNodes { child.geometry?.firstMaterial = arcMat }
        for child in rightHappyArc.childNodes { child.geometry?.firstMaterial = arcMat }
        let lidMat = (pal.pattern == .pointed) ? earAccentMat : solidFurMat
        leftUpperLid.geometry?.firstMaterial = lidMat
        leftLowerLid.geometry?.firstMaterial = lidMat
        rightUpperLid.geometry?.firstMaterial = lidMat
        rightLowerLid.geometry?.firstMaterial = lidMat

        let armMat = pal.pattern == .pointed ? earAccentMat : solidFurMat
        leftForearmNode.geometry?.firstMaterial = armMat
        rightForearmNode.geometry?.firstMaterial = armMat
        leftPawNode.geometry?.firstMaterial = pawMat
        rightPawNode.geometry?.firstMaterial = pawMat
        leftPawTipNode.geometry?.firstMaterial = pawMat
        rightPawTipNode.geometry?.firstMaterial = pawMat

        for (idx, segGeo) in tailGeometryNodes.enumerated() {
            segGeo.geometry?.firstMaterial = (pal.pattern == .pointed || idx % 2 == 1 && pal.pattern == .tabby) ? earAccentMat : solidFurMat
        }
    }

    private func syncEyes(engine: DeskPawStateEngine, mood: CatMood) {
        let ex = engine.eyeOffsetX * 0.042
        let ey = -engine.eyeOffsetY * 0.032
        leftPupilGroup.position = SCNVector3(ex, ey, 0)
        rightPupilGroup.position = SCNVector3(ex, ey, 0)

        let pScale: CGFloat = (mood == .purring || mood == .playingYarn) ? 1.18 : 1.0
        leftPupilCore.scale = SCNVector3(0.82 * pScale, 1.15 * pScale, 0.55)
        rightPupilCore.scale = SCNVector3(0.82 * pScale, 1.15 * pScale, 0.55)

        let isPurr = (mood == .purring)
        let blink = engine.blinkAmount
        leftHappyArc.isHidden = !isPurr
        rightHappyArc.isHidden = !isPurr

        if isPurr {
            leftUpperLid.isHidden = false
            rightUpperLid.isHidden = false
            leftLowerLid.isHidden = true
            rightLowerLid.isHidden = true
            leftUpperLid.position = SCNVector3(0, 0, 0.012)
            rightUpperLid.position = SCNVector3(0, 0, 0.012)
            leftUpperLid.scale = SCNVector3(1.04, 1.05, 0.70)
            rightUpperLid.scale = SCNVector3(1.04, 1.05, 0.70)
        } else {
            let close = min(max(blink, 0), 1)
            let showLid = close > 0.08
            leftUpperLid.isHidden = !showLid
            rightUpperLid.isHidden = !showLid
            leftLowerLid.isHidden = !showLid
            rightLowerLid.isHidden = !showLid
            if showLid {
                leftUpperLid.scale = SCNVector3(1.04, 0.25 + close * 0.82, 0.70)
                rightUpperLid.scale = SCNVector3(1.04, 0.25 + close * 0.82, 0.70)
                leftUpperLid.position = SCNVector3(0, 0.10 - close * 0.10, 0.012)
                rightUpperLid.position = SCNVector3(0, 0.10 - close * 0.10, 0.012)
                leftLowerLid.position = SCNVector3(0, -0.10 + close * 0.07, 0.012)
                rightLowerLid.position = SCNVector3(0, -0.10 + close * 0.07, 0.012)
            }
        }

        shieldNode.isHidden = (mood != .passwordShut)
        shieldNode.eulerAngles = SCNVector3(0, sin(engine.breathePhase * 2.0) * 0.25, 0)
        zzzPlaneNode.isHidden = (mood != .napping)
        if mood == .napping {
            zzzPlaneNode.position = SCNVector3(0.68, 0.90 + sin(engine.breathePhase * 1.6) * 0.08, 0.22)
        }
    }

    private func syncPeripheralsAndPaws(prefs: DeskPawPreferences, engine: DeskPawStateEngine, mood: CatMood) {
        let setup = prefs.deskSetup
        if lastDeskSetup != setup {
            lastDeskSetup = setup
            keyboardGroup.isHidden = !(setup == .compactKeyboardMouse || setup == .fullNumpadMouse || setup == .keyboardOnly)
            numpadGroup.isHidden = (setup != .fullNumpadMouse)
            mouseGroup.isHidden = !(setup == .compactKeyboardMouse || setup == .fullNumpadMouse)
            tabletGroup.isHidden = (setup != .drawingTablet)
            tabletPreviewFrame.isHidden = (setup != .drawingTablet)
            gamepadGroup.isHidden = (setup != .gamepad)
            stylusNode.isHidden = (setup != .drawingTablet)
        }

        // Desk layout offsets
        switch setup {
        case .compactKeyboardMouse:
            keyboardGroup.position = SCNVector3(-0.22, 0, 0)
            mouseGroup.position = SCNVector3(1.16, 0, 0.05)
        case .fullNumpadMouse:
            keyboardGroup.position = SCNVector3(-0.42, 0, 0)
            numpadGroup.position = SCNVector3(0.92, 0, 0)
            mouseGroup.position = SCNVector3(1.48, 0, 0.05)
        case .keyboardOnly, .catOnly:
            keyboardGroup.position = SCNVector3(0, 0, 0)
        case .drawingTablet:
            tabletGroup.position = SCNVector3(0.05, 0, 0)
        case .gamepad:
            gamepadGroup.position = SCNVector3(0, 0.06, 0.14)
        }

        // Keyboard Chassis + Keycaps & Live Depress
        if !keyboardGroup.isHidden {
            let bodyColor = prefs.keyboardBodyColor.nsColor
            if lastKeyboardBody != prefs.keyboardBodyColor {
                lastKeyboardBody = prefs.keyboardBodyColor
                kbChassisNode.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(bodyColor)
            }
            syncKeycapColorsAndPress(prefs: prefs, engine: engine)
        }

        // Mouse & Wheel
        if !mouseGroup.isHidden {
            if lastMouseColor != prefs.mouseColor {
                lastMouseColor = prefs.mouseColor
                mouseBodyNode.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(prefs.mouseColor.nsColor)
            }
            let scroll = engine.mouseScrollDelta
            mouseWheelNode.eulerAngles = SCNVector3(scroll * 3.5, 0, .pi * 0.5)
            let rgb = NSColor(hue: engine.rgbHue, saturation: 0.85, brightness: 0.95, alpha: 0.85)
            mouseRimNode.geometry?.firstMaterial?.diffuse.contents = rgb
            mouseRimNode.geometry?.firstMaterial?.emission.contents = rgb
        }

        // Drawing Tablet preview texture
        if setup == .drawingTablet {
            tabletPreviewFrame.position = SCNVector3(-1.05, 0.72 + sin(engine.breathePhase) * 0.025, -0.15)
            if engine.drawingTrail.count != lastTrailCount {
                lastTrailCount = engine.drawingTrail.count
                tabletPreviewCanvas.geometry?.firstMaterial?.diffuse.contents = texCache.drawingCanvasTexture(trail: engine.drawingTrail)
            }
        }

        // Gamepad thumbsticks
        if setup == .gamepad {
            gpStickL.eulerAngles = SCNVector3(engine.leftPawDown * 0.35, 0, (engine.leftPawTargetNorm - 0.5) * 0.65)
            gpStickR.eulerAngles = SCNVector3(engine.rightPawDown * 0.35, 0, engine.eyeOffsetX * 0.4)
        }

        // Arms / Paws 3D Kinematics (negative X rotates forward +Z onto keyboard/mouse)
        let lTap = engine.leftPawDown
        let rTap = engine.rightPawDown
        let lNorm = engine.leftPawTargetNorm // 0..1

        if mood == .lifted {
            // Dangling paws in mid-air
            let sway = sin(engine.breathePhase * 5.0) * 0.14
            leftShoulderPivot.eulerAngles = SCNVector3(-0.22, 0, 0.16 + sway)
            leftForearmNode.eulerAngles = SCNVector3(-0.15, 0, 0)
            rightShoulderPivot.eulerAngles = SCNVector3(-0.22, 0, -0.16 + sway)
            rightForearmNode.eulerAngles = SCNVector3(-0.15, 0, 0)
        } else if mood == .kneading {
            let kL = max(0, sin(engine.kneadPhase))
            let kR = max(0, sin(engine.kneadPhase + .pi))
            leftShoulderPivot.eulerAngles = SCNVector3(-0.88 + kL * 0.18, 0.10, 0.04)
            leftForearmNode.eulerAngles = SCNVector3(-0.35 - kL * 0.15, 0, 0)
            rightShoulderPivot.eulerAngles = SCNVector3(-0.88 + kR * 0.18, -0.10, -0.04)
            rightForearmNode.eulerAngles = SCNVector3(-0.35 - kR * 0.15, 0, 0)
        } else if setup == .gamepad {
            leftShoulderPivot.eulerAngles = SCNVector3(-0.78 + lTap * 0.12, 0.18, 0.08)
            leftForearmNode.eulerAngles = SCNVector3(-0.38, 0, 0)
            rightShoulderPivot.eulerAngles = SCNVector3(-0.78 + rTap * 0.12, -0.18, -0.08)
            rightForearmNode.eulerAngles = SCNVector3(-0.38, 0, 0)
        } else if setup == .drawingTablet {
            leftShoulderPivot.eulerAngles = SCNVector3(-0.82 + lTap * 0.18, 0.14, 0.05)
            leftForearmNode.eulerAngles = SCNVector3(-0.35, 0, 0)
            let drawYaw = engine.eyeOffsetX * 0.34
            let drawPitch = -0.84 + engine.eyeOffsetY * 0.14 + rTap * 0.14
            rightShoulderPivot.eulerAngles = SCNVector3(drawPitch, drawYaw, -0.05)
            rightForearmNode.eulerAngles = SCNVector3(-0.35, 0, 0)
        } else {
            // Standard 3D Keyboard + Mouse arm poses
            let aimYaw = (lNorm - 0.5) * 0.72
            let lStrike = lTap * 0.24
            leftShoulderPivot.eulerAngles = SCNVector3(-0.86 + lStrike, aimYaw, 0.05)
            leftForearmNode.eulerAngles = SCNVector3(-0.36 + lStrike * 0.35, 0, 0)

            let rStrike = rTap * 0.22
            let rightYaw: Double = (setup == .keyboardOnly || setup == .catOnly) ? 0.08 : 0.68
            rightShoulderPivot.eulerAngles = SCNVector3(-0.84 + rStrike, rightYaw, -0.06)
            rightForearmNode.eulerAngles = SCNVector3(-0.36 + rStrike * 0.35, 0, 0)
        }
    }

    private func syncKeycapColorsAndPress(prefs: DeskPawPreferences, engine: DeskPawStateEngine) {
        let baseColor: NSColor
        let accentDefault: NSColor = prefs.keyboardAccentColor.nsColor
        switch prefs.keycapSkin {
        case .classic: baseColor = NSColor(calibratedRed: 0.15, green: 0.16, blue: 0.20, alpha: 1)
        case .stars: baseColor = NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.30, alpha: 1)
        case .amber: baseColor = NSColor(calibratedRed: 0.24, green: 0.17, blue: 0.12, alpha: 1)
        case .cyber: baseColor = NSColor(calibratedRed: 0.10, green: 0.11, blue: 0.15, alpha: 1)
        }

        for (rIdx, rowNodes) in keycapGrid.enumerated() {
            for (cIdx, node) in rowNodes.enumerated() {
                let meta = keycapRowsMeta[rIdx][cIdx]
                let isPressed = engine.activeKeys.contains { k in
                    k.row == rIdx && abs(k.col - meta.col) < 0.85
                }
                let y: CGFloat = isPressed ? 0.042 : 0.075
                node.position = SCNVector3(node.position.x, y, node.position.z)

                let col: NSColor
                let em: NSColor?
                if isPressed {
                    col = accentDefault
                    em = accentDefault.withAlphaComponent(0.7)
                } else if prefs.keycapSkin == .cyber {
                    let hue = (engine.rgbHue + Double(cIdx) * 0.055 + Double(rIdx) * 0.04).truncatingRemainder(dividingBy: 1.0)
                    col = baseColor
                    em = NSColor(hue: hue, saturation: 0.9, brightness: 0.75, alpha: 0.45)
                } else if prefs.keycapSkin == .stars && (cIdx + rIdx) % 3 == 0 {
                    col = baseColor
                    em = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.36, alpha: 0.35)
                } else if prefs.keycapSkin == .amber && meta.isAccent {
                    col = NSColor(calibratedRed: 0.96, green: 0.65, blue: 0.14, alpha: 1)
                    em = NSColor(calibratedRed: 0.45, green: 0.25, blue: 0.04, alpha: 0.4)
                } else if meta.isAccent {
                    col = accentDefault
                    em = nil
                } else {
                    col = baseColor
                    em = nil
                }
                let mat = node.geometry?.firstMaterial
                mat?.diffuse.contents = col
                mat?.emission.contents = em ?? NSColor.black
            }
        }
    }

    private func syncAccessories(prefs: DeskPawPreferences, engine: DeskPawStateEngine) {
        // Neck & Head
        let hasScarf = (prefs.neckAccessory == .redScarf || prefs.neckAccessory == .plaidScarf)
        scarfGroup.isHidden = !hasScarf
        if prefs.neckAccessory == .plaidScarf {
            let plaidMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.16, green: 0.46, blue: 0.30, alpha: 1))
            let stripeRed = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.82, green: 0.18, blue: 0.22, alpha: 1))
            scarfRing.geometry?.firstMaterial = plaidMat
            scarfTail1.geometry?.firstMaterial = plaidMat
            scarfTail2.geometry?.firstMaterial = stripeRed
        } else {
            let redMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.85, green: 0.14, blue: 0.20, alpha: 1))
            let whiteMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.92, alpha: 1))
            scarfRing.geometry?.firstMaterial = redMat
            scarfTail1.geometry?.firstMaterial = redMat
            scarfTail2.geometry?.firstMaterial = whiteMat
        }
        collarGroup.isHidden = (prefs.neckAccessory != .bellCollar)
        crownNode.isHidden = true

        // Antlers
        antlersGroup.isHidden = !prefs.antlers

        // Santa Hat 4 positions
        santaHatPivot.isHidden = (prefs.santaHat == .none)
        switch prefs.santaHat {
        case .none: break
        case .classic:
            santaHatPivot.position = SCNVector3(0, 0.48, 0.04)
            santaHatPivot.eulerAngles = SCNVector3(0.10, 0, -0.06)
            santaHatPivot.scale = SCNVector3(1.0, 1.0, 1.0)
        case .miniLeft:
            santaHatPivot.position = SCNVector3(-0.24, 0.45, 0.04)
            santaHatPivot.eulerAngles = SCNVector3(0.10, 0, 0.32)
            santaHatPivot.scale = SCNVector3(0.66, 0.70, 0.66)
        case .miniRight:
            santaHatPivot.position = SCNVector3(0.24, 0.45, 0.04)
            santaHatPivot.eulerAngles = SCNVector3(0.10, 0, -0.32)
            santaHatPivot.scale = SCNVector3(0.66, 0.70, 0.66)
        case .curved:
            santaHatPivot.position = SCNVector3(0, 0.49, 0.04)
            santaHatPivot.eulerAngles = SCNVector3(0.14, 0, 0.24)
            santaHatPivot.scale = SCNVector3(0.96, 1.05, 0.96)
        }
        santaPomNode.position = SCNVector3(-0.14 + sin(engine.breathePhase * 3.0) * 0.025, 0.43, -0.04)

        // Headphones
        let hp = prefs.headphones
        headphonesGroup.isHidden = (hp == .none)
        if hp != .none {
            if lastHeadphones != hp {
                lastHeadphones = hp
                let bandMat: SCNMaterial
                let cupMat: SCNMaterial
                switch hp {
                case .walkmanOrange:
                    bandMat = Cat3DMaterials.glossy(NSColor(white: 0.72, alpha: 1))
                    cupMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.98, green: 0.45, blue: 0.14, alpha: 1))
                case .studio:
                    bandMat = Cat3DMaterials.mattePlastic(NSColor(white: 0.16, alpha: 1))
                    cupMat = Cat3DMaterials.mattePlastic(NSColor(white: 0.24, alpha: 1))
                case .gamingRGB, .none:
                    bandMat = Cat3DMaterials.mattePlastic(NSColor(white: 0.14, alpha: 1))
                    cupMat = Cat3DMaterials.mattePlastic(NSColor(white: 0.18, alpha: 1))
                }
                hpBandNode.geometry?.firstMaterial = bandMat
                hpCupL.geometry?.firstMaterial = cupMat
                hpCupR.geometry?.firstMaterial = cupMat
            }
            let showRGB = (hp == .gamingRGB)
            hpRgbRingL.isHidden = !showRGB
            hpRgbRingR.isHidden = !showRGB
            if showRGB {
                let rgb = NSColor(hue: engine.rgbHue, saturation: 0.95, brightness: 1.0, alpha: 1.0)
                let mat = Cat3DMaterials.glossy(rgb, emission: rgb)
                hpRgbRingL.geometry?.firstMaterial = mat
                hpRgbRingR.geometry?.firstMaterial = mat
            }
        }

        // Fairy Lights
        fairyLightsGroup.isHidden = !prefs.fairyLights || keyboardGroup.isHidden
        if !fairyLightsGroup.isHidden {
            let colors: [NSColor] = [
                NSColor(calibratedRed: 1.0, green: 0.35, blue: 0.35, alpha: 1),
                NSColor(calibratedRed: 1.0, green: 0.85, blue: 0.25, alpha: 1),
                NSColor(calibratedRed: 0.30, green: 0.95, blue: 0.52, alpha: 1),
                NSColor(calibratedRed: 0.35, green: 0.72, blue: 1.0, alpha: 1)
            ]
            for (i, bulb) in fairyBulbNodes.enumerated() {
                let twinkle = 0.5 + 0.5 * sin(engine.breathePhase * 3.5 + Double(i) * 1.1)
                let c = colors[i % colors.count]
                bulb.geometry?.firstMaterial?.diffuse.contents = c
                bulb.geometry?.firstMaterial?.emission.contents = c.withAlphaComponent(0.45 + twinkle * 0.55)
            }
        }

        // Yarn Ball Toy
        yarnBallGroup.isHidden = !(engine.mood == .playingYarn && prefs.yarnToyEnabled)
        if !yarnBallGroup.isHidden {
            yarnBallGroup.position = SCNVector3(-1.32 + engine.yarnShiftX * 0.03, 0.14, 0.18)
            yarnBallGroup.eulerAngles = SCNVector3(engine.yarnAngle, engine.yarnAngle * 0.5, 0)
        }
    }

    private func syncFX(prefs: DeskPawPreferences, engine: DeskPawStateEngine, mood: CatMood) {
        // Floating 3D Keycaps
        let showKeys = prefs.showFloatingKeycaps && !prefs.privacyModePawsOnly && mood != .passwordShut
        for (idx, node) in floatingKeyNodes.enumerated() {
            if showKeys, idx < engine.floatingKeycaps.count {
                let fk = engine.floatingKeycaps[idx]
                let t = fk.age / max(fk.lifetime, 0.01)
                node.isHidden = false
                let baseX = (fk.xNormalized - 0.5) * 1.7 - 0.18
                node.position = SCNVector3(
                    baseX + fk.driftX * 0.01 * t,
                    -0.38 + t * 1.25,
                    0.55 + t * 0.20
                )
                node.eulerAngles = SCNVector3(0.45 + t * 0.5, fk.tilt * 2.5, fk.tilt)
                node.opacity = max(0, 1.0 - t)
                let tex = texCache.keycapTopTexture(label: fk.label, isAccent: fk.isAccent, accentColor: prefs.keyboardAccentColor.nsColor)
                node.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(.white)
                node.geometry?.firstMaterial?.diffuse.contents = tex
                node.geometry?.firstMaterial?.emission.contents = tex
            } else {
                node.isHidden = true
            }
        }

        // Purr 3D Hearts
        for (idx, node) in purrHeartNodes.enumerated() {
            if idx < engine.purrHearts.count {
                let h = engine.purrHearts[idx]
                let t = h.age / max(h.lifetime, 0.01)
                node.isHidden = false
                node.position = SCNVector3(
                    h.x * 0.022 + sin(t * 5.0) * 0.08,
                    0.55 + (-h.y) * 0.018 + t * 0.65,
                    0.45
                )
                node.eulerAngles = SCNVector3(0, t * .pi * 1.5, 0)
                node.opacity = max(0, 1.0 - t)
            } else {
                node.isHidden = true
            }
        }

        // Ambient 3D Snow / Starlight
        let showSnow = prefs.snowParticles
        let showStars = prefs.starlightSparkles
        for (idx, node) in ambientParticleNodes.enumerated() {
            if idx < engine.ambientParticles.count {
                let p = engine.ambientParticles[idx]
                let visible = p.isStar ? showStars : showSnow
                node.isHidden = !visible
                if visible {
                    node.position = SCNVector3(
                        (p.x - 0.5) * 4.4,
                        (0.5 - p.y) * 2.8,
                        p.isStar ? -0.45 : 0.65
                    )
                    if p.isStar {
                        node.eulerAngles = SCNVector3(0, p.phase, 0)
                    }
                }
            } else {
                node.isHidden = true
            }
        }
    }
}

private extension SCNNode {
    func materialOrCreate() {
        if geometry?.firstMaterial == nil {
            geometry?.firstMaterial = SCNMaterial()
        }
    }
}
