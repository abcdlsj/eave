import AppKit
import SwiftUI

/// Restrained, monochrome editorial Settings studio for Eave.
/// Synchronizes Light / Dark / System appearance live across sidebar, canvas, and cards.
struct SettingsView: View {
    @Environment(\.eaveHairline) private var hairline
    let coordinator: AppCoordinator
    var embedsDetailInScrollView: Bool = true

    @State private var hoveredTab: SettingsTab?
    @State private var isStatusHovered = false
    @Namespace private var sidebarNamespace
    @Environment(\.colorScheme) private var systemColorScheme

    private var selectedTab: SettingsTab {
        coordinator.selectedSettingsTab
    }

    enum SettingsTab: String, CaseIterable, Identifiable {
        case general = "General"
        case menuBar = "Menu Bar"
        case notch = "Notch"
        case shortcuts = "Shortcuts"

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .menuBar: "menubar.rectangle"
            case .notch: "macbook"
            case .shortcuts: "command"
            }
        }

        /// Maps persisted handoff tab names (including legacy v0.3.x tabs) onto the 4-tab layout.
        static func fromHandoff(_ rawValue: String) -> SettingsTab? {
            if let exact = SettingsTab(rawValue: rawValue) {
                return exact
            }
            switch rawValue {
            case "Watched Apps": return .notch
            case "Advanced": return .menuBar
            default: return nil
            }
        }
    }

    /// Clean marketing version (e.g. "0.4.0") for compact UI slots like the sidebar.
    static var marketingVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    /// Marketing version for tagged builds ("0.4.0"); local builds past a tag show the exact
    /// `git describe` revision ("0.4.0-2-g1a2b3c4") so testers know what they're running.
    static var appVersion: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = marketingVersion
        let revision = (info["EaveBuildRevision"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        guard !revision.isEmpty else { return version }
        let trimmed = revision.hasPrefix("v") ? String(revision.dropFirst()) : revision
        if trimmed == version { return version }
        return trimmed.hasPrefix(version) ? trimmed : "\(version) (\(trimmed))"
    }

    private var effectiveColorScheme: ColorScheme {
        coordinator.settings.appearanceMode.colorScheme ?? systemColorScheme
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 192)
                .background(EavePalette.sidebar(effectiveColorScheme))

            Rectangle()
                .fill(EavePalette.divider(effectiveColorScheme))
                .frame(width: hairline)

            if embedsDetailInScrollView {
                ScrollView {
                    detailPane
                        .padding(.horizontal, 26)
                        .padding(.top, 22)
                        .padding(.bottom, 22)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id(selectedTab)
                        .transition(.opacity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(EavePalette.canvas(effectiveColorScheme))
            } else {
                EavePalette.canvas(effectiveColorScheme)
                    .overlay(alignment: .topLeading) {
                        detailPane
                            .padding(.horizontal, 26)
                            .padding(.top, 22)
                            .padding(.bottom, 22)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .clipped()
                    .id(selectedTab)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .frame(width: 740, height: 540)
        .preferredColorScheme(coordinator.settings.appearanceMode.colorScheme)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Minimalist brand header
            HStack(spacing: 10) {
                if let appIcon = NSApp.applicationIconImage {
                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 30, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("Eave")
                        .font(.system(size: 14, weight: .semibold))
                        .tracking(-0.2)
                    Text("v\(SettingsView.marketingVersion)")
                        .font(.system(size: 10.5, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 42)
            .padding(.bottom, 18)

            VStack(spacing: 2) {
                ForEach(Array(SettingsTab.allCases.enumerated()), id: \.element.id) { index, tab in
                    sidebarRow(tab, index: index)
                }
            }

            Spacer()

            // Quiet Accessibility status pill
            Button {
                if coordinator.permissions.hasAccessibility {
                    coordinator.permissions.refresh()
                } else {
                    coordinator.permissions.requestAccessibilityPrompt()
                    coordinator.permissions.openAccessibilitySettings()
                }
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(
                            coordinator.permissions.hasAccessibility
                                ? Color.green
                                : Color.orange
                        )
                        .frame(width: 6.5, height: 6.5)
                        .shadow(
                            color: (coordinator.permissions.hasAccessibility ? Color.green : Color.orange).opacity(0.35),
                            radius: 3
                        )

                    VStack(alignment: .leading, spacing: 1) {
                        Text(coordinator.permissions.hasAccessibility ? "Accessibility On" : "Grant Accessibility")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.86))
                            .lineLimit(1)
                        Text(coordinator.permissions.hasAccessibility ? "All signals active" : "Required for badges & clicks")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    if !coordinator.permissions.hasAccessibility {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(Color.primary.opacity(isStatusHovered ? 0.065 : 0.032))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .strokeBorder(EavePalette.insetBorder(effectiveColorScheme), lineWidth: hairline)
                )
                .padding(.horizontal, 11)
                .padding(.bottom, 14)
            }
            .buttonStyle(EaveTactileButtonStyle(pressedScale: 0.98))
            .onHover { hovering in
                withAnimation(EaveMotion.hover) {
                    isStatusHovered = hovering
                }
            }
        }
    }

    private func sidebarRow(_ tab: SettingsTab, index: Int) -> some View {
        let isSelected = selectedTab == tab
        let isHovered = hoveredTab == tab

        return Button {
            if selectedTab != tab {
                withAnimation(EaveMotion.tabSwitch) {
                    coordinator.selectedSettingsTab = tab
                }
            }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(width: 18, alignment: .center)

                Text(tab.rawValue)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)

                Spacer(minLength: 4)

                Text("⌘\(index + 1)")
                    .font(.system(size: 10, weight: .regular))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? .tertiary : .quaternary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            effectiveColorScheme == .dark
                                ? Color.white.opacity(0.09)
                                : Color.white
                        )
                        .shadow(
                            color: Color.black.opacity(effectiveColorScheme == .dark ? 0.0 : 0.055),
                            radius: 2,
                            y: 0.5
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    effectiveColorScheme == .dark
                                        ? Color.white.opacity(0.08)
                                        : Color.black.opacity(0.055),
                                    lineWidth: hairline
                                )
                        )
                        .matchedGeometryEffect(id: "activeSidebarRow", in: sidebarNamespace)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                }
            }
            .padding(.horizontal, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(EaveTactileButtonStyle(pressedScale: 0.98))
        .modifier(SidebarShortcut(tab: tab))
        .onHover { hovering in
            withAnimation(EaveMotion.hover) {
                hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
            }
        }
    }

    /// ⌘1 … ⌘4 switch sidebar sections in order.
    private struct SidebarShortcut: ViewModifier {
        let tab: SettingsTab

        func body(content: Content) -> some View {
            if let index = SettingsTab.allCases.firstIndex(of: tab), index < 9 {
                let digit = Character(String(index + 1))
                content
                    .keyboardShortcut(KeyEquivalent(digit), modifiers: .command)
                    .help("\(tab.rawValue) (⌘\(index + 1))")
            } else {
                content
            }
        }
    }

    @ViewBuilder
    private var detailPane: some View {
        switch selectedTab {
        case .general:
            GeneralSettingsTab(coordinator: coordinator)
        case .menuBar:
            MenuBarSettingsTab(coordinator: coordinator)
        case .notch:
            NotchSettingsTab(coordinator: coordinator)
        case .shortcuts:
            ShortcutsSettingsTab(coordinator: coordinator)
        }
    }
}

// MARK: - Shared

/// Quiet secondary button that resets a section and briefly confirms with a checkmark.
private struct RestoreDefaultsButton: View {
    var title = "Restore Defaults"
    let action: () -> Void
    @State private var restored = false

    var body: some View {
        Button {
            action()
            withAnimation(EaveMotion.microSpring) {
                restored = true
            }
            Task {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                withAnimation(EaveMotion.hover) {
                    restored = false
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: restored ? "checkmark" : "arrow.counterclockwise")
                    .font(.system(size: 10, weight: .medium))
                Text(restored ? "Restored" : title)
            }
        }
        .buttonStyle(EaveSecondaryButtonStyle(compact: true))
    }
}

// MARK: - General Tab

private struct GeneralSettingsTab: View {
    @Environment(\.eaveHairline) private var hairline
    let coordinator: AppCoordinator
    @Bindable var settings: EaveSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        self._settings = Bindable(coordinator.settings)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            EavePageHeader(
                title: "General",
                subtitle: "Appearance, startup behavior, and the one permission Eave needs."
            )

            appearanceCard
            startupAndPermissionsCard
            aboutCard
        }
        .onAppear {
            coordinator.permissions.refresh()
            coordinator.launchAtLogin.refresh()
        }
    }

    private var appearanceCard: some View {
        EaveSettingsCard("Appearance") {
            HStack(spacing: 10) {
                ForEach(AppAppearanceMode.allCases) { mode in
                    AppearanceThemeCard(
                        mode: mode,
                        isSelected: settings.appearanceMode == mode
                    ) {
                        withAnimation(EaveMotion.microSpring) {
                            settings.appearanceMode = mode
                        }
                        coordinator.applyAppearance()
                    }
                }
            }
            .padding(12)
        }
    }

    private var startupAndPermissionsCard: some View {
        EaveSettingsCard("Startup & Permissions") {
            EaveSettingsToggleRow(
                "Launch Eave at login",
                subtitle: "Start quietly in the menu bar when you sign in.",
                isOn: Binding(
                    get: { coordinator.launchAtLogin.isEnabled },
                    set: { coordinator.launchAtLogin.setEnabled($0) }
                )
            )

            if coordinator.launchAtLogin.requiresApproval {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                    Text("Approval required in System Settings → General → Login Items.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    Button("Login Items") {
                        coordinator.launchAtLogin.openLoginItemsSettings()
                    }
                    .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            } else if let error = coordinator.launchAtLogin.lastError {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                        .padding(.top, 1)
                    Text("Couldn't change login item: \(error)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
                .accessibilityElement(children: .combine)
            }

            EaveCardDivider()

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 7) {
                        Text("Accessibility")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(.primary)
                        HStack(spacing: 4.5) {
                            Circle()
                                .fill(
                                    coordinator.permissions.hasAccessibility
                                        ? Color.green
                                        : Color.orange
                                )
                                .frame(width: 5.5, height: 5.5)
                            Text(coordinator.permissions.hasAccessibility ? "Granted" : "Not Granted")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(EavePalette.pillFill(colorScheme)))
                    }

                    Text("Unlocks hidden-app discovery, Dock badges, and click forwarding. 100% local.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                if coordinator.permissions.hasAccessibility {
                    Button("Refresh") {
                        coordinator.permissions.refresh()
                    }
                    .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                } else {
                    HStack(spacing: 6) {
                        Button("Grant") {
                            coordinator.permissions.requestAccessibilityPrompt()
                        }
                        .buttonStyle(EaveProminentButtonStyle())
                        Button("Settings") {
                            coordinator.permissions.openAccessibilitySettings()
                        }
                        .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            EaveCardDivider()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Quick Start Guide")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.primary)
                    Text("Revisit the interactive walkthrough for hiding icons and Notch signals.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Button("Open") {
                    coordinator.openOnboardingWindow()
                }
                .buttonStyle(EaveSecondaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
        }
    }

    private var aboutCard: some View {
        let updateStatus = coordinator.autoUpdater.status
        return EaveSettingsCard("About") {
            HStack(spacing: 12) {
                if let appIcon = NSApp.applicationIconImage {
                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text("Eave")
                            .font(.system(size: 13, weight: .medium))
                        UpdatePill(
                            status: updateStatus,
                            showUpToDate: coordinator.autoUpdater.upToDateFeedbackVisible
                        ) {
                            coordinator.autoUpdater.handlePrimaryUpdateAction()
                        }
                    }
                    Text("Version \(SettingsView.appVersion)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .textSelection(.enabled)
                        .help("Version \(SettingsView.appVersion)")
                }

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    updateActionButton(for: updateStatus)

                    Button {
                        if let url = URL(string: "https://github.com/abcdlsj/eave") {
                            openURL(url)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("GitHub")
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9, weight: .medium))
                        }
                    }
                    .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                    .help("Open github.com/abcdlsj/eave")
                    .accessibilityLabel("Open Eave on GitHub")
                }
                .fixedSize()
                .layoutPriority(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            if updateStatus.phase == .error, let err = updateStatus.error {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                        .padding(.top, 1)
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }
        }
    }

    @ViewBuilder
    private func updateActionButton(for updateStatus: AutoUpdater.UpdateStatus) -> some View {
        switch updateStatus.phase {
        case .checking:
            Button("Checking…") {}
                .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                .disabled(true)
        case .available:
            let label = updateStatus.canApply ? "Update" : "Download"
            Button(label) {
                coordinator.autoUpdater.handlePrimaryUpdateAction()
            }
            .buttonStyle(EaveProminentButtonStyle())
        case .downloading:
            Button("Downloading…") {}
                .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                .disabled(true)
        case .verifying:
            Button("Verifying…") {}
                .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                .disabled(true)
        case .readyToRestart:
            Button("Restart") {
                coordinator.autoUpdater.commitRestart()
            }
            .buttonStyle(EaveProminentButtonStyle())
        case .installing:
            Button("Installing…") {}
                .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                .disabled(true)
        case .idle, .error:
            Button("Check Updates") {
                coordinator.autoUpdater.checkForUpdatesManually()
            }
            .buttonStyle(EaveSecondaryButtonStyle(compact: true))
        }
    }
}

private struct AppearanceThemeCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.eaveHairline) private var hairline

    let mode: AppAppearanceMode
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    private var selectedBorderColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.88) : Color(red: 0.12, green: 0.125, blue: 0.14)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                thumbnail
                    .frame(height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: hairline)
                    )

                HStack(spacing: 4) {
                    Text(mode.title)
                        .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                        .foregroundStyle(isSelected ? .primary : .secondary)

                    Spacer(minLength: 2)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(selectedBorderColor)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 1)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                    .fill(
                        isSelected
                            ? (colorScheme == .dark ? Color.white.opacity(0.055) : Color.white)
                            : (isHovered ? Color.primary.opacity(0.03) : EavePalette.insetFill(colorScheme))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                    .strokeBorder(
                        isSelected ? selectedBorderColor : EavePalette.insetBorder(colorScheme),
                        lineWidth: isSelected ? 1.5 : hairline
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 9.5, style: .continuous))
        }
        .buttonStyle(EaveTactileButtonStyle(pressedScale: 0.98))
        .onHover { hovering in
            withAnimation(EaveMotion.hover) {
                isHovered = hovering
            }
        }
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private var thumbnail: some View {
        switch mode {
        case .system:
            HStack(spacing: 0) {
                miniCanvas(dark: false)
                miniCanvas(dark: true)
            }
        case .light:
            miniCanvas(dark: false)
        case .dark:
            miniCanvas(dark: true)
        }
    }

    private func miniCanvas(dark: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            // Miniature menu bar strip
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(dark ? Color.white.opacity(0.16) : Color.black.opacity(0.14))
                .frame(width: 34, height: 3.5)

            // Miniature settings card
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(dark ? Color(white: 0.14) : Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(dark ? Color.white.opacity(0.09) : Color.black.opacity(0.07), lineWidth: 0.5)
                )
        }
        .padding(7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(dark ? Color(red: 0.08, green: 0.085, blue: 0.095) : Color(red: 0.945, green: 0.948, blue: 0.958))
    }
}

