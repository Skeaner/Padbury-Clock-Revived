//
//  ClockView.swift
//  Padbury Clock Revived
//
//  Created by Hans Schülein on 2.2.2021.
//

import Cocoa
import OSLog
import QuartzCore
import ScreenSaver

final class ClockView: ScreenSaverView {
    private static let logger = Logger(subsystem: "com.hans.Padbury-Clock-Revived", category: "ClockView")

    lazy var sheetController: ConfigureSheetController = ConfigureSheetController()
    var preferences: Preferences = Preferences()

    static var shared: ClockView? = nil

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        // Standard 1 Hz heartbeat; exact second alignment is handled by a single-shot timer (1 wakeup/sec)
        animationTimeInterval = 1.0
        lastWaveDate = Date()
        if isPreview { ClockView.shared = self }
        registerLifecycleObservers()
        Self.logger.notice("init isPreview=\(isPreview, privacy: .public) size=\(Int(frame.width))x\(Int(frame.height))")
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        animationTimeInterval = 1.0
        lastWaveDate = Date()
        registerLifecycleObservers()
    }

    deinit {
        secondTimer?.invalidate()
        secondTimer = nil
        waveTimer?.invalidate()
        waveTimer = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    private func registerLifecycleObservers() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleDisplaySleep(_:)),
            name: NSWorkspace.screensDidSleepNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleDisplaySleep(_:)),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleDisplayWake(_:)),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleDisplayWake(_:)),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    @objc private func handleDisplaySleep(_ notification: Notification) {
        Self.logger.notice("displaySleep notification=\(notification.name.rawValue, privacy: .public)")
        stopSecondTimer()
        stopWave(redraw: false, resumeClock: false)
    }

    @objc private func handleDisplayWake(_ notification: Notification) {
        Self.logger.notice("displayWake notification=\(notification.name.rawValue, privacy: .public) hasWindow=\(self.window != nil) isAnimating=\(self.isAnimating)")
        stopWave(redraw: false, resumeClock: false)
        lastWaveDate = Date()
        hasLoggedFirstDraw = false
        invalidateLayout()
        if window != nil {
            if !isAnimating {
                startAnimation()
            } else {
                scheduleNextSecondTick()
            }
            needsDisplay = true
        }
    }

    // MARK: - Configuration

    var hasSetup = false

    // Plain-text clock metrics
    var fontSize: CGFloat = 0
    var vOffset: CGFloat = 0
    var lineHeight: CGFloat = 0
    var clockCapHeight: CGFloat = 0

    // Fliqlo-style card metrics
    var cardRects: [NSRect] = []
    var cardCornerRadius: CGFloat = 0
    var cardDividerThickness: CGFloat = 2
    var cardDigitLineHeight: CGFloat = 0
    var cardDigitVOffset: CGFloat = 0
    var cardDigitAttributes: [NSAttributedString.Key: Any] = [:]
    var cardSeparatorLineHeight: CGFloat = 0
    var cardSeparatorVOffset: CGFloat = 0
    var cardSeparatorAttributes: [NSAttributedString.Key: Any] = [:]
    var amPmLineHeight: CGFloat = 0
    var amPmAttributes: [NSAttributedString.Key: Any] = [:]

    // Theme colors
    var backgroundColor: NSColor = .black
    var foregroundColor: NSColor = .white
    var cardBackgroundColor: NSColor = NSColor(white: 0.11, alpha: 1)
    var cardBorderColor: NSColor = NSColor(white: 1.0, alpha: 0.06)
    var cardDividerColor: NSColor = .black
    private var waveRenderStyle: WaveRenderStyle = .dark
    private lazy var waveRenderer: WaveFieldRenderer = WaveFieldRenderer()

    // Formatters
    var dateFormatter: DateFormatter = DateFormatter()
    var hourFormatter: DateFormatter = DateFormatter()
    var minuteFormatter: DateFormatter = DateFormatter()
    var secondFormatter: DateFormatter = DateFormatter()
    var amPmFormatter: DateFormatter = DateFormatter()
    var topDateFormatter: DateFormatter = DateFormatter()

    // Text attributes
    var attributes: [NSAttributedString.Key: Any] = [:]
    var topDateAttributes: [NSAttributedString.Key: Any] = [:]
    var topDateLineHeight: CGFloat = 0
    var footerAttributes: [NSAttributedString.Key: Any] = [:]

    var lastUsedNightTimeMode: Bool = false
    var systemWasDarkMode: Bool = false

    // Anti-burn-in wave & second-alignment timer state
    private var lastWaveDate: Date = Date()
    private var waveStartTime: CFTimeInterval? = nil
    private var waveStartWallDate: Date? = nil
    private var waveTimer: Timer? = nil
    private var secondTimer: Timer? = nil
    private let waveDuration: TimeInterval = 6.0
    private var hasLoggedFirstDraw: Bool = false

    // Per-second render cache to align ticks cleanly and avoid redundant formatting during wave animation
    private var lastRenderedSecond: Int = -1
    private var cachedTimeSecond: Int = -1
    private var cachedPlainTime: String = ""
    private var cachedHour: String = ""
    private var cachedMinute: String = ""
    private var cachedSecond: String = ""
    private var cachedAmPm: String? = nil
    private var cachedTopDate: String = ""

    private var shouldDrawClock: Bool {
        if isPreview { return true }
        guard preferences.mainScreenOnly else { return true }
        let screens = NSScreen.screens
        if screens.count <= 1 { return true }
        guard let windowScreen = window?.screen else { return true }
        guard let primaryScreen = screens.first else { return true }
        return windowScreen == primaryScreen
    }

    private func invalidateLayout() {
        hasSetup = false
        cachedTimeSecond = -1
        lastRenderedSecond = -1
    }

    func setup(force: Bool = false) {
        guard bounds.width > 0, bounds.height > 0 else {
            hasSetup = false
            return
        }

        // Get the current hour to determine conditions for night mode
        let currentHour = Calendar.current.component(.hour, from: Date())
        let useNightTimeMode = preferences.nightTimeMode && (currentHour >= (10 + 12) || currentHour < 6)
        let nightTimeModeChanged = lastUsedNightTimeMode != useNightTimeMode
        lastUsedNightTimeMode = useNightTimeMode

        // Compute dark mode
        let systemIsDarkMode = effectiveAppearance.bestMatch(from: [.darkAqua, .vibrantDark]) == .darkAqua
        let darkModeChanged = systemIsDarkMode != systemWasDarkMode
        systemWasDarkMode = systemIsDarkMode

        // Stop any active wave immediately if the user turned off the wave setting
        if !preferences.enableBurnInWave && waveStartTime != nil {
            stopWave()
        }

        // Don't run the setup for every frame, only for the first time or when explicitly asked to
        // or when the night time mode conditions or dark mode changed
        if hasSetup && !(force || nightTimeModeChanged || darkModeChanged) { return }
        hasSetup = true
        cachedTimeSecond = -1
        lastRenderedSecond = -1

        // Set the background, foreground, card, and wave colors
        if useNightTimeMode {
            backgroundColor = .black
            // Red night time mode color, picked from the original
            foregroundColor = NSColor(red: 255 / 255, green: 59 / 255, blue: 48 / 255, alpha: 1)
            cardBackgroundColor = NSColor(red: 24 / 255, green: 12 / 255, blue: 12 / 255, alpha: 1)
            cardBorderColor = foregroundColor.withAlphaComponent(0.10)
            cardDividerColor = .black
            waveRenderStyle = .nightRed
        } else if preferences.appearance == .dark || (preferences.appearance == .system && systemIsDarkMode) {
            backgroundColor = .black
            foregroundColor = .white
            cardBackgroundColor = NSColor(white: 0.11, alpha: 1)
            cardBorderColor = NSColor(white: 1.0, alpha: 0.06)
            cardDividerColor = .black
            waveRenderStyle = .dark
        } else { // light theme
            backgroundColor = .white
            foregroundColor = .black
            cardBackgroundColor = NSColor(white: 0.92, alpha: 1)
            cardBorderColor = NSColor(white: 0.0, alpha: 0.06)
            cardDividerColor = .white
            waveRenderStyle = .light
        }

        // Configure time formatters
        let posixLocale = Locale(identifier: "en_US_POSIX")
        let separator = preferences.showTimeSeparators ? ":" : " "
        let hourFormat = preferences.useAmPm ? "h" : "HH"
        let minuteFormat = "\(separator)mm"
        let secondFormat = preferences.showSeconds ? "\(separator)ss" : ""
        let suffixFormat = preferences.useAmPm ? " a" : ""

        dateFormatter.locale = posixLocale
        dateFormatter.dateFormat = "\(hourFormat)\(minuteFormat)\(secondFormat)\(suffixFormat)"
        dateFormatter.amSymbol = "AM"
        dateFormatter.pmSymbol = "PM"

        hourFormatter.locale = posixLocale
        hourFormatter.dateFormat = hourFormat

        minuteFormatter.locale = posixLocale
        minuteFormatter.dateFormat = "mm"

        secondFormatter.locale = posixLocale
        secondFormatter.dateFormat = "ss"

        amPmFormatter.locale = posixLocale
        amPmFormatter.dateFormat = "a"
        amPmFormatter.amSymbol = "AM"
        amPmFormatter.pmSymbol = "PM"

        let preferredLanguage = Locale.preferredLanguages.first
            ?? (UserDefaults.standard.array(forKey: "AppleLanguages") as? [String])?.first
            ?? Locale.autoupdatingCurrent.identifier
        topDateFormatter.locale = Locale(identifier: preferredLanguage)
        topDateFormatter.dateFormat = "yyyy-MM-dd EE"

        // Plain-text clock metrics (used when card background is disabled)
        var sizingString = "<11"
        sizingString += preferences.showTimeSeparators ? ":" : " "
        sizingString += "59"
        if preferences.showSeconds {
            sizingString += preferences.showTimeSeparators ? ":" : " "
            sizingString += "59"
            sizingString += preferences.useAmPm ? " AM" : ""
        } else {
            sizingString += preferences.useAmPm ? " AM" : "X"
        }
        sizingString += ">"

        let samplePlainWidth = NSString(string: sizingString).size(withAttributes: [.font: preferences.nsFont(ofSize: 100)]).width
        fontSize = samplePlainWidth > 0 ? (100 * bounds.width / samplePlainWidth) : 48

        let font = preferences.nsFont(ofSize: fontSize)
        lineHeight = font.ascender - font.descender - font.leading
        vOffset = (font.descender + font.leading) - 0.5 * font.capHeight
        clockCapHeight = font.capHeight

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        attributes = [
            .font: font,
            .foregroundColor: foregroundColor,
            .paragraphStyle: paragraphStyle,
        ]

        // Fliqlo-style card metrics
        setupCardMetrics()

        // Top date attributes (yyyy-MM-dd EE, no background; 1.5x larger than original 0.042 / 48pt)
        let dateFontSize = bounds.height < 250
            ? max(11, bounds.height * 0.085)
            : max(15, min(72, bounds.height * 0.063))
        let dateFont = preferences.nsFont(ofSize: dateFontSize)
        topDateLineHeight = ceil(dateFont.ascender - dateFont.descender + abs(dateFont.leading)) + 4
        let dateParagraphStyle = NSMutableParagraphStyle()
        dateParagraphStyle.alignment = .center
        topDateAttributes = [
            .font: dateFont,
            .foregroundColor: foregroundColor.withAlphaComponent(0.85),
            .paragraphStyle: dateParagraphStyle,
        ]

        // Footer attributes
        let footerParagraphStyle = NSMutableParagraphStyle()
        footerParagraphStyle.alignment = .center
        footerParagraphStyle.lineBreakMode = .byTruncatingTail
        let footerFontSize = bounds.height < 300
            ? max(9, bounds.height * 0.045)
            : max(18, min(32, fontSize * 0.08))
        let footerFont = preferences.nsFont(ofSize: footerFontSize)
        footerAttributes = [
            .font: footerFont,
            .foregroundColor: foregroundColor.withAlphaComponent(0.85),
            .paragraphStyle: footerParagraphStyle,
        ]
    }

    private func setupCardMetrics() {
        let cardCount = preferences.showSeconds ? 3 : 2
        let gapRatio: CGFloat = preferences.showTimeSeparators ? 0.18 : 0.08
        let usableWidth = bounds.width * 0.84
        let maxCardWidth = usableWidth / (CGFloat(cardCount) + CGFloat(cardCount - 1) * gapRatio)
        let maxCardHeight = bounds.height * (preferences.showDate ? 0.52 : 0.62)
        let cardSize = max(16, min(maxCardWidth, maxCardHeight))
        let cardGap = cardSize * gapRatio

        let totalRowWidth = CGFloat(cardCount) * cardSize + CGFloat(cardCount - 1) * cardGap
        let startX = (bounds.width - totalRowWidth) / 2
        let cardY = (bounds.height - cardSize) / 2

        cardRects = (0..<cardCount).map { index in
            NSRect(
                x: startX + CGFloat(index) * (cardSize + cardGap),
                y: cardY,
                width: cardSize,
                height: cardSize
            )
        }

        cardCornerRadius = cardSize * 0.09
        cardDividerThickness = max(1.5, cardSize * 0.012)

        // Size the digits to fit comfortably inside each square card
        let sampleFont = preferences.nsFont(ofSize: 100)
        let sampleWidth = NSString(string: "88").size(withAttributes: [.font: sampleFont]).width
        let widthBasedSize = sampleWidth > 0 ? (100 * (cardSize * 0.82) / sampleWidth) : (cardSize * 0.5)
        let heightBasedSize = sampleFont.capHeight > 0 ? (100 * (cardSize * 0.64) / sampleFont.capHeight) : (cardSize * 0.5)
        let cardFontSize = max(8, min(widthBasedSize, heightBasedSize))

        let cardFont = preferences.nsFont(ofSize: cardFontSize)
        cardDigitLineHeight = cardFont.ascender - cardFont.descender - cardFont.leading
        cardDigitVOffset = (cardFont.descender + cardFont.leading) - 0.5 * cardFont.capHeight

        let centerParagraph = NSMutableParagraphStyle()
        centerParagraph.alignment = .center
        cardDigitAttributes = [
            .font: cardFont,
            .foregroundColor: foregroundColor,
            .paragraphStyle: centerParagraph,
        ]

        // Separator colon between cards
        let separatorFont = preferences.nsFont(ofSize: max(8, cardFontSize * 0.72))
        cardSeparatorLineHeight = separatorFont.ascender - separatorFont.descender - separatorFont.leading
        cardSeparatorVOffset = (separatorFont.descender + separatorFont.leading) - 0.5 * separatorFont.capHeight
        cardSeparatorAttributes = [
            .font: separatorFont,
            .foregroundColor: foregroundColor.withAlphaComponent(0.8),
            .paragraphStyle: centerParagraph,
        ]

        // AM/PM badge in bottom-left corner of the hour card (Fliqlo style)
        let amPmFontSize = max(7, cardSize * 0.07)
        let amPmFont = preferences.nsFont(ofSize: amPmFontSize)
        amPmLineHeight = ceil(amPmFont.ascender - amPmFont.descender + abs(amPmFont.leading)) + 2
        let leftParagraph = NSMutableParagraphStyle()
        leftParagraph.alignment = .left
        amPmAttributes = [
            .font: amPmFont,
            .foregroundColor: foregroundColor.withAlphaComponent(0.75),
            .paragraphStyle: leftParagraph,
        ]
    }

    // MARK: - Animation & Anti-Burn-In Wave Lifecycle

    override func startAnimation() {
        super.startAnimation()
        lastWaveDate = Date()
        lastRenderedSecond = -1
        hasLoggedFirstDraw = false
        Self.logger.notice("startAnimation isPreview=\(self.isPreview, privacy: .public) size=\(Int(self.bounds.width))x\(Int(self.bounds.height)) hasWindow=\(self.window != nil)")
        needsDisplay = true
        scheduleNextSecondTick()
    }

    override func stopAnimation() {
        Self.logger.notice("stopAnimation isPreview=\(self.isPreview, privacy: .public)")
        stopSecondTimer()
        stopWave(redraw: false, resumeClock: false)
        super.stopAnimation()
    }

    private func scheduleNextSecondTick() {
        stopSecondTimer()
        guard isAnimating, waveStartTime == nil, window != nil else { return }

        let nowTime = Date().timeIntervalSince1970
        let nextBoundary = floor(nowTime) + 1.005
        let delay = max(0.02, nextBoundary - nowTime)

        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            self?.handleSecondTick()
        }
        timer.tolerance = 0.005
        RunLoop.main.add(timer, forMode: .common)
        secondTimer = timer
    }

    private func stopSecondTimer() {
        secondTimer?.invalidate()
        secondTimer = nil
    }

    private func handleSecondTick() {
        stopSecondTimer()
        guard waveStartTime == nil else { return }

        let now = Date()
        let currentSecond = Int(floor(now.timeIntervalSince1970))
        if currentSecond != lastRenderedSecond {
            lastRenderedSecond = currentSecond
            needsDisplay = true

            // Trigger wave right on a clean second boundary so seconds never jump mid-second
            if shouldDrawClock && preferences.enableBurnInWave {
                let elapsed = now.timeIntervalSince(lastWaveDate)
                if elapsed >= preferences.burnInWaveInterval.seconds {
                    startWave()
                    return
                }
            }
        }

        scheduleNextSecondTick()
    }

    override func animateOneFrame() {
        // Guard against a suspended/stalled wave timer across sleep so the clock can never freeze
        if let startTime = waveStartTime {
            let mediaElapsed = CACurrentMediaTime() - startTime
            let wallElapsed = waveStartWallDate.map { Date().timeIntervalSince($0) } ?? mediaElapsed
            if mediaElapsed >= waveDuration || wallElapsed >= waveDuration + 2.0 {
                lastWaveDate = Date()
                stopWave()
            } else {
                return
            }
        }

        // 1 Hz ScreenSaverView heartbeat fallback in case secondTimer was paused or not yet scheduled
        let currentSecond = Int(floor(Date().timeIntervalSince1970))
        if secondTimer == nil || currentSecond != lastRenderedSecond {
            handleSecondTick()
        }
    }

    func triggerWavePreview() {
        guard shouldDrawClock, preferences.enableBurnInWave else { return }
        startWave()
    }

    private func startWave() {
        stopSecondTimer()
        waveTimer?.invalidate()
        waveTimer = nil
        let now = Date()
        waveStartTime = CACurrentMediaTime()
        waveStartWallDate = now
        lastWaveDate = now

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard let startTime = self.waveStartTime else {
                self.stopWave()
                return
            }
            let elapsed = CACurrentMediaTime() - startTime
            if elapsed >= self.waveDuration {
                self.lastWaveDate = Date()
                self.stopWave()
            } else {
                self.needsDisplay = true
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        waveTimer = timer
        needsDisplay = true
    }

    private func stopWave(redraw: Bool = true, resumeClock: Bool = true) {
        waveTimer?.invalidate()
        waveTimer = nil
        waveStartTime = nil
        waveStartWallDate = nil
        lastRenderedSecond = -1
        if redraw {
            needsDisplay = true
        }
        if resumeClock && isAnimating && window != nil {
            scheduleNextSecondTick()
        }
    }

    private func updateCachedStringsIfNeeded(for date: Date, second: Int) {
        guard second != cachedTimeSecond else { return }
        cachedTimeSecond = second
        cachedPlainTime = dateFormatter.string(from: date)
        cachedHour = hourFormatter.string(from: date)
        cachedMinute = minuteFormatter.string(from: date)
        cachedSecond = secondFormatter.string(from: date)
        cachedAmPm = preferences.useAmPm ? amPmFormatter.string(from: date) : nil
        cachedTopDate = topDateFormatter.string(from: date)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let now = Date()
        let currentSecond = Int(floor(now.timeIntervalSince1970))

        // Only run setup check once per second (or before initial setup) to avoid redundant work at 30 FPS
        if !hasSetup || currentSecond != cachedTimeSecond {
            setup()
        }

        // Paint full background
        backgroundColor.setFill()
        bounds.fill()

        // If configured for main screen only and this isn't the main screen, stop here
        if !shouldDrawClock {
            if !hasLoggedFirstDraw {
                hasLoggedFirstDraw = true
                Self.logger.notice("draw skipped (shouldDrawClock=false) screens=\(NSScreen.screens.count)")
            }
            return
        }

        if !hasLoggedFirstDraw {
            hasLoggedFirstDraw = true
            Self.logger.notice("firstDraw size=\(Int(self.bounds.width))x\(Int(self.bounds.height)) cardMode=\(self.preferences.showCardBackground)")
        }

        updateCachedStringsIfNeeded(for: now, second: currentSecond)
        lastRenderedSecond = currentSecond

        // Draw clock (Fliqlo cards or original minimalist text)
        if preferences.showCardBackground {
            drawCardClock()
        } else {
            drawPlainClock()
        }

        // Draw top date & weekday (no background)
        if preferences.showDate {
            drawTopDate()
        }

        // Draw optional footer message
        drawFooter()

        // Draw anti-burn-in sweeping wave overlay if active
        if let startTime = waveStartTime {
            let elapsed = max(0.0, CACurrentMediaTime() - startTime)
            drawBurnInWave(elapsed: elapsed)
        }
    }

    private func drawPlainClock() {
        let targetRect = NSRect(x: 0, y: bounds.height / 2 + vOffset, width: bounds.width, height: lineHeight)
        let time = NSString(string: cachedPlainTime)
        time.draw(in: targetRect, withAttributes: attributes)
    }

    private func drawCardClock() {
        var components: [String] = [cachedHour, cachedMinute]
        if preferences.showSeconds {
            components.append(cachedSecond)
        }

        let amPmText = cachedAmPm

        for (index, rect) in cardRects.enumerated() where index < components.count {
            // Rounded card background
            let cardPath = NSBezierPath(roundedRect: rect, xRadius: cardCornerRadius, yRadius: cardCornerRadius)
            cardBackgroundColor.setFill()
            cardPath.fill()

            cardBorderColor.setStroke()
            cardPath.lineWidth = max(0.5, rect.width * 0.003)
            cardPath.stroke()

            // Digit centered optically inside the card
            let digitRect = NSRect(
                x: rect.minX,
                y: rect.midY + cardDigitVOffset,
                width: rect.width,
                height: cardDigitLineHeight
            )
            NSString(string: components[index]).draw(in: digitRect, withAttributes: cardDigitAttributes)

            // AM/PM indicator in bottom-left of the hour card
            if index == 0, let amPmText {
                let amPmRect = NSRect(
                    x: rect.minX + rect.width * 0.085,
                    y: rect.minY + rect.height * 0.055,
                    width: rect.width * 0.45,
                    height: amPmLineHeight
                )
                NSString(string: amPmText).draw(in: amPmRect, withAttributes: amPmAttributes)
            }

            // Classic Fliqlo horizontal flip-clock hinge split line across card center
            let dividerRect = NSRect(
                x: rect.minX,
                y: rect.midY - cardDividerThickness / 2,
                width: rect.width,
                height: cardDividerThickness
            )
            cardDividerColor.setFill()
            dividerRect.fill()

            // Subtle highlight directly below the hinge line
            let highlightRect = NSRect(
                x: rect.minX,
                y: dividerRect.minY - max(0.5, cardDividerThickness * 0.25),
                width: rect.width,
                height: max(0.5, cardDividerThickness * 0.25)
            )
            cardBorderColor.withAlphaComponent(0.5).setFill()
            highlightRect.fill()
        }

        // Optional colon separators centered between cards
        if preferences.showTimeSeparators && cardRects.count > 1 {
            for index in 0..<(cardRects.count - 1) {
                let leftCard = cardRects[index]
                let rightCard = cardRects[index + 1]
                let gapWidth = rightCard.minX - leftCard.maxX
                let sepRect = NSRect(
                    x: leftCard.maxX,
                    y: leftCard.midY + cardSeparatorVOffset,
                    width: gapWidth,
                    height: cardSeparatorLineHeight
                )
                NSString(string: ":").draw(in: sepRect, withAttributes: cardSeparatorAttributes)
            }
        }
    }

    private func drawTopDate() {
        let clockTopEdgeY: CGFloat
        if preferences.showCardBackground, let firstCard = cardRects.first {
            clockTopEdgeY = firstCard.maxY
        } else {
            clockTopEdgeY = bounds.height / 2 + 0.5 * clockCapHeight
        }

        let topSafeInset = (window?.screen?.safeAreaInsets.top ?? 0) + (bounds.height < 250 ? 4 : max(12, bounds.height * 0.03))
        let spacing = bounds.height < 250 ? max(4, bounds.height * 0.035) : max(12, bounds.height * 0.04)
        let maxAllowedY = bounds.height - topSafeInset - topDateLineHeight
        let dateY = min(clockTopEdgeY + spacing, maxAllowedY)

        let horizontalMargin = min(24, bounds.width * 0.04)
        let dateRect = NSRect(
            x: horizontalMargin,
            y: dateY,
            width: max(0, bounds.width - horizontalMargin * 2),
            height: topDateLineHeight
        )
        let dateString = NSString(string: cachedTopDate)
        dateString.draw(in: dateRect, withAttributes: topDateAttributes)
    }

    private func drawFooter() {
        let footerMessage = preferences.footerMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !footerMessage.isEmpty else { return }

        let bottomInset = (window?.screen?.safeAreaInsets.bottom ?? 0) + (bounds.height < 300 ? 8 : 24)
        let horizontalMargin = min(24, bounds.width * 0.04)
        let footerRect = NSRect(
            x: horizontalMargin,
            y: bottomInset,
            width: max(0, bounds.width - horizontalMargin * 2),
            height: bounds.height < 300 ? 20 : 40
        )
        NSString(string: footerMessage).draw(in: footerRect, withAttributes: footerAttributes)
    }

    private func drawBurnInWave(elapsed: TimeInterval) {
        guard let cgContext = NSGraphicsContext.current?.cgContext else { return }
        waveRenderer.draw(
            in: cgContext,
            rect: bounds,
            elapsedSec: elapsed,
            durationSec: waveDuration,
            style: waveRenderStyle
        )
    }

    // MARK: - Preferences

    override var hasConfigureSheet: Bool {
        return true
    }

    override var configureSheet: NSWindow? {
        sheetController.setup()
        return sheetController.window
    }

    override func setFrameSize(_ newSize: NSSize) {
        if frame.size != newSize {
            invalidateLayout()
        }
        super.setFrameSize(newSize)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        Self.logger.notice("viewDidMoveToWindow hasWindow=\(self.window != nil) size=\(Int(self.bounds.width))x\(Int(self.bounds.height))")
        if window != nil {
            invalidateLayout()
            needsDisplay = true
            if isAnimating && waveStartTime == nil {
                scheduleNextSecondTick()
            }
        } else {
            stopSecondTimer()
            stopWave(redraw: false, resumeClock: false)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        invalidateLayout()
        super.viewDidChangeEffectiveAppearance()
    }
}

// MARK: - Twisted Silk Anti-Burn-In Wave Renderer (Ported from WaveFieldGenerator)

private enum WaveRenderStyle {
    case dark
    case nightRed
    case light
}

private final class WaveFieldRenderer {
    static let texWidth = 320
    static let texHeight = 180

    private static let gaussLUT: [Double] = (0..<256).map { i in
        let z = (Double(i) / 255.0) * 4.0
        return exp(-0.5 * z * z)
    }

    private let bitmapContext: CGContext?

    init() {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        bitmapContext = CGContext(
            data: nil,
            width: Self.texWidth,
            height: Self.texHeight,
            bitsPerComponent: 8,
            bytesPerRow: Self.texWidth * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        )
    }

    @inline(__always)
    private static func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = min(1.0, max(0.0, (x - edge0) / (edge1 - edge0)))
        return t * t * (3.0 - 2.0 * t)
    }

    @inline(__always)
    private static func gauss(_ dist: Double, _ sigma: Double) -> Double {
        let z = dist / sigma
        if z >= 4.0 { return 0.0 }
        let idx = min(255, max(0, Int(z * (255.0 / 4.0))))
        return gaussLUT[idx]
    }

    func draw(in cgContext: CGContext, rect: NSRect, elapsedSec: Double, durationSec: Double, style: WaveRenderStyle) {
        guard rect.width > 0, rect.height > 0, durationSec > 0 else { return }
        let p = max(0.0, elapsedSec / durationSec)
        guard p < 1.0 else { return }
        guard let bitmapContext, let rawData = bitmapContext.data else { return }

        let bytes = rawData.assumingMemoryBound(to: UInt8.self)
        let timeSec = elapsedSec
        let fade = Self.smoothstep(0.0, 0.14, p) * Self.smoothstep(1.0, 0.86, p)
        let pGlide = 0.35 * p + 0.65 * Self.smoothstep(0.0, 1.0, p)
        let cxNorm = -0.22 + 1.44 * pGlide
        let breath = 1.0 + 0.22 * sin(timeSec * 1.35)

        let texW = Self.texWidth
        let texH = Self.texHeight
        let invH = 1.0 / Double(texH - 1)
        let invW = 1.0 / Double(texW - 1)
        let pi = Double.pi

        for yi in 0..<texH {
            let yn = Double(yi) * invH
            let e1 = cxNorm +
                (0.095 * breath) * sin(pi * yn * 1.35 - timeSec * 1.55 + 0.8) +
                0.028 * sin(2.0 * pi * yn * 1.25 + timeSec * 2.15)
            let e2 = cxNorm -
                0.075 * sin(pi * yn * 1.15 + timeSec * 1.15 + 0.3) +
                0.026 * cos(pi * yn * 1.9 - timeSec * 1.85)
            let e3 = cxNorm - 0.045 +
                0.068 * sin(pi * yn * 1.65 - timeSec * 2.05 + 2.1) +
                0.018 * sin(3.0 * pi * yn + timeSec * 2.5)

            let left = min(e1, e2)
            let right = max(e1, e2)
            let span = max(0.012, right - left)
            let pinch = min(1.65, 0.090 / (span + 0.042))
            let shimmer = 0.68 + 0.32 * sin(pi * yn * 1.7 - timeSec * 2.3)
            let vMod = (0.68 + 0.32 * sin(pi * (0.10 + 0.80 * yn))) * shimmer
            let mid = 0.5 * (e1 + e2)
            let rowScale = vMod * fade
            let rowByteOffset = yi * texW * 4
            let e1GeE2 = e1 >= e2
            let invSpan = 1.0 / span

            for xi in 0..<texW {
                let xn = Double(xi) * invW
                var value = 0.0

                if xn > left - 0.018 && xn < right + 0.018 {
                    let inMask = Self.smoothstep(left - 0.018, left + 0.010, xn) *
                        Self.smoothstep(right + 0.018, right - 0.010, xn)
                    if inMask > 0.001 {
                        let rawU = e1GeE2 ? (xn - left) * invSpan : (right - xn) * invSpan
                        let u = min(1.0, max(0.0, rawU))
                        value += inMask * (0.18 + 0.82 * u * u) * 0.115 * pinch
                    }
                }

                let d1 = abs(xn - e1)
                if d1 < 0.09 { value += Self.gauss(d1, 0.015) * 0.115 }

                let d2 = abs(xn - e2)
                if d2 < 0.10 { value += Self.gauss(d2, 0.020) * 0.068 }

                let d3 = abs(xn - e3)
                if d3 < 0.08 { value += Self.gauss(d3, 0.017) * 0.052 }

                let dm = abs(xn - mid)
                if dm < 0.24 { value += Self.gauss(dm, 0.068) * 0.036 }

                value *= rowScale
                if value > 1.0 { value = 1.0 }

                let offset = rowByteOffset + xi * 4
                switch style {
                case .dark:
                    let v = UInt8(min(255, max(0, Int(value * 255.0))))
                    bytes[offset] = v
                    bytes[offset + 1] = v
                    bytes[offset + 2] = v
                    bytes[offset + 3] = v
                case .nightRed:
                    let v = min(255, max(0, Int(value * 255.0)))
                    bytes[offset] = UInt8(v)
                    bytes[offset + 1] = UInt8((v * 59) / 255)
                    bytes[offset + 2] = UInt8((v * 48) / 255)
                    bytes[offset + 3] = UInt8(v)
                case .light:
                    let a = min(255, max(0, Int(value * 220.0)))
                    bytes[offset] = UInt8((a * 38) / 255)
                    bytes[offset + 1] = UInt8((a * 42) / 255)
                    bytes[offset + 2] = UInt8((a * 52) / 255)
                    bytes[offset + 3] = UInt8(a)
                }
            }
        }

        guard let image = bitmapContext.makeImage() else { return }
        cgContext.saveGState()
        cgContext.interpolationQuality = .high
        cgContext.setBlendMode(style == .light ? .normal : .plusLighter)
        cgContext.draw(image, in: rect)
        cgContext.restoreGState()
    }
}
