//
//  ConfigureSheetController.swift
//  Padbury Clock Revived
//
//  Created by Hans Schülein on 2.2.2021.
//

import Cocoa

final class ConfigureSheetController: NSObject, NSTextFieldDelegate {

    var window: NSWindow?

    // UI controls
    private var versionStringLabel: NSTextField!

    private var appearanceSelector: NSPopUpButton!
    private var nightTimeModeCheckbox: NSButton!

    private var twentyfourHoursCheckbox: NSButton!
    private var showSecondsCheckbox: NSButton!
    private var showTimeSeparatorsCheckbox: NSButton!
    private var showCardBackgroundCheckbox: NSButton!
    private var showDateCheckbox: NSButton!

    private var enableBurnInWaveCheckbox: NSButton!
    private var burnInWaveIntervalSelector: NSPopUpButton!
    private var previewWaveButton: NSButton!

    private var fontSelector: NSPopUpButton!
    private var fontWeightSelector: NSPopUpButton!
    private var plainFontsOnlyCheckbox: NSButton!

    private var footerMessageField: NSTextField!
    private var mainScreenCheckbox: NSButton!

    override init() {
        super.init()
        buildWindow()
        setup()
    }

    // MARK: - Programmatic UI Construction

    private func buildWindow() {
        let sheetWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 490, height: 500),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        sheetWindow.title = "Padbury Clock Revived"
        sheetWindow.titlebarAppearsTransparent = true
        sheetWindow.isReleasedWhenClosed = false

        guard let contentView = sheetWindow.contentView else { return }

