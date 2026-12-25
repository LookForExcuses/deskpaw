import Cocoa
import Combine
import AVFoundation
import ServiceManagement
import Carbon.HIToolbox

// MARK: - Color & Geometry Primitives

public struct RGBAColor: Codable, Equatable, Hashable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = min(max(r, 0), 1)
        self.g = min(max(g, 0), 1)
        self.b = min(max(b, 0), 1)
        self.a = min(max(a, 0), 1)
    }

    public init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var val: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&val)
        if cleaned.count == 6 {
            self.init(
                r: Double((val >> 16) & 0xFF) / 255.0,
                g: Double((val >> 8) & 0xFF) / 255.0,
                b: Double(val & 0xFF) / 255.0,
                a: 1.0
            )
        } else {
            self.init(r: 0.12, g: 0.12, b: 0.14, a: 1.0)
        }
    }

    public var nsColor: NSColor {
        NSColor(calibratedRed: r, green: g, blue: b, alpha: a)
    }

    public var cgColor: CGColor {
        CGColor(red: r, green: g, blue: b, alpha: a)
    }

    public var hexString: String {
        let ri = Int(round(min(max(r, 0), 1) * 255))
        let gi = Int(round(min(max(g, 0), 1) * 255))
        let bi = Int(round(min(max(b, 0), 1) * 255))
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }

    public var luminance: Double {
        0.2126 * r + 0.7152 * g + 0.0722 * b
    }
}

// MARK: - 16 Cat Coat Presets + Custom Palette

public enum CoatPattern: String, Codable, CaseIterable, Sendable {
    case solid
    case whitePaws
    case tuxedo
    case pointed
    case shaded
    case calico
    case tortoiseshell
    case tabby
    case bicolor
}

public struct CatPalette: Codable, Equatable, Sendable {
    public var fur: RGBAColor
    public var accent: RGBAColor
    public var belly: RGBAColor
    public var pawTip: RGBAColor
    public var earInner: RGBAColor
    public var eye: RGBAColor
    public var rimHighlight: RGBAColor
    public var pattern: CoatPattern

    public init(
        fur: RGBAColor,
        accent: RGBAColor,
        belly: RGBAColor,
        pawTip: RGBAColor,
        earInner: RGBAColor,
        eye: RGBAColor,
        rimHighlight: RGBAColor,
        pattern: CoatPattern
    ) {
        self.fur = fur
        self.accent = accent
        self.belly = belly
        self.pawTip = pawTip
        self.earInner = earInner
        self.eye = eye
        self.rimHighlight = rimHighlight
        self.pattern = pattern
    }
}

