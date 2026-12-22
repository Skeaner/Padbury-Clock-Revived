//
//  ClockView.swift
//  Padbury Clock Revived
//
//  Created by Hans Schülein on 2.2.2021.
//

import Cocoa
import QuartzCore
import ScreenSaver

final class ClockView: ScreenSaverView {
    lazy var sheetController: ConfigureSheetController = ConfigureSheetController()
    var preferences: Preferences = Preferences()

    static var shared: ClockView? = nil
    private static var isExitingProcess = false

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        // Poll lightly so idle redraws happen right on exact wall-clock second boundaries (still 1 draw/sec)
        animationTimeInterval = 0.05
        lastWaveDate = Date()
        if isPreview { ClockView.shared = self }
        registerLifecycleObservers()
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        animationTimeInterval = 0.05
        lastWaveDate = Date()
        registerLifecycleObservers()
    }

    deinit {
        waveTimer?.invalidate()
        waveTimer = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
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

        // Workaround for macOS 14+ legacyScreenSaver zombie process bug:
        // only full-screen instances exit cleanly on screensaver stop so the next launch gets a fresh host process.
        if !isPreview {
            let distributedCenter = DistributedNotificationCenter.default()
            distributedCenter.addObserver(
                self,
                selector: #selector(handleScreenSaverWillStop(_:)),
                name: NSNotification.Name("com.apple.screensaver.willstop"),
                object: nil
            )
            distributedCenter.addObserver(
                self,
                selector: #selector(handleScreenSaverWillStop(_:)),
                name: NSNotification.Name("com.apple.screensaver.didstop"),
                object: nil
            )
        }
    }

    @objc private func handleDisplaySleep(_ notification: Notification) {
        stopWave(redraw: false)
    }

    @objc private func handleDisplayWake(_ notification: Notification) {
        stopWave(redraw: false)
        lastWaveDate = Date()
        invalidateLayout()
        needsDisplay = true
    }

    @objc private func handleScreenSaverWillStop(_ notification: Notification) {
        guard !isPreview else { return }
        DispatchQueue.main.async { [weak self] in
            self?.stopWave(redraw: false)
            guard !ClockView.isExitingProcess else { return }
            ClockView.isExitingProcess = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                exit(0)
            }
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
    var waveColor: NSColor = .white
    var waveBaseAlpha: CGFloat = 0.085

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

    // Anti-burn-in wave state
    private var lastWaveDate: Date = Date()
    private var waveStartTime: CFTimeInterval? = nil
    private var waveStartWallDate: Date? = nil
    private var waveTimer: Timer? = nil
    private let waveDuration: TimeInterval = 6.0

    // Per-second render cache to align ticks cleanly and avoid redundant formatting during wave animation
    private var lastRenderedSecond: Int = -1
    private var cachedTimeSecond: Int = -1
    private var cachedPlainTime: String = ""
    private var cachedHour: String = ""
    private var cachedMinute: String = ""
    private var cachedSecond: String = ""
    private var cachedAmPm: String? = nil
    private var cachedTopDate: String = ""

    private var primaryScreen: NSScreen? {
        NSScreen.screens.first
    }

    private var shouldDrawClock: Bool {
        if isPreview { return true }
        guard preferences.mainScreenOnly else { return true }
        guard let windowScreen = window?.screen else { return false }
        guard let primaryScreen else { return true }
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
            waveColor = foregroundColor
            waveBaseAlpha = 0.070
        } else if preferences.appearance == .dark || (preferences.appearance == .system && systemIsDarkMode) {
            backgroundColor = .black
            foregroundColor = .white
            cardBackgroundColor = NSColor(white: 0.11, alpha: 1)
            cardBorderColor = NSColor(white: 1.0, alpha: 0.06)
            cardDividerColor = .black
            waveColor = NSColor(white: 1.0, alpha: 1)
            waveBaseAlpha = 0.085
        } else { // light theme
            backgroundColor = .white
            foregroundColor = .black
            cardBackgroundColor = NSColor(white: 0.92, alpha: 1)
            cardBorderColor = NSColor(white: 0.0, alpha: 0.06)
            cardDividerColor = .white
            waveColor = NSColor(white: 0.18, alpha: 1)
            waveBaseAlpha = 0.065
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

        // Top date attributes (yyyy-MM-dd EE, no background)
        let dateFontSize = max(10, min(48, bounds.height * 0.042))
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
    }

    override func stopAnimation() {
        stopWave(redraw: false)
        super.stopAnimation()
    }

    override func animateOneFrame() {
        // When the wave is active, its 30 FPS timer drives redraws directly;
        // also guard against a suspended/stalled timer across sleep so the clock can never freeze.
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
                }
            }
        }
    }

    func triggerWavePreview() {
        guard shouldDrawClock, preferences.enableBurnInWave else { return }
        startWave()
    }

    private func startWave() {
        waveTimer?.invalidate()
        waveTimer = nil
        let now = Date()
        waveStartTime = CACurrentMediaTime()
        waveStartWallDate = now
        lastWaveDate = now

        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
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

    private func stopWave(redraw: Bool = true) {
        waveTimer?.invalidate()
        waveTimer = nil
        waveStartTime = nil
        waveStartWallDate = nil
        lastRenderedSecond = -1
        if redraw {
            needsDisplay = true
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
        if !shouldDrawClock { return }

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
            let progress = min(1.0, max(0.0, (CACurrentMediaTime() - startTime) / waveDuration))
            drawBurnInWave(progress: progress)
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

        let topSafeInset = (window?.screen?.safeAreaInsets.top ?? 0) + max(12, bounds.height * 0.03)
        let spacing = max(12, bounds.height * 0.045)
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

    private func drawBurnInWave(progress: Double) {
        let t = CGFloat(progress)
        // Expressive ease-in-out sweep
        let eased = t * t * (3 - 2 * t)

        // Gentle breathing fade-in and fade-out at start and end of sweep
        let edgeFade: CGFloat
        if t < 0.16 {
            let f = t / 0.16
            edgeFade = f * f * (3 - 2 * f)
        } else if t > 0.84 {
            let f = (1 - t) / 0.16
            edgeFade = f * f * (3 - 2 * f)
        } else {
            edgeFade = 1
        }

        struct SilkVeil {
            let widthRatio: CGFloat
            let amplitudeRatio: CGFloat
            let frequency: CGFloat
            let harmonicFrequency: CGFloat
            let phaseSpeed: CGFloat
            let phaseOffset: CGFloat
            let leadOffset: CGFloat
            let tiltRatio: CGFloat
            let alphaScale: CGFloat
            let slices: Int
        }

        // Three counter-flowing soft silk veils for fluid aurora-like motion at delicate opacity
        let veils: [SilkVeil] = [
            SilkVeil(
                widthRatio: 0.34,
                amplitudeRatio: 0.065,
                frequency: 1.5,
                harmonicFrequency: 2.9,
                phaseSpeed: -3.2 * .pi,
                phaseOffset: 0.9,
                leadOffset: -0.08,
                tiltRatio: 0.07,
                alphaScale: 0.34,
                slices: 6
            ),
            SilkVeil(
                widthRatio: 0.22,
                amplitudeRatio: 0.085,
                frequency: 1.7,
                harmonicFrequency: 3.4,
                phaseSpeed: 4.4 * .pi,
                phaseOffset: 0.15,
                leadOffset: 0.00,
                tiltRatio: 0.10,
                alphaScale: 0.72,
                slices: 10
            ),
            SilkVeil(
                widthRatio: 0.14,
                amplitudeRatio: 0.055,
                frequency: 2.2,
                harmonicFrequency: 4.1,
                phaseSpeed: 5.6 * .pi,
                phaseOffset: 2.4,
                leadOffset: 0.07,
                tiltRatio: 0.06,
                alphaScale: 0.42,
                slices: 6
            ),
        ]

        let steps = 28
        let height = bounds.height
        let width = bounds.width
        let swayFactor = sin(t * .pi)

        for veil in veils {
            let veilProgress = max(0, min(1, eased + veil.leadOffset * swayFactor))
            let maxWidth = max(42, width * veil.widthRatio)
            let amplitude = max(10, width * veil.amplitudeRatio)
            let tilt = width * veil.tiltRatio * swayFactor
            let margin = maxWidth + amplitude + abs(tilt)
            let centerX = -margin + (width + margin * 2) * veilProgress
            let phase = veil.phaseOffset + t * veil.phaseSpeed

            // Precompute compound multi-harmonic undulating centerline and organic width breathing
            var centerlineX = [CGFloat](repeating: 0, count: steps + 1)
            var widthScale = [CGFloat](repeating: 1, count: steps + 1)
            for step in 0...steps {
                let yNorm = CGFloat(step) / CGFloat(steps)
                let primaryWave = sin(yNorm * veil.frequency * .pi + phase)
                let secondaryWave = sin(yNorm * veil.harmonicFrequency * .pi - phase * 0.72 + veil.phaseOffset)
                let diagonalLean = tilt * (yNorm - 0.5)
                centerlineX[step] = centerX + diagonalLean + amplitude * (primaryWave * 0.70 + secondaryWave * 0.30)

                let breath = 0.5 + 0.5 * sin(yNorm * 2.1 * .pi - phase * 0.65 + veil.phaseOffset)
                widthScale[step] = 0.74 + 0.42 * breath
            }

            let peakOpacity = waveBaseAlpha * veil.alphaScale * edgeFade
            let sliceCount = max(2, veil.slices)

            // Layer concentric contour-aligned strips so edges feather smoothly to zero
            for sliceIndex in 0..<sliceCount {
                let frac = CGFloat(sliceIndex) / CGFloat(sliceCount - 1)
                let baseTrailing = maxWidth * 0.68 * pow(1.0 - frac * 0.86, 1.45)
                let baseLeading = maxWidth * 0.32 * pow(1.0 - frac * 0.92, 1.75)

                let path = NSBezierPath()
                for step in 0...steps {
                    let y = (CGFloat(step) / CGFloat(steps)) * height
                    let pt = NSPoint(x: centerlineX[step] - baseTrailing * widthScale[step], y: y)
                    if step == 0 {
                        path.move(to: pt)
                    } else {
                        path.line(to: pt)
                    }
                }
                for step in stride(from: steps, through: 0, by: -1) {
                    let y = (CGFloat(step) / CGFloat(steps)) * height
                    path.line(to: NSPoint(x: centerlineX[step] + baseLeading * widthScale[step], y: y))
                }
                path.close()

                let sliceAlpha = (peakOpacity / CGFloat(sliceCount)) * (0.45 + 1.1 * frac)
                waveColor.withAlphaComponent(sliceAlpha).setFill()
                path.fill()
            }
        }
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
        if window != nil {
            invalidateLayout()
            needsDisplay = true
        } else {
            stopWave(redraw: false)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        invalidateLayout()
        super.viewDidChangeEffectiveAppearance()
    }
}