        // Theme section
        appearanceSelector = makePopUpButton(action: #selector(toggledCheckbox(_:)))
        nightTimeModeCheckbox = makeCheckbox("Night Time Mode", action: #selector(toggledCheckbox(_:)))
        let nightModeNote = makeFootnote("Displays the time in red from 10:00 PM – 6:00 AM")
        let themeStack = makeVerticalStack([appearanceSelector, nightTimeModeCheckbox, nightModeNote], spacing: 6)

        // Format section
        twentyfourHoursCheckbox = makeCheckbox("24h Time", action: #selector(toggledCheckbox(_:)))
        showSecondsCheckbox = makeCheckbox("Show Seconds", action: #selector(toggledCheckbox(_:)))
        showTimeSeparatorsCheckbox = makeCheckbox("Time Separators", action: #selector(toggledCheckbox(_:)))
        showCardBackgroundCheckbox = makeCheckbox("Show Card Background (Fliqlo Style)", action: #selector(toggledCheckbox(_:)))
        showDateCheckbox = makeCheckbox("Show Date (yyyy-MM-dd EE)", action: #selector(toggledCheckbox(_:)))
        let formatStack = makeVerticalStack([
            twentyfourHoursCheckbox,
            showSecondsCheckbox,
            showTimeSeparatorsCheckbox,
            showCardBackgroundCheckbox,
            showDateCheckbox,
        ], spacing: 6)

        // Anti-burn-in wave section
        enableBurnInWaveCheckbox = makeCheckbox("Enable Wave Effect", action: #selector(toggledCheckbox(_:)))
        let intervalLabel = makeLabel("Interval:")
        burnInWaveIntervalSelector = makePopUpButton(action: #selector(toggledCheckbox(_:)))
        previewWaveButton = makePushButton("Preview", action: #selector(previewBurnInWave(_:)))

        let intervalRow = NSStackView(views: [intervalLabel, burnInWaveIntervalSelector, previewWaveButton])
        intervalRow.orientation = .horizontal
        intervalRow.alignment = .centerY
        intervalRow.spacing = 8
        intervalRow.translatesAutoresizingMaskIntoConstraints = false

        let burnInNote = makeFootnote("Periodically sweeps a soft luminous wave across the screen")
        let burnInStack = makeVerticalStack([enableBurnInWaveCheckbox, intervalRow, burnInNote], spacing: 6)

        // Font section
        fontSelector = makePopUpButton(action: #selector(toggledCheckbox(_:)))
        fontWeightSelector = makePopUpButton(action: #selector(toggledCheckbox(_:)))
        plainFontsOnlyCheckbox = makeCheckbox("Only Show Regular Width Roman Fonts", action: #selector(toggledCheckbox(_:)))
        let fontStack = makeVerticalStack([fontSelector, fontWeightSelector, plainFontsOnlyCheckbox], spacing: 8)
        NSLayoutConstraint.activate([
            fontSelector.widthAnchor.constraint(equalTo: fontStack.widthAnchor),
            fontWeightSelector.widthAnchor.constraint(equalTo: fontStack.widthAnchor),
        ])

        // Footer section
        footerMessageField = NSTextField()
        footerMessageField.translatesAutoresizingMaskIntoConstraints = false
        footerMessageField.placeholderString = "Optional footer message"
        footerMessageField.delegate = self
        footerMessageField.isEditable = true
        footerMessageField.isSelectable = true
        footerMessageField.isBordered = true
        footerMessageField.isBezeled = true
        footerMessageField.bezelStyle = .roundedBezel
        footerMessageField.drawsBackground = true
        footerMessageField.usesSingleLineMode = true
        footerMessageField.lineBreakMode = .byTruncatingTail

        // Misc section
        mainScreenCheckbox = makeCheckbox("Show on Main Screen Only", action: #selector(toggledCheckbox(_:)))

        // Main grid layout
        let gridView = NSGridView(views: [
            [makeLabel("Theme:"), themeStack],
            [makeLabel("Format:"), formatStack],
            [makeLabel("Anti-Burn-In:"), burnInStack],
            [makeLabel("Font:"), fontStack],
            [makeLabel("Footer:"), footerMessageField],
            [makeLabel("Misc:"), mainScreenCheckbox],
        ])
        gridView.translatesAutoresizingMaskIntoConstraints = false
        gridView.rowSpacing = 14
        gridView.columnSpacing = 10
        gridView.rowAlignment = .firstBaseline
        gridView.column(at: 0).xPlacement = .trailing
        gridView.column(at: 0).width = 106
        gridView.column(at: 1).xPlacement = .fill
        gridView.column(at: 1).width = 350

        // Bottom bar
        versionStringLabel = makeFootnote("")
        versionStringLabel.alignment = .left

        let githubButton = makePushButton("GitHub", action: #selector(openGithubLink(_:)))
        let okButton = makePushButton("OK", action: #selector(closeConfigureSheet(_:)))
        okButton.keyEquivalent = "\r"
        okButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 70).isActive = true

        let bottomSpacer = NSView()
        bottomSpacer.translatesAutoresizingMaskIntoConstraints = false
        bottomSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let buttonsRow = NSStackView(views: [githubButton, bottomSpacer, okButton])
        buttonsRow.orientation = .horizontal
        buttonsRow.alignment = .centerY
        buttonsRow.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(gridView)
        contentView.addSubview(versionStringLabel)
        contentView.addSubview(buttonsRow)

        NSLayoutConstraint.activate([
            gridView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 18),
            gridView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 18),
            gridView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -18),

            buttonsRow.topAnchor.constraint(equalTo: gridView.bottomAnchor, constant: 20),
            buttonsRow.leadingAnchor.constraint(equalTo: fontStack.leadingAnchor),
            buttonsRow.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -18),
            buttonsRow.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -16),

            versionStringLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            versionStringLabel.centerYAnchor.constraint(equalTo: buttonsRow.centerYAnchor),
            versionStringLabel.trailingAnchor.constraint(lessThanOrEqualTo: buttonsRow.leadingAnchor, constant: -8),
        ])

        sheetWindow.setContentSize(contentView.fittingSize)
        sheetWindow.layoutIfNeeded()
        self.window = sheetWindow
    }

    private func makeLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        label.textColor = .labelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    private func makeFootnote(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    private func makeCheckbox(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: self, action: action)
        button.font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    private func makePopUpButton(action: Selector) -> NSPopUpButton {
        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        popup.target = self
        popup.action = action
        popup.translatesAutoresizingMaskIntoConstraints = false
        return popup
    }

    private func makePushButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    private func makeVerticalStack(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    // MARK: - Sync UI with Preferences

    func setup() {
        // Display the version number in the corner
        let bundle = Bundle(for: ConfigureSheetController.self)
        let versionNumber = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "?.?.?"
        let buildNumber = bundle.object(forInfoDictionaryKey: "CFBundleVersion") ?? "?"
        versionStringLabel.stringValue = "v\(versionNumber) b\(buildNumber)"

        // Continue only if the preferences can be loaded
        guard let preferences = Preferences.shared else { return }

        // Theme selector
        appearanceSelector.removeAllItems()
        appearanceSelector.addItems(withTitles: Appearance.allCases.map { $0.title })
        appearanceSelector.selectItem(withTitle: preferences.appearance.title)

        // Checkboxes & fields
        nightTimeModeCheckbox.state = preferences.nightTimeMode ? .on : .off
        twentyfourHoursCheckbox.state = preferences.useAmPm ? .off : .on
        showSecondsCheckbox.state = preferences.showSeconds ? .on : .off
        showTimeSeparatorsCheckbox.state = preferences.showTimeSeparators ? .on : .off
        showCardBackgroundCheckbox.state = preferences.showCardBackground ? .on : .off
        showDateCheckbox.state = preferences.showDate ? .on : .off

        enableBurnInWaveCheckbox.state = preferences.enableBurnInWave ? .on : .off
        burnInWaveIntervalSelector.removeAllItems()
        burnInWaveIntervalSelector.addItems(withTitles: BurnInWaveInterval.allCases.map { $0.title })
        burnInWaveIntervalSelector.selectItem(withTitle: preferences.burnInWaveInterval.title)
        burnInWaveIntervalSelector.isEnabled = preferences.enableBurnInWave
        previewWaveButton.isEnabled = preferences.enableBurnInWave

        mainScreenCheckbox.state = preferences.mainScreenOnly ? .on : .off
        plainFontsOnlyCheckbox.state = preferences.plainFontsOnly ? .on : .off
        footerMessageField.stringValue = preferences.footerMessage

        // Font selector
        fontSelector.removeAllItems()
        fontSelector.addItems(withTitles: SupportedFont.allCases.map { $0.name })
        fontSelector.selectItem(withTitle: preferences.fontFamily.name)
        for (index, font) in SupportedFont.allCases.enumerated() {
            fontSelector.item(at: index)?.attributedTitle = NSAttributedString(
                string: font.name,
                attributes: [.font: NSFont(name: font.fontFamilyName, size: NSFont.systemFontSize) ?? NSFont.menuFont(ofSize: NSFont.systemFontSize)]
            )
        }

        // Font weight selector
        fontWeightSelector.removeAllItems()
        fontWeightSelector.addItems(withTitles: preferences.fontFamily.availableWeights)
        fontWeightSelector.selectItem(at: preferences.fontFamily.availableWeights.firstIndex(of: preferences.styleName) ?? 0)
        for (index, typeName) in preferences.fontFamily.availableWeights.enumerated() {
            fontWeightSelector.item(at: index)?.attributedTitle = NSAttributedString(
                string: typeName,
                attributes: [.font: NSFont(name: preferences.fontFamily.postscriptName(for: typeName) ?? "", size: NSFont.systemFontSize) ?? NSFont.menuFont(ofSize: NSFont.systemFontSize)]
            )
        }
        preferences.styleName = fontWeightSelector.selectedItem?.title ?? ""

        // Trigger update of the preview window
        ClockView.shared?.setup(force: true)
        ClockView.shared?.needsDisplay = true
    }

    // MARK: - Actions

    @objc func toggledCheckbox(_ sender: Any?) {
        guard let preferences = Preferences.shared else { return }

        preferences.appearance = Appearance.titled(appearanceSelector.titleOfSelectedItem ?? "") ?? .dark
        preferences.nightTimeMode = nightTimeModeCheckbox.state == .on
        preferences.useAmPm = twentyfourHoursCheckbox.state == .off
        preferences.showSeconds = showSecondsCheckbox.state == .on
        preferences.showTimeSeparators = showTimeSeparatorsCheckbox.state == .on
        preferences.showCardBackground = showCardBackgroundCheckbox.state == .on
        preferences.showDate = showDateCheckbox.state == .on

        preferences.enableBurnInWave = enableBurnInWaveCheckbox.state == .on
        preferences.burnInWaveInterval = BurnInWaveInterval.titled(burnInWaveIntervalSelector.titleOfSelectedItem ?? "") ?? .fifteenMinutes

        preferences.fontFamily = SupportedFont.named(fontSelector.selectedItem?.title ?? "")
        preferences.styleName = fontWeightSelector.selectedItem?.title ?? ""
        preferences.mainScreenOnly = mainScreenCheckbox.state == .on
        preferences.plainFontsOnly = plainFontsOnlyCheckbox.state == .on
        preferences.footerMessage = footerMessageField.stringValue

        self.setup()
    }

    @objc func previewBurnInWave(_ sender: Any?) {
        ClockView.shared?.triggerWavePreview()
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let textField = obj.object as? NSTextField, textField == footerMessageField else { return }
        guard let preferences = Preferences.shared else { return }

        preferences.footerMessage = textField.stringValue
        ClockView.shared?.setup(force: true)
        ClockView.shared?.needsDisplay = true
    }

    @objc func closeConfigureSheet(_ sender: Any?) {
        guard let window else { return }
        if let parent = window.sheetParent {
            parent.endSheet(window)
        } else {
            window.close()
        }
    }

    @objc func openGithubLink(_ sender: Any?) {
        if let url = URL(string: "https://github.com/Skeaner/Padbury-Clock-Revived") {
            NSWorkspace.shared.open(url)
        }
    }
}