public enum CoatPreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case black
    case blackWhitePaws
    case tuxedo
    case siamese
    case flamePoint
    case silverShaded
    case calico
    case tortoiseshell
    case gingerTabby
    case gingerWhite
    case cream
    case white
    case russianBlue
    case ragdoll
    case bengal
    case strawberryMilk

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .black: return "Чёрный уголёк"
        case .blackWhitePaws: return "Белые носочки"
        case .tuxedo: return "Смокинг"
        case .siamese: return "Сиамский"
        case .flamePoint: return "Огненный пойнт"
        case .silverShaded: return "Серебристый"
        case .calico: return "Калико"
        case .tortoiseshell: return "Черепаховый"
        case .gingerTabby: return "Рыжий табби"
        case .gingerWhite: return "Рыжий с белым"
        case .cream: return "Кремовый"
        case .white: return "Белоснежный"
        case .russianBlue: return "Русский голубой"
        case .ragdoll: return "Рэгдолл"
        case .bengal: return "Бенгальский"
        case .strawberryMilk: return "Розовый"
        }
    }

    public var palette: CatPalette {
        switch self {
        case .black:
            return CatPalette(
                fur: RGBAColor(hex: "#121316"),
                accent: RGBAColor(hex: "#1E2026"),
                belly: RGBAColor(hex: "#16181C"),
                pawTip: RGBAColor(hex: "#121316"),
                earInner: RGBAColor(hex: "#262025"),
                eye: RGBAColor(hex: "#F2BE46"),
                rimHighlight: RGBAColor(hex: "#3E424C"),
                pattern: .solid
            )
        case .blackWhitePaws:
            return CatPalette(
                fur: RGBAColor(hex: "#141519"),
                accent: RGBAColor(hex: "#23252C"),
                belly: RGBAColor(hex: "#191B20"),
                pawTip: RGBAColor(hex: "#F6F5F0"),
                earInner: RGBAColor(hex: "#462E37"),
                eye: RGBAColor(hex: "#F5BD38"),
                rimHighlight: RGBAColor(hex: "#969CA9"),
                pattern: .whitePaws
            )
        case .tuxedo:
            return CatPalette(
                fur: RGBAColor(hex: "#15171C"),
                accent: RGBAColor(hex: "#23262E"),
                belly: RGBAColor(hex: "#F5F4EE"),
                pawTip: RGBAColor(hex: "#F5F4EE"),
                earInner: RGBAColor(hex: "#4D323B"),
                eye: RGBAColor(hex: "#6CE06E"),
                rimHighlight: RGBAColor(hex: "#9AA1AE"),
                pattern: .tuxedo
            )
        case .siamese:
            return CatPalette(
                fur: RGBAColor(hex: "#EFE5D2"),
                accent: RGBAColor(hex: "#4C372B"),
                belly: RGBAColor(hex: "#F7F0E2"),
                pawTip: RGBAColor(hex: "#473328"),
                earInner: RGBAColor(hex: "#6E5245"),
                eye: RGBAColor(hex: "#58B9FF"),
                rimHighlight: RGBAColor(hex: "#FFF9EE"),
                pattern: .pointed
            )
        case .flamePoint:
            return CatPalette(
                fur: RGBAColor(hex: "#FAF3E8"),
                accent: RGBAColor(hex: "#E8843C"),
                belly: RGBAColor(hex: "#FFFBF4"),
                pawTip: RGBAColor(hex: "#EE944E"),
                earInner: RGBAColor(hex: "#F5B89A"),
                eye: RGBAColor(hex: "#63C5FF"),
                rimHighlight: RGBAColor(hex: "#FFFFFF"),
                pattern: .pointed
            )
        case .silverShaded:
            return CatPalette(
                fur: RGBAColor(hex: "#D7DCE3"),
                accent: RGBAColor(hex: "#848D9B"),
                belly: RGBAColor(hex: "#F2F4F7"),
                pawTip: RGBAColor(hex: "#B5BDC9"),
                earInner: RGBAColor(hex: "#DFA5AF"),
                eye: RGBAColor(hex: "#5AD39A"),
                rimHighlight: RGBAColor(hex: "#FFFFFF"),
                pattern: .shaded
            )
        case .calico:
            return CatPalette(
                fur: RGBAColor(hex: "#F9F6F0"),
                accent: RGBAColor(hex: "#E98A3A"),
                belly: RGBAColor(hex: "#FFFFFF"),
                pawTip: RGBAColor(hex: "#F9F6F0"),
                earInner: RGBAColor(hex: "#F2AEBA"),
                eye: RGBAColor(hex: "#F3BE42"),
                rimHighlight: RGBAColor(hex: "#302D2A"),
                pattern: .calico
            )
        case .tortoiseshell:
            return CatPalette(
                fur: RGBAColor(hex: "#2B211B"),
                accent: RGBAColor(hex: "#D77E36"),
                belly: RGBAColor(hex: "#382A21"),
                pawTip: RGBAColor(hex: "#D77E36"),
                earInner: RGBAColor(hex: "#5D423A"),
                eye: RGBAColor(hex: "#F2BA3B"),
                rimHighlight: RGBAColor(hex: "#A88B72"),
                pattern: .tortoiseshell
            )
        case .gingerTabby:
            return CatPalette(
                fur: RGBAColor(hex: "#E98B3E"),
                accent: RGBAColor(hex: "#B6571B"),
                belly: RGBAColor(hex: "#F5B87A"),
                pawTip: RGBAColor(hex: "#F7D3A3"),
                earInner: RGBAColor(hex: "#F3B0B6"),
                eye: RGBAColor(hex: "#84D957"),
                rimHighlight: RGBAColor(hex: "#FFD9AE"),
                pattern: .tabby
            )
        case .gingerWhite:
            return CatPalette(
                fur: RGBAColor(hex: "#EE9446"),
                accent: RGBAColor(hex: "#C86724"),
                belly: RGBAColor(hex: "#FBF8F2"),
                pawTip: RGBAColor(hex: "#FBF8F2"),
                earInner: RGBAColor(hex: "#F4B4BE"),
                eye: RGBAColor(hex: "#67CC73"),
                rimHighlight: RGBAColor(hex: "#FFE4C2"),
                pattern: .bicolor
            )
        case .cream:
            return CatPalette(
                fur: RGBAColor(hex: "#F3DEC0"),
                accent: RGBAColor(hex: "#D7B48A"),
                belly: RGBAColor(hex: "#FBF1E1"),
                pawTip: RGBAColor(hex: "#FAF0E0"),
                earInner: RGBAColor(hex: "#EFC0C5"),
                eye: RGBAColor(hex: "#62B8EE"),
                rimHighlight: RGBAColor(hex: "#FFF9F0"),
                pattern: .shaded
            )
        case .white:
            return CatPalette(
                fur: RGBAColor(hex: "#F7F7F4"),
                accent: RGBAColor(hex: "#E3E5EA"),
                belly: RGBAColor(hex: "#FFFFFF"),
                pawTip: RGBAColor(hex: "#FFFFFF"),
                earInner: RGBAColor(hex: "#F3B5C1"),
                eye: RGBAColor(hex: "#5BC0F8"),
                rimHighlight: RGBAColor(hex: "#CBD0DA"),
                pattern: .solid
            )
        case .russianBlue:
            return CatPalette(
                fur: RGBAColor(hex: "#667486"),
                accent: RGBAColor(hex: "#4A5666"),
                belly: RGBAColor(hex: "#7D8B9D"),
                pawTip: RGBAColor(hex: "#6F7D90"),
                earInner: RGBAColor(hex: "#9B8691"),
                eye: RGBAColor(hex: "#72E289"),
                rimHighlight: RGBAColor(hex: "#B8C4D4"),
                pattern: .solid
            )
        case .ragdoll:
            return CatPalette(
                fur: RGBAColor(hex: "#F6EFE5"),
                accent: RGBAColor(hex: "#6E5A4F"),
                belly: RGBAColor(hex: "#FFFFFF"),
                pawTip: RGBAColor(hex: "#FFFFFF"),
                earInner: RGBAColor(hex: "#E5B4BC"),
                eye: RGBAColor(hex: "#4BB4F5"),
                rimHighlight: RGBAColor(hex: "#FFFFFF"),
                pattern: .pointed
            )
        case .bengal:
            return CatPalette(
                fur: RGBAColor(hex: "#D5994E"),
                accent: RGBAColor(hex: "#5B381B"),
                belly: RGBAColor(hex: "#F5DEB8"),
                pawTip: RGBAColor(hex: "#E3B26F"),
                earInner: RGBAColor(hex: "#D99F9D"),
                eye: RGBAColor(hex: "#93E359"),
                rimHighlight: RGBAColor(hex: "#FBE5BE"),
                pattern: .tabby
            )
        case .strawberryMilk:
            return CatPalette(
                fur: RGBAColor(hex: "#F9D6DE"),
                accent: RGBAColor(hex: "#EC9DB0"),
                belly: RGBAColor(hex: "#FFF2F5"),
                pawTip: RGBAColor(hex: "#FFF2F5"),
                earInner: RGBAColor(hex: "#E87A96"),
                eye: RGBAColor(hex: "#F6C453"),
                rimHighlight: RGBAColor(hex: "#FFFFFF"),
                pattern: .bicolor
            )
        }
    }
}

// MARK: - Customization Enums

public enum EarStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case standard
    case folded
    case clipped

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .standard: return "Острые"
        case .folded: return "Вислоухие"
        case .clipped: return "Купированное ушко"
        }
    }
}

public enum DeskSetup: String, CaseIterable, Codable, Identifiable, Sendable {
    case compactKeyboardMouse
    case fullNumpadMouse
    case drawingTablet
    case gamepad
    case catOnly
    case keyboardOnly

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .compactKeyboardMouse: return "Клавиатура + мышь"
        case .fullNumpadMouse: return "С цифровым блоком"
        case .drawingTablet: return "Графический планшет"
        case .gamepad: return "Геймпад"
        case .catOnly: return "Только кот"
        case .keyboardOnly: return "Только клавиатура"
        }
    }
}

public enum KeycapSkin: String, CaseIterable, Codable, Identifiable, Sendable {
    case classic
    case stars
    case amber
    case cyber

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .classic: return "Классика"
        case .stars: return "Звёздочки"
        case .amber: return "Янтарь"
        case .cyber: return "Графит"
        }
    }
}

public enum HeadphoneStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case studio
    case walkmanOrange
    case gamingRGB

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: return "Без наушников"
        case .studio: return "Студийные"
        case .walkmanOrange: return "Ретро Walkman"
        case .gamingRGB: return "Игровая RGB"
        }
    }
}

public enum SantaHatStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case classic
    case miniLeft
    case miniRight
    case curved

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: return "Без шапки"
        case .classic: return "Классическая"
        case .miniLeft: return "Мини слева"
        case .miniRight: return "Мини справа"
        case .curved: return "Изогнутая"
        }
    }
}

public enum NeckAccessory: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case redScarf
    case plaidScarf
    case bellCollar

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: return "Без шарфа"
        case .redScarf: return "Красный шарф"
        case .plaidScarf: return "Шарф в клетку"
        case .bellCollar: return "Ошейник с бубенцом"
        }
    }
}

