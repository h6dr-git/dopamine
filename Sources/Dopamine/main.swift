import AppKit

// 이미 다른 도파민이 떠 있으면 아무것도 건드리지 않고 조용히 끝낸다 — 메뉴바 알약은 늘 하나(SingleInstance.swift).
guard SingleInstance.acquire() else { exit(0) }

// Menu-bar-only agent: no Dock icon, no main window (programmatic LSUIElement).
let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let controller = AppController()
app.delegate = controller
app.run()
