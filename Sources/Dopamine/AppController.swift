import AppKit

final class AppController: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let awake = Awake()
    private var lidOn = false                 // our intent: we set disablesleep=1
    private var onSince: Date?
    private var offDeadline: Date?
    private var offTimer: Timer?
    private var tickTimer: Timer?
    private var syncTimer: Timer?
    private var signalSources: [DispatchSourceSignal] = []

    // 허브용 옵션: 로그인(=앱 시작)할 때 자동으로 켜기. 맥마다 따로 저장된다
    // (UserDefaults, 도메인 com.akf0526.dopamine) — 늘 켜 둘 허브 맥에서만 체크.
    private static let autoOnKey = "autoOnAtLogin"
    private var autoOnAtLogin: Bool {
        get { UserDefaults.standard.bool(forKey: Self.autoOnKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.autoOnKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        // Self-heal: a crash/hard kill can leave disablesleep=1 behind. Dopamine
        // owns that flag on this Mac and always starts OFF — unless 자동 켜기 is
        // checked, in which case a leftover 1 is the wanted state and is adopted.
        // Launch-time only — pmset run manually mid-session is never touched.
        if LidMode.isOn {
            if autoOnAtLogin {
                lidOn = true
            } else {
                LidMode.set(false)
                if LidMode.isOn {             // couldn't clear (sudoers 없음) — show the truth
                    lidOn = true
                    awake.turnOn()
                }
            }
        }

        awake.onUnexpectedExit = { [weak self] in self?.syncWithSystemState() }

        let wsnc = NSWorkspace.shared.notificationCenter
        wsnc.addObserver(self, selector: #selector(handleWillPowerOff), name: NSWorkspace.willPowerOffNotification, object: nil)
        wsnc.addObserver(self, selector: #selector(handleDidWake), name: NSWorkspace.didWakeNotification, object: nil)

        // Scriptable controls + clean SIGTERM. Cocoa doesn't run
        // applicationWillTerminate on a bare SIGTERM (launchctl bootout,
        // logout), and disablesleep would linger until the next launch.
        installSignal(SIGUSR1) { [weak self] in self?.toggle() }          // pkill -USR1 -x Dopamine
        installSignal(SIGUSR2) { [weak self] in self?.turnOn(for: 3600) } // pkill -USR2 -x Dopamine
        installSignal(SIGTERM) { [weak self] in
            self?.turnOff(interactive: false)
            NSApp.terminate(nil)
        }

        // 허브용 자동 켜기: 로그인 직후라 암호 창은 띄우지 않는다(sudoers 무인 경로만).
        // 실패하면(규칙 없음) 평소처럼 꺼진 채로 시작.
        if autoOnAtLogin {
            turnOn(for: nil, interactive: false)
        }

        updateSyncTimer()
        render()
    }

    func applicationWillTerminate(_ notification: Notification) {
        turnOff(interactive: false)
    }

    @objc private func handleWillPowerOff() {
        turnOff(interactive: false)
    }

    @objc private func handleDidWake() {
        syncWithSystemState()
    }

    private func installSignal(_ sig: Int32, handler: @escaping () -> Void) {
        signal(sig, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
        src.setEventHandler(handler: handler)
        src.resume()
        signalSources.append(src)
    }

    // MARK: - 상태 전환

    private var isOn: Bool { lidOn || awake.isOn }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            toggle()
        }
    }

    @objc private func toggle() {
        syncWithSystemState()
        if isOn { turnOff(interactive: true) } else { turnOn(for: nil) }
    }

    @objc private func turnOnInfinite() { turnOn(for: nil) }

    @objc private func turnOnTimed(_ sender: NSMenuItem) { turnOn(for: TimeInterval(sender.tag)) }

    @objc private func turnOffFromMenu() { turnOff(interactive: true) }

    @objc private func quit() { NSApp.terminate(nil) }    // willTerminate가 원복

    // 체크하면 지금 바로 켜고, 이후 로그인(재시동 포함)할 때마다 자동으로 켠다.
    // 체크 해제는 다음 로그인부터 적용 — 지금 켜진 상태는 그대로 둔다(끄기는 클릭).
    @objc private func toggleAutoOn() {
        autoOnAtLogin.toggle()
        if autoOnAtLogin && !isOn {
            turnOn(for: nil)
        }
        render()
    }

    // All-or-nothing: if disablesleep can't be set (password cancelled), stay
    // fully OFF — a filled pill must always mean "lid-close safe".
    private func turnOn(for seconds: TimeInterval?, interactive: Bool = true) {
        guard LidMode.set(true, interactive: interactive) else { render(); return }
        lidOn = true
        if onSince == nil { onSince = Date() }
        awake.turnOn()
        schedule(seconds)
        updateSyncTimer()
        render()
    }

    // disablesleep 원복에 실패하면(sudoers 없음 + 암호 취소 등) awake와 타이머도
    // 건드리지 않아 UI와 실제 상태가 엇갈리지 않게 한다.
    private func turnOff(interactive: Bool) {
        if lidOn {
            guard LidMode.set(false, interactive: interactive) else { render(); return }
            lidOn = false
        }
        awake.turnOff()
        onSince = nil
        schedule(nil)
        updateSyncTimer()
        render()
    }

    // 외부에서 `pmset disablesleep 0`으로 바뀌었거나 `caffeinate`가 죽었을 때
    // 메모리 상태를 실제 시스템 상태에 맞춘다('채워진 알약 = 뚜껑 닫아도 안전' 유지).
    private func syncWithSystemState() {
        let actualLid = LidMode.isOn
        if lidOn != actualLid {
            lidOn = actualLid
            if !actualLid {
                awake.turnOff()
                onSince = nil
                schedule(nil)
            } else if !awake.isOn {
                awake.turnOn()
            }
            updateSyncTimer()
            render()
        } else if lidOn && !awake.isOn {
            awake.turnOn()
            render()
        }
    }

    private func schedule(_ seconds: TimeInterval?) {
        offTimer?.invalidate(); offTimer = nil
        tickTimer?.invalidate(); tickTimer = nil
        offDeadline = nil
        guard let seconds else { return }
        offDeadline = Date().addingTimeInterval(seconds)
        let off = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.turnOff(interactive: false)  // unattended: silent path only
        }
        off.tolerance = 5
        offTimer = off
        let tick = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.render()                     // 메뉴바·툴팁의 남은 시간 갱신
        }
        tick.tolerance = 5
        tickTimer = tick
    }

    private func updateSyncTimer() {
        if lidOn {
            guard syncTimer == nil else { return }
            let timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                self?.syncWithSystemState()
            }
            timer.tolerance = 15
            syncTimer = timer
        } else {
            syncTimer?.invalidate()
            syncTimer = nil
        }
    }

    // MARK: - 표시

    private func render() {
        let badge: String? = (isOn && offDeadline != nil) ? Self.compactRemaining(to: offDeadline!) : nil
        statusItem.length = badge == nil ? NSStatusItem.squareLength : NSStatusItem.variableLength
        statusItem.button?.image = Self.icon(on: isOn, badge: badge)

        var tip = isOn ? "도파민 켜짐 — 뚜껑 닫아도 안 잠듦" : "도파민 꺼짐 — 평소대로 잠듦"
        if isOn, let d = offDeadline { tip += " · \(Self.hhmm(d))까지" }
        if autoOnAtLogin { tip += " · 로그인하면 자동 켜기" }
        tip += isOn ? " (클릭: 끄기)" : " (클릭: 켜기)"
        statusItem.button?.toolTip = tip
    }

    private static func icon(on: Bool, badge: String? = nil) -> NSImage {
        let desc = on ? "도파민 켜짐" : "도파민 꺼짐"
        var symbol: NSImage?
        for name in on ? ["pill.fill", "bolt.fill"] : ["pill", "bolt"] {
            if let img = NSImage(systemSymbolName: name, accessibilityDescription: desc) {
                symbol = img.withSymbolConfiguration(.init(pointSize: 15, weight: .medium)) ?? img
                break
            }
        }

        if let sized = symbol {
            // SF Symbol(pill/pill.fill 등)의 NSSymbolImageRep은 실제 글리프 높이보다 좁은
            // 타이포그래피 alignmentRect(높이 ~10.5pt)를 보고해 NSStatusBarButton이 위아래를
            // 잘라 그린다. drawingHandler로 감싸면 alignmentRect가 전체 크기와 일치해 잘리지 않는다.
            if let badge {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
                    .foregroundColor: NSColor.black,
                ]
                let label = NSAttributedString(string: badge, attributes: attrs)
                let textSize = label.size()
                let gap: CGFloat = 2
                let height = max(sized.size.height, ceil(textSize.height))
                let width = ceil(sized.size.width + gap + textSize.width)
                let wrapped = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
                    sized.draw(in: NSRect(x: 0, y: (height - sized.size.height) / 2,
                                          width: sized.size.width, height: sized.size.height))
                    label.draw(at: NSPoint(x: sized.size.width + gap, y: (height - textSize.height) / 2))
                    return true
                }
                wrapped.isTemplate = true
                wrapped.accessibilityDescription = "\(desc) \(badge)"
                return wrapped
            }

            let wrapped = NSImage(size: sized.size, flipped: false) { rect in
                sized.draw(in: rect)
                return true
            }
            wrapped.isTemplate = true
            wrapped.accessibilityDescription = desc
            return wrapped
        }

        // No SF Symbol available: draw a letter so the item is still visible.
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let s = NSAttributedString(string: "D", attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: on ? .heavy : .regular),
                .foregroundColor: NSColor.black,
            ])
            let size = s.size()
            s.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
            return true
        }
        img.isTemplate = true
        return img
    }

    private func showMenu() {
        syncWithSystemState()

        let menu = NSMenu()
        menu.autoenablesItems = false

        add(disabled: statusLine(), to: menu)
        if isOn, let d = offDeadline {
            add(disabled: "⏱ \(remainingText(to: d)) 남음 — \(Self.hhmm(d))에 자동 꺼짐", to: menu)
        }
        menu.addItem(.separator())

        if isOn {
            addItem("끄기", #selector(turnOffFromMenu), to: menu)
        } else {
            addItem("켜기 (끌 때까지)", #selector(turnOnInfinite), to: menu)
        }
        addItem("1시간만 켜기", #selector(turnOnTimed(_:)), to: menu).tag = 3600
        addItem("3시간만 켜기", #selector(turnOnTimed(_:)), to: menu).tag = 10800

        menu.addItem(.separator())
        let autoItem = addItem("로그인하면 자동 켜기 (허브용)", #selector(toggleAutoOn), to: menu)
        autoItem.state = autoOnAtLogin ? .on : .off

        menu.addItem(.separator())
        add(disabled: "⚠️ 충전기 없어도 동작 — 켠 채 가방에 넣지만 말 것 (발열)", to: menu)
        menu.addItem(.separator())
        addItem("도파민 종료", #selector(quit), to: menu, key: "q")

        // Transient menu: attach only while it tracks, so plain clicks keep toggling.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func statusLine() -> String {
        guard isOn else { return "꺼짐 — 평소대로 잠듦" }
        if let t = onSince { return "켜짐 — \(Self.hhmm(t))부터 뚜껑 닫아도 안 잠듦" }
        return "켜짐 — 뚜껑 닫아도 안 잠듦"
    }

    private func remainingText(to d: Date) -> String {
        let m = max(0, Int(ceil(d.timeIntervalSinceNow / 60)))
        if m >= 60 {
            return m % 60 == 0 ? "\(m / 60)시간" : "\(m / 60)시간 \(m % 60)분"
        }
        return "\(m)분"
    }

    private static func compactRemaining(to d: Date) -> String {
        let m = max(1, Int(ceil(d.timeIntervalSinceNow / 60)))
        return m >= 60 ? String(format: "%d:%02d", m / 60, m % 60) : "\(m)m"
    }

    private static func hhmm(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "a h:mm"
        return f.string(from: d)
    }

    @discardableResult
    private func addItem(_ title: String, _ action: Selector, to menu: NSMenu, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    private func add(disabled title: String, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }
}