public enum TailCharm: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case goldBell
    case redBow

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: return "Нет"
        case .goldBell: return "Золотой бубенец"
        case .redBow: return "Красный бант"
        }
    }
}

public enum KeySoundPreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case muted
    case paw
    case woodBlock
    case clicky
    case thock
    case typewriter

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .muted: return "Без звука"
        case .paw: return "Мягкие лапки"
        case .woodBlock: return "Дерево"
        case .clicky: return "Clicky"
        case .thock: return "Thock PBT"
        case .typewriter: return "Пишущая машинка"
        }
    }
}

public enum CatMood: String, Codable, Equatable, Sendable {
    case idle
    case typing
    case mouseActive
    case drawing
    case gamepad
    case purring
    case kneading
    case playingYarn
    case dancing
    case zoningOut
    case napping
    case lifted
    case passwordShut
}

// MARK: - Preferences

public final class DeskPawPreferences: ObservableObject {
    public static let shared = DeskPawPreferences()

    private let defaults: UserDefaults
    private var isRestoring = false

    @Published public var isVisible: Bool = true { didSet { save() } }
    @Published public var clickThrough: Bool = false { didSet { save() } }
    @Published public var alwaysOnTop: Bool = true { didSet { save() } }
    @Published public var greenScreenMode: Bool = false { didSet { save() } }
    @Published public var launchAtLogin: Bool = false { didSet { save() } }

    // Privacy & Input
    @Published public var showFloatingKeycaps: Bool = true { didSet { save() } }
    @Published public var privacyModePawsOnly: Bool = false { didSet { save() } }
    @Published public var closeEyesOnPasswords: Bool = true { didSet { save() } }
    @Published public var trackMouseEyes: Bool = true { didSet { save() } }
    @Published public var isSoundEnabled: Bool = true { didSet { save() } }
    @Published public var keySound: KeySoundPreset = .paw { didSet { save() } }

    public var effectiveKeySound: KeySoundPreset {
        isSoundEnabled ? keySound : .muted
    }

    // Geometry
    @Published public var scale: Double = 1.0 {
        didSet {
            let clamped = min(max(scale, 0.45), 1.80)
            if abs(clamped - scale) > 0.0001 { scale = clamped; return }
            save()
        }
    }
    @Published public var opacity: Double = 1.0 {
        didSet {
            let clamped = min(max(opacity, 0.25), 1.0)
            if abs(clamped - opacity) > 0.0001 { opacity = clamped; return }
            save()
        }
    }
    @Published public var windowX: Double = -1 { didSet { save() } }
    @Published public var windowY: Double = -1 { didSet { save() } }

    // Appearance
    @Published public var coatPreset: CoatPreset = .black { didSet { save() } }
    @Published public var customPalette: CatPalette = CoatPreset.black.palette { didSet { save() } }
    @Published public var earStyle: EarStyle = .standard { didSet { save() } }

    // 3D Camera & Parallax
    @Published public var cameraYaw: Double = 0.16 {
        didSet {
            let clamped = min(max(cameraYaw, -0.75), 0.75)
            if abs(clamped - cameraYaw) > 0.0001 { cameraYaw = clamped; return }
            save()
        }
    }
    @Published public var cameraPitch: Double = 0.08 {
        didSet {
            let clamped = min(max(cameraPitch, -0.35), 0.45)
            if abs(clamped - cameraPitch) > 0.0001 { cameraPitch = clamped; return }
            save()
        }
    }
    @Published public var cameraParallax: Bool = true { didSet { save() } }

    // Peripherals & Colors
    @Published public var deskSetup: DeskSetup = .compactKeyboardMouse { didSet { save() } }
    @Published public var keycapSkin: KeycapSkin = .classic { didSet { save() } }
    @Published public var keyboardBodyColor: RGBAColor = RGBAColor(hex: "#202229") { didSet { save() } }
    @Published public var keyboardAccentColor: RGBAColor = RGBAColor(hex: "#F5A623") { didSet { save() } }
    @Published public var mouseColor: RGBAColor = RGBAColor(hex: "#F4F5F8") { didSet { save() } }

    // Accessories & Seasonal Pack
    @Published public var headphones: HeadphoneStyle = .none { didSet { save() } }
    @Published public var santaHat: SantaHatStyle = .none { didSet { save() } }
    @Published public var neckAccessory: NeckAccessory = .none { didSet { save() } }
    @Published public var tailCharm: TailCharm = .none { didSet { save() } }
    @Published public var antlers: Bool = false { didSet { save() } }
    @Published public var fairyLights: Bool = false { didSet { save() } }
    @Published public var snowParticles: Bool = false { didSet { save() } }
    @Published public var starlightSparkles: Bool = false { didSet { save() } }
    @Published public var stickerOutline: Bool = false { didSet { save() } }
    @Published public var yarnToyEnabled: Bool = true { didSet { save() } }
    @Published public var danceModeEnabled: Bool = false { didSet { save() } }

    private enum Key {
        static let blob = "deskpaw.preferences.v1"
    }

    private struct Snapshot: Codable {
        var isVisible: Bool
        var clickThrough: Bool
        var alwaysOnTop: Bool
        var greenScreenMode: Bool
        var launchAtLogin: Bool
        var showFloatingKeycaps: Bool
        var privacyModePawsOnly: Bool
        var closeEyesOnPasswords: Bool
        var trackMouseEyes: Bool
        var isSoundEnabled: Bool?
        var keySound: KeySoundPreset
        var scale: Double
        var opacity: Double
        var windowX: Double
        var windowY: Double
        var coatPreset: CoatPreset
        var customPalette: CatPalette
        var earStyle: EarStyle
        var deskSetup: DeskSetup
        var keycapSkin: KeycapSkin
        var keyboardBodyColor: RGBAColor
        var keyboardAccentColor: RGBAColor
        var mouseColor: RGBAColor
        var headphones: HeadphoneStyle
        var santaHat: SantaHatStyle
        var neckAccessory: NeckAccessory
        var tailCharm: TailCharm
        var antlers: Bool
        var fairyLights: Bool
        var snowParticles: Bool
        var starlightSparkles: Bool
        var stickerOutline: Bool
        var yarnToyEnabled: Bool
        var danceModeEnabled: Bool
        var cameraYaw: Double?
        var cameraPitch: Double?
        var cameraParallax: Bool?
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    public func applyCoatPreset(_ preset: CoatPreset) {
        coatPreset = preset
        customPalette = preset.palette
    }

    public func enableHolidayPack() {
        santaHat = .classic
        neckAccessory = .redScarf
        tailCharm = .goldBell
        fairyLights = true
        snowParticles = true
        starlightSparkles = true
    }

