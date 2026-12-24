import SwiftUI

/// File › Profile › New Profile… and Settings › Profiles › New Profile…: names a profile
/// that starts as a copy of the current one, then switches to it.
struct NewProfileSheet: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("New Profile")
                .font(.inter(16, .medium))
                .foregroundStyle(Theme.textBright)
            Text("It starts with the settings of “\(settings.activeProfile.name)”. Changes you make while it's selected are kept for this profile only.")
                .font(.inter(13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                Text("Name")
                    .font(.inter(14))
                    .foregroundStyle(Theme.textSecondary)
                TextField("Movies, Shows, Music…", text: $name)
                    .accessibilityIdentifier("profile.name")
                    .textFieldStyle(.plain)
                    .font(.inter(14))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(Theme.well, in: .rect(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.panel))
                    .focused($isFocused)
                    .onSubmit(create)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 12)
                Button(action: create) {
                    Text("Create")
                        .font(.inter(14, .semibold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 20)
                        .frame(height: 32)
                        .background(Theme.accent.opacity(isNameEmpty ? 0.4 : 1), in: .rect(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .disabled(isNameEmpty)
                .accessibilityIdentifier("profile.create")
            }
        }
        .padding(24)
        .frame(width: 460)
        .background(Theme.bar)
        .onAppear { isFocused = true }
    }

    private var isNameEmpty: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func create() {
        guard !isNameEmpty else { return }
        settings.createProfile(named: name)
        dismiss()
    }
}

/// The Figma's "Profile (Movies)" submenu: pick a profile, or make a new one.
struct ProfileMenu: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(Navigation.self) private var navigation
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Menu("Profile (\(settings.activeProfile.name))") {
            Picker("Profile", selection: Binding(get: { settings.activeProfileID }, set: { settings.switchToProfile($0) })) {
                ForEach(settings.profiles) { profile in
                    Text(profile.name).tag(profile.id)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button("New Profile…") { navigation.isCreatingProfile = true }
            Button("Manage Profiles…") {
                UserDefaults.standard.set(SettingsView.Pane.profiles.rawValue, forKey: "settingsPane")
                openSettings()
            }
        }
    }
}