private struct UpdatePill: View {
    let status: AutoUpdater.UpdateStatus
    let showUpToDate: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        switch status.phase {
        case .available:
            if let latest = status.latest {
                Button(action: action) {
                    HStack(spacing: 4.5) {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 5.5, height: 5.5)
                        Text("v\(latest) available")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.84))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(EavePalette.pillFill(colorScheme)))
                }
                .buttonStyle(EaveTactileButtonStyle(pressedScale: 0.96))
            }
        case .downloading:
            pillLabel(dot: .accentColor, text: "Downloading \(status.progress)%")
        case .verifying:
            pillLabel(dot: .accentColor, text: "Verifying…")
        case .readyToRestart:
            if let latest = status.latest {
                Button(action: action) {
                    pillLabel(dot: .green, text: "v\(latest) ready")
                }
                .buttonStyle(EaveTactileButtonStyle(pressedScale: 0.96))
            }
        case .installing:
            pillLabel(dot: .green, text: "Installing…")
        case .error:
            pillLabel(dot: .orange, text: "Update failed")
                .help(status.error ?? "Update failed")
        case .idle:
            if showUpToDate {
                pillLabel(dot: .green, text: "Up to date")
            }
        case .checking:
            EmptyView()
        }
    }

    private func pillLabel(dot: Color, text: String) -> some View {
        HStack(spacing: 4.5) {
            Circle()
                .fill(dot)
                .frame(width: 5.5, height: 5.5)
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(EavePalette.pillFill(colorScheme)))
    }
}