    public func disableHolidayPack() {
        santaHat = .none
        neckAccessory = .none
        tailCharm = .none
        antlers = false
        fairyLights = false
        snowParticles = false
        starlightSparkles = false
    }

    public func resetVisualDefaults() {
        applyCoatPreset(.black)
        earStyle = .standard
        deskSetup = .compactKeyboardMouse
        keycapSkin = .classic
        keyboardBodyColor = RGBAColor(hex: "#202229")
        keyboardAccentColor = RGBAColor(hex: "#F5A623")
        mouseColor = RGBAColor(hex: "#F4F5F8")
        headphones = .none
        disableHolidayPack()
        stickerOutline = false
        cameraYaw = 0.16
        cameraPitch = 0.08
        cameraParallax = true
        scale = 1.0
        opacity = 1.0
    }

    private func load() {
        guard let data = defaults.data(forKey: Key.blob),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            return
        }
        isRestoring = true
        defer { isRestoring = false }
        isVisible = snap.isVisible
        clickThrough = snap.clickThrough
        alwaysOnTop = snap.alwaysOnTop
        greenScreenMode = snap.greenScreenMode
        launchAtLogin = snap.launchAtLogin
        showFloatingKeycaps = snap.showFloatingKeycaps
        privacyModePawsOnly = snap.privacyModePawsOnly
        closeEyesOnPasswords = snap.closeEyesOnPasswords
        trackMouseEyes = snap.trackMouseEyes
        isSoundEnabled = snap.isSoundEnabled ?? true
        keySound = snap.keySound
        scale = min(max(snap.scale, 0.45), 1.80)
        opacity = min(max(snap.opacity, 0.25), 1.0)
        windowX = snap.windowX
        windowY = snap.windowY
        coatPreset = snap.coatPreset
        customPalette = snap.customPalette
        earStyle = snap.earStyle
        deskSetup = snap.deskSetup
        keycapSkin = snap.keycapSkin
        keyboardBodyColor = snap.keyboardBodyColor
        keyboardAccentColor = snap.keyboardAccentColor
        mouseColor = snap.mouseColor
        headphones = snap.headphones
        santaHat = snap.santaHat
        neckAccessory = snap.neckAccessory
        tailCharm = snap.tailCharm
        antlers = snap.antlers
        fairyLights = snap.fairyLights
        snowParticles = snap.snowParticles
        starlightSparkles = snap.starlightSparkles
        stickerOutline = snap.stickerOutline
        yarnToyEnabled = snap.yarnToyEnabled
        danceModeEnabled = snap.danceModeEnabled
        cameraYaw = min(max(snap.cameraYaw ?? 0.16, -0.75), 0.75)
        cameraPitch = min(max(snap.cameraPitch ?? 0.08, -0.35), 0.45)
        cameraParallax = snap.cameraParallax ?? true
    }

    private func save() {
        guard !isRestoring else { return }
        let snap = Snapshot(
            isVisible: isVisible,
            clickThrough: clickThrough,
            alwaysOnTop: alwaysOnTop,
            greenScreenMode: greenScreenMode,
            launchAtLogin: launchAtLogin,
            showFloatingKeycaps: showFloatingKeycaps,
            privacyModePawsOnly: privacyModePawsOnly,
            closeEyesOnPasswords: closeEyesOnPasswords,
            trackMouseEyes: trackMouseEyes,
            isSoundEnabled: isSoundEnabled,
            keySound: keySound,
            scale: scale,
            opacity: opacity,
            windowX: windowX,
            windowY: windowY,
            coatPreset: coatPreset,
            customPalette: customPalette,
            earStyle: earStyle,
            deskSetup: deskSetup,
            keycapSkin: keycapSkin,
            keyboardBodyColor: keyboardBodyColor,
            keyboardAccentColor: keyboardAccentColor,
            mouseColor: mouseColor,
            headphones: headphones,
            santaHat: santaHat,
            neckAccessory: neckAccessory,
            tailCharm: tailCharm,
            antlers: antlers,
            fairyLights: fairyLights,
            snowParticles: snowParticles,
            starlightSparkles: starlightSparkles,
            stickerOutline: stickerOutline,
            yarnToyEnabled: yarnToyEnabled,
            danceModeEnabled: danceModeEnabled,
            cameraYaw: cameraYaw,
            cameraPitch: cameraPitch,
            cameraParallax: cameraParallax
        )
        if let data = try? JSONEncoder().encode(snap) {
            defaults.set(data, forKey: Key.blob)
        }
    }
}

// MARK: - Key Mapping (Safe, Local-Only, In-Memory)

public struct KeyPlacement: Equatable, Sendable {
    public var row: Int      // 0..4
    public var col: Double   // 0..14
    public var label: String
    public var isAccent: Bool

    public init(row: Int, col: Double, label: String, isAccent: Bool = false) {
        self.row = row
        self.col = col
        self.label = label
        self.isAccent = isAccent
    }
}

