import AppKit
import SwiftUI

/// The Figma's onboarding: welcome with a media folder, theme and colour, then the basic
/// keyboard shortcuts. Shown once on a new install; Help › Welcome to Cone Player
/// shows it again.
struct OnboardingView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(MediaLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case 0: welcome
                case 1: themeAndColor
                default: shortcuts
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack {
                StepDots(count: 3, current: step)
                Spacer()
                if step > 0 {
                    Button("Back") { step -= 1 }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 12)
                        .accessibilityIdentifier("onboarding.back")
                }
                Button {
                    if step == 2 { finish() } else { step += 1 }
                } label: {
                    Text(step == 2 ? "Finish" : "Next")
                        .font(.inter(14, .semibold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 18)
                        .frame(height: 32)
                        .background(Theme.accent, in: .rect(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("onboarding.next")
            }
        }
        .padding(32)
        .frame(width: 720, height: 520)
        .background(Theme.bar)
        .onDisappear { settings.hasSeenOnboarding = true }
    }

    private func finish() {
        settings.hasSeenOnboarding = true
        dismiss()
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 18) {
            Spacer()
            Image("ConeMark")
                .resizable()
                .scaledToFit()
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)
            Text("Welcome to Cone Player")
                .font(.inter(24, .medium))
                .foregroundStyle(Theme.textBright)
                .accessibilityIdentifier("onboarding.title")
            Text("Cone Player plays almost any video or audio file, network streams and the media shared on your network. It's built on VLC.")
                .font(.inter(14))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                Text("Your library shows Movies and Music. Add another folder to get started with:")
                    .font(.inter(13))
                    .foregroundStyle(Theme.textSecondary)
                HStack {
                    Text(library.customFolders.last.map { ($0.path as NSString).abbreviatingWithTildeInPath } ?? L("No folder added"))
                        .font(.inter(13))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                        .background(Theme.well, in: .rect(cornerRadius: 6))
                    Button("Browse…", action: chooseFolder)
                        .accessibilityIdentifier("onboarding.browse")
                }
            }
            .frame(maxWidth: 520)
            Spacer()
        }
    }

    private var themeAndColor: some View {
        @Bindable var settings = settings
        return VStack(spacing: 28) {
            Spacer()
            Text("Select your preferred theme and color.")
                .font(.inter(18, .medium))
                .foregroundStyle(Theme.textBright)
            HStack(spacing: 24) {
                ForEach([SettingsStore.Appearance.light, .dark, .system], id: \.self) { appearance in
                    ThemeTile(appearance: appearance, isSelected: settings.appearance == appearance) {
                        settings.appearance = appearance
                    }
                }
            }
            AccentSwatches(selection: $settings.accentColor, size: 28)
            Text("You can change both in Settings › Interface.")
                .font(.inter(12))
                .foregroundStyle(Theme.textMuted)
            Spacer()
        }
    }

    private var shortcuts: some View {
        let actions: [[ShortcutAction]] = [
            [.playPause], [.jumpBack, .jumpForward], [.previous, .next], [.toggleFullScreen],
            [.volumeUp, .volumeDown], [.mute], [.record], [.find], [.openFile],
        ]
        return VStack(spacing: 22) {
            Spacer()
            Text("Learn the basic keyboard shortcuts.")
                .font(.inter(18, .medium))
                .foregroundStyle(Theme.textBright)
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                ForEach(actions, id: \.self) { group in
                    GridRow {
                        Text(group.map(\.title).joined(separator: " / "))
                            .font(.inter(14))
                            .foregroundStyle(Theme.textPrimary)
                        HStack(spacing: 6) {
                            ForEach(group) { action in
                                KeyLabel(text: settings.shortcuts.shortcut(for: action)?.displayString ?? "—")
                            }
                        }
                    }
                }
            }
            Text("Change them in Settings › Controls. The menus show them too.")
                .font(.inter(12))
                .foregroundStyle(Theme.textMuted)
            Spacer()
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = L("Add Folder")
        if panel.runModal() == .OK, let url = panel.url {
            library.addFolder(url)
        }
    }
}

/// Light, Dark or System, drawn as a small window in that appearance.
private struct ThemeTile: View {
    let appearance: SettingsStore.Appearance
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    switch appearance {
                    case .light: Color(hex: 0xE8E8E8)
                    case .dark: Color(hex: 0x1B1B1B)
                    case .system:
                        LinearGradient(stops: [.init(color: Color(hex: 0xE8E8E8), location: 0.5),
                                               .init(color: Color(hex: 0x1B1B1B), location: 0.5)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
                .frame(width: 96, height: 72)
                .clipShape(.rect(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(isSelected ? Theme.accent : Theme.separator, lineWidth: isSelected ? 3 : 1))
                Text(appearance.title)
                    .font(.inter(13))
                    .foregroundStyle(isSelected ? Theme.textBright : Theme.textSecondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(appearance.title) theme")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("onboarding.theme.\(appearance.rawValue)")
    }
}

/// A row of the nine accent colours; the chosen one has a ring.
struct AccentSwatches: View {
    @Binding var selection: AccentColor
    var size: CGFloat = 20

    var body: some View {
        HStack(spacing: size * 0.6) {
            ForEach(AccentColor.allCases) { color in
                Button { selection = color } label: {
                    Circle()
                        .fill(Color(hex: color.hex))
                        .frame(width: size, height: size)
                        .padding(3)
                        .overlay(Circle().strokeBorder(selection == color ? Theme.textBright : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .help(color.name)
                .accessibilityLabel(color.name)
                .accessibilityAddTraits(selection == color ? .isSelected : [])
                .accessibilityIdentifier("accent.\(color.rawValue)")
            }
        }
    }
}

private struct KeyLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.inter(13, .medium).monospacedDigit())
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 8)
            .frame(minWidth: 34, minHeight: 26)
            .background(Theme.well, in: .rect(cornerRadius: 5))
    }
}

private struct StepDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == current ? Theme.accent : Theme.separator)
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(current + 1) of \(count)")
    }
}