// MARK: - Menu Bar Tab

private struct MenuBarSettingsTab: View {
    @Environment(\.eaveHairline) private var hairline
    let coordinator: AppCoordinator
    @Bindable var settings: EaveSettings
    @Environment(\.colorScheme) private var colorScheme

    @State private var showSpacingOptions = false
    @State private var spacingValue: Double = 10
    @State private var paddingValue: Double = 8
    @State private var appliedFeedback = false

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        self._settings = Bindable(coordinator.settings)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            EavePageHeader(
                title: "Menu Bar",
                subtitle: "How hidden icons reveal on click or hover, organize into sections, and tuck away."
            )

            revealBehaviorCard
            sectionsCard
            densityCard

            HStack {
                RestoreDefaultsButton {
                    withAnimation(EaveMotion.microSpring) {
                        settings.resetMenuBarBehavior()
                    }
                    coordinator.syncAlwaysHiddenSection()
                    coordinator.syncHoverSettings()
                }
                Spacer()
            }
        }
        .onAppear {
            coordinator.spacingManager.reload()
            if let s = coordinator.spacingManager.config.spacing { spacingValue = Double(s) }
            if let p = coordinator.spacingManager.config.selectionPadding { paddingValue = Double(p) }
        }
    }

    private var usesSecondRow: Bool {
        settings.clickDisplayMode == .secondRow
            || (settings.expandOnEaveHover && settings.hoverDisplayMode == .secondRow)
    }

    private var revealBehaviorCard: some View {
        EaveSettingsCard("Reveal Behavior") {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Click Eave icon")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.primary)
                    Text(
                        settings.clickDisplayMode == .secondRow
                            ? "Opens a floating Second Row tray — unaffected by the notch."
                            : "Expands hidden icons directly inside the macOS menu bar."
                    )
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                }

                HStack(spacing: 10) {
                    DisplayStyleCard(
                        mode: .secondRow,
                        title: "Second Row",
                        subtitle: "Floating tray below menu bar",
                        isSelected: settings.clickDisplayMode == .secondRow
                    ) {
                        withAnimation(EaveMotion.microSpring) {
                            settings.clickDisplayMode = .secondRow
                        }
                        coordinator.syncHoverSettings()
                    }

                    DisplayStyleCard(
                        mode: .inline,
                        title: "Inline",
                        subtitle: "Expand directly in macOS bar",
                        isSelected: settings.clickDisplayMode == .inline
                    ) {
                        withAnimation(EaveMotion.microSpring) {
                            settings.clickDisplayMode = .inline
                        }
                        coordinator.syncHoverSettings()
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            EaveCardDivider()

            EaveSettingsToggleRow(
                "Hover Eave icon to reveal",
                subtitle: "Rest your pointer over Eave to inspect hidden menu bar apps.",
                isOn: $settings.expandOnEaveHover.animation(EaveMotion.microSpring)
            )
            .onChange(of: settings.expandOnEaveHover) { _, _ in
                coordinator.syncHoverSettings()
            }

            if settings.expandOnEaveHover {
                EaveCardDivider()

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hover style")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(.primary)
                        Text(
                            settings.hoverDisplayMode == .secondRow
                                ? "Float hidden icons in the Second Row tray."
                                : "Expand hidden icons inline in the menu bar."
                        )
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 8)

                    EaveSegmentedControl(
                        items: [
                            (.secondRow, "Second Row"),
                            (.inline, "Inline")
                        ],
                        selection: Binding(
                            get: { settings.hoverDisplayMode },
                            set: { newValue in
                                withAnimation(EaveMotion.microSpring) {
                                    settings.hoverDisplayMode = newValue
                                }
                                coordinator.syncHoverSettings()
                            }
                        )
                    )
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .transition(.opacity)

                EaveCardDivider()

                EaveSettingsSliderRow(
                    "Hover delay",
                    subtitle: "Time pointer rests on the Eave icon before opening.",
                    value: $settings.hoverDelaySeconds,
                    in: 0.10...1.00,
                    step: 0.05,
                    valueText: String(format: "%.2fs", settings.hoverDelaySeconds)
                )
            }

            if usesSecondRow {
                EaveCardDivider()

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Second Row overflow")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(.primary)
                        Text(
                            settings.secondRowLayoutMode == .horizontalScroll
                                ? "Single sleek row with horizontal swipe."
                                : "Wrap extra icons onto new rows automatically."
                        )
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 8)

                    EaveSegmentedControl(
                        items: [
                            (.horizontalScroll, "Scroll"),
                            (.multiRow, "Multi-Row")
                        ],
                        selection: Binding(
                            get: { settings.secondRowLayoutMode },
                            set: {
                                settings.secondRowLayoutMode = $0
                                coordinator.syncHoverSettings()
                            }
                        )
                    )
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                EaveCardDivider()

                EaveSettingsSliderRow(
                    "Items per row",
                    value: Binding(
                        get: { Double(settings.secondRowItemsPerRow) },
                        set: { settings.secondRowItemsPerRow = Int($0.rounded()) }
                    ),
                    in: Double(EaveSettings.secondRowItemsPerRowRange.lowerBound)...Double(EaveSettings.secondRowItemsPerRowRange.upperBound),
                    step: 1,
                    valueText: "\(settings.secondRowItemsPerRow) / row"
                ) {
                    Button("Preview") {
                        coordinator.showSecondRowBar(pinnedForPreview: true)
                    }
                    .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                }
                .onChange(of: settings.secondRowItemsPerRow) { _, _ in
                    coordinator.syncHoverSettings()
                }
            }

            EaveCardDivider()

            EaveSettingsToggleRow(
                "Auto-rehide expanded items",
                subtitle: "Collapses automatically after 8s of inactivity or when switching apps.",
                isOn: $settings.rehideAutomatically
            )
        }
    }

    private var sectionsCard: some View {
        EaveSettingsCard("Sections") {
            EaveSettingsToggleRow(
                "Always-Hidden section",
                subtitle: "Add a second ◦ divider for rarely used icons. Only icons between ◦ and • reveal normally.",
                isOn: $settings.enableAlwaysHiddenSection.animation(EaveMotion.microSpring)
            )
            .onChange(of: settings.enableAlwaysHiddenSection) { _, _ in
                coordinator.syncAlwaysHiddenSection()
            }

            if settings.enableAlwaysHiddenSection {
                EaveCardDivider()

                VStack(alignment: .leading, spacing: 10) {
                    threeSectionDiagram

                    HStack(alignment: .center, spacing: 10) {
                        HStack(spacing: 4) {
                            EaveKeycap(label: "⌥", fontSize: 9.5, horizontalPadding: 4.5, verticalPadding: 1.5)
                            Text("+ click Eave to reveal Always-Hidden, or")
                            EaveKeycap(label: "⌘", fontSize: 9.5, horizontalPadding: 4.5, verticalPadding: 1.5)
                            Text("-drag across ◦ and •.")
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                        Spacer(minLength: 4)

                        Button(coordinator.menuBarManager.isAlwaysHiddenExpanded ? "Collapse" : "Show Dividers") {
                            if coordinator.menuBarManager.isAlwaysHiddenExpanded {
                                coordinator.menuBarManager.collapseAll()
                            } else {
                                coordinator.menuBarManager.expandAllSections()
                            }
                        }
                        .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .transition(.opacity)
            }
        }
    }

    private var threeSectionDiagram: some View {
        HStack(spacing: 0) {
            sectionDiagramSegment(
                label: "Always-Hidden",
                icons: ["gearshape", "bell.slash"],
                dimmed: true
            )

            // Hollow ring `◦` divider
            Circle()
                .strokeBorder(Color.primary.opacity(0.55), lineWidth: 1.25)
                .frame(width: 5.5, height: 5.5)
                .padding(.horizontal, 7)

            sectionDiagramSegment(
                label: "Hidden",
                icons: ["bubble.left", "network", "cloud"],
                dimmed: false
            )

            // Solid dot `•` divider
            Circle()
                .fill(Color.primary.opacity(0.70))
                .frame(width: 4.5, height: 4.5)
                .padding(.horizontal, 7)

            sectionDiagramSegment(
                label: "Visible",
                icons: ["wifi", "battery.100percent"],
                dimmed: false,
                showEaveAnchor: true
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(EavePalette.insetFill(colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(EavePalette.insetBorder(colorScheme), lineWidth: hairline)
        )
    }

    private func sectionDiagramSegment(
        label: String,
        icons: [String],
        dimmed: Bool,
        showEaveAnchor: Bool = false
    ) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                ForEach(icons, id: \.self) { sym in
                    Image(systemName: sym)
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(.primary.opacity(dimmed ? 0.30 : 0.78))
                }
                if showEaveAnchor {
                    Capsule()
                        .fill(Color.primary.opacity(0.88))
                        .frame(width: 10, height: 4)
                }
            }
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(dimmed ? .tertiary : .secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private var densityCard: some View {
        EaveSettingsCard("Density") {
            Button {
                withAnimation(EaveMotion.microSpring) {
                    showSpacingOptions.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("System icon spacing")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(.primary)
                        Text("Fine-tune macOS menu bar gap and selection padding.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text("\(Int(spacingValue))pt · \(Int(paddingValue))pt")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(EavePalette.pillFill(colorScheme)))

                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(showSpacingOptions ? 90 : 0))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showSpacingOptions {
                EaveCardDivider()

                menuBarSpacingPreview
                    .padding(.horizontal, 14)
                    .padding(.top, 11)
                    .padding(.bottom, 4)

                EaveSettingsSliderRow(
                    "Icon spacing",
                    value: $spacingValue,
                    in: 4...20,
                    step: 1,
                    valueText: "\(Int(spacingValue)) pt"
                )

                EaveCardDivider()

                EaveSettingsSliderRow(
                    "Selection padding",
                    value: $paddingValue,
                    in: 2...16,
                    step: 1,
                    valueText: "\(Int(paddingValue)) pt"
                )

                HStack(spacing: 8) {
                    Button {
                        coordinator.spacingManager.apply(
                            spacing: Int(spacingValue),
                            selectionPadding: Int(paddingValue)
                        )
                        withAnimation(EaveMotion.microSpring) {
                            appliedFeedback = true
                        }
                        Task {
                            try? await Task.sleep(nanoseconds: 2_600_000_000)
                            withAnimation(EaveMotion.hover) {
                                appliedFeedback = false
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if appliedFeedback {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            Text(appliedFeedback ? "Applied" : "Apply")
                        }
                    }
                    .buttonStyle(EaveProminentButtonStyle(isConfirmed: appliedFeedback))

                    Button("Reset") {
                        coordinator.spacingManager.resetToSystemDefault()
                        withAnimation(EaveMotion.microSpring) {
                            spacingValue = 10
                            paddingValue = 8
                        }
                    }
                    .buttonStyle(EaveSecondaryButtonStyle(compact: true))

                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.top, 2)

                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 1)
                    Text("Third-party apps pick up new spacing after relaunching; built-in macOS items require signing out.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
        }
    }

    private var menuBarSpacingPreview: some View {
        let previewSymbols = ["bubble.left", "cloud", "network", "wifi", "battery.100percent"]
        return HStack {
            Text("Menu Bar")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.tertiary)

            Spacer()

            HStack(spacing: max(2, spacingValue * 0.65)) {
                ForEach(Array(previewSymbols.enumerated()), id: \.offset) { index, sym in
                    Image(systemName: sym)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(.primary.opacity(index == 2 ? 0.95 : 0.65))
                        .padding(.horizontal, max(2, paddingValue * 0.5))
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .fill(index == 2 ? Color.primary.opacity(0.10) : Color.clear)
                        )
                }
            }
            .animation(EaveMotion.microSpring, value: spacingValue)
            .animation(EaveMotion.microSpring, value: paddingValue)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .fill(EavePalette.insetFill(colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .strokeBorder(EavePalette.insetBorder(colorScheme), lineWidth: hairline)
        )
    }
}

private struct DisplayStyleCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.eaveHairline) private var hairline

    let mode: HoverDisplayMode
    let title: String
    let subtitle: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    private var selectedBorderColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.88) : Color(red: 0.12, green: 0.125, blue: 0.14)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                wireframe
                    .frame(height: 50)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                            .fill(colorScheme == .dark ? Color(white: 0.085) : Color(red: 0.935, green: 0.94, blue: 0.95))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.07), lineWidth: hairline)
                    )

                HStack(alignment: .bottom, spacing: 6) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(title)
                            .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                        Text(subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(selectedBorderColor)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                    .fill(
                        isSelected
                            ? (colorScheme == .dark ? Color.white.opacity(0.05) : Color.white)
                            : (isHovered ? Color.primary.opacity(0.03) : EavePalette.insetFill(colorScheme))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                    .strokeBorder(
                        isSelected ? selectedBorderColor : EavePalette.insetBorder(colorScheme),
                        lineWidth: isSelected ? 1.5 : hairline
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 9.5, style: .continuous))
        }
        .buttonStyle(EaveTactileButtonStyle(pressedScale: 0.98))
        .onHover { hovering in
            withAnimation(EaveMotion.hover) {
                isHovered = hovering
            }
        }
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private var wireframe: some View {
        let anchorColor = colorScheme == .dark ? Color.white.opacity(0.88) : Color.black.opacity(0.75)
        let dotColor = Color.primary.opacity(0.28)

        switch mode {
        case .secondRow:
            VStack(alignment: .trailing, spacing: 6) {
                // Miniature top menu bar strip
                HStack(spacing: 4) {
                    Spacer()
                    Capsule()
                        .fill(anchorColor)
                        .frame(width: 9, height: 3.5)
                    Circle().fill(dotColor).frame(width: 3.5, height: 3.5)
                    Circle().fill(dotColor).frame(width: 3.5, height: 3.5)
                }

                // Floating Second Row pill
                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(idx == 1 ? anchorColor.opacity(0.85) : Color.primary.opacity(0.22))
                            .frame(width: 11, height: 11)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.10) : Color.white)
                        .shadow(color: Color.black.opacity(0.08), radius: 2, y: 1)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)

        case .inline:
            VStack {
                HStack(spacing: 4) {
                    Spacer()
                    Circle().fill(dotColor).frame(width: 3.5, height: 3.5)
                    Circle().fill(dotColor).frame(width: 3.5, height: 3.5)
                    Circle().fill(dotColor).frame(width: 3.5, height: 3.5)
                    Rectangle()
                        .fill(Color.primary.opacity(0.22))
                        .frame(width: 1, height: 7)
                    Capsule()
                        .fill(anchorColor)
                        .frame(width: 9, height: 3.5)
                    Circle().fill(dotColor).frame(width: 3.5, height: 3.5)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.07) : Color.white.opacity(0.85))
                )
                Spacer(minLength: 0)
            }
            .padding(8)
        }
    }
}