public enum KeyboardMapper {
    public static func placement(for keyCode: UInt16, characters: String?) -> KeyPlacement {
        switch keyCode {
        case 53: return KeyPlacement(row: 0, col: 0, label: "ESC", isAccent: true)
        case 18: return KeyPlacement(row: 0, col: 1, label: "1")
        case 19: return KeyPlacement(row: 0, col: 2, label: "2")
        case 20: return KeyPlacement(row: 0, col: 3, label: "3")
        case 21: return KeyPlacement(row: 0, col: 4, label: "4")
        case 23: return KeyPlacement(row: 0, col: 5, label: "5")
        case 22: return KeyPlacement(row: 0, col: 6, label: "6")
        case 26: return KeyPlacement(row: 0, col: 7, label: "7")
        case 28: return KeyPlacement(row: 0, col: 8, label: "8")
        case 25: return KeyPlacement(row: 0, col: 9, label: "9")
        case 29: return KeyPlacement(row: 0, col: 10, label: "0")
        case 27: return KeyPlacement(row: 0, col: 11, label: "-")
        case 24: return KeyPlacement(row: 0, col: 12, label: "=")
        case 51: return KeyPlacement(row: 0, col: 13.2, label: "⌫", isAccent: true)

        case 48: return KeyPlacement(row: 1, col: 0.2, label: "⇥")
        case 12: return KeyPlacement(row: 1, col: 1.4, label: "Q")
        case 13: return KeyPlacement(row: 1, col: 2.4, label: "W")
        case 14: return KeyPlacement(row: 1, col: 3.4, label: "E")
        case 15: return KeyPlacement(row: 1, col: 4.4, label: "R")
        case 17: return KeyPlacement(row: 1, col: 5.4, label: "T")
        case 16: return KeyPlacement(row: 1, col: 6.4, label: "Y")
        case 32: return KeyPlacement(row: 1, col: 7.4, label: "U")
        case 34: return KeyPlacement(row: 1, col: 8.4, label: "I")
        case 31: return KeyPlacement(row: 1, col: 9.4, label: "O")
        case 35: return KeyPlacement(row: 1, col: 10.4, label: "P")
        case 33: return KeyPlacement(row: 1, col: 11.4, label: "[")
        case 30: return KeyPlacement(row: 1, col: 12.4, label: "]")
        case 42: return KeyPlacement(row: 1, col: 13.4, label: "\\")

        case 0: return KeyPlacement(row: 2, col: 1.6, label: "A")
        case 1: return KeyPlacement(row: 2, col: 2.6, label: "S")
        case 2: return KeyPlacement(row: 2, col: 3.6, label: "D")
        case 3: return KeyPlacement(row: 2, col: 4.6, label: "F")
        case 5: return KeyPlacement(row: 2, col: 5.6, label: "G")
        case 4: return KeyPlacement(row: 2, col: 6.6, label: "H")
        case 38: return KeyPlacement(row: 2, col: 7.6, label: "J")
        case 40: return KeyPlacement(row: 2, col: 8.6, label: "K")
        case 37: return KeyPlacement(row: 2, col: 9.6, label: "L")
        case 41: return KeyPlacement(row: 2, col: 10.6, label: ";")
        case 39: return KeyPlacement(row: 2, col: 11.6, label: "'")
        case 36: return KeyPlacement(row: 2, col: 13.0, label: "↩", isAccent: true)

        case 56, 60: return KeyPlacement(row: 3, col: 0.6, label: "⇧")
        case 6: return KeyPlacement(row: 3, col: 2.0, label: "Z")
        case 7: return KeyPlacement(row: 3, col: 3.0, label: "X")
        case 8: return KeyPlacement(row: 3, col: 4.0, label: "C")
        case 9: return KeyPlacement(row: 3, col: 5.0, label: "V")
        case 11: return KeyPlacement(row: 3, col: 6.0, label: "B")
        case 45: return KeyPlacement(row: 3, col: 7.0, label: "N")
        case 46: return KeyPlacement(row: 3, col: 8.0, label: "M")
        case 43: return KeyPlacement(row: 3, col: 9.0, label: ",")
        case 47: return KeyPlacement(row: 3, col: 10.0, label: ".")
        case 44: return KeyPlacement(row: 3, col: 11.0, label: "/")
        case 126: return KeyPlacement(row: 3, col: 12.6, label: "↑", isAccent: true)

        case 55, 54: return KeyPlacement(row: 4, col: 2.5, label: "⌘")
        case 58, 61: return KeyPlacement(row: 4, col: 1.4, label: "⌥")
        case 59, 62: return KeyPlacement(row: 4, col: 0.4, label: "⌃")
        case 49: return KeyPlacement(row: 4, col: 6.5, label: "␣")
        case 123: return KeyPlacement(row: 4, col: 11.6, label: "←", isAccent: true)
        case 125: return KeyPlacement(row: 4, col: 12.6, label: "↓", isAccent: true)
        case 124: return KeyPlacement(row: 4, col: 13.6, label: "→", isAccent: true)

        default:
            let clean = (characters ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let label = clean.isEmpty ? "•" : String(clean.prefix(1)).uppercased()
            let hashCol = Double(Int(keyCode) % 10) + 2.0
            let hashRow = (Int(keyCode) % 3) + 1
            return KeyPlacement(row: hashRow, col: hashCol, label: label)
        }
    }
}

// MARK: - Live State & Animation Engine

public struct KeyHighlight: Equatable, Sendable {
    public var row: Int
    public var col: Double
    public var age: Double
    public var duration: Double
}

public struct FloatingKeycap: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var label: String
    public var xNormalized: Double
    public var age: Double
    public var lifetime: Double
    public var driftX: Double
    public var tilt: Double
    public var isAccent: Bool

    public init(
        id: UUID = UUID(),
        label: String,
        xNormalized: Double,
        age: Double = 0,
        lifetime: Double = 0.72,
        driftX: Double = 0,
        tilt: Double = 0,
        isAccent: Bool = false
    ) {
        self.id = id
        self.label = label
        self.xNormalized = xNormalized
        self.age = age
        self.lifetime = lifetime
        self.driftX = driftX
        self.tilt = tilt
        self.isAccent = isAccent
    }
}

public struct PurrHeart: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var x: Double
    public var y: Double
    public var age: Double
    public var lifetime: Double
    public var driftX: Double

    public init(
        id: UUID = UUID(),
        x: Double,
        y: Double,
        age: Double,
        lifetime: Double,
        driftX: Double
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.age = age
        self.lifetime = lifetime
        self.driftX = driftX
    }
}

public struct AmbientParticle: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var x: Double
    public var y: Double
    public var vx: Double
    public var vy: Double
    public var size: Double
    public var phase: Double
    public var isStar: Bool
}

public struct DrawPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var isBreak: Bool
}

public final class DeskPawStateEngine: ObservableObject {
    public static let shared = DeskPawStateEngine()

    @Published public private(set) var mood: CatMood = .idle
    @Published public private(set) var eyeOffsetX: Double = 0
    @Published public private(set) var eyeOffsetY: Double = 0
    @Published public private(set) var blinkAmount: Double = 0 // 0 = open, 1 = closed
    @Published public private(set) var leftPawDown: Double = 0 // 0..1 tap depth
    @Published public private(set) var rightPawDown: Double = 0
    @Published public private(set) var leftPawTargetNorm: Double = 0.28 // 0..1 across keyboard
    @Published public private(set) var leftPawRow: Double = 2.0 // 0..4 row
    @Published public private(set) var rightPawTargetNorm: Double = 0.72
    @Published public private(set) var rightPawRow: Double = 2.0
    @Published public private(set) var rightPawOnKeyboard: Double = 0.0 // 0 = mouse, 1 = keyboard
    @Published public private(set) var leftArmExtend: Double = 0.0      // 0 = tucked at chest, 1 = reaching
    @Published public private(set) var rightArmExtend: Double = 0.0     // 0 = tucked at chest, 1 = reaching
    @Published public private(set) var leftPawOnMouse: Double = 0.0     // 0 = keyboard, 1 = mouse (left of kb)
    @Published public private(set) var mouseScrollDelta: Double = 0
    @Published public private(set) var headBob: Double = 0
    @Published public private(set) var headTilt: Double = 0
    @Published public private(set) var tailPhase: Double = 0
    @Published public private(set) var breathePhase: Double = 0
    @Published public private(set) var kneadPhase: Double = 0
    @Published public private(set) var dancePhase: Double = 0
    @Published public private(set) var rgbHue: Double = 0
    @Published public private(set) var activeKeys: [KeyHighlight] = []
    @Published public private(set) var floatingKeycaps: [FloatingKeycap] = []
    @Published public private(set) var purrHearts: [PurrHeart] = []
    @Published public private(set) var ambientParticles: [AmbientParticle] = []
    @Published public private(set) var drawingTrail: [DrawPoint] = []
    @Published public private(set) var yarnAngle: Double = 0
    @Published public private(set) var yarnShiftX: Double = 0
    @Published public private(set) var isPasswordProtected: Bool = false

