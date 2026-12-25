import SwiftUI
import AppKit

// MARK: - Menu Bar Popover

public struct DeskPawPopoverView: View {
    @ObservedObject public var prefs: DeskPawPreferences
    @ObservedObject public var engine: DeskPawStateEngine
    @ObservedObject public var updater: UpdateStateStore

    public var onOpenStudio: () -> Void
    public var onOpenInputPermissions: () -> Void
    public var onTestTap: () -> Void
    public var onQuit: () -> Void
    public var hasGlobalKeyPermission: Bool

    public init(
        prefs: DeskPawPreferences,
        engine: DeskPawStateEngine,
        updater: UpdateStateStore,
        hasGlobalKeyPermission: Bool,
        onOpenStudio: @escaping () -> Void,
        onOpenInputPermissions: @escaping () -> Void,
        onTestTap: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.prefs = prefs
        self.engine = engine
        self.updater = updater
        self.hasGlobalKeyPermission = hasGlobalKeyPermission
        self.onOpenStudio = onOpenStudio
        self.onOpenInputPermissions = onOpenInputPermissions
        self.onTestTap = onTestTap
        self.onQuit = onQuit
    }

    private var popoverHeight: CGFloat {
        hasGlobalKeyPermission ? 464 : 512
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            headerRow
            Divider()
            quickActionsGrid
            slidersSection
            privacyAndPermissionSection
            Spacer(minLength: 0)
            Divider()
            footerRow
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 336, height: popoverHeight)
    }

    private var headerRow: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.accentColor.opacity(0.16))
                    .frame(width: 36, height: 36)
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.accentColor)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("DeskPaw")
                        .font(.system(size: 14, weight: .bold))
                    Text("MIT Open Source")
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.green.opacity(0.16))
                        .foregroundColor(.green)
                        .clipShape(Capsule())
                }
                Text(prefs.isVisible ? "Активен · \(prefs.coatPreset.title)" : "Скрыт с экрана")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            Spacer()
            Toggle("", isOn: $prefs.isVisible)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }

    private var quickActionsGrid: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    onOpenStudio()
                } label: {
                    Label("Мастерская", systemImage: "paintpalette.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    onTestTap()
                } label: {
                    Label("Погладить", systemImage: "heart.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            HStack(spacing: 8) {
                Toggle("Пропускать клики", isOn: $prefs.clickThrough)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                Spacer()
                Toggle("OBS Хромакей", isOn: $prefs.greenScreenMode)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
            }

            HStack(spacing: 8) {
                Text("Стол:")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                Picker("", selection: $prefs.deskSetup) {
                    ForEach(DeskSetup.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }

            HStack(spacing: 8) {
                Button {
                    prefs.isSoundEnabled.toggle()
                } label: {
                    Image(systemName: prefs.isSoundEnabled && prefs.keySound != .muted ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .foregroundColor(prefs.isSoundEnabled && prefs.keySound != .muted ? .accentColor : .secondary)
                        .frame(width: 18)
                }
                .buttonStyle(.plain)
                .help(prefs.isSoundEnabled ? "Выключить звук клавиш" : "Включить звук клавиш")

                Text("Звук:")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                Picker("", selection: $prefs.keySound) {
                    ForEach(KeySoundPreset.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .disabled(!prefs.isSoundEnabled)

                Toggle("", isOn: $prefs.isSoundEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
            }
        }
    }

    private var slidersSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Размер")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(Int(round(prefs.scale * 100)))%")
                    .font(.system(size: 11, design: .monospaced))
                Button("Mini") { prefs.scale = 0.62 }
                    .font(.system(size: 10))
                    .buttonStyle(.borderless)
            }
            Slider(value: $prefs.scale, in: 0.45...1.60)

            HStack {
                Text("Прозрачность")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(Int(round(prefs.opacity * 100)))%")
                    .font(.system(size: 11, design: .monospaced))
            }
            Slider(value: $prefs.opacity, in: 0.30...1.0)
        }
    }

    private var privacyAndPermissionSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Режим приватности (только лапки, без букв)", isOn: $prefs.privacyModePawsOnly)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))
            Toggle("Закрывать глаза на полях паролей", isOn: $prefs.closeEyesOnPasswords)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))
            Toggle("Запускать при входе в macOS", isOn: Binding(
                get: { prefs.launchAtLogin },
                set: {
                    prefs.launchAtLogin = $0
                    LaunchAtLoginService.sync(enabled: $0)
                }
            ))
            .toggleStyle(.checkbox)
            .font(.system(size: 11.5))

            if !hasGlobalKeyPermission {
                Button {
                    onOpenInputPermissions()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "hand.raised.fill")
                            .foregroundColor(.orange)
                        Text("Разрешить отслеживание клавиш в фоне")
                            .font(.system(size: 11, weight: .medium))
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10))
                    }
                    .padding(7)
                    .background(Color.orange.opacity(0.12))
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var footerRow: some View {
        HStack(spacing: 10) {
            Button {
                if let url = URL(string: "https://t.me/aidevsecopsbot") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Label("Telegram", systemImage: "paperplane.fill")
                    .font(.system(size: 11))
            }
            .buttonStyle(.borderless)

            Button {
                if let url = URL(string: "https://github.com/LookForExcuses/deskpaw") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 11))
            }
            .buttonStyle(.borderless)

            Spacer()

            Button("Выход") {
                onQuit()
            }
            .font(.system(size: 11))
            .foregroundColor(.red)
            .buttonStyle(.borderless)
        }
    }
}

