import AppKit

struct DopamineSnapshot {
    var isOn: Bool
    var onSince: Date?
    var offDeadline: Date?
    var autoOnAtLogin: Bool
    var now: Date
}

// MARK: - 컴팩트 팝오버 (순수 AppKit — 서드파티·SwiftUI 매크로 의존성 0)
final class PopoverViewController: NSViewController {
    var onSetPower: ((Bool) -> Void)?
    var onSetTimerMinutes: ((Int) -> Void)?
    var onToggleAutoOn: ((Bool) -> Void)?
    var onQuit: (() -> Void)?

    private var snapshot = DopamineSnapshot(isOn: false, onSince: nil, offDeadline: nil, autoOnAtLogin: false, now: Date())

    private let iconBadge = GradientBadgeView()
    private let iconImageView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "도파민")
    private let subtitleLabel = NSTextField(labelWithString: "꺼짐 · 평소대로 잠듦")
    private let powerSwitch = NSSwitch()

    private let timerCard = CardView(cornerRadius: 12)
    private let dialView = RotaryTimerDialView()
    private let resetTimerButton = CircleIconButton(symbolName: "infinity", tooltip: "타이머 해제 (끌 때까지 유지)")

    private let autoCard = CardView(cornerRadius: 10)
    private let autoIconBadge = CardView(cornerRadius: 6.5)
    private let autoIconView = NSImageView()
    private let autoTitleLabel = NSTextField(labelWithString: "로그인 시 자동 켜기")
    private let autoSubtitleLabel = NSTextField(labelWithString: "허브용 맥 · 재시동 시 유지")
    private let autoSwitch = NSSwitch()

    private let hintLabel = NSTextField(labelWithString: "가방에 넣기 전 끄기")
    private let quitButton = PillButton(title: "종료")

    override func loadView() {
        let root = AppearanceAwareView()
        root.translatesAutoresizingMaskIntoConstraints = false
        root.onAppearanceChange = { [weak self] in self?.refreshColors() }
        self.view = root

        buildLayout(in: root)
        applySnapshot()
    }

    func update(_ newSnapshot: DopamineSnapshot) {
        snapshot = newSnapshot
        if isViewLoaded {
            applySnapshot()
        }
    }

    private func buildLayout(in root: NSView) {
        // 1. 상단 헤더: 아이콘 배지 + 제목/상태 + 메인 스위치
        iconBadge.translatesAutoresizingMaskIntoConstraints = false
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        iconImageView.imageScaling = .scaleProportionallyDown
        iconBadge.addSubview(iconImageView)

        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .labelColor
        subtitleLabel.font = .systemFont(ofSize: 10.5, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail

        let titleStack = NSStackView(views: [titleLabel, subtitleLabel])
        titleStack.orientation = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 1

        powerSwitch.controlSize = .small
        powerSwitch.target = self
        powerSwitch.action = #selector(powerSwitchChanged)

        let header = NSStackView(views: [iconBadge, titleStack, makeSpacer(), powerSwitch])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 10
        header.translatesAutoresizingMaskIntoConstraints = false

        // 2. 중앙 로터리 타이머 카드
        timerCard.translatesAutoresizingMaskIntoConstraints = false
        dialView.translatesAutoresizingMaskIntoConstraints = false
        dialView.onCommit = { [weak self] minutes in
            self?.onSetTimerMinutes?(minutes)
        }
        resetTimerButton.translatesAutoresizingMaskIntoConstraints = false
        resetTimerButton.target = self
        resetTimerButton.action = #selector(resetTimerClicked)

        timerCard.addSubview(dialView)
        timerCard.addSubview(resetTimerButton)

        // 3. 로그인 시 자동 켜기 설정 카드
        autoCard.translatesAutoresizingMaskIntoConstraints = false
        autoIconBadge.translatesAutoresizingMaskIntoConstraints = false
        autoIconView.translatesAutoresizingMaskIntoConstraints = false
        if let powerSym = NSImage(systemSymbolName: "power", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold)) {
            autoIconView.image = powerSym
        }
        autoIconBadge.addSubview(autoIconView)

        autoTitleLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
        autoTitleLabel.textColor = .labelColor
        autoSubtitleLabel.font = .systemFont(ofSize: 9.5, weight: .regular)
        autoSubtitleLabel.textColor = .secondaryLabelColor

        let autoTextStack = NSStackView(views: [autoTitleLabel, autoSubtitleLabel])
        autoTextStack.orientation = .vertical
        autoTextStack.alignment = .leading
        autoTextStack.spacing = 1

        autoSwitch.controlSize = .mini
        autoSwitch.target = self
        autoSwitch.action = #selector(autoSwitchChanged)

        let autoRow = NSStackView(views: [autoIconBadge, autoTextStack, makeSpacer(), autoSwitch])
        autoRow.orientation = .horizontal
        autoRow.alignment = .centerY
        autoRow.spacing = 9
        autoRow.translatesAutoresizingMaskIntoConstraints = false
        autoCard.addSubview(autoRow)

        // 4. 하단 푸터
        hintLabel.font = .systemFont(ofSize: 10, weight: .regular)
        hintLabel.textColor = .tertiaryLabelColor

        quitButton.target = self
        quitButton.action = #selector(quitClicked)

        let footer = NSStackView(views: [hintLabel, makeSpacer(), quitButton])
        footer.orientation = .horizontal
        footer.alignment = .centerY
        footer.translatesAutoresizingMaskIntoConstraints = false

        let mainStack = NSStackView(views: [header, timerCard, autoCard, footer])
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 11
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(mainStack)

        NSLayoutConstraint.activate([
            root.widthAnchor.constraint(equalToConstant: 244),

            mainStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),
            mainStack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14),
            mainStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 14),
            mainStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -14),

            header.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            timerCard.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            autoCard.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            footer.widthAnchor.constraint(equalTo: mainStack.widthAnchor),

            iconBadge.widthAnchor.constraint(equalToConstant: 28),
            iconBadge.heightAnchor.constraint(equalToConstant: 28),
            iconImageView.centerXAnchor.constraint(equalTo: iconBadge.centerXAnchor),
            iconImageView.centerYAnchor.constraint(equalTo: iconBadge.centerYAnchor),

            dialView.centerXAnchor.constraint(equalTo: timerCard.centerXAnchor),
            dialView.topAnchor.constraint(equalTo: timerCard.topAnchor, constant: 12),
            dialView.bottomAnchor.constraint(equalTo: timerCard.bottomAnchor, constant: -12),
            dialView.widthAnchor.constraint(equalToConstant: 136),
            dialView.heightAnchor.constraint(equalToConstant: 136),

            resetTimerButton.topAnchor.constraint(equalTo: timerCard.topAnchor, constant: 8),
            resetTimerButton.trailingAnchor.constraint(equalTo: timerCard.trailingAnchor, constant: -8),
            resetTimerButton.widthAnchor.constraint(equalToConstant: 22),
            resetTimerButton.heightAnchor.constraint(equalToConstant: 22),

            autoIconBadge.widthAnchor.constraint(equalToConstant: 24),
            autoIconBadge.heightAnchor.constraint(equalToConstant: 24),
            autoIconView.centerXAnchor.constraint(equalTo: autoIconBadge.centerXAnchor),
            autoIconView.centerYAnchor.constraint(equalTo: autoIconBadge.centerYAnchor),

            autoRow.topAnchor.constraint(equalTo: autoCard.topAnchor, constant: 8),
            autoRow.bottomAnchor.constraint(equalTo: autoCard.bottomAnchor, constant: -8),
            autoRow.leadingAnchor.constraint(equalTo: autoCard.leadingAnchor, constant: 10),
            autoRow.trailingAnchor.constraint(equalTo: autoCard.trailingAnchor, constant: -10),
        ])
    }

    private func makeSpacer() -> NSView {
        let v = NSView()
        v.setContentHuggingPriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return v
    }

    private func applySnapshot() {
        let isOn = snapshot.isOn
        powerSwitch.state = isOn ? .on : .off
        autoSwitch.state = snapshot.autoOnAtLogin ? .on : .off

        if isOn, let since = snapshot.onSince {
            subtitleLabel.stringValue = "켜짐 · \(Self.hhmm(since))부터"
        } else if isOn {
            subtitleLabel.stringValue = "켜짐 · 안 잠듦"
        } else {
            subtitleLabel.stringValue = "꺼짐 · 평소대로 잠듦"
        }

        let symbolName = isOn ? "pill.fill" : "pill"
        if let sym = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13.5, weight: .semibold)) {
            iconImageView.image = sym
        }

        let activeMinutes: Int
        if isOn, let deadline = snapshot.offDeadline {
            activeMinutes = max(1, Int(ceil(deadline.timeIntervalSince(snapshot.now) / 60)))
        } else {
            activeMinutes = 0
        }
        dialView.configure(committedMinutes: activeMinutes, isOn: isOn, now: snapshot.now)
        resetTimerButton.isHidden = !(isOn && snapshot.offDeadline != nil)

        refreshColors()
    }

    private func refreshColors() {
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            iconBadge.isActive = snapshot.isOn
            iconImageView.contentTintColor = snapshot.isOn ? .white : .secondaryLabelColor

            autoIconBadge.customFill = snapshot.autoOnAtLogin
                ? NSColor.controlAccentColor.withAlphaComponent(0.18)
                : NSColor.labelColor.withAlphaComponent(0.07)
            autoIconBadge.showsBorder = false
            autoIconView.contentTintColor = snapshot.autoOnAtLogin ? .controlAccentColor : .secondaryLabelColor

            timerCard.needsDisplay = true
            autoCard.needsDisplay = true
            autoIconBadge.needsDisplay = true
            resetTimerButton.needsDisplay = true
            quitButton.needsDisplay = true
            dialView.needsDisplay = true
        }
    }

    @objc private func powerSwitchChanged() {
        onSetPower?(powerSwitch.state == .on)
    }

    @objc private func autoSwitchChanged() {
        onToggleAutoOn?(autoSwitch.state == .on)
    }

    @objc private func resetTimerClicked() {
        onSetTimerMinutes?(0)
    }

    @objc private func quitClicked() {
        onQuit?()
    }

    static func hhmm(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "a h:mm"
        return f.string(from: date)
    }
}

