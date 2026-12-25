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
    // Stylized Indie Vinyl-Toy Cel + Velvet Rim shader driven by lighting contribution
    // (works cleanly across pitch-black, Russian blue, ginger, and pastel coats).
    static let indieToonFragment = """
    #pragma arguments
    float4 rimColor;
    float4 shadowTint;
    float rimStrength;
    #pragma body
    float3 N = normalize(_surface.normal);
    float3 V = normalize(_surface.view);
    float ndotv = clamp(dot(N, V), 0.0, 1.0);
    float lightLum = dot(_lightingContribution.diffuse, float3(0.299, 0.587, 0.114));
    float b1 = smoothstep(0.08, 0.18, lightLum);
    float b2 = smoothstep(0.32, 0.46, lightLum);
    float b3 = smoothstep(0.65, 0.80, lightLum);
    float band = 0.62 + b1 * 0.16 + b2 * 0.14 + b3 * 0.08;
    float3 albedo = _surface.diffuse.rgb;
    float3 shadowed = albedo * shadowTint.rgb * 0.72;
    float3 lit = albedo * (0.70 + band * 0.36);
    float3 cel = mix(shadowed, lit, smoothstep(0.05, 0.26, lightLum));
    float3 envAmbient = albedo * _lightingContribution.ambient * 0.22;
    float rim = smoothstep(0.66, 0.92, 1.0 - ndotv);
    _output.color.rgb = cel + envAmbient + _lightingContribution.specular * 0.18 + rimColor.rgb * rim * rimStrength;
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
        rimColor: NSColor
    ) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        if let texture {
            m.diffuse.contents = texture
        } else {
            m.diffuse.contents = color
        }
        m.specular.contents = NSColor(white: 0.06, alpha: 1.0)
        m.shininess = 0.06
        m.fresnelExponent = 1.6
        m.shaderModifiers = [.fragment: CatShaderModifiers.indieToonFragment]
        let rimVec = SCNVector4(rimColor.redComponent, rimColor.greenComponent, rimColor.blueComponent, 1.0)
        let shadowVec = SCNVector4(0.84, 0.83, 0.94, 1.0)
        m.setValue(NSValue(scnVector4: rimVec), forKey: "rimColor")
        m.setValue(NSValue(scnVector4: shadowVec), forKey: "shadowTint")
        let adaptiveRim: CGFloat = color.brightnessComponent < 0.25 ? 0.14 : (color.brightnessComponent < 0.55 ? 0.10 : 0.06)
        m.setValue(adaptiveRim, forKey: "rimStrength")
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
        m.specular.contents = NSColor(white: 0.14, alpha: 1.0)
        m.shininess = 0.18
        m.shaderModifiers = [.fragment: CatShaderModifiers.indieToonFragment]
        m.setValue(NSValue(scnVector4: SCNVector4(0.95, 0.95, 1.0, 1.0)), forKey: "rimColor")
        m.setValue(NSValue(scnVector4: SCNVector4(0.84, 0.82, 0.92, 1.0)), forKey: "shadowTint")
        m.setValue(0.10 as CGFloat, forKey: "rimStrength")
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
        m.shininess = 0.88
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
    // Parametric UV mesh builder with smooth analytical/finite-difference normals
    private static func buildSurfaceGeometry(
        uSteps: Int,
        vSteps: Int,
        pointAt: (Float, Float) -> SIMD3<Float>
    ) -> SCNGeometry {
        let cols = uSteps + 1
        let rows = vSteps + 1
        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        positions.reserveCapacity(cols * rows)
        normals.reserveCapacity(cols * rows)
        uvs.reserveCapacity(cols * rows)

        let eps: Float = 0.0025
        for iv in 0...vSteps {
            let v = Float(iv) / Float(vSteps)
            let vMinus = max(0.001, v - eps)
            let vPlus = min(0.999, v + eps)
            for iu in 0...uSteps {
                let u = Float(iu) / Float(uSteps)
                let p = pointAt(u, v)
                let pu1 = pointAt(u - eps, v)
                let pu2 = pointAt(u + eps, v)
                let pv1 = pointAt(u, vMinus)
                let pv2 = pointAt(u, vPlus)

                let du = pu2 - pu1
                let dv = pv2 - pv1
                var n = simd_cross(du, dv)
                let len = simd_length(n)
                if len > 1e-6 {
                    n /= len
                } else {
                    n = p.y >= 0 ? SIMD3<Float>(0, 1, 0) : SIMD3<Float>(0, -1, 0)
                }
                // SceneKit SCNSphere texture convention: u = 0.5 faces +Z front, v=0 top of texture
                positions.append(SCNVector3(p.x, p.y, p.z))
                normals.append(SCNVector3(n.x, n.y, n.z))
                uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(v)))
            }
        }

        var indices: [Int32] = []
        indices.reserveCapacity(uSteps * vSteps * 6)
        for iv in 0..<vSteps {
            for iu in 0..<uSteps {
                let a = Int32(iv * cols + iu)
                let b = Int32(iv * cols + iu + 1)
                let c = Int32((iv + 1) * cols + iu)
                let d = Int32((iv + 1) * cols + iu + 1)
                indices.append(a)
                indices.append(c)
                indices.append(b)
                indices.append(b)
                indices.append(c)
                indices.append(d)
            }
        }

        let posSource = SCNGeometrySource(vertices: positions)
        let normSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: uvs)
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [posSource, normSource, uvSource], elements: [element])
    }

    // Sculpted Indie Vinyl Mochi/Bao Head: smooth plump chibi width, soft cheeks, clean frontal curve
    static func sculptedHeadGeometry() -> SCNGeometry {
        buildSurfaceGeometry(uSteps: 48, vSteps: 32) { u, v in
            let theta = (u - 0.5) * Float.pi * 2.0 // u=0.5 -> theta=0 (+Z front)
            let phi = v * Float.pi                  // v=0 top pole, v=1 bottom pole
            let sinPhi = sin(phi)
            let cosPhi = cos(phi)
            let nx = sinPhi * sin(theta)
            let ny = cosPhi
            let nz = sinPhi * cos(theta)

            let cheekBand = exp(-pow((ny + 0.18) / 0.45, 2))
            let crownTaper: Float = ny > 0.25 ? (1.0 - 0.045 * pow((ny - 0.25) / 0.75, 1.5)) : 1.0
            let rx: Float = 0.65 * crownTaper * (1.0 + 0.045 * cheekBand)
            let ry: Float = 0.51
            let rz: Float = 0.53 * (1.0 + 0.025 * cheekBand)

            let px = nx * rx
            var py = ny * ry
            var pz = nz * rz

            // Subtle smooth frontal ease so eyes sit flush without distorting surface normals
            if nz > 0.20 {
                let faceMask = pow((nz - 0.20) / 0.80, 1.6)
                pz -= faceMask * 0.022
            }

            if ny < -0.58 {
                py += (-0.58 - ny) * 0.05
            }
            return SIMD3<Float>(px, py, pz)
        }
    }

    // Seamless Velvety Playful S-Curve Plush Tail curling upward like a designer vinyl figurine
    static func sculptedTailGeometry() -> SCNGeometry {
        let uSteps = 20
        let vSteps = 32
        func centerAt(_ t: Float) -> SIMD3<Float> {
            let x = 0.08 + 0.54 * sin(t * Float.pi * 0.72)
            let y = 0.06 * sin(t * Float.pi) + 0.52 * pow(t, 1.65)
            let z = -0.10 * sin(t * Float.pi * 1.1)
            return SIMD3<Float>(x, y, z)
        }
        func radiusAt(_ t: Float) -> Float {
            if t > 0.88 {
                let tipT = (t - 0.88) / 0.12
                return 0.086 * sqrt(max(0.01, 1.0 - tipT * tipT))
            }
            return 0.056 + 0.036 * sin(t * Float.pi * 0.72)
        }

        let cols = uSteps + 1
        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        for iv in 0...vSteps {
            let t = Float(iv) / Float(vSteps)
            let c = centerAt(t)
            let cNext = centerAt(min(1.0, t + 0.015))
            let cPrev = centerAt(max(0.0, t - 0.015))
            let tan = simd_normalize(cNext - cPrev)
            let refUp = SIMD3<Float>(0, 0, 1)
            let n1 = simd_normalize(simd_cross(tan, refUp))
            let n2 = simd_normalize(simd_cross(n1, tan))
            let r = radiusAt(t)

            for iu in 0...uSteps {
                let u = Float(iu) / Float(uSteps)
                let ang = u * Float.pi * 2.0
                let radial = n1 * cos(ang) + n2 * sin(ang)
                let p = c + radial * r
                var norm = radial
                if t > 0.94 {
                    norm = simd_normalize(mix(radial, tan, t: (t - 0.94) / 0.06))
                }
                positions.append(SCNVector3(p.x, p.y, p.z))
                normals.append(SCNVector3(norm.x, norm.y, norm.z))
                uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(t)))
            }
        }
        var indices: [Int32] = []
        for iv in 0..<vSteps {
            for iu in 0..<uSteps {
                let a = Int32(iv * cols + iu)
                let b = Int32(iv * cols + iu + 1)
                let c = Int32((iv + 1) * cols + iu)
                let d = Int32((iv + 1) * cols + iu + 1)
                indices.append(a); indices.append(b); indices.append(c)
                indices.append(b); indices.append(d); indices.append(c)
            }
        }
        return SCNGeometry(
            sources: [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals), SCNGeometrySource(textureCoordinates: uvs)],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
    }

    // Seamless Chubby Gumdrop/Pear Sitting Torso
    static func sculptedBodyGeometry() -> SCNGeometry {
        buildSurfaceGeometry(uSteps: 40, vSteps: 28) { u, v in
            let theta = (u - 0.5) * Float.pi * 2.0
            let phi = v * Float.pi
            let sinPhi = sin(phi)
            let cosPhi = cos(phi)
            let nx = sinPhi * sin(theta)
            let ny = cosPhi
            let nz = sinPhi * cos(theta)

            // Pear silhouette: narrower top shoulders, wide plump hip & tummy bottom
            let tDown = (1.0 - ny) * 0.5 // 0 at top, 1 at bottom
            let pear = 0.72 + 0.38 * sin(min(tDown * 1.15, 1.0) * Float.pi * 0.75)
            let rx: Float = 0.52 * pear
            let ry: Float = 0.48
            let rz: Float = 0.46 * pear

            let px = nx * rx
            var py = ny * ry
            var pz = nz * rz

            // Cozy plump tummy curve + stable seated bottom
            if nz > 0.1 {
                let belly = exp(-pow((ny + 0.18) / 0.42, 2)) * pow(nz, 1.2)
                pz += belly * 0.055
            }
            if ny < -0.62 {
                py = -0.62 * ry + (ny + 0.62) * ry * 0.28
            }
            return SIMD3<Float>(px, py, pz)
        }
    }

    // Organic Lofted Indie Toy Cat Ear (thick curved rim, plush rounded tip, subtle cupped front)
    static func sculptedEarGeometry(inner: Bool = false) -> SCNGeometry {
        let uSteps = 20
        let vSteps = 14
        return buildSurfaceGeometry(uSteps: uSteps, vSteps: vSteps) { u, v in
            let ang = u * Float.pi * 2.0
            // v = 0 -> tip (dome cap), v = 1 -> wide curved base
            let height: Float = inner ? 0.28 : 0.44
            let profile = pow(sin(v * Float.pi * 0.5), 0.78) // rounded chubby tip
            let radiusX: Float = (inner ? 0.125 : 0.225) * profile
            let radiusZ: Float = (inner ? 0.055 : 0.125) * (0.45 + 0.55 * profile)

            var x = cos(ang) * radiusX
            var z = sin(ang) * radiusZ
            // Gentle outward-curve & cupped front cavity on outer ear
            if !inner && sin(ang) > 0 {
                z *= 0.62
            }
            let bendBack: Float = (1.0 - v) * 0.025
            let y = (1.0 - v) * height
            x *= (1.0 + 0.05 * (1.0 - v))
            return SIMD3<Float>(x, y, z - bendBack)
        }
    }

    // Plush Marshmallow Mitten Paw (soft scalloped 3-toe pillow, zero pointy claws)
    static func sculptedPawGeometry() -> SCNGeometry {
        buildSurfaceGeometry(uSteps: 28, vSteps: 20) { u, v in
            let theta = (u - 0.5) * Float.pi * 2.0
            let phi = v * Float.pi
            let sinPhi = sin(phi)
            let nx = sinPhi * sin(theta)
            let ny = cos(phi)
            let nz = sinPhi * cos(theta)

            var rx: Float = 0.165
            let ry: Float = 0.105
            let rz: Float = 0.185

            // Wider squishy front toe cushion
            if nz > 0 {
                rx *= (1.0 + 0.10 * nz)
            }
            let px = nx * rx
            var py = ny * ry
            var pz = nz * rz

            // Soft 3 scalloped finger pillows across the front edge
            if nz > 0.35 && abs(ny) < 0.75 {
                let scallop = cos(nx * Float.pi * 3.0) * 0.5 + 0.5
                pz += scallop * pow((nz - 0.35) / 0.65, 1.3) * 0.026
            }
            // Gently flatter bottom pad
            if ny < -0.4 {
                py = -0.4 * ry + (ny + 0.4) * ry * 0.45
            }
            return SIMD3<Float>(px, py, pz)
        }
    }

    // Tapered Plush Forearm Sleeve
    static func sculptedArmGeometry(length: Float = 0.36) -> SCNGeometry {
        buildSurfaceGeometry(uSteps: 20, vSteps: 14) { u, v in
            let ang = u * Float.pi * 2.0
            let t = v // 0 top cap -> 1 bottom wrist
            let endCap = sin(min(max(t, 0.02), 0.98) * Float.pi)
            let capFactor = pow(endCap, 0.28)
            let r = (0.088 + 0.032 * t) * capFactor
            let y = (0.5 - t) * length
            return SIMD3<Float>(cos(ang) * r, y, sin(ang) * r)
        }
    }

    // Sleek Tapered Upper Eyelash Curve (cute friendly anime-vinyl look)
    static func upperLashArcGeometry(radius: CGFloat = 0.156) -> SCNGeometry {
        let path = NSBezierPath()
        let steps = 16
        let startA: CGFloat = 0.12 * .pi
        let endA: CGFloat = 0.88 * .pi
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let a = startA + t * (endA - startA)
            let thick = 0.011 + 0.016 * sin(t * .pi)
            let r = radius + thick * 0.5
            let pt = NSPoint(x: cos(a) * r, y: sin(a) * r)
            if i == 0 { path.move(to: pt) } else { path.line(to: pt) }
        }
        for i in (0...steps).reversed() {
            let t = CGFloat(i) / CGFloat(steps)
            let a = startA + t * (endA - startA)
            let thick = 0.011 + 0.016 * sin(t * .pi)
            let r = radius - thick * 0.5
            path.line(to: NSPoint(x: cos(a) * r, y: sin(a) * r))
        }
        path.close()
        let shape = SCNShape(path: path, extrusionDepth: 0.022)
        shape.chamferRadius = 0.006
        return shape
    }

    static func noseGeometry() -> SCNGeometry {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: -0.048, y: 0.024))
        path.curve(
            to: NSPoint(x: 0.048, y: 0.024),
            controlPoint1: NSPoint(x: -0.018, y: 0.036),
            controlPoint2: NSPoint(x: 0.018, y: 0.036)
        )
        path.curve(
            to: NSPoint(x: 0, y: -0.030),
            controlPoint1: NSPoint(x: 0.048, y: -0.005),
            controlPoint2: NSPoint(x: 0.018, y: -0.030)
        )
        path.curve(
            to: NSPoint(x: -0.048, y: 0.024),
            controlPoint1: NSPoint(x: -0.018, y: -0.030),
            controlPoint2: NSPoint(x: -0.048, y: -0.005)
        )
        path.close()
        let shape = SCNShape(path: path, extrusionDepth: 0.038)
        shape.chamferRadius = 0.014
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
    private var irisImages: [String: NSImage] = [:]
    private var keycapImages: [String: NSImage] = [:]
    private var zzzImage: NSImage?

    func irisTexture(for color: NSColor) -> NSImage {
        let key = color.description
        if let hit = irisImages[key] { return hit }
        let size = NSSize(width: 128, height: 128)
        let img = NSImage(size: size)
        img.lockFocus()
        if let ctx = NSGraphicsContext.current?.cgContext {
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
            let cal = color.usingColorSpace(.deviceRGB) ?? color
            cal.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            let topShadow = NSColor(calibratedHue: h, saturation: min(1.0, s * 1.15), brightness: max(0.28, b * 0.56), alpha: 1).cgColor
            let midTone = cal.cgColor
            let bottomGlow = NSColor(calibratedHue: h, saturation: max(0.28, s * 0.72), brightness: min(1.0, b * 1.24 + 0.12), alpha: 1).cgColor
            let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [bottomGlow, midTone, topShadow] as CFArray,
                locations: [0.0, 0.52, 1.0]
            )!
            ctx.drawLinearGradient(grad, start: CGPoint(x: 64, y: 0), end: CGPoint(x: 64, y: 128), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else {
            color.setFill()
            NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()
        }
        img.unlockFocus()
        if irisImages.count > 24 { irisImages.removeAll() }
        irisImages[key] = img
        return img
    }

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
                startRadius: 0,
                endCenter: CGPoint(x: frontX, y: midY * 0.92),
                endRadius: 44,
                options: [.drawsBeforeStartLocation]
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

        // Soft indie-toy cheek blush + subtle painted freckles on front UV
        ctx.setFillColor(pal.earInner.nsColor.withAlphaComponent(0.36).cgColor)
        ctx.fillEllipse(in: CGRect(x: frontX - 31, y: h * 0.34, width: 17, height: 10))
        ctx.fillEllipse(in: CGRect(x: frontX + 14, y: h * 0.34, width: 17, height: 10))
        ctx.setStrokeColor(pal.earInner.nsColor.withAlphaComponent(0.45).cgColor)
        ctx.setLineWidth(1.6)
        for sideX in [frontX - 25.0, frontX + 20.0] {
            for dx in [-3.0, 2.0, 7.0] {
                ctx.move(to: CGPoint(x: sideX + dx, y: h * 0.36))
                ctx.addLine(to: CGPoint(x: sideX + dx + 2.0, y: h * 0.40))
                ctx.strokePath()
            }
        }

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
    private let haunchLNode = SCNNode()
    private let haunchRNode = SCNNode()
    private let footLNode = SCNNode()
    private let footRNode = SCNNode()

    // Head & Face
    private let neckPivot = SCNNode()
    private let headNode = SCNNode()
    private let muzzleL = SCNNode()
    private let muzzleR = SCNNode()
    private let blushL = SCNNode()
    private let blushR = SCNNode()
    private let noseNode = SCNNode()
    private var mouthNodes: [SCNNode] = []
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
    private let leftEyeRim = SCNNode()
    private let rightEyeRim = SCNNode()

    // Arms & Paws (Shoulder -> Forearm -> Marshmallow Mitten Paw + Bean Pad)
    private let leftShoulderPivot = SCNNode()
    private let leftForearmNode = SCNNode()
    private let leftPawNode = SCNNode()
    private let leftPawTipNode = SCNNode()
    private let leftPawPad = SCNNode()
    private var leftPawToes: [SCNNode] = []
    private let stylusNode = SCNNode()

    private let rightShoulderPivot = SCNNode()
    private let rightForearmNode = SCNNode()
    private let rightPawNode = SCNNode()
    private let rightPawTipNode = SCNNode()
    private let rightPawPad = SCNNode()
    private var rightPawToes: [SCNNode] = []

    // 10-Segment Velvety Continuous Tail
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
        cam.fieldOfView = 31
        cam.zNear = 0.2
        cam.zFar = 50
        cameraNode.camera = cam
        cameraNode.position = SCNVector3(0, 0.42, 6.50)
        cameraNode.look(at: SCNVector3(0, -0.08, 0.06))
        cameraOrbitPivot.addChildNode(cameraNode)

        // Warm creamy studio key spotlight
        let keyLight = SCNLight()
        keyLight.type = .spot
        keyLight.color = NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.92, alpha: 1.0)
        keyLight.intensity = 1140
        keyLight.castsShadow = true
        keyLight.shadowRadius = 5.0
        keyLight.shadowSampleCount = 8
        keyLight.shadowColor = NSColor.black.withAlphaComponent(0.28)
        keyLight.spotInnerAngle = 36
        keyLight.spotOuterAngle = 82
        let keyNode = SCNNode()
        keyNode.light = keyLight
        keyNode.position = SCNVector3(-2.4, 4.4, 4.7)
        keyNode.look(at: SCNVector3(0, -0.18, 0))
        scene.rootNode.addChildNode(keyNode)

        // Soft cool fill light from right
        let fillLight = SCNLight()
        fillLight.type = .omni
        fillLight.color = NSColor(calibratedRed: 0.80, green: 0.90, blue: 1.0, alpha: 1.0)
        fillLight.intensity = 460
        let fillNode = SCNNode()
        fillNode.light = fillLight
        fillNode.position = SCNVector3(3.4, 1.4, 3.8)
        scene.rootNode.addChildNode(fillNode)

        // Crisp sky rim back light for designer-toy contour separation
        let rimLight = SCNLight()
        rimLight.type = .directional
        rimLight.color = NSColor(calibratedRed: 0.88, green: 0.94, blue: 1.0, alpha: 1.0)
        rimLight.intensity = 760
        let rimNode = SCNNode()
        rimNode.light = rimLight
        rimNode.position = SCNVector3(0.4, 2.8, -4.5)
        rimNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(rimNode)

        // Soft bounced ambient base
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = NSColor(calibratedWhite: 0.95, alpha: 1.0)
        ambient.intensity = 380
        let ambNode = SCNNode()
        ambNode.light = ambient
        scene.rootNode.addChildNode(ambNode)
    }

    // MARK: - 3D Cat Skeleton & Sculpted Indie Toy Anatomy

    private func buildCatRig() {
        catRoot.position = SCNVector3(0, 0.0, -0.18)
        scene.rootNode.addChildNode(catRoot)

        // Sculpted Seamless Pear/Gumdrop Sitting Body
        torsoPivot.position = SCNVector3(0, -0.45, -0.14)
        catRoot.addChildNode(torsoPivot)

        torsoNode.geometry = Cat3DShapes.sculptedBodyGeometry()
        torsoNode.position = SCNVector3(0, -0.02, 0)
        torsoPivot.addChildNode(torsoNode)

        // Subtle torsoLower anchor & belly chest patch (for tuxedo / bicolor / calico)
        let lowerAnchor = SCNSphere(radius: 0.34)
        lowerAnchor.segmentCount = 20
        torsoLowerNode.geometry = lowerAnchor
        torsoLowerNode.position = SCNVector3(0, -0.22, -0.02)
        torsoLowerNode.isHidden = true
        torsoPivot.addChildNode(torsoLowerNode)

        let bellyGeo = SCNSphere(radius: 0.30)
        bellyGeo.segmentCount = 28
        bellyNode.geometry = bellyGeo
        bellyNode.position = SCNVector3(0, 0.06, 0.25)
        bellyNode.scale = SCNVector3(0.92, 1.06, 0.44)
        torsoPivot.addChildNode(bellyNode)

        // Plump tucked bunny/kitty haunches & stubby feet
        let haunchGeo = SCNSphere(radius: 0.20)
        haunchGeo.segmentCount = 24
        haunchLNode.geometry = haunchGeo
        haunchLNode.position = SCNVector3(-0.34, -0.24, 0.08)
        haunchLNode.scale = SCNVector3(0.92, 0.96, 1.12)
        torsoPivot.addChildNode(haunchLNode)

        haunchRNode.geometry = haunchGeo.copy() as? SCNGeometry
        haunchRNode.position = SCNVector3(0.34, -0.24, 0.08)
        haunchRNode.scale = SCNVector3(0.92, 0.96, 1.12)
        torsoPivot.addChildNode(haunchRNode)

        let footGeo = SCNSphere(radius: 0.12)
        footLNode.geometry = footGeo
        footLNode.position = SCNVector3(-0.35, -0.35, 0.24)
        footLNode.scale = SCNVector3(1.02, 0.62, 1.28)
        torsoPivot.addChildNode(footLNode)

        footRNode.geometry = footGeo.copy() as? SCNGeometry
        footRNode.position = SCNVector3(0.35, -0.35, 0.24)
        footRNode.scale = SCNVector3(1.02, 0.62, 1.28)
        torsoPivot.addChildNode(footRNode)

        // Velvety Seamless Sculpted S-Curve Plush Tail (zero ribbed joints)
        let tailRootJoint = SCNNode()
        tailRootJoint.position = SCNVector3(0.32, -0.25, -0.24)
        torsoPivot.addChildNode(tailRootJoint)
        tailSegments.append(tailRootJoint)

        let tailMeshNode = SCNNode(geometry: Cat3DShapes.sculptedTailGeometry())
        tailRootJoint.addChildNode(tailMeshNode)
        tailGeometryNodes.append(tailMeshNode)

        tailCharmRoot.position = SCNVector3(0.49, 0.58, -0.02)
        tailRootJoint.addChildNode(tailCharmRoot)

        // Neck + Sculpted Chibi Bao/Mochi Head
        neckPivot.position = SCNVector3(0, 0.36, 0.03)
        torsoPivot.addChildNode(neckPivot)

        headNode.geometry = Cat3DShapes.sculptedHeadGeometry()
        headNode.position = SCNVector3(0, 0.18, 0.02)
        neckPivot.addChildNode(headNode)

        // Soft sculpted muzzle cushions (:3 smile rests right on them)
        let cheekGeo = SCNSphere(radius: 0.060)
        cheekGeo.segmentCount = 20
        muzzleL.geometry = cheekGeo
        muzzleL.position = SCNVector3(-0.052, -0.112, 0.495)
        muzzleL.scale = SCNVector3(1.12, 0.72, 0.35)
        headNode.addChildNode(muzzleL)

        muzzleR.geometry = cheekGeo.copy() as? SCNGeometry
        muzzleR.position = SCNVector3(0.052, -0.112, 0.495)
        muzzleR.scale = SCNVector3(1.12, 0.72, 0.35)
        headNode.addChildNode(muzzleR)

        // Soft Embossed Sakura Cheek Blush Ovals cleanly flush on cheeks
        let blushGeo = SCNSphere(radius: 0.088)
        blushGeo.segmentCount = 18
        let blushMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.98, green: 0.54, blue: 0.64, alpha: 0.72))
        blushGeo.firstMaterial = blushMat
        blushL.geometry = blushGeo
        blushL.position = SCNVector3(-0.32, -0.135, 0.415)
        blushL.scale = SCNVector3(1.22, 0.62, 0.18)
        blushL.eulerAngles = SCNVector3(0.08, -0.45, 0.10)
        headNode.addChildNode(blushL)

        blushR.geometry = blushGeo.copy() as? SCNGeometry
        blushR.position = SCNVector3(0.32, -0.135, 0.415)
        blushR.scale = SCNVector3(1.22, 0.62, 0.18)
        blushR.eulerAngles = SCNVector3(0.08, 0.45, -0.10)
        headNode.addChildNode(blushR)

        // Rounded Candy Nose
        noseNode.geometry = Cat3DShapes.noseGeometry()
        noseNode.position = SCNVector3(0, -0.072, 0.515)
        noseNode.materialOrCreate()
        headNode.addChildNode(noseNode)

        // Crisp ":3" Smile Arcs on front face
        let smileMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.94, green: 0.58, blue: 0.66, alpha: 0.98))
        for side in [-1.0, 1.0] {
            let smilePath = NSBezierPath()
            let rOut: CGFloat = 0.044
            let rIn: CGFloat = 0.030
            for i in 0...10 {
                let a = .pi + CGFloat(i) / 10.0 * .pi
                let pt = NSPoint(x: cos(a) * rOut, y: sin(a) * rOut)
                if i == 0 { smilePath.move(to: pt) } else { smilePath.line(to: pt) }
            }
            for i in (0...10).reversed() {
                let a = .pi + CGFloat(i) / 10.0 * .pi
                smilePath.line(to: NSPoint(x: cos(a) * rIn, y: sin(a) * rIn))
            }
            smilePath.close()
            let shape = SCNShape(path: smilePath, extrusionDepth: 0.016)
            shape.chamferRadius = 0.004
            shape.firstMaterial = smileMat
            let smileNode = SCNNode(geometry: shape)
            smileNode.position = SCNVector3(side * 0.036, -0.108, 0.506)
            headNode.addChildNode(smileNode)
            mouthNodes.append(smileNode)
        }

        // Delicate Crisp Whiskers (3 per cheek)
        let whiskerMat = Cat3DMaterials.mattePlastic(NSColor(white: 0.92, alpha: 0.92))
        for side in [-1.0, 1.0] {
            for row in [-1, 0, 1] {
                let len: CGFloat = (row == 0) ? 0.30 : 0.25
                let wGeo = SCNCapsule(capRadius: 0.006, height: len)
                wGeo.firstMaterial = whiskerMat
                let wNode = SCNNode(geometry: wGeo)
                wNode.position = SCNVector3(side * 0.54, -0.095 + Double(row) * 0.048, 0.28)
                wNode.eulerAngles = SCNVector3(0.06, side * -0.25, .pi * 0.5 + side * Double(row) * 0.17)
                headNode.addChildNode(wNode)
                whiskerNodes.append(wNode)
            }
        }

        // Organic Lofted Indie Toy Ears (soft rounded tips + cushioned inner bowls)
        leftEarPivot.position = SCNVector3(-0.34, 0.30, -0.03)
        leftEarPivot.eulerAngles = SCNVector3(0.08, 0.16, 0.32)
        headNode.addChildNode(leftEarPivot)

        rightEarPivot.position = SCNVector3(0.34, 0.30, -0.03)
        rightEarPivot.eulerAngles = SCNVector3(0.08, -0.16, -0.32)
        headNode.addChildNode(rightEarPivot)

        let outerEarGeo = Cat3DShapes.sculptedEarGeometry(inner: false)
        let innerEarGeo = Cat3DShapes.sculptedEarGeometry(inner: true)

        leftEarOuter.geometry = outerEarGeo
        leftEarOuter.position = SCNVector3(0, -0.02, 0)
        leftEarPivot.addChildNode(leftEarOuter)

        leftEarInner.geometry = innerEarGeo
        leftEarInner.position = SCNVector3(0, 0.038, 0.050)
        leftEarPivot.addChildNode(leftEarInner)

        rightEarOuter.geometry = outerEarGeo.copy() as? SCNGeometry
        rightEarOuter.position = SCNVector3(0, -0.02, 0)
        rightEarPivot.addChildNode(rightEarOuter)

        rightEarInner.geometry = innerEarGeo.copy() as? SCNGeometry
        rightEarInner.position = SCNVector3(0, 0.038, 0.050)
        rightEarPivot.addChildNode(rightEarInner)

        // Lynx ear tufts (optional)
        let tuftGeo = SCNCone(topRadius: 0.004, bottomRadius: 0.045, height: 0.14)
        leftEarTuft.geometry = tuftGeo
        leftEarTuft.position = SCNVector3(0, 0.44, 0)
        leftEarPivot.addChildNode(leftEarTuft)

        rightEarTuft.geometry = tuftGeo.copy() as? SCNGeometry
        rightEarTuft.position = SCNVector3(0, 0.44, 0)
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

        // Expressive Indie-Toy Eyes (lower midline chibi ratio, upper lash curve, luminous gradient iris)
        buildEye(pivot: leftEyePivot, eyeRim: leftEyeRim, iris: leftIrisNode, pupilGroup: leftPupilGroup, pupilCore: leftPupilCore, upperLid: leftUpperLid, lowerLid: leftLowerLid, happyArc: leftHappyArc, xPos: -0.238)
        buildEye(pivot: rightEyePivot, eyeRim: rightEyeRim, iris: rightIrisNode, pupilGroup: rightPupilGroup, pupilCore: rightPupilCore, upperLid: rightUpperLid, lowerLid: rightLowerLid, happyArc: rightHappyArc, xPos: 0.238)

        // Plush Arms & Marshmallow Mitten Paws
        buildArm(
            shoulder: leftShoulderPivot,
            forearm: leftForearmNode,
            paw: leftPawNode,
            pawTip: leftPawTipNode,
            pawPad: leftPawPad,
            toeList: &leftPawToes,
            position: SCNVector3(-0.39, 0.07, 0.14),
            addStylus: false
        )
        buildArm(
            shoulder: rightShoulderPivot,
            forearm: rightForearmNode,
            paw: rightPawNode,
            pawTip: rightPawTipNode,
            pawPad: rightPawPad,
            toeList: &rightPawToes,
            position: SCNVector3(0.39, 0.07, 0.14),
            addStylus: true
        )
    }

    private func buildEye(
        pivot: SCNNode,
        eyeRim: SCNNode,
        iris: SCNNode,
        pupilGroup: SCNNode,
        pupilCore: SCNNode,
        upperLid: SCNNode,
        lowerLid: SCNNode,
        happyArc: SCNNode,
        xPos: CGFloat
    ) {
        let side: CGFloat = xPos < 0 ? -1.0 : 1.0
        pivot.position = SCNVector3(xPos, -0.012, 0.456)
        pivot.eulerAngles = SCNVector3(0.02, side * 0.14, 0)
        headNode.addChildNode(pivot)

        // Cute Tapered Upper Eyelash Arc (replaces harsh bottom ring for friendly toy expression)
        eyeRim.geometry = Cat3DShapes.upperLashArcGeometry(radius: 0.148)
        eyeRim.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.09, green: 0.08, blue: 0.12, alpha: 1))
        eyeRim.position = SCNVector3(0, 0.006, 0.034)
        eyeRim.scale = SCNVector3(1.02, 1.06, 1.0)
        pivot.addChildNode(eyeRim)

        // Rich Gradient Colored Iris Cushion
        let irisGeo = SCNSphere(radius: 0.142)
        irisGeo.segmentCount = 30
        iris.geometry = irisGeo
        iris.scale = SCNVector3(1.02, 1.08, 0.42)
        pivot.addChildNode(iris)

        // Glossy outer cornea dome
        let corneaGeo = SCNSphere(radius: 0.146)
        corneaGeo.segmentCount = 26
        let corneaMat = SCNMaterial()
        corneaMat.lightingModel = .blinn
        corneaMat.diffuse.contents = NSColor(white: 1.0, alpha: 0.04)
        corneaMat.specular.contents = NSColor.white
        corneaMat.shininess = 0.98
        corneaMat.transparency = 0.18
        corneaGeo.firstMaterial = corneaMat
        let cornea = SCNNode(geometry: corneaGeo)
        cornea.scale = SCNVector3(1.02, 1.08, 0.44)
        pivot.addChildNode(cornea)

        // Expressive Pupil cleanly seated inside iris + Double Starlight Catchlights
        pivot.addChildNode(pupilGroup)
        let pupilGeo = SCNSphere(radius: 0.072)
        pupilGeo.segmentCount = 22
        pupilGeo.firstMaterial = Cat3DMaterials.glossy(NSColor(white: 0.02, alpha: 1.0))
        pupilCore.geometry = pupilGeo
        pupilCore.position = SCNVector3(0, 0.0, 0.044)
        pupilCore.scale = SCNVector3(0.88, 1.06, 0.30)
        pupilGroup.addChildNode(pupilCore)

        let glintMat = Cat3DMaterials.glossy(.white, emission: .white)
        let glint1 = SCNNode(geometry: SCNSphere(radius: 0.032))
        glint1.geometry?.firstMaterial = glintMat
        glint1.position = SCNVector3(-0.038, 0.040, 0.068)
        glint1.scale = SCNVector3(1.15, 0.92, 0.45)
        pupilGroup.addChildNode(glint1)

        let glint2 = SCNNode(geometry: SCNSphere(radius: 0.015))
        glint2.geometry?.firstMaterial = glintMat
        glint2.position = SCNVector3(0.034, -0.028, 0.068)
        pupilGroup.addChildNode(glint2)

        // Eyelids (flush soft shells hidden when open)
        let lidGeo = SCNSphere(radius: 0.162)
        lidGeo.segmentCount = 24
        upperLid.geometry = lidGeo
        upperLid.scale = SCNVector3(1.06, 1.08, 0.58)
        upperLid.position = SCNVector3(0, 0.0, 0.008)
        upperLid.isHidden = true
        pivot.addChildNode(upperLid)

        lowerLid.geometry = lidGeo.copy() as? SCNGeometry
        lowerLid.scale = SCNVector3(1.04, 0.44, 0.58)
        lowerLid.position = SCNVector3(0, -0.095, 0.008)
        lowerLid.isHidden = true
        pivot.addChildNode(lowerLid)

        // Happy purring "^" 3D curved arch
        let arcMat = Cat3DMaterials.glossy(.white, emission: NSColor(white: 0.45, alpha: 1))
        for i in 0..<5 {
            let t = CGFloat(i) / 4.0
            let ang = 0.25 * .pi + t * 0.5 * .pi
            let r: CGFloat = 0.100
            let seg = SCNNode(geometry: SCNCapsule(capRadius: 0.016, height: 0.060))
            seg.geometry?.firstMaterial = arcMat
            seg.position = SCNVector3(-cos(ang) * r, sin(ang) * r - 0.060, 0.104)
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
        pawPad: SCNNode,
        toeList: inout [SCNNode],
        position: SCNVector3,
        addStylus: Bool
    ) {
        shoulder.position = position
        torsoPivot.addChildNode(shoulder)

        forearm.geometry = Cat3DShapes.sculptedArmGeometry(length: 0.36)
        forearm.position = SCNVector3(0, -0.17, 0.10)
        forearm.eulerAngles = SCNVector3(-0.35, 0, 0)
        shoulder.addChildNode(forearm)

        paw.geometry = Cat3DShapes.sculptedPawGeometry()
        paw.position = SCNVector3(0, -0.19, 0.05)
        paw.eulerAngles = SCNVector3(1.08, 0, 0)
        forearm.addChildNode(paw)

        // Soft front tip cushion (for tuxedo/pointed paw dip markings)
        let tipSphere = SCNSphere(radius: 0.115)
        tipSphere.segmentCount = 20
        pawTip.geometry = tipSphere
        pawTip.position = SCNVector3(0, -0.015, 0.055)
        pawTip.scale = SCNVector3(1.18, 0.68, 1.18)
        paw.addChildNode(pawTip)

        // Cute Pink Toe-Bean Pad underneath mitten paw (seen when lifted / animated)
        let mainBean = SCNNode(geometry: SCNSphere(radius: 0.058))
        mainBean.scale = SCNVector3(1.2, 0.32, 1.0)
        mainBean.position = SCNVector3(0, -0.082, 0.01)
        pawPad.addChildNode(mainBean)
        for dx in [-0.055, 0.0, 0.055] {
            let miniBean = SCNNode(geometry: SCNSphere(radius: 0.025))
            miniBean.scale = SCNVector3(1.0, 0.4, 1.1)
            miniBean.position = SCNVector3(dx, -0.082, 0.082 - abs(dx) * 0.25)
            pawPad.addChildNode(miniBean)
        }
        paw.addChildNode(pawPad)

        if addStylus {
            let pen = SCNCapsule(capRadius: 0.023, height: 0.44)
            pen.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.18, green: 0.20, blue: 0.26, alpha: 1))
            let grip = SCNNode(geometry: SCNCylinder(radius: 0.026, height: 0.14))
            grip.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.98, green: 0.66, blue: 0.26, alpha: 1))
            grip.position = SCNVector3(0, -0.06, 0)
            let nib = SCNCone(topRadius: 0.002, bottomRadius: 0.019, height: 0.065)
            nib.firstMaterial = Cat3DMaterials.glossy(NSColor(calibratedRed: 0.98, green: 0.72, blue: 0.25, alpha: 1))
            let nibNode = SCNNode(geometry: nib)
            nibNode.position = SCNVector3(0, -0.245, 0)
            nibNode.eulerAngles = SCNVector3(CGFloat.pi, 0, 0)
            stylusNode.geometry = pen
            stylusNode.addChildNode(nibNode)
            stylusNode.addChildNode(grip)
            stylusNode.position = SCNVector3(-0.04, 0.02, 0.04)
            stylusNode.eulerAngles = SCNVector3(-0.35, 0.12, -0.25)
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

        // Headphones (Walkman / Studio / Gaming RGB) - attached to neckPivot so head squash never warps earcups
        neckPivot.addChildNode(headphonesGroup)
        headphonesGroup.position = SCNVector3(0, 0.16, 0.02)
        let archPath = NSBezierPath()
        let outRx: CGFloat = 0.72
        let outRy: CGFloat = 0.56
        let inRx: CGFloat = 0.65
        let inRy: CGFloat = 0.49
        let steps = 28
        for i in 0...steps {
            let a = CGFloat(i) / CGFloat(steps) * .pi
            let pt = NSPoint(x: cos(a) * outRx, y: sin(a) * outRy)
            if i == 0 { archPath.move(to: pt) } else { archPath.line(to: pt) }
        }
        for i in (0...steps).reversed() {
            let a = CGFloat(i) / CGFloat(steps) * .pi
            archPath.line(to: NSPoint(x: cos(a) * inRx, y: sin(a) * inRy))
        }
        archPath.close()
        let bandShape = SCNShape(path: archPath, extrusionDepth: 0.08)
        bandShape.chamferRadius = 0.016
        hpBandNode.geometry = bandShape
        hpBandNode.position = SCNVector3(0, 0.02, -0.04)
        headphonesGroup.addChildNode(hpBandNode)

        let cupGeo = SCNCylinder(radius: 0.16, height: 0.105)
        hpCupL.geometry = cupGeo
        hpCupL.position = SCNVector3(-0.70, 0.01, 0.02)
        hpCupL.eulerAngles = SCNVector3(0, 0, .pi * 0.5)
        headphonesGroup.addChildNode(hpCupL)

        hpCupR.geometry = cupGeo.copy() as? SCNGeometry
        hpCupR.position = SCNVector3(0.70, 0.01, 0.02)
        hpCupR.eulerAngles = SCNVector3(0, 0, .pi * 0.5)
        headphonesGroup.addChildNode(hpCupR)

        let rgbRingGeo = SCNTorus(ringRadius: 0.125, pipeRadius: 0.018)
        hpRgbRingL.geometry = rgbRingGeo
        hpRgbRingL.position = SCNVector3(-0.755, 0.01, 0.02)
        hpRgbRingL.eulerAngles = SCNVector3(0, 0, .pi * 0.5)
        headphonesGroup.addChildNode(hpRgbRingL)

        hpRgbRingR.geometry = rgbRingGeo.copy() as? SCNGeometry
        hpRgbRingR.position = SCNVector3(0.755, 0.01, 0.02)
        hpRgbRingR.eulerAngles = SCNVector3(0, 0, .pi * 0.5)
        headphonesGroup.addChildNode(hpRgbRingR)
    }

    // MARK: - 3D Desk & Peripherals

    private func buildDeskAndPeripherals() {
        deskGroup.position = SCNVector3(0, -0.68, 0.48)
        deskGroup.eulerAngles = SCNVector3(0.28, 0, 0)
        scene.rootNode.addChildNode(deskGroup)

        // 1. 65% Mechanical 3D Keyboard (chunky rounded indie-toy aesthetic)
        deskGroup.addChildNode(keyboardGroup)
        let kbW: CGFloat = 2.04
        let kbD: CGFloat = 0.78
        let kbBox = SCNBox(width: kbW, height: 0.13, length: kbD, chamferRadius: 0.045)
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
                let kBox = SCNBox(width: w, height: 0.062, length: rowStepZ - 0.018, chamferRadius: 0.020)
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

        // 3. Indie Artist Drawing Tablet + Express Keys + Floating Preview Glass
        deskGroup.addChildNode(tabletGroup)
        let tabBody = SCNNode(geometry: SCNBox(width: 1.56, height: 0.075, length: 0.96, chamferRadius: 0.032))
        tabBody.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.15, green: 0.17, blue: 0.22, alpha: 1))
        tabletGroup.addChildNode(tabBody)

        let tabActive = SCNNode(geometry: SCNBox(width: 1.14, height: 0.018, length: 0.72, chamferRadius: 0.016))
        tabActive.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.12, alpha: 1))
        tabActive.position = SCNVector3(0.11, 0.040, 0)
        tabletGroup.addChildNode(tabActive)

        // Left-bezel tactile express keys + status LED
        let expressMat = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.24, green: 0.27, blue: 0.34, alpha: 1))
        for kIdx in 0..<4 {
            let ek = SCNNode(geometry: SCNBox(width: 0.085, height: 0.022, length: 0.11, chamferRadius: 0.008))
            ek.geometry?.firstMaterial = expressMat
            ek.position = SCNVector3(-0.60, 0.040, -0.24 + CGFloat(kIdx) * 0.16)
            tabletGroup.addChildNode(ek)
        }
        let tabLed = SCNNode(geometry: SCNSphere(radius: 0.016))
        tabLed.geometry?.firstMaterial = Cat3DMaterials.glossy(
            NSColor(calibratedRed: 0.35, green: 0.92, blue: 0.65, alpha: 1),
            emission: NSColor(calibratedRed: 0.25, green: 0.85, blue: 0.55, alpha: 1)
        )
        tabLed.position = SCNVector3(-0.60, 0.042, -0.37)
        tabletGroup.addChildNode(tabLed)

        // Compact holographic preview frame beside head (never clips viewport, shown when strokes exist)
        scene.rootNode.addChildNode(tabletPreviewFrame)
        tabletPreviewFrame.position = SCNVector3(-1.02, 0.62, -0.10)
        tabletPreviewFrame.eulerAngles = SCNVector3(0, 0.16, 0)
        let frameBox = SCNNode(geometry: SCNBox(width: 0.84, height: 0.52, length: 0.030, chamferRadius: 0.02))
        frameBox.geometry?.firstMaterial = Cat3DMaterials.mattePlastic(NSColor(calibratedRed: 0.14, green: 0.16, blue: 0.20, alpha: 0.92))
        tabletPreviewFrame.addChildNode(frameBox)

        let canvasPlane = SCNPlane(width: 0.76, height: 0.44)
        canvasPlane.cornerRadius = 0.025
        tabletPreviewCanvas.geometry = canvasPlane
        tabletPreviewCanvas.position = SCNVector3(0, 0, 0.019)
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

        // 10 3D Plump Vinyl Hearts (composite 3D spheres + cone)
        let heartMat = Cat3DMaterials.glossy(
            NSColor(calibratedRed: 1.0, green: 0.36, blue: 0.56, alpha: 1.0),
            emission: NSColor(calibratedRed: 0.72, green: 0.10, blue: 0.28, alpha: 1.0)
        )
        for _ in 0..<10 {
            let hNode = SCNNode()
            let lobeGeo = SCNSphere(radius: 0.052)
            lobeGeo.firstMaterial = heartMat
            let l1 = SCNNode(geometry: lobeGeo)
            l1.position = SCNVector3(-0.036, 0.028, 0)
            let l2 = SCNNode(geometry: lobeGeo)
            l2.position = SCNVector3(0.036, 0.028, 0)
            let tip = SCNNode(geometry: SCNCone(topRadius: 0.072, bottomRadius: 0.005, height: 0.095))
            tip.geometry?.firstMaterial = heartMat
            tip.position = SCNVector3(0, -0.025, 0)
            tip.scale = SCNVector3(1.1, 1.0, 0.72)
            hNode.addChildNode(l1)
            hNode.addChildNode(l2)
            hNode.addChildNode(tip)
            hNode.isHidden = true
            scene.rootNode.addChildNode(hNode)
            purrHeartNodes.append(hNode)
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
        let targets = [torsoNode, haunchLNode, haunchRNode, footLNode, footRNode, headNode, leftEarOuter, rightEarOuter, leftFoldEar, rightFoldEar] + tailGeometryNodes + [leftForearmNode, leftPawNode, rightForearmNode, rightPawNode]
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

        // 5. Breathing, Squash & Stretch, Lifting, Head Bob/Tilt, Purr, Ears
        let breathe = sin(engine.breathePhase)
        let tapImpulse = max(engine.leftPawDown, engine.rightPawDown)
        let purrSquash = (mood == .purring) ? sin(engine.breathePhase * 6.0) * 0.03 : 0.0
        let danceBounce: Double = (mood == .dancing) ? abs(sin(engine.dancePhase)) * 0.09 : 0.0
        let squashAmt = tapImpulse * 0.045 + purrSquash + (mood == .dancing ? cos(engine.dancePhase * 2.0) * 0.04 : 0.0)
        let liftOffset: Double = (mood == .lifted) ? 0.24 : 0.0
        let stretchLift = (mood == .lifted) ? 0.08 : 0.0
        catRoot.position = SCNVector3(0, liftOffset + danceBounce, -0.18)
        catRoot.scale = SCNVector3(
            1.0 + squashAmt - stretchLift * 0.5,
            1.0 - squashAmt + stretchLift,
            1.0 + squashAmt - stretchLift * 0.5
        )

        torsoNode.scale = SCNVector3(
            1.0 + breathe * 0.020,
            1.0 - breathe * 0.020,
            1.0 + breathe * 0.020
        )
        let typingLean = (mood == .typing) ? (engine.leftPawTargetNorm - 0.5) * 0.10 : 0.0
        torsoPivot.eulerAngles = SCNVector3(
            mood == .napping ? 0.14 : 0.0,
            0,
            mood == .lifted ? sin(engine.breathePhase * 3.0) * 0.10 : typingLean
        )

        neckPivot.eulerAngles = SCNVector3(
            (mood == .napping ? 0.18 : 0.04) + engine.eyeOffsetY * 0.11,
            engine.eyeOffsetX * 0.18,
            engine.headTilt * 1.5 + tapImpulse * (engine.leftPawDown > engine.rightPawDown ? -0.05 : 0.05)
        )
        headNode.position = SCNVector3(0, 0.18 - engine.headBob * 0.014, 0.02)
        headphonesGroup.position = headNode.position

        // Ear expressive twitch
        let earTwitch = (mood == .purring) ? sin(engine.breathePhase * 6.0) * 0.11 : sin(engine.breathePhase * 1.6) * 0.03 + tapImpulse * 0.05
        leftEarPivot.eulerAngles = SCNVector3(0.08, 0.16, 0.32 + earTwitch)
        rightEarPivot.eulerAngles = SCNVector3(0.08, -0.16, -0.32 - earTwitch)

        // 6. 3D Eye Tracking, Blinking, Happy Arcs & Password Shield
        syncEyes(engine: engine, mood: mood)

        // 7. Continuous Velvety S-Curve Tail Sway
        let swayAmp = (mood == .purring || mood == .playingYarn) ? 0.22 : 0.11
        if let rootTail = tailSegments.first {
            let phase = engine.tailPhase
            rootTail.eulerAngles = SCNVector3(
                0.08 + cos(phase * 0.8) * swayAmp * 0.45,
                0.18 + sin(phase) * swayAmp * 0.85,
                sin(phase * 0.9) * swayAmp
            )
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
        let noseMat = Cat3DMaterials.mattePlastic(pal.earInner.nsColor)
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
        let irisTex = texCache.irisTexture(for: pal.eye.nsColor)
        let eyeMat = Cat3DMaterials.glossy(
            pal.eye.nsColor,
            emission: pal.eye.nsColor.withAlphaComponent(0.18)
        )
        eyeMat.diffuse.contents = irisTex
        let beanMat = Cat3DMaterials.mattePlastic(pal.earInner.nsColor)
        let blushMat = Cat3DMaterials.mattePlastic(
            pal.earInner.nsColor.blended(withFraction: 0.45, of: NSColor(calibratedRed: 1.0, green: 0.48, blue: 0.62, alpha: 1.0)) ?? pal.earInner.nsColor
        )
        blushMat.transparency = 0.62

        headNode.geometry?.firstMaterial = headMat
        torsoNode.geometry?.firstMaterial = torsoMat
        torsoLowerNode.geometry?.firstMaterial = torsoMat
        haunchLNode.geometry?.firstMaterial = solidFurMat
        haunchRNode.geometry?.firstMaterial = solidFurMat
        footLNode.geometry?.firstMaterial = pawMat
        footRNode.geometry?.firstMaterial = pawMat
        bellyNode.geometry?.firstMaterial = bellyMat
        bellyNode.isHidden = (pal.pattern != .tuxedo && pal.pattern != .bicolor && pal.pattern != .calico)
        blushL.geometry?.firstMaterial = blushMat
        blushR.geometry?.firstMaterial = blushMat

        let mouthCol: NSColor = (pal.fur.luminance < 0.45 || pal.pattern == .pointed)
            ? NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.70, alpha: 0.95)
            : NSColor(calibratedRed: 0.22, green: 0.16, blue: 0.20, alpha: 0.95)
        let mouthMat = Cat3DMaterials.mattePlastic(mouthCol)
        for m in mouthNodes { m.geometry?.firstMaterial = mouthMat }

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
        for child in leftPawPad.childNodes + rightPawPad.childNodes {
            child.geometry?.firstMaterial = beanMat
        }
        for t in leftPawToes + rightPawToes {
            t.geometry?.firstMaterial = pawMat
        }

        for (idx, segGeo) in tailGeometryNodes.enumerated() {
            segGeo.geometry?.firstMaterial = (pal.pattern == .pointed || idx % 2 == 1 && pal.pattern == .tabby) ? earAccentMat : solidFurMat
        }
    }

    private func syncEyes(engine: DeskPawStateEngine, mood: CatMood) {
        let ex = engine.eyeOffsetX * 0.042
        let ey = -engine.eyeOffsetY * 0.032
        leftPupilGroup.position = SCNVector3(ex, ey, 0)
        rightPupilGroup.position = SCNVector3(ex, ey, 0)

        let pScale: CGFloat = (mood == .purring || mood == .playingYarn) ? 1.14 : 1.0
        leftPupilCore.scale = SCNVector3(0.88 * pScale, 1.06 * pScale, 0.30)
        rightPupilCore.scale = SCNVector3(0.88 * pScale, 1.06 * pScale, 0.30)

        let isPurr = (mood == .purring)
        let blink = engine.blinkAmount
        leftHappyArc.isHidden = !isPurr
        rightHappyArc.isHidden = !isPurr
        let hideRim = isPurr || blink > 0.35
        leftEyeRim.isHidden = hideRim
        rightEyeRim.isHidden = hideRim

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

        // Drawing Tablet preview texture (visible only once drawing strokes exist so tablet mode stays uncluttered)
        if setup == .drawingTablet {
            let hasStrokes = !engine.drawingTrail.isEmpty
            tabletPreviewFrame.isHidden = !hasStrokes
            if hasStrokes {
                tabletPreviewFrame.position = SCNVector3(-1.02, 0.62 + sin(engine.breathePhase) * 0.020, -0.10)
                if engine.drawingTrail.count != lastTrailCount {
                    lastTrailCount = engine.drawingTrail.count
                    tabletPreviewCanvas.geometry?.firstMaterial?.diffuse.contents = texCache.drawingCanvasTexture(trail: engine.drawingTrail)
                }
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
        case .classic: baseColor = NSColor(calibratedRed: 0.18, green: 0.20, blue: 0.24, alpha: 1)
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
                    h.x * 0.024 + sin(t * 5.0) * 0.08,
                    0.82 + (-h.y) * 0.018 + t * 0.65,
                    0.48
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