// MARK: - Notch Tab (Unified Stage + Notifications + Watched Apps + NotchBridge)

private struct NotchSettingsTab: View {
    @Environment(\.eaveHairline) private var hairline
    let coordinator: AppCoordinator
    @Bindable var settings: EaveSettings
    @Environment(\.colorScheme) private var colorScheme

    enum PreviewStyle: String, CaseIterable {
        case dot = "Dot"
        case badge = "Badge"
        case wave = "Wave"
    }

    @State private var previewStyle: PreviewStyle = .wave
    @State private var showCustomBundleInput = false
    @State private var newBundleID: String = ""
    @State private var showBridgeDetails = false
    @State private var copiedURL = false
    @State private var copiedNotif = false

    private let sampleURL = "open -g \"eave://notify?id=demo&symbol=sparkles&accent=%2334C759&url=eave://settings\""

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        self._settings = Bindable(coordinator.settings)
    }

    private var runningRegularApps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            EavePageHeader(
                title: "Notch",
                subtitle: "Quiet hardware-height signals, watched apps, and local script automation."
            )

            notchStageAndAlertsCard
            watchedAppsCard
            notchBridgeCard

            HStack {
                RestoreDefaultsButton {
                    withAnimation(EaveMotion.microSpring) {
                        settings.resetNotchAlerts()
                    }
                }
                Spacer()
            }
        }
    }

    private var notchStageAndAlertsCard: some View {
        EaveSettingsCard {
            // Hardware notch live stage
            VStack(spacing: 10) {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: colorScheme == .dark
                                    ? [Color(red: 0.095, green: 0.105, blue: 0.125), Color(red: 0.065, green: 0.07, blue: 0.08)]
                                    : [Color(red: 0.90, green: 0.915, blue: 0.94), Color(red: 0.945, green: 0.95, blue: 0.965)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(height: 54)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(EavePalette.insetBorder(colorScheme), lineWidth: hairline)
                        )

                    miniNotchSilhouette
                }

                HStack(spacing: 8) {
                    EaveSegmentedControl(
                        items: PreviewStyle.allCases.map { ($0, $0.rawValue) },
                        selection: $previewStyle
                    )

                    Spacer()

                    Button("Preview") {
                        triggerSelectedNotchPreview()
                    }
                    .buttonStyle(EaveProminentButtonStyle())
                    .disabled(!settings.enableNotchPeek && !settings.enableNotchBridge)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            EaveCardDivider()

            EaveSettingsToggleRow(
                "Show hidden app notifications",
                subtitle: "Briefly surface icon and unread count when a watched app updates.",
                isOn: $settings.enableNotchPeek.animation(EaveMotion.microSpring)
            )
            .onChange(of: settings.enableNotchPeek) { _, _ in
                coordinator.signalHub.syncSettings()
            }

            if settings.enableNotchPeek {
                EaveCardDivider()

                EaveSettingsSliderRow(
                    "Alert duration",
                    subtitle: "How long a notch alert stays visible before retracting.",
                    value: $settings.peekDurationSeconds,
                    in: 2.0...10.0,
                    step: 0.5,
                    valueText: String(format: "%.1fs", settings.peekDurationSeconds)
                )
            }
        }
    }

    private var miniNotchSilhouette: some View {
        let isActive = settings.enableNotchPeek || settings.enableNotchBridge
        return HStack(spacing: 0) {
            if isActive {
                Group {
                    switch previewStyle {
                    case .dot:
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.white.opacity(0.88))
                    case .badge:
                        Image(systemName: "bell.fill")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.88))
                    case .wave:
                        Image(systemName: "sparkles")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                }
                .frame(width: 28)
                .transition(.opacity)
            }

            Circle()
                .fill(Color(white: 0.14))
                .overlay(Circle().strokeBorder(.white.opacity(0.10), lineWidth: 0.5))
                .frame(width: 5.5, height: 5.5)
                .frame(width: 78)

            if isActive {
                Group {
                    switch previewStyle {
                    case .dot:
                        Circle()
                            .fill(Color(eaveHex: "#34C759"))
                            .frame(width: 6.5, height: 6.5)
                    case .badge:
                        Text("3")
                            .font(EaveTypography.badgeFont(size: 11, weight: "Fredoka-Regular"))
                            .foregroundStyle(Color(eaveHex: "#FF453A"))
                    case .wave:
                        HStack(spacing: 2) {
                            Capsule().fill(Color(eaveHex: "#38BDF8")).frame(width: 2, height: 6)
                            Capsule().fill(Color(eaveHex: "#38BDF8")).frame(width: 2, height: 10)
                            Capsule().fill(Color(eaveHex: "#38BDF8")).frame(width: 2, height: 7)
                        }
                    }
                }
                .frame(width: 28)
                .transition(.opacity)
            }
        }
        .frame(height: 24)
        .padding(.horizontal, 8)
        .background(
            NotchShape(topCornerRadius: 6.5, bottomCornerRadius: 9.5)
                .fill(Color.black)
                .overlay(
                    NotchBottomRimShape(topCornerRadius: 6.5, bottomCornerRadius: 9.5)
                        .stroke(.white.opacity(0.12), lineWidth: 0.5)
                )
        )
        .animation(EaveMotion.notchMorph, value: isActive)
        .animation(EaveMotion.microSpring, value: previewStyle)
    }

    private func triggerSelectedNotchPreview() {
        switch previewStyle {
        case .dot:
            if settings.enableNotchBridge,
               let url = URL(string: "eave://notify?id=demo-dot&symbol=checkmark.circle.fill&accent=%2334C759&url=eave://settings") {
                coordinator.handleIncomingURL(url)
            } else {
                coordinator.signalHub.sendTestPeek()
            }
        case .badge:
            if settings.enableNotchBridge,
               let url = URL(string: "eave://notify?id=demo-badge&symbol=bell.fill&badge=3&accent=%23FF453A&url=eave://settings") {
                coordinator.handleIncomingURL(url)
            } else {
                coordinator.signalHub.sendTestPeek()
            }
        case .wave:
            if settings.enableNotchBridge,
               let url = URL(string: "eave://notify?id=demo-ambient&mode=ambient&style=wave&symbol=sparkles&accent=%2338BDF8&url=eave://settings") {
                coordinator.handleIncomingURL(url)
            } else {
                coordinator.signalHub.sendTestPeek()
            }
        }
    }

    private var watchedAppsCard: some View {
        EaveSettingsCard("Watched Apps") {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Automatically watch hidden apps")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.primary)
                    Text(
                        settings.watchHiddenAppsAutomatically
                            ? "Tracking \(coordinator.signalHub.discoveredHiddenBundleIDs.count) hidden · \(settings.watchedBundleIDs.count) pinned."
                            : "Only pinned apps are watched · \(settings.watchedBundleIDs.count) pinned."
                    )
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 6)

                Menu {
                    ForEach(runningRegularApps, id: \.processIdentifier) { app in
                        if let id = app.bundleIdentifier {
                            Button(app.localizedName ?? id) {
                                withAnimation(EaveMotion.microSpring) {
                                    settings.addWatchedBundleID(id)
                                }
                            }
                        }
                    }

                    Divider()

                    Button("Enter Custom Bundle ID…") {
                        withAnimation(EaveMotion.microSpring) {
                            showCustomBundleInput = true
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 9.5, weight: .medium))
                        Text("Add App")
                    }
                }
                .menuStyle(.button)
                .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                .fixedSize()

                Toggle("Automatically watch hidden apps", isOn: $settings.watchHiddenAppsAutomatically)
                    .labelsHidden()
                    .toggleStyle(EaveSwitchToggleStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            if showCustomBundleInput {
                EaveCardDivider()
                HStack(spacing: 8) {
                    TextField("Bundle ID (e.g. com.tinyspeck.slackmacgap)", text: $newBundleID)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                        .onSubmit {
                            addCustomBundleID()
                        }

                    Button("Add") {
                        addCustomBundleID()
                    }
                    .buttonStyle(EaveSecondaryButtonStyle(compact: true))
                    .disabled(newBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button {
                        withAnimation(EaveMotion.microSpring) {
                            showCustomBundleInput = false
                            newBundleID = ""
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
            }

            if !settings.watchedBundleIDs.isEmpty {
                ForEach(settings.watchedBundleIDs, id: \.self) { bundleID in
                    EaveCardDivider()
                    WatchedAppRow(bundleID: bundleID) {
                        withAnimation(EaveMotion.microSpring) {
                            settings.removeWatchedBundleID(bundleID)
                        }
                    }
                }
            }
        }
    }

    private func addCustomBundleID() {
        let trimmed = newBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withAnimation(EaveMotion.microSpring) {
            settings.addWatchedBundleID(trimmed)
            newBundleID = ""
            showCustomBundleInput = false
        }
    }

    private var notchBridgeCard: some View {
        EaveSettingsCard("Automation") {
            HStack(alignment: .center, spacing: 10) {
                Button {
                    if settings.enableNotchBridge {
                        withAnimation(EaveMotion.microSpring) {
                            showBridgeDetails.toggle()
                        }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 7) {
                            Text("NotchBridge API")
                                .font(.system(size: 13, weight: .regular))
                                .foregroundStyle(.primary)

                            Text("eave://notify")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(EavePalette.pillFill(colorScheme)))
                        }

                        Text("Accept local signals from shell scripts, CLIs, and agent hooks.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Toggle("NotchBridge API", isOn: $settings.enableNotchBridge.animation(EaveMotion.microSpring))
                    .labelsHidden()
                    .toggleStyle(EaveSwitchToggleStyle())
                    .onChange(of: settings.enableNotchBridge) { _, enabled in
                        coordinator.signalHub.syncSettings()
                        if !enabled { showBridgeDetails = false }
                    }

                if settings.enableNotchBridge {
                    Button {
                        withAnimation(EaveMotion.microSpring) {
                            showBridgeDetails.toggle()
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(showBridgeDetails ? 90 : 0))
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                    .help(showBridgeDetails ? "Hide Protocol & Simulator" : "Show Protocol & Simulator")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            if settings.enableNotchBridge && showBridgeDetails {
                EaveCardDivider()
                notchBridgeDetailsContent
                    .transition(.opacity)
            }
        }
    }

    private var notchBridgeDetailsContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("URL Scheme")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                copyButton(isCopied: copiedURL) {
                    copyToClipboard(sampleURL)
                    triggerCopied($copiedURL)
                }
            }

            Text(sampleURL)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.primary.opacity(0.86))
                .textSelection(.enabled)
                .padding(9.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(EavePalette.insetFill(colorScheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(EavePalette.insetBorder(colorScheme), lineWidth: hairline)
                )

            HStack {
                VStack(alignment: .leading, spacing: 1.5) {
                    Text("App notification name")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(NotchBridge.distributedNotificationName.rawValue)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.primary.opacity(0.84))
                        .textSelection(.enabled)
                }
                Spacer()
                copyButton(isCopied: copiedNotif) {
                    copyToClipboard(NotchBridge.distributedNotificationName.rawValue)
                    triggerCopied($copiedNotif)
                }
            }

            HStack(spacing: 7) {
                Button("Test Dot") {
                    if let url = URL(string: "eave://notify?id=demo-dot&symbol=checkmark.circle.fill&accent=%2334C759&url=eave://settings") {
                        coordinator.handleIncomingURL(url)
                    }
                }
                .buttonStyle(EaveSecondaryButtonStyle(compact: true))

                Button("Test Badge") {
                    if let url = URL(string: "eave://notify?id=demo-badge&symbol=bell.fill&badge=3&accent=%23FF453A&url=eave://settings") {
                        coordinator.handleIncomingURL(url)
                    }
                }
                .buttonStyle(EaveSecondaryButtonStyle(compact: true))

                Button("Test Wave") {
                    if let url = URL(string: "eave://notify?id=demo-ambient&mode=ambient&style=wave&symbol=sparkles&accent=%2338BDF8&url=eave://settings") {
                        coordinator.handleIncomingURL(url)
                    }
                }
                .buttonStyle(EaveSecondaryButtonStyle(compact: true))

                Button("Clear") {
                    if let url = URL(string: "eave://clear?id=demo-ambient") {
                        coordinator.handleIncomingURL(url)
                    }
                }
                .buttonStyle(EaveSecondaryButtonStyle(compact: true))

                Spacer()
            }
            .padding(.top, 2)
        }
        .padding(14)
    }

    private func copyButton(isCopied: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 9.5, weight: .medium))
                Text(isCopied ? "Copied" : "Copy")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(isCopied ? .primary : .secondary)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(Color.primary.opacity(isCopied ? 0.11 : 0.05))
            )
        }
        .buttonStyle(EaveTactileButtonStyle(pressedScale: 0.94))
        .animation(EaveMotion.microSpring, value: isCopied)
    }

    private func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func triggerCopied(_ flag: Binding<Bool>) {
        withAnimation(EaveMotion.microSpring) {
            flag.wrappedValue = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation(EaveMotion.hover) {
                flag.wrappedValue = false
            }
        }
    }
}