// MARK: - 뱅글뱅글 돌리는 멀티-턴 로터리 타이머 다이얼
// 1바퀴 = 60분(시계처럼 12개 5분 눈금), 계속 돌리면 최대 12시간까지 감기고,
// 0으로 되돌리면 ∞(끌 때까지). 눈금을 넘을 때마다 트랙패드 햅틱 피드백을 준다.
final class RotaryTimerDialView: NSView {
    var onCommit: ((Int) -> Void)?

    private static let maxMinutes: Double = 720   // 최대 12시간
    private static let stepMinutes: Int = 5       // 5분 단위 스냅
    private static let ringWidth: CGFloat = 11

    private var committedMinutes: Int = 0
    private var isOn: Bool = false
    private var now: Date = Date()

    private var isDragging = false
    private var rawMinutes: Double = 0
    private var lastAngle: Double = 0
    private var lastSnapped: Int = 0
    private var scrollCommitTimer: Timer?
    private var isScrolling = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    func configure(committedMinutes: Int, isOn: Bool, now: Date) {
        self.committedMinutes = committedMinutes
        self.isOn = isOn
        self.now = now
        if !isDragging && !isScrolling {
            needsDisplay = true
        }
    }

    private var activeRawMinutes: Double {
        (isDragging || isScrolling) ? rawMinutes : Double(committedMinutes)
    }

