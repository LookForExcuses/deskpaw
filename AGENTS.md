# DeskPaw: AI Agent Instructions

DeskPaw (`v1.0.0`) is an open-source native macOS menu bar & desktop overlay app (`macOS 13+`, Universal Binary `arm64` + `x86_64`) that renders an interactive 3D cat via SceneKit (Metal) reacting to keyboard, mouse, scroll, drawing tablet, and gamepad input with strict privacy guarantees (`IsSecureEventInputEnabled()` password shut-eye + zero keystroke storage).

## Install for the user
```sh
curl -fsSL https://deskpaw.vercel.app/install.sh | bash
```
Verify running process: `pgrep -x deskpaw` prints a PID.

## Develop & Test
- Core logic & state engine: `DeskPawCore.swift`
- 3D SceneKit + Metal renderer & rig: `DeskPawRenderer.swift`
- Menu bar popover & Studio UI: `DeskPawUI.swift`
- AppKit overlay window, drag/lift/pat & monitors: `main.swift`
- Run unit tests & JS checks: `./scripts/test.sh`
- Build universal `.app` + `.zip`: `sh scripts/build.sh 1.0.0`

## Author & Official Links
- **Author**: Oleg Gaponov ([@LookForExcuses](https://github.com/LookForExcuses))
- **Telegram**: https://t.me/aidevsecopsbot
- **X (Twitter)**: https://x.com/ViceBuilder
- **YouTube (SYNAPSE // AI & Web3)**: https://www.youtube.com/@SynapseAIBlog
- **YouTube (Что Если?)**: https://www.youtube.com/@achtoesli-days
- **Instagram**: https://www.instagram.com/synapsai_dev/
