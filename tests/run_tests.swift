import Cocoa

func expect(_ cond: Bool, _ msg: String) {
    if !cond {
        fputs("FAIL: \(msg)\n", stderr)
        exit(1)
    }
}

@main
struct DeskPawTestRunner {
    static func main() {
        let suiteName = "dev.lookforexcuses.deskpaw.tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            fputs("FAIL: could not create UserDefaults suite\n", stderr)
            exit(1)
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // 1. RGBAColor hex & luminance
        let black = RGBAColor(hex: "#000000")
        let white = RGBAColor(hex: "#FFFFFF")
        expect(black.hexString == "#000000", "black hex roundtrip")
        expect(white.hexString == "#FFFFFF", "white hex roundtrip")
        expect(white.luminance > 0.99 && black.luminance < 0.01, "luminance range valid")

        // 2. All 16 Coat Presets exist & produce valid palettes
        expect(CoatPreset.allCases.count == 16, "exactly 16 coat presets")
        for preset in CoatPreset.allCases {
            expect(!preset.title.isEmpty, "coat preset \(preset.rawValue) has title")
            expect(preset.palette.eye.a == 1.0, "coat preset \(preset.rawValue) eye opaque")
        }

        // 3. Preferences clamping, holiday pack & persistence
        let prefs = DeskPawPreferences(defaults: defaults)
        prefs.scale = 5.0
        expect(abs(prefs.scale - 1.80) < 0.001, "scale clamped to max 1.80")
        prefs.scale = 0.1
        expect(abs(prefs.scale - 0.45) < 0.001, "scale clamped to min 0.45")
        prefs.opacity = 0.05
        expect(abs(prefs.opacity - 0.25) < 0.001, "opacity clamped to min 0.25")

        prefs.applyCoatPreset(.siamese)
        prefs.enableHolidayPack()
        expect(prefs.santaHat == .classic && prefs.fairyLights && prefs.snowParticles && prefs.starlightSparkles, "holiday pack enabled")

        let reloaded = DeskPawPreferences(defaults: defaults)
        expect(reloaded.coatPreset == .siamese, "coatPreset persisted")
        expect(reloaded.santaHat == .classic && reloaded.tailCharm == .goldBell, "accessories persisted")

        prefs.disableHolidayPack()
        expect(prefs.santaHat == .none && !prefs.fairyLights && !prefs.snowParticles, "holiday pack disabled cleanly")

        // 4. KeyboardMapper placements
        let fKey = KeyboardMapper.placement(for: 3, characters: "f")
        expect(fKey.label == "F" && fKey.row == 2, "keyCode 3 maps to F row 2")
        let escKey = KeyboardMapper.placement(for: 53, characters: nil)
        expect(escKey.label == "ESC" && escKey.isAccent, "ESC mapped as accent key")

        // 5. State Engine: typing, floating keycaps & Privacy Mode
        let engine = DeskPawStateEngine(now: 100.0)
        prefs.showFloatingKeycaps = true
        prefs.privacyModePawsOnly = false
        engine.registerKeyDown(keyCode: 3, characters: "f", prefs: prefs, now: 100.1, secureInput: false)
        expect(engine.mood == .typing, "mood becomes typing")
        expect(engine.activeKeys.count == 1, "active key recorded")
        expect(engine.floatingKeycaps.count == 1 && engine.floatingKeycaps[0].label == "F", "floating badge F spawned")

        prefs.privacyModePawsOnly = true
        engine.registerKeyDown(keyCode: 0, characters: "a", prefs: prefs, now: 100.2, secureInput: false)
        expect(engine.floatingKeycaps.count == 1, "privacy mode suppresses new floating badges")

        // 6. Secure Input / Password Guard: eyes shut & zero keycap capture
        prefs.privacyModePawsOnly = false
        prefs.closeEyesOnPasswords = true
        engine.registerKeyDown(keyCode: 14, characters: "e", prefs: prefs, now: 100.3, secureInput: true)
        expect(engine.mood == .passwordShut && engine.isPasswordProtected, "secure input activates passwordShut mood")
        expect(engine.floatingKeycaps.count == 1, "secure input never spawns floating letter badges")
        engine.advance(dt: 0.1, prefs: prefs, now: 100.4, secureInput: true)
        engine.advance(dt: 0.1, prefs: prefs, now: 100.5, secureInput: true)
        expect(engine.blinkAmount > 0.9, "eyes shut tightly during secure password input")

        // 7. Eye tracking & Idle -> Zoning Out -> Napping lifecycle
        engine.setCursorDirection(normX: 0.8, normY: -0.6)
        for step in 1...10 {
            engine.advance(dt: 0.05, prefs: prefs, now: 101.0 + Double(step) * 0.05, secureInput: false)
        }
        expect(engine.eyeOffsetX > 0.4 && engine.eyeOffsetY < -0.3, "eyes track cursor smoothly")

        engine.advance(dt: 0.05, prefs: prefs, now: 122.0, secureInput: false)
        expect(engine.mood == .zoningOut || engine.mood == .playingYarn, "idle transitions to zoningOut/playingYarn after 12s")

        engine.advance(dt: 0.05, prefs: prefs, now: 140.0, secureInput: false)
        expect(engine.mood == .napping, "idle transitions to napping after 35s")

        // 8. Head pat purring, kneading & lifting
        engine.triggerHeadPat(now: 141.0)
        expect(engine.mood == .purring && !engine.purrHearts.isEmpty, "head pat triggers purring with hearts")
        engine.setLifted(true, now: 142.0)
        engine.advance(dt: 0.02, prefs: prefs, now: 142.02, secureInput: false)
        expect(engine.mood == .lifted, "dragging sets lifted mood")
        engine.setLifted(false, now: 142.1)

        // 9. Drawing tablet trail
        prefs.deskSetup = .drawingTablet
        engine.registerMouseClick(prefs: prefs, now: 143.0)
        engine.registerMouseMove(normScreenX: -0.3, normScreenY: 0.2, prefs: prefs, now: 143.05)
        engine.registerMouseMove(normScreenX: 0.4, normScreenY: -0.2, prefs: prefs, now: 143.10)
        expect(engine.drawingTrail.count == 2, "drawing tablet records live strokes")

        // 10. Version comparator
        expect(VersionComparator.isNewer("v1.2.0", than: "1.0.0"), "v1.2.0 > 1.0.0")
        expect(!VersionComparator.isNewer("1.0.0", than: "1.0.0"), "equal versions not newer")

        // 11. 3D camera bounds & persistence
        prefs.cameraYaw = 2.0
        expect(abs(prefs.cameraYaw - 0.75) < 0.001, "cameraYaw clamped to max 0.75")
        prefs.cameraPitch = -1.5
        expect(abs(prefs.cameraPitch - (-0.35)) < 0.001, "cameraPitch clamped to min -0.35")
        prefs.cameraParallax = false
        let reloaded3D = DeskPawPreferences(defaults: defaults)
        expect(abs(reloaded3D.cameraYaw - 0.75) < 0.001 && !reloaded3D.cameraParallax, "3D camera settings persisted")
        prefs.resetVisualDefaults()
        expect(abs(prefs.cameraYaw - 0.16) < 0.001 && prefs.cameraParallax, "3D camera reset to default")

        // 12. Key sound mute toggle preserves preset
        prefs.keySound = .thock
        prefs.isSoundEnabled = false
        expect(prefs.effectiveKeySound == .muted, "muted state resolves effectiveKeySound to .muted")
        expect(prefs.keySound == .thock, "chosen sound preset preserved when muted")
        let reloadedSound = DeskPawPreferences(defaults: defaults)
        expect(!reloadedSound.isSoundEnabled && reloadedSound.keySound == .thock, "sound toggle & preset persisted")
        prefs.isSoundEnabled = true
        expect(prefs.effectiveKeySound == .thock, "unmuting restores previous preset")

        // 13. Two-handed IK routing & password privacy isolation
        prefs.deskSetup = .compactKeyboardMouse
        engine.registerKeyDown(keyCode: 12, characters: "q", prefs: prefs, now: 150.0, secureInput: false)
        expect(engine.leftPawTargetNorm < 0.35 && engine.leftPawDown > 0.9, "left key routes to left paw")
        engine.registerKeyDown(keyCode: 35, characters: "p", prefs: prefs, now: 150.2, secureInput: false)
        expect(engine.rightPawTargetNorm > 0.65 && engine.rightPawDown > 0.9, "right key routes to right paw")
        engine.advance(dt: 0.1, prefs: prefs, now: 150.3, secureInput: false)
        expect(engine.rightPawOnKeyboard > 0.5, "right paw hops onto keyboard when typing right keys")
        engine.registerMouseClick(prefs: prefs, now: 150.4)
        for _ in 0..<10 { engine.advance(dt: 0.08, prefs: prefs, now: 151.0, secureInput: false) }
        expect(engine.rightPawOnKeyboard < 0.1, "mouse click returns right paw back to mouse")

        let countBeforeSecure = engine.floatingKeycaps.count
        engine.registerKeyDown(keyCode: 35, characters: "p", prefs: prefs, now: 152.0, secureInput: true)
        expect(engine.mood == .passwordShut && engine.floatingKeycaps.count == countBeforeSecure, "secure input locks letters and shuts eyes")

        // 14. Chest-tucked rest & left-mouse IK transitions
        engine.registerKeyDown(keyCode: 12, characters: "q", prefs: prefs, now: 160.0, secureInput: false)
        for _ in 0..<8 { engine.advance(dt: 0.08, prefs: prefs, now: 160.4, secureInput: false) }
        expect(engine.leftArmExtend > 0.6, "left arm extends onto keyboard during typing")
        engine.registerMouseClick(prefs: prefs, now: 162.0)
        for _ in 0..<8 { engine.advance(dt: 0.08, prefs: prefs, now: 162.3, secureInput: false) }
        expect(engine.leftPawOnMouse > 0.6 && engine.leftArmExtend > 0.6, "mouse click reaches left-side mouse")
        for _ in 0..<12 { engine.advance(dt: 0.08, prefs: prefs, now: 165.0, secureInput: false) }
        expect(engine.leftArmExtend < 0.1 && engine.rightArmExtend < 0.1, "idle returns both forelegs to chest-tucked rest")

        print("ALL DESKPAW UNIT TESTS PASSED (14/14 suites)")
    }
}
