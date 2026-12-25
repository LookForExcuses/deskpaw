<p align="center">
  <img src="web/icon-256.png" width="96" height="96" alt="DeskPaw App Icon">
</p>

<h1 align="center">DeskPaw for macOS</h1>

<p align="center">
  <a href="https://github.com/LookForExcuses/deskpaw/releases/latest"><img src="https://img.shields.io/badge/release-v1.1.0-F5A623?style=flat-square&labelColor=0D1117" alt="Release v1.1.0"></a>
  <a href="https://github.com/LookForExcuses/deskpaw/releases"><img src="https://img.shields.io/github/downloads/LookForExcuses/deskpaw/total?style=flat-square&label=downloads&color=34D399&labelColor=0D1117" alt="GitHub Downloads"></a>
  <a href="https://deskpaw.vercel.app"><img src="https://img.shields.io/badge/website-deskpaw.vercel.app-9FE848?style=flat-square&labelColor=0D1117" alt="Website"></a>
  <img src="https://img.shields.io/badge/macOS-13.0%2B-94A3B8?style=flat-square&labelColor=0D1117" alt="macOS 13+">
  <img src="https://img.shields.io/badge/arch-Apple_Silicon_%26_Intel-94A3B8?style=flat-square&labelColor=0D1117" alt="Universal Binary">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-64748B?style=flat-square&labelColor=0D1117" alt="MIT License"></a>
</p>

<p align="center">
  <a href="https://t.me/aidevsecopsbot"><img src="https://img.shields.io/badge/Telegram-@aidevsecopsbot-26A5E4?style=flat-square&logo=telegram&logoColor=white&labelColor=0D1117" alt="Telegram"></a>
  <a href="https://x.com/ViceBuilder"><img src="https://img.shields.io/badge/X_(Twitter)-@ViceBuilder-F8FAFC?style=flat-square&logo=x&logoColor=white&labelColor=0D1117" alt="X @ViceBuilder"></a>
  <a href="https://www.youtube.com/@SynapseAIBlog"><img src="https://img.shields.io/badge/YouTube-SYNAPSE_%2F%2F_AI_%26_Web3-FF0000?style=flat-square&logo=youtube&logoColor=white&labelColor=0D1117" alt="YouTube SYNAPSE"></a>
  <a href="https://www.youtube.com/@achtoesli-days"><img src="https://img.shields.io/badge/YouTube-%D0%A7%D1%82%D0%BE_%D0%95%D1%81%D0%BB%D0%B8%3F-FF0000?style=flat-square&logo=youtube&logoColor=white&labelColor=0D1117" alt="YouTube Что Если?"></a>
  <a href="https://www.instagram.com/synapsai_dev/"><img src="https://img.shields.io/badge/Instagram-@synapsai__dev-E4405F?style=flat-square&logo=instagram&logoColor=white&labelColor=0D1117" alt="Instagram"></a>
</p>

<p align="center">
  <b>Open-source native 3D macOS desktop pet (SceneKit + Metal) that types along with your keyboard, tracks your cursor, draws on a 3D tablet, and shuts its eyes on password fields — zero keyloggers, pure Swift.</b>
</p>

---

## Author & Official Channels / Автор проекта