    private var targetEyeX: Double = 0
    private var targetEyeY: Double = 0
    private var targetLeftX: Double = 0.28
    private var targetLeftRow: Double = 2.0
    private var targetRightX: Double = 0.72
    private var targetRightRow: Double = 2.0
    private var lastLeftTypeTime: TimeInterval = -10
    private var lastRightTypeTime: TimeInterval = -10
    private var lastActivityTime: TimeInterval = 0
    private var lastTypingTime: TimeInterval = -10
    private var lastMouseTime: TimeInterval = -10
    private var purrUntilTime: TimeInterval = -10
    private var kneadUntilTime: TimeInterval = -10
    private var blinkTimer: Double = 2.8
    private var isBlinking: Bool = false
    private var blinkPhase: Double = 0
    private var isLifted: Bool = false
    private var pawAlternate: Bool = false
    private var keyCounter: Int = 0
    private var particleSeedDone: Bool = false

    public init(now: TimeInterval = Date().timeIntervalSinceReferenceDate) {
        self.lastActivityTime = now
        seedParticlesIfNeeded()
    }

    public func setCursorDirection(normX: Double, normY: Double) {
        targetEyeX = min(max(normX, -1), 1)
        targetEyeY = min(max(normY, -1), 1)
    }

    public func registerKeyDown(
        keyCode: UInt16,
        characters: String?,
        prefs: DeskPawPreferences,
        now: TimeInterval = Date().timeIntervalSinceReferenceDate,
        secureInput: Bool? = nil
    ) {
        let secure = secureInput ?? (prefs.closeEyesOnPasswords && IsSecureEventInputEnabled())
        isPasswordProtected = secure
        lastActivityTime = now
        lastTypingTime = now

        if secure {
            pawAlternate.toggle()
            if pawAlternate { leftPawDown = 1.0 } else { rightPawDown = 1.0 }
            mood = .passwordShut
            return
        }

        let placement = KeyboardMapper.placement(for: keyCode, characters: characters)
        let normCol = min(max(placement.col / 14.2, 0.06), 0.94)
        let rowD = Double(min(max(placement.row, 0), 4))

        // Natural two-hand routing: left hand owns col < 6.8, right hand hops between right keys and mouse
        if placement.col < 6.8 || prefs.deskSetup == .drawingTablet {
            targetLeftX = normCol
            targetLeftRow = rowD
            leftPawTargetNorm = normCol
            leftPawRow = rowD
            lastLeftTypeTime = now
            leftPawDown = 1.0
            rightPawDown = max(0, rightPawDown)
        } else {
            targetRightX = normCol
            targetRightRow = rowD
            rightPawTargetNorm = normCol
            rightPawRow = rowD
            lastRightTypeTime = now
            rightPawDown = 1.0
            leftPawDown = max(0, leftPawDown - 0.1)
        }
        activeKeys.append(KeyHighlight(row: placement.row, col: placement.col, age: 0, duration: 0.22))
        if activeKeys.count > 24 {
            activeKeys.removeFirst(activeKeys.count - 24)
        }

        if prefs.showFloatingKeycaps && !prefs.privacyModePawsOnly {
            keyCounter += 1
            let drift = Double((keyCounter % 5) - 2) * 5.0
            let tilt = Double((keyCounter % 3) - 1) * 0.08
            floatingKeycaps.append(
                FloatingKeycap(
                    label: placement.label,
                    xNormalized: normCol,
                    age: 0,
                    lifetime: 0.78,
                    driftX: drift,
                    tilt: tilt,
                    isAccent: placement.isAccent
                )
            )
            if floatingKeycaps.count > 12 {
                floatingKeycaps.removeFirst(floatingKeycaps.count - 12)
            }
        }

        if prefs.deskSetup == .gamepad {
            mood = .gamepad
        } else {
            mood = .typing
        }
    }

    public func registerMouseClick(
        prefs: DeskPawPreferences,
        now: TimeInterval = Date().timeIntervalSinceReferenceDate
    ) {
        lastActivityTime = now
        lastMouseTime = now
        lastRightTypeTime = -10
        rightPawDown = 1.0
        if prefs.deskSetup == .drawingTablet {
            mood = .drawing
        } else {
            mood = .mouseActive
        }
    }

    public func registerMouseMove(
        normScreenX: Double,
        normScreenY: Double,
        prefs: DeskPawPreferences,
        now: TimeInterval = Date().timeIntervalSinceReferenceDate
    ) {
        setCursorDirection(normX: normScreenX, normY: normScreenY)
        if prefs.deskSetup == .drawingTablet && now - lastActivityTime < 2.0 {
            let px = (normScreenX + 1.0) * 0.5
            let py = (normScreenY + 1.0) * 0.5
            if let last = drawingTrail.last {
                let dist = hypot(last.x - px, last.y - py)
                if dist > 0.015 {
                    drawingTrail.append(DrawPoint(x: px, y: py, isBreak: dist > 0.25))
                    if drawingTrail.count > 90 {
                        drawingTrail.removeFirst(drawingTrail.count - 90)
                    }
                }
            } else {
                drawingTrail.append(DrawPoint(x: px, y: py, isBreak: true))
            }
        }
    }

    public func registerScroll(deltaY: Double, now: TimeInterval = Date().timeIntervalSinceReferenceDate) {
        lastActivityTime = now
        lastMouseTime = now
        rightPawDown = max(rightPawDown, 0.55)
        mouseScrollDelta = min(max(deltaY, -1.0), 1.0)
    }

    public func triggerHeadPat(now: TimeInterval = Date().timeIntervalSinceReferenceDate) {
        lastActivityTime = now
        purrUntilTime = now + 2.4
        mood = .purring
        let rx = Double.random(in: -34...34)
        let ry = Double.random(in: -14...4)
        purrHearts.append(PurrHeart(x: rx, y: ry, age: 0, lifetime: 1.35, driftX: Double.random(in: -12...12)))
        if purrHearts.count > 10 {
            purrHearts.removeFirst(purrHearts.count - 10)
        }
    }

    public func triggerKneading(now: TimeInterval = Date().timeIntervalSinceReferenceDate) {
        lastActivityTime = now
        kneadUntilTime = now + 3.2
        mood = .kneading
    }

    public func setLifted(_ lifted: Bool, now: TimeInterval = Date().timeIntervalSinceReferenceDate) {
        isLifted = lifted
        lastActivityTime = now
        if lifted {
            mood = .lifted
        }
    }

    public func resetDrawingTrail() {
        drawingTrail.removeAll()
    }