// MARK: - Studio Customization Window

public enum StudioTab: String, CaseIterable, Identifiable {
    case coats = "Окрас"
    case desk = "Стол"
    case wardrobe = "Аксессуары"
    case habits = "Приватность"

    public var id: String { rawValue }
}

public final class StudioNavState: ObservableObject {
    public static let shared = StudioNavState()
    @Published public var selectedTab: StudioTab = .coats
}

public struct DeskPawStudioView: View {
    @ObservedObject public var prefs: DeskPawPreferences
    @ObservedObject public var engine: DeskPawStateEngine
    @ObservedObject public var updater: UpdateStateStore
    @ObservedObject private var nav = StudioNavState.shared

    public init(
        prefs: DeskPawPreferences,
        engine: DeskPawStateEngine,
        updater: UpdateStateStore
    ) {
        self.prefs = prefs
        self.engine = engine
        self.updater = updater
    }

    public var body: some View {
        VStack(spacing: 0) {
            previewHeader
            Divider()
            Picker("", selection: $nav.selectedTab) {
                ForEach(StudioTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch nav.selectedTab {
                    case .coats: coatsTab
                    case .desk: deskTab
                    case .wardrobe: wardrobeTab
                    case .habits: habitsTab
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
        .frame(width: 520, height: 610)
    }

    private var previewHeader: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.09, green: 0.10, blue: 0.13), Color(red: 0.05, green: 0.06, blue: 0.08)],
                startPoint: .top,
                endPoint: .bottom
            )
            DeskPawSceneView(prefs: prefs, engine: engine, interactive: false, previewScale: 0.74, allowOrbit: true)

            VStack {
                HStack(spacing: 6) {
                    Text("Крути 3D мышью · Клик — погладить")
                        .font(.system(size: 10.5))
                        .foregroundColor(.white.opacity(0.68))
                    Spacer()
                    Button("Фронт") {
                        prefs.cameraYaw = 0.0
                        prefs.cameraPitch = 0.05
                    }
                    .font(.system(size: 10.5))
                    .buttonStyle(.bordered)
                    .tint(.white)

                    Button("3/4") {
                        prefs.cameraYaw = 0.16
                        prefs.cameraPitch = 0.08
                    }
                    .font(.system(size: 10.5))
                    .buttonStyle(.bordered)
                    .tint(.white)

                    Button("Тест клавиши") {
                        engine.registerKeyDown(keyCode: UInt16([0, 1, 2, 3, 14, 15].randomElement()!), characters: nil, prefs: prefs, secureInput: false)
                        KeySoundEngine.shared.play(for: prefs)
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.bordered)
                    .tint(.white)
                }
                Spacer()
            }
            .padding(10)
        }
        .frame(height: 204)
    }

    private var coatsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("16 готовых окрасов")
                .font(.headline)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(CoatPreset.allCases) { preset in
                    let active = prefs.coatPreset == preset
                    Button {
                        prefs.applyCoatPreset(preset)
                    } label: {
                        VStack(spacing: 5) {
                            HStack(spacing: 3) {
                                Circle().fill(Color(nsColor: preset.palette.fur.nsColor)).frame(width: 12, height: 12)
                                    .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 0.8))
                                Circle().fill(Color(nsColor: preset.palette.eye.nsColor)).frame(width: 9, height: 9)
                            }
                            Text(preset.title)
                                .font(.system(size: 10.5, weight: active ? .bold : .regular))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(active ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(active ? Color.accentColor : Color.clear, lineWidth: 1.5)
                        )
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()
            Text("Свой конструктор цветов и ушей")
                .font(.headline)

            HStack(spacing: 16) {
                colorPickerRow("Шерсть", binding: colorBinding(\.fur))
                colorPickerRow("Акцент", binding: colorBinding(\.accent))
                colorPickerRow("Глаза", binding: colorBinding(\.eye))
                colorPickerRow("Лапки", binding: colorBinding(\.pawTip))
            }

            HStack {
                Text("Форма ушей")
                Spacer()
                Picker("", selection: $prefs.earStyle) {
                    ForEach(EarStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 310)
            }

            Toggle("Белый стикер-контур вокруг кота", isOn: $prefs.stickerOutline)

            Divider()
            Text("3D-ракурс и параллакс")
                .font(.headline)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Поворот камеры: \(Int(round(prefs.cameraYaw * 57.3)))°")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Slider(value: $prefs.cameraYaw, in: -0.75...0.75)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Наклон сверху: \(Int(round(prefs.cameraPitch * 57.3)))°")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Slider(value: $prefs.cameraPitch, in: -0.35...0.45)
                }
            }
            Toggle("Лёгкий 3D-параллакс камеры за мышкой", isOn: $prefs.cameraParallax)
        }
    }

    private var deskTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Периферия на столе")
                .font(.headline)

            Picker("Режим стола", selection: $prefs.deskSetup) {
                ForEach(DeskSetup.allCases) { setup in
                    Text(setup.title).tag(setup)
                }
            }
            .pickerStyle(.radioGroup)

            if prefs.deskSetup == .drawingTablet {
                Button("Очистить рисунок на мини-холсте") {
                    engine.resetDrawingTrail()
                }
                .buttonStyle(.bordered)
            }

            Divider()
            Text("Стиль и цвета клавиатуры")
                .font(.headline)

            Picker("Скин кейкапов", selection: $prefs.keycapSkin) {
                ForEach(KeycapSkin.allCases) { skin in
                    Text(skin.title).tag(skin)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 16) {
                colorPickerRow("Корпус", binding: Binding(
                    get: { Color(nsColor: prefs.keyboardBodyColor.nsColor) },
                    set: { prefs.keyboardBodyColor = rgbaFrom($0) }
                ))
                colorPickerRow("Акцент клавиш", binding: Binding(
                    get: { Color(nsColor: prefs.keyboardAccentColor.nsColor) },
                    set: { prefs.keyboardAccentColor = rgbaFrom($0) }
                ))
                colorPickerRow("Мышь", binding: Binding(
                    get: { Color(nsColor: prefs.mouseColor.nsColor) },
                    set: { prefs.mouseColor = rgbaFrom($0) }
                ))
            }

            Toggle("Всплывающие буквы клавиш над клавиатурой", isOn: $prefs.showFloatingKeycaps)

            Divider()
            Text("Звук печатания")
                .font(.headline)
            Toggle("Озвучивать нажатия клавиш", isOn: $prefs.isSoundEnabled)
            HStack(spacing: 10) {
                Picker("Пресет звука", selection: $prefs.keySound) {
                    ForEach(KeySoundPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .disabled(!prefs.isSoundEnabled)
                Button("Тест звука") {
                    KeySoundEngine.shared.play(for: prefs)
                }
                .disabled(!prefs.isSoundEnabled || prefs.keySound == .muted)
            }
        }
    }

    private var wardrobeTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Наушники")
                .font(.headline)
            Picker("", selection: $prefs.headphones) {
                ForEach(HeadphoneStyle.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            Divider()
            HStack {
                Text("Зимняя коллекция (10 элементов)")
                    .font(.headline)
                Spacer()
                Button("Надеть всё") { prefs.enableHolidayPack() }
                    .buttonStyle(.bordered)
                Button("Снять") { prefs.disableHolidayPack() }
                    .buttonStyle(.borderless)
            }

            HStack {
                Text("Шапка Санты (4 посадки)")
                Spacer()
                Picker("", selection: $prefs.santaHat) {
                    ForEach(SantaHatStyle.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .labelsHidden()
                .frame(width: 210)
            }

            HStack {
                Text("Шарф / ошейник")
                Spacer()
                Picker("", selection: $prefs.neckAccessory) {
                    ForEach(NeckAccessory.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .labelsHidden()
                .frame(width: 210)
            }

            HStack {
                Text("Украшение на хвост")
                Spacer()
                Picker("", selection: $prefs.tailCharm) {
                    ForEach(TailCharm.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .labelsHidden()
                .frame(width: 210)
            }

            Toggle("Оленьи рожки", isOn: $prefs.antlers)
            Toggle("Гирлянда на клавиатуре", isOn: $prefs.fairyLights)
            Toggle("Падающий снег вокруг кота", isOn: $prefs.snowParticles)
            Toggle("Золотые звёздочки (Starlight)", isOn: $prefs.starlightSparkles)
        }
    }

    private var habitsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Привычки и поведение")
                .font(.headline)
            Toggle("Глаза следят за курсором по экрану", isOn: $prefs.trackMouseEyes)
            Toggle("Розовый клубок в режиме ожидания", isOn: $prefs.yarnToyEnabled)
            Toggle("Танцевальный ритм (качать головой под музыку)", isOn: $prefs.danceModeEnabled)
            HStack(spacing: 8) {
                Button("Помять лапками (Knead)") { engine.triggerKneading() }
                Button("Погладить голову (Purr)") { engine.triggerHeadPat() }
            }

            Divider()
            Text("Безопасность и приватность (Open Source)")
                .font(.headline)
            Text("DeskPaw работает 100% локально в памяти, не сохраняет нажатия клавиш на диск и не отправляет текст в сеть. При вводе пароля (`IsSecureEventInputEnabled`) кот автоматически закрывает глаза.")
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Toggle("Режим приватности (скрыть всплывающие буквы)", isOn: $prefs.privacyModePawsOnly)
            Toggle("Закрывать глаза при вводе паролей", isOn: $prefs.closeEyesOnPasswords)
            Toggle("Поверх полноэкранных приложений и игр", isOn: $prefs.alwaysOnTop)

            Divider()
            HStack {
                Text(updater.statusText)
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                Spacer()
                Button("Проверить обновления") {
                    let v = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
                    updater.check(currentVersion: v)
                }
                .disabled(updater.isChecking)
            }
            HStack {
                Button("Сбросить внешность") { prefs.resetVisualDefaults() }
                Spacer()
                Link("Telegram @aidevsecopsbot", destination: URL(string: "https://t.me/aidevsecopsbot")!)
            }
            .font(.system(size: 11.5))
        }
    }

    private func colorPickerRow(_ label: String, binding: Binding<Color>) -> some View {
        VStack(spacing: 4) {
            ColorPicker("", selection: binding, supportsOpacity: false)
                .labelsHidden()
            Text(label)
                .font(.system(size: 10.5))
                .foregroundColor(.secondary)
        }
    }

    private func colorBinding(_ kp: WritableKeyPath<CatPalette, RGBAColor>) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: prefs.customPalette[keyPath: kp].nsColor) },
            set: { prefs.customPalette[keyPath: kp] = rgbaFrom($0) }
        )
    }

    private func rgbaFrom(_ color: Color) -> RGBAColor {
        let ns = NSColor(color).usingColorSpace(.deviceRGB) ?? NSColor.white
        return RGBAColor(r: Double(ns.redComponent), g: Double(ns.greenComponent), b: Double(ns.blueComponent), a: 1.0)
    }
}