Built and maintained by **Oleg Gaponov** ([@LookForExcuses](https://github.com/LookForExcuses)) alongside [Snowtop](https://github.com/LookForExcuses/snowtop) and [MyNotch](https://github.com/LookForExcuses/mynotch).

| Платформа / Platform | Ссылка / Link | Описание |
| :--- | :--- | :--- |
| **Telegram** | [**t.me/aidevsecopsbot**](https://t.me/aidevsecopsbot) | Основной канал, ИИ-агенты, разборы систем и новые утилиты |
| **X (Twitter)** | [**x.com/ViceBuilder**](https://x.com/ViceBuilder) | Build in public, релизы, AI &amp; Web3 инженерия |
| **YouTube (SYNAPSE)** | [**youtube.com/@SynapseAIBlog**](https://www.youtube.com/@SynapseAIBlog) | Канал `SYNAPSE // AI & Web3`: архитектура ИИ и практика |
| **YouTube (Что Если?)** | [**youtube.com/@achtoesli-days**](https://www.youtube.com/@achtoesli-days) | Авторский научно-популярный канал `Что Если?` |
| **Instagram** | [**instagram.com/synapsai_dev**](https://www.instagram.com/synapsai_dev/) | Короткие ролики, эксперименты и бэкстейдж разработки |
| **GitHub** | [**github.com/LookForExcuses**](https://github.com/LookForExcuses) | Открытые проекты и утилиты для macOS |

---

## Install

### Way 1: One-line install in 5 seconds (Terminal & AI Agents)

```sh
curl -fsSL https://deskpaw.vercel.app/install.sh | bash
```

Or directly from GitHub Raw:

```sh
curl -fsSL https://raw.githubusercontent.com/LookForExcuses/deskpaw/main/install.sh | bash
```

### Way 2: Manual `.zip` download (macOS Sequoia & Tahoe Gatekeeper guide)

1. Download `DeskPaw-1.1.0.zip` from [deskpaw.vercel.app](https://deskpaw.vercel.app) or [GitHub Releases](https://github.com/LookForExcuses/deskpaw/releases/latest).
2. Unzip and move `DeskPaw.app` into `/Applications`.
3. In **macOS 15 Sequoia / macOS 26+ Tahoe**, if macOS shows *"“DeskPaw” Not Opened"*, click **Done**, open **System Settings → Privacy & Security**, and click **Open Anyway**, or run:
   ```sh
   xattr -dr com.apple.quarantine /Applications/DeskPaw.app && open /Applications/DeskPaw.app
   ```

---

## Features

- **3D SceneKit + Metal Engine & Interactive Camera**:
  - Articulated 3D cat rig with Fresnel rim lighting, procedural 3D fur textures, 6-segment 3D waving tail, blinking eyelids, and optional 3D white sticker outline.
  - 360° orbit preview in **DeskPaw Studio**, custom desktop camera angle sliders, and live 3D mouse parallax.
- **Real-Time Input Mirroring (100% Local, Zero Storage)**:
  - Compact 65% mechanical keyboard & full-size keyboard with numpad: pressed keys depress and light up, with optional floating 3D keycap badges.
  - Round mouse mirroring clicks & scroll wheel, **Drawing Tablet** with a live floating stroke preview frame, **Gamepad** mode, **Cat Only**, and **Keyboard Only** presets.
  - **5 Procedural Key Sounds**: `Мягкие лапки`, `Дерево`, `Clicky`, `Thock PBT`, `Пишущая машинка` (synthesized locally via `AVAudioEngine`, zero audio files).
- **Privacy First (No Keylogger)**:
  - Inspect `IsSecureEventInputEnabled()` before handling any key event: automatically shuts eyes (`🔒 Пароль скрыт`) and suppresses key labels on password fields.
  - Built-in **Privacy Mode** (paws-only animation, zero letter badges).
  - Never saves keystrokes to disk and never sends input data over the network.
- **16 Coat Presets + Custom Studio**:
  - 16 coats (`Black`, `White Paws`, `Tuxedo`, `Siamese`, `Flame Point`, `Silver Shaded`, `Calico`, `Tortoiseshell`, `Ginger Tabby`, `Ginger & White`, `Cream`, `White`, `Russian Blue`, `Ragdoll`, `Bengal`, `Strawberry Milk`) + custom RGB pickers for fur, accent, eyes, paws, keyboard, and mouse.
  - **3 Ear Styles** (`Острые`, `Вислоухие`, `Купированное ушко`) and optional white sticker outline.
  - **Headphones & Holiday Pack (10 items)**: Studio, Retro Walkman, Gaming RGB with boom mic, Santa Hat (4 wear styles), Red & Plaid Scarves, Bell Collar, Reindeer Antlers, Tail Bell & Bow, Keyboard Fairy Lights, Falling Snow, and Starlight Sparkles.
- **Habits & Streamer Controls**:
  - Cursor eye tracking, idle zoning out, napping (`Zzz`), pink yarn ball play, head-pat purring (`♥`), kneading, dragging/lifting with dangling paws, dance mode.
  - **Click-Through Lock** (`⌥⌘P`), **Always On Top** over full-screen games, **Mini Size** (`45%`–`180%`), Opacity slider, and **OBS Green-Screen Mode**.

---

## Build & Test from Source

```sh
# Run unit tests (11 suites covering preferences, 3D camera, coats, key mapper, state engine, secure input guard) and JS checks
./scripts/test.sh

# Build universal binary (dist/DeskPaw.app + dist/DeskPaw-1.1.0.zip)
sh scripts/build.sh 1.1.0
```

## License

[MIT](LICENSE) © [Oleg Gaponov (@LookForExcuses)](https://github.com/LookForExcuses)