    public func advance(
        dt: Double,
        prefs: DeskPawPreferences,
        now: TimeInterval = Date().timeIntervalSinceReferenceDate,
        secureInput: Bool? = nil
    ) {
        let clampedDt = min(max(dt, 0.001), 0.1)
        let secure = secureInput ?? (prefs.closeEyesOnPasswords && IsSecureEventInputEnabled())
        isPasswordProtected = secure

        // Smooth eye tracking
        let eyeLerp = min(1.0, clampedDt * 12.0)
        if prefs.trackMouseEyes && !secure {
            eyeOffsetX += (targetEyeX - eyeOffsetX) * eyeLerp
            eyeOffsetY += (targetEyeY - eyeOffsetY) * eyeLerp
        } else {
            eyeOffsetX += (0 - eyeOffsetX) * eyeLerp
            eyeOffsetY += (0 - eyeOffsetY) * eyeLerp
        }

        // Smooth agile limb reach interpolation
        let reachLerp = min(1.0, clampedDt * 18.0)
        leftPawTargetNorm += (targetLeftX - leftPawTargetNorm) * reachLerp
        leftPawRow += (targetLeftRow - leftPawRow) * reachLerp
        rightPawTargetNorm += (targetRightX - rightPawTargetNorm) * reachLerp
        rightPawRow += (targetRightRow - rightPawRow) * reachLerp
        let wantRightOnKeys: Double = (prefs.deskSetup == .keyboardOnly || prefs.deskSetup == .catOnly || (now - lastRightTypeTime < 0.85)) ? 1.0 : 0.0
        rightPawOnKeyboard += (wantRightOnKeys - rightPawOnKeyboard) * min(1.0, clampedDt * 14.0)

        let recentLeftKey = (now - lastLeftTypeTime) < 1.15
        let recentRightKey = (now - lastRightTypeTime) < 1.15
        let recentMouse = (now - lastMouseTime) < 1.25
        let hasMouseSetup = (prefs.deskSetup == .compactKeyboardMouse || prefs.deskSetup == .fullNumpadMouse)
        let wantLeftMouse: Double = (hasMouseSetup && recentMouse && !recentLeftKey) ? 1.0 : 0.0
        leftPawOnMouse += (wantLeftMouse - leftPawOnMouse) * min(1.0, clampedDt * 12.0)

        let wantLeftExtend: Double = (prefs.deskSetup == .gamepad || prefs.deskSetup == .drawingTablet || recentLeftKey || (hasMouseSetup && recentMouse)) ? 1.0 : 0.0
        let wantRightExtend: Double = (prefs.deskSetup == .gamepad || prefs.deskSetup == .drawingTablet || recentRightKey) ? 1.0 : 0.0
        leftArmExtend += (wantLeftExtend - leftArmExtend) * min(1.0, clampedDt * 11.0)
        rightArmExtend += (wantRightExtend - rightArmExtend) * min(1.0, clampedDt * 11.0)

        // Decay paws & scroll
        leftPawDown = max(0, leftPawDown - clampedDt * 6.5)
        rightPawDown = max(0, rightPawDown - clampedDt * 6.0)
        mouseScrollDelta *= max(0, 1.0 - clampedDt * 7.0)

        // Phases
        breathePhase += clampedDt * 2.1
        tailPhase += clampedDt * (mood == .purring || mood == .playingYarn ? 4.4 : 2.0)
        rgbHue = (rgbHue + clampedDt * 0.24).truncatingRemainder(dividingBy: 1.0)
        if prefs.danceModeEnabled {
            dancePhase += clampedDt * 6.2
        }

        // Active key highlights & floating badges
        for idx in activeKeys.indices {
            activeKeys[idx].age += clampedDt
        }
        activeKeys.removeAll { $0.age >= $0.duration }

        for idx in floatingKeycaps.indices {
            floatingKeycaps[idx].age += clampedDt
        }
        floatingKeycaps.removeAll { $0.age >= $0.lifetime }

        for idx in purrHearts.indices {
            purrHearts[idx].age += clampedDt
            purrHearts[idx].y -= clampedDt * 26.0
        }
        purrHearts.removeAll { $0.age >= $0.lifetime }

        // Ambient snow & starlight
        updateParticles(dt: clampedDt, prefs: prefs)

        // Mood state machine
        let idleSeconds = now - lastActivityTime
        if secure {
            mood = .passwordShut
        } else if isLifted {
            mood = .lifted
        } else if now < purrUntilTime {
            mood = .purring
        } else if now < kneadUntilTime {
            mood = .kneading
            kneadPhase += clampedDt * 5.2
        } else if prefs.danceModeEnabled {
            mood = .dancing
        } else if now - lastTypingTime < 0.45 {
            mood = prefs.deskSetup == .gamepad ? .gamepad : .typing
        } else if now - lastMouseTime < 0.35 {
            mood = prefs.deskSetup == .drawingTablet ? .drawing : .mouseActive
        } else if idleSeconds >= 35.0 {
            mood = .napping
        } else if idleSeconds >= 12.0 {
            if prefs.yarnToyEnabled && Int(idleSeconds / 8) % 2 == 1 {
                mood = .playingYarn
                yarnAngle += clampedDt * 2.5
                yarnShiftX = sin(yarnAngle) * 7.0
            } else {
                mood = .zoningOut
            }
        } else {
            mood = .idle
        }

        // Blinking / Closed eyes
        if mood == .passwordShut || mood == .napping {
            blinkAmount = min(1.0, blinkAmount + clampedDt * 10.0)
        } else if mood == .purring {
            blinkAmount = 0.88
        } else {
            if isBlinking {
                blinkPhase += clampedDt * 8.0
                if blinkPhase >= 1.0 {
                    isBlinking = false
                    blinkPhase = 0
                    blinkAmount = 0
                    blinkTimer = Double.random(in: 2.4...5.2)
                } else {
                    blinkAmount = sin(blinkPhase * .pi)
                }
            } else {
                blinkTimer -= clampedDt
                if blinkTimer <= 0 {
                    isBlinking = true
                    blinkPhase = 0
                }
                let targetResting = mood == .zoningOut ? 0.38 : 0.0
                blinkAmount += (targetResting - blinkAmount) * min(1.0, clampedDt * 8.0)
            }
        }

        // Head bob & tilt
        if mood == .dancing {
            headBob = sin(dancePhase) * 3.5
            headTilt = sin(dancePhase * 0.5) * 0.07
        } else if mood == .purring {
            headBob = sin(breathePhase * 3.0) * 1.4
            headTilt = 0.06
        } else if mood == .typing || mood == .gamepad {
            headBob = (leftPawDown + rightPawDown) * 1.2
            headTilt = (leftPawTargetNorm - 0.5) * 0.05
        } else if mood == .napping {
            headBob = 2.5 + sin(breathePhase * 0.6) * 1.2
            headTilt = -0.05
        } else {
            headBob = sin(breathePhase) * 0.8
            headTilt = eyeOffsetX * 0.04
        }
    }