    private var displayedMinutes: Int {
        (isDragging || isScrolling) ? Self.snap(rawMinutes) : committedMinutes
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) / 2 - Self.ringWidth / 2 - 4

        let m = activeRawMinutes
        let fraction: Double
        if m <= 0 {
            fraction = 0
        } else {
            let rem = m.truncatingRemainder(dividingBy: 60)
            fraction = rem == 0 ? 1.0 : rem / 60.0
        }
        let completedTurns = m > 60 ? Int(ceil(m / 60.0)) - 1 : 0

        // 1. 바탕 트랙 링
        ctx.saveGState()
        ctx.setStrokeColor(NSColor.labelColor.withAlphaComponent(0.09).cgColor)
        ctx.setLineWidth(Self.ringWidth)
        ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()

        // 2. 12개 시계 눈금 (5분 간격, 12/3/6/9시는 살짝 강조)
        let tickOuter = radius - Self.ringWidth / 2 - 3.5
        for i in 0..<12 {
            let major = (i % 3 == 0)
            let a = CGFloat(i) * (.pi / 6) - .pi / 2
            let len: CGFloat = major ? 5.5 : 3.5
            let p1 = CGPoint(x: center.x + cos(a) * tickOuter, y: center.y + sin(a) * tickOuter)
            let p2 = CGPoint(x: center.x + cos(a) * (tickOuter - len), y: center.y + sin(a) * (tickOuter - len))
            ctx.saveGState()
            ctx.setStrokeColor(NSColor.labelColor.withAlphaComponent(major ? 0.28 : 0.14).cgColor)
            ctx.setLineWidth(major ? 1.8 : 1.1)
            ctx.setLineCap(.round)
            ctx.move(to: p1)
            ctx.addLine(to: p2)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 3. 멀티-턴(1시간 이상)일 때 이전 바퀴 바닥 링
        if completedTurns >= 1 {
            ctx.saveGState()
            ctx.setStrokeColor(NSColor(calibratedRed: 0.45, green: 0.20, blue: 0.92, alpha: 0.38).cgColor)
            ctx.setLineWidth(Self.ringWidth)
            ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 4. 진행 호 (도파민 앱 아이콘의 바이올렛 → 마젠타 → 골드 그라데이션)
        let startRGB: (CGFloat, CGFloat, CGFloat) = completedTurns >= 1
            ? (0.94, 0.12, 0.54)
            : (0.42, 0.22, 0.94)
        let endRGB: (CGFloat, CGFloat, CGFloat) = completedTurns >= 1
            ? (1.00, 0.68, 0.08)
            : (0.96, 0.16, 0.56)

        if fraction > 0 {
            let totalAngle = CGFloat(fraction) * .pi * 2
            let segments = max(8, Int(ceil(fraction * 72)))
            let stepAngle = totalAngle / CGFloat(segments)

            ctx.saveGState()
            ctx.setLineWidth(Self.ringWidth)
            for i in 0..<segments {
                let t = CGFloat(i) / CGFloat(max(1, segments - 1))
                let r = startRGB.0 + (endRGB.0 - startRGB.0) * t
                let g = startRGB.1 + (endRGB.1 - startRGB.1) * t
                let b = startRGB.2 + (endRGB.2 - startRGB.2) * t
                let a0 = -CGFloat.pi / 2 + CGFloat(i) * stepAngle
                let a1 = a0 + stepAngle + 0.015 // 미세 오버랩으로 이음새 제거

                ctx.setStrokeColor(NSColor(calibratedRed: r, green: g, blue: b, alpha: 1).cgColor)
                ctx.setLineCap((i == 0 || i == segments - 1) ? .round : .butt)
                ctx.addArc(center: center, radius: radius, startAngle: a0, endAngle: min(-CGFloat.pi / 2 + totalAngle, a1), clockwise: false)
                ctx.strokePath()
            }
            ctx.restoreGState()
        }

        // 5. 드래그 손잡이(노브)
        let knobAngle = CGFloat(fraction) * .pi * 2 - .pi / 2
        let knobCenter = CGPoint(x: center.x + cos(knobAngle) * radius, y: center.y + sin(knobAngle) * radius)
        let knobDiameter: CGFloat = isDragging ? 17 : 15
        let knobRect = CGRect(
            x: knobCenter.x - knobDiameter / 2,
            y: knobCenter.y - knobDiameter / 2,
            width: knobDiameter,
            height: knobDiameter
        )

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 1), blur: 3.5, color: NSColor.black.withAlphaComponent(0.32).cgColor)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: knobRect)
        ctx.restoreGState()

        let dotDiameter: CGFloat = 5.5
        let dotRect = CGRect(
            x: knobCenter.x - dotDiameter / 2,
            y: knobCenter.y - dotDiameter / 2,
            width: dotDiameter,
            height: dotDiameter
        )
        let dotColor = displayedMinutes > 0
            ? NSColor(calibratedRed: endRGB.0, green: endRGB.1, blue: endRGB.2, alpha: 1)
            : NSColor(calibratedWhite: 0.62, alpha: 1)
        ctx.saveGState()
        ctx.setFillColor(dotColor.cgColor)
        ctx.fillEllipse(in: dotRect)
        ctx.restoreGState()

        // 6. 중앙 시간 표시
        let shown = displayedMinutes
        let titleText: String
        if shown == 0 {
            titleText = "∞"
        } else if shown < 60 {
            titleText = "\(shown)m"
        } else {
            titleText = String(format: "%d:%02d", shown / 60, shown % 60)
        }

        let subtitleText: String
        if shown > 0 {
            let end = now.addingTimeInterval(TimeInterval(shown * 60))
            subtitleText = "\(PopoverViewController.hhmm(end))까지"
        } else {
            subtitleText = isOn ? "끌 때까지" : "돌려서 타이머"
        }

        let baseFont = NSFont.monospacedDigitSystemFont(ofSize: shown == 0 ? 25 : 22, weight: .bold)
        let titleFont: NSFont
        if let rounded = baseFont.fontDescriptor.withDesign(.rounded), let f = NSFont(descriptor: rounded, size: baseFont.pointSize) {
            titleFont = f
        } else {
            titleFont = baseFont
        }
        let titleColor: NSColor = (shown > 0 || isOn) ? .labelColor : .secondaryLabelColor
        let titleAttr = NSAttributedString(string: titleText, attributes: [
            .font: titleFont,
            .foregroundColor: titleColor,
        ])
        let subAttr = NSAttributedString(string: subtitleText, attributes: [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .medium),
            .foregroundColor: NSColor.secondaryLabelColor,
        ])

        let tSize = titleAttr.size()
        let sSize = subAttr.size()
        let gap: CGFloat = 1
        let totalH = tSize.height + gap + sSize.height
        let startY = center.y - totalH / 2

        titleAttr.draw(at: NSPoint(x: center.x - tSize.width / 2, y: startY))
        subAttr.draw(at: NSPoint(x: center.x - sSize.width / 2, y: startY + tSize.height + gap))
    }

    // MARK: - 마우스 드래그 (뱅글뱅글 회전)

    override func mouseDown(with event: NSEvent) {
        scrollCommitTimer?.invalidate()
        scrollCommitTimer = nil
        isScrolling = false

        let p = convert(event.locationInWindow, from: nil)
        guard let angle = angleForPoint(p) else { return }

        isDragging = true
        lastAngle = angle

        if committedMinutes == 0 {
            let distFromTop = min(angle, 2 * .pi - angle)
            rawMinutes = distFromTop <= 0.6 ? 0 : (angle / (2 * .pi)) * 60.0
        } else {
            let currentAngle = (Double(committedMinutes).truncatingRemainder(dividingBy: 60) / 60.0) * 2 * .pi
            var diff = angle - currentAngle
            if diff > .pi { diff -= 2 * .pi }
            if diff < -.pi { diff += 2 * .pi }
            if abs(diff) <= .pi / 4 {
                rawMinutes = Double(committedMinutes)
            } else {
                rawMinutes = max(0, min(Self.maxMinutes, Double(committedMinutes) + (diff / (2 * .pi)) * 60.0))
            }
        }
        lastSnapped = Self.snap(rawMinutes)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        let p = convert(event.locationInWindow, from: nil)
        guard let angle = angleForPoint(p) else { return }

        var delta = angle - lastAngle
        if delta > .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        lastAngle = angle

        rawMinutes = max(0, min(Self.maxMinutes, rawMinutes + (delta / (2 * .pi)) * 60.0))
        let snapped = Self.snap(rawMinutes)
        if snapped != lastSnapped {
            lastSnapped = snapped
            let pattern: NSHapticFeedbackManager.FeedbackPattern = (snapped == 0 || snapped % 60 == 0)
                ? .levelChange
                : .alignment
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        let finalMinutes = Self.snap(rawMinutes)
        isDragging = false
        needsDisplay = true
        onCommit?(finalMinutes)
    }

    // 트랙패드·마우스 휠로도 미세하게 돌릴 수 있게 지원
    override func scrollWheel(with event: NSEvent) {
        guard !isDragging else { return }
        let dy = event.scrollingDeltaY
        guard abs(dy) > 0.1 else { return }

        if !isScrolling {
            isScrolling = true
            rawMinutes = Double(committedMinutes)
            lastSnapped = committedMinutes
        }
        let scale: Double = event.hasPreciseScrollingDeltas ? 0.35 : 5.0
        rawMinutes = max(0, min(Self.maxMinutes, rawMinutes + Double(dy) * scale))
        let snapped = Self.snap(rawMinutes)
        if snapped != lastSnapped {
            lastSnapped = snapped
            let pattern: NSHapticFeedbackManager.FeedbackPattern = (snapped == 0 || snapped % 60 == 0)
                ? .levelChange
                : .alignment
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        }
        needsDisplay = true

        scrollCommitTimer?.invalidate()
        scrollCommitTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            guard let self, self.isScrolling else { return }
            let finalMinutes = Self.snap(self.rawMinutes)
            self.isScrolling = false
            self.needsDisplay = true
            self.onCommit?(finalMinutes)
        }
    }

    private func angleForPoint(_ p: CGPoint) -> Double? {
        let dx = Double(p.x - bounds.midX)
        let dy = Double(p.y - bounds.midY)
        guard hypot(dx, dy) >= 14 else { return nil }
        var angle = atan2(dx, -dy) // 12시 = 0, 시계 방향 증가
        if angle < 0 { angle += 2 * .pi }
        return angle
    }

    private static func snap(_ raw: Double) -> Int {
        guard raw >= 2.5 else { return 0 }
        let rounded = Int((raw / Double(stepMinutes)).rounded()) * stepMinutes
        return min(Int(maxMinutes), max(stepMinutes, rounded))
    }
}