private struct WatchedAppRow: View {
    let bundleID: String
    let onRemove: () -> Void
    @State private var isHovered = false

    var body: some View {
        let resolved = AppIconService.shared.resolve(
            bundleIdentifier: bundleID,
            fallbackSymbol: "app.fill",
            fallbackAccentHex: nil
        )
        let appName = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .map { $0.deletingPathExtension().lastPathComponent } ?? bundleID

        HStack(spacing: 11) {
            if let img = resolved.image {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 22, height: 22)
            } else {
                Image(systemName: "app")
                    .frame(width: 22, height: 22)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(appName)
                    .font(.system(size: 12.5, weight: .regular))
                    .lineLimit(1)
                Text(bundleID)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Button(role: .destructive) {
                onRemove()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(isHovered ? .primary : .tertiary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.primary.opacity(isHovered ? 0.08 : 0.0)))
            }
            .buttonStyle(EaveTactileButtonStyle(pressedScale: 0.88))
            .accessibilityLabel("Stop watching \(appName)")
            .help("Stop watching \(appName)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
        .onHover { hovering in
            withAnimation(EaveMotion.hover) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - Shortcuts Tab

private struct ShortcutsSettingsTab: View {
    @Environment(\.eaveHairline) private var hairline
    @Environment(\.colorScheme) private var colorScheme
    let coordinator: AppCoordinator
    @State private var errors: [HotKeyAction: String] = [:]

    private func message(for error: AppCoordinator.HotKeyUpdateError) -> String {
        switch error {
        case .missingModifier: "Add ⌘, ⌥ or ⌃"
        case .duplicate(let other): "Already used by \(other.title)"
        case .unavailable: "Taken by another app"
        }
    }

    private func subtitle(for action: HotKeyAction) -> String {
        switch action {
        case .toggleHidden: "Expand or collapse hidden menu bar items inline."
        case .openSearch: "Open the keyboard-first menu bar search palette."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            EavePageHeader(
                title: "Shortcuts",
                subtitle: "Global keyboard shortcuts and a compact reference for clicks and gestures."
            )

            EaveSettingsCard("Global Shortcuts") {
                ForEach(Array(HotKeyAction.allCases.enumerated()), id: \.element.id) { index, action in
                    if index > 0 {
                        EaveCardDivider()
                    }
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(action.title)
                                .font(.system(size: 13, weight: .regular))
                            Text(subtitle(for: action))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 3) {
                            HotKeyRecorderView(
                                combo: coordinator.settings.hotKey(for: action),
                                onRecordingChanged: { coordinator.setHotKeysSuspended($0) }
                            ) { newCombo in
                                withAnimation(EaveMotion.microSpring) {
                                    errors[action] = coordinator.updateHotKey(newCombo, for: action).map(message(for:))
                                }
                            }
                            let displayError = errors[action]
                                ?? (coordinator.hotKeyRegistrationFailures.contains(action)
                                    ? message(for: .unavailable)
                                    : nil)
                            if let error = displayError {
                                Text(error)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.red)
                                    .transition(.opacity)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                }
            }

            EaveSettingsCard("Gestures & Clicks") {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        gestureCell(
                            gesture: "Left-click Eave",
                            description: "Expand or collapse hidden items inline in the menu bar."
                        )
                        Rectangle()
                            .fill(EavePalette.divider(colorScheme))
                            .frame(width: hairline)
                        gestureCell(
                            gesture: "Hover Eave",
                            description: "Reveal hidden items inline or in the floating Second Row."
                        )
                    }

                    EaveCardDivider(leadingInset: 0)

                    HStack(spacing: 0) {
                        gestureCell(
                            gesture: "Right-click icon",
                            description: "In the Second Row, open an app's menu bar menu directly."
                        )
                        Rectangle()
                            .fill(EavePalette.divider(colorScheme))
                            .frame(width: hairline)
                        gestureCell(
                            gesture: "⌘ + Drag icon",
                            description: "Show the • divider, then ⌘-drag icons to its left to hide them."
                        )
                    }
                }
            }

            HStack {
                RestoreDefaultsButton(title: "Restore Defaults") {
                    coordinator.resetHotKeysToDefaults()
                    errors.removeAll()
                }
                Spacer()
            }
        }
    }

    private func gestureCell(gesture: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            EaveKeycap(label: gesture, fontSize: 10.5, horizontalPadding: 7, verticalPadding: 3)
            Text(description)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