    private func seedParticlesIfNeeded() {
        guard !particleSeedDone else { return }
        particleSeedDone = true
        for i in 0..<18 {
            ambientParticles.append(
                AmbientParticle(
                    id: UUID(),
                    x: Double((i * 53) % 100) / 100.0,
                    y: Double((i * 37) % 100) / 100.0,
                    vx: Double((i % 3) - 1) * 0.025,
                    vy: 0.14 + Double(i % 4) * 0.04,
                    size: 2.0 + Double(i % 3),
                    phase: Double(i) * 0.7,
                    isStar: i % 3 == 0
                )
            )
        }
    }

    private func updateParticles(dt: Double, prefs: DeskPawPreferences) {
        guard prefs.snowParticles || prefs.starlightSparkles else { return }
        for idx in ambientParticles.indices {
            ambientParticles[idx].phase += dt * 2.2
            ambientParticles[idx].y += ambientParticles[idx].vy * dt
            ambientParticles[idx].x += sin(ambientParticles[idx].phase) * 0.025 * dt
            if ambientParticles[idx].y > 1.05 {
                ambientParticles[idx].y = -0.05
                ambientParticles[idx].x = Double.random(in: 0.05...0.95)
            }
        }
    }
}

// MARK: - Procedural Key Sound Synthesizer (Zero Asset Files)

public final class KeySoundEngine {
    public static let shared = KeySoundEngine()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format: AVAudioFormat
    private var buffers: [KeySoundPreset: AVAudioPCMBuffer] = [:]
    private var isStarted = false
    private var lastPlayTime: TimeInterval = 0

    private init() {
        let sampleRate = 44100.0
        self.format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        buildBuffers()
    }

    public func play(for prefs: DeskPawPreferences) {
        play(prefs.effectiveKeySound)
    }

    public func play(_ preset: KeySoundPreset) {
        guard preset != .muted else { return }
        let now = Date().timeIntervalSinceReferenceDate
        if now - lastPlayTime < 0.018 { return }
        lastPlayTime = now

        if !isStarted {
            do {
                try engine.start()
                player.play()
                isStarted = true
            } catch {
                return
            }
        }
        guard let buf = buffers[preset] else { return }
        player.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
    }

    private func buildBuffers() {
        buffers[.paw] = synthesize(duration: 0.032, baseFreq: 190, chirp: -90, noiseMix: 0.35, gain: 0.22)
        buffers[.woodBlock] = synthesize(duration: 0.045, baseFreq: 680, chirp: -160, noiseMix: 0.15, gain: 0.26)
        buffers[.clicky] = synthesize(duration: 0.024, baseFreq: 2150, chirp: -750, noiseMix: 0.55, gain: 0.20)
        buffers[.thock] = synthesize(duration: 0.052, baseFreq: 280, chirp: -130, noiseMix: 0.22, gain: 0.28)
        buffers[.typewriter] = synthesize(duration: 0.038, baseFreq: 1550, chirp: -420, noiseMix: 0.65, gain: 0.22)
    }

    private func synthesize(
        duration: Double,
        baseFreq: Double,
        chirp: Double,
        noiseMix: Double,
        gain: Float
    ) -> AVAudioPCMBuffer? {
        let count = AVAudioFrameCount(duration * format.sampleRate)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { return nil }
        buf.frameLength = count
        guard let ptr = buf.floatChannelData?[0] else { return nil }

        var phase = 0.0
        var seed: UInt32 = 0x13572468
        for i in 0..<Int(count) {
            let t = Double(i) / format.sampleRate
            let progress = Double(i) / Double(count)
            let env = exp(-progress * 8.5) * min(1.0, Double(i) / 14.0)
            let freq = max(60, baseFreq + chirp * progress)
            phase += 2.0 * Double.pi * freq / format.sampleRate
            let tone = sin(phase)
            seed = seed &* 1664525 &+ 1013904223
            let noise = (Double(seed) / Double(UInt32.max)) * 2.0 - 1.0
            let mixed = tone * (1.0 - noiseMix) + noise * noiseMix
            ptr[i] = Float(mixed * env) * gain
            _ = t
        }
        return buf
    }
}

// MARK: - Launch at Login, Telemetry & Updates

public final class LaunchAtLoginService {
    public static func sync(enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    if SMAppService.mainApp.status != .enabled {
                        try SMAppService.mainApp.register()
                    }
                } else if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                // Ad-hoc / non-/Applications builds may ignore SMAppService silently
            }
        }
    }
}

public enum DeskPawTelemetry {
    public static let endpoint = URL(string: "https://deskpaw.vercel.app/api/telemetry")!

    public static func send(event: String, version: String) {
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 4
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: String] = [
            "event": event,
            "appVersion": version,
            "osVersion": ProcessInfo.processInfo.operatingSystemVersionString
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        URLSession.shared.dataTask(with: req) { _, _, _ in }.resume()
    }
}

public struct ReleaseInfo: Equatable, Sendable {
    public var version: String
    public var downloadURL: URL
    public var notesURL: URL
}

public enum VersionComparator {
    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = candidate.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: ".").compactMap { Int($0) }
        let b = current.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: ".").compactMap { Int($0) }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let va = i < a.count ? a[i] : 0
            let vb = i < b.count ? b[i] : 0
            if va != vb { return va > vb }
        }
        return false
    }
}

public final class UpdateStateStore: ObservableObject {
    public static let shared = UpdateStateStore()

    @Published public var statusText: String = "Версия актуальна"
    @Published public var availableRelease: ReleaseInfo? = nil
    @Published public var isChecking: Bool = false

    public func check(currentVersion: String) {
        guard !isChecking else { return }
        isChecking = true
        statusText = "Проверяем обновления..."
        let url = URL(string: "https://api.github.com/repos/LookForExcuses/deskpaw/releases/latest")!
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        URLSession.shared.dataTask(with: req) { [weak self] data, _, err in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isChecking = false
                if err != nil {
                    self.statusText = "Не удалось проверить GitHub"
                    return
                }
                guard let data,
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let tag = obj["tag_name"] as? String else {
                    self.statusText = "Релизы пока не найдены"
                    return
                }
                let htmlURL = URL(string: (obj["html_url"] as? String) ?? "https://github.com/LookForExcuses/deskpaw/releases")!
                var zipURL = htmlURL
                if let assets = obj["assets"] as? [[String: Any]],
                   let firstZip = assets.first(where: { ($0["name"] as? String)?.hasSuffix(".zip") == true }),
                   let dl = firstZip["browser_download_url"] as? String,
                   let parsed = URL(string: dl) {
                    zipURL = parsed
                }
                if VersionComparator.isNewer(tag, than: currentVersion) {
                    self.availableRelease = ReleaseInfo(version: tag, downloadURL: zipURL, notesURL: htmlURL)
                    self.statusText = "Доступна версия \(tag)"
                } else {
                    self.availableRelease = nil
                    self.statusText = "Установлена актуальная версия \(currentVersion)"
                }
            }
        }.resume()
    }
}