// MARK: - 작은 UI 보조 뷰

private final class AppearanceAwareView: NSView {
    var onAppearanceChange: (() -> Void)?
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onAppearanceChange?()
    }
}

private final class CardView: NSView {
    let cornerRadius: CGFloat
    var customFill: NSColor?
    var showsBorder = true

    init(cornerRadius: CGFloat) {
        self.cornerRadius = cornerRadius
        super.init(frame: .zero)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
        (customFill ?? NSColor.labelColor.withAlphaComponent(0.045)).setFill()
        path.fill()
        if showsBorder {
            NSColor.labelColor.withAlphaComponent(0.08).setStroke()
            path.lineWidth = 0.75
            path.stroke()
        }
    }
}

private final class GradientBadgeView: NSView {
    var isActive = false { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
        if isActive {
            let grad = NSGradient(
                starting: NSColor(calibratedRed: 0.36, green: 0.16, blue: 0.88, alpha: 1),
                ending: NSColor(calibratedRed: 0.92, green: 0.14, blue: 0.56, alpha: 1)
            )
            grad?.draw(in: path, angle: -45)
        } else {
            NSColor.labelColor.withAlphaComponent(0.08).setFill()
            path.fill()
        }
    }
}

private final class CircleIconButton: NSButton {
    private var hovered = false

    init(symbolName: String, tooltip: String) {
        super.init(frame: .zero)
        isBordered = false
        title = ""
        toolTip = tooltip
        image = NSImage(systemSymbolName: symbolName, accessibilityDescription: tooltip)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
        contentTintColor = .secondaryLabelColor
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(ovalIn: bounds)
        NSColor.labelColor.withAlphaComponent(hovered ? 0.14 : 0.07).setFill()
        path.fill()
        super.draw(dirtyRect)
    }
}

private final class PillButton: NSButton {
    private var hovered = false

    init(title: String) {
        super.init(frame: .zero)
        isBordered = false
        self.title = title
        font = .systemFont(ofSize: 11, weight: .medium)
        contentTintColor = .secondaryLabelColor
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize {
        let s = super.intrinsicContentSize
        return NSSize(width: s.width + 16, height: max(20, s.height + 4))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        NSColor.labelColor.withAlphaComponent(hovered ? 0.13 : 0.06).setFill()
        path.fill()
        let attr = NSAttributedString(string: title, attributes: [
            .font: font ?? NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: hovered ? NSColor.labelColor : NSColor.secondaryLabelColor,
        ])
        let size = attr.size()
        attr.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}
