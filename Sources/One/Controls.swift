import SwiftUI

// Paper's own controls, so no part of Bindle falls back to stock macOS grey and blue.
// Menus, tooltips, scroll bars and Quick Look stay system: they're the Mac's, not Bindle's.

extension Paper {
    /// Good news (a file that's kept, a safe clean-up) and a heads-up (a full disk, "your call").
    static let positive = Color(light: 0x3E7B4C, dark: 0x8CCB98)
    static let warning = Color(light: 0xB5541E, dark: 0xF0A050)
    /// Filled controls with a white mark on them (ticks, a chosen segment). By night `accent` is amber, too light to
    /// carry white, so these take the asset catalogue's terracotta, which stays deep in both modes.
    static let fill = Color.accentColor
}

/// A hairline, in place of the system's grey Divider.
struct Rule: View {
    var vertical = false
    var body: some View {
        Rectangle().fill(Paper.line).frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
    }
}

/// Choose one of a few: a paper chip slides along a soft track.
struct Segmented<Value: Hashable>: View {
    struct Option { let label: String; var icon: String? = nil; let value: Value }
    let options: [Option]
    @Binding var selection: Value
    @Namespace private var chip

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i], on = option.value == selection
                Button { selection = option.value } label: {
                    Group {
                        if let icon = option.icon { Image(systemName: icon).frame(width: 18) } else { Text(option.label) }
                    }
                    .font(.system(size: 12, weight: on ? .semibold : .medium))
                    .foregroundStyle(on ? Paper.ink : .secondary)
                    .padding(.horizontal, option.icon == nil ? 12 : 6).frame(height: 24)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Paper.field)
                                .shadow(color: .black.opacity(0.10), radius: 1.5, y: 1)
                                .matchedGeometryEffect(id: "chip", in: chip)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(option.icon == nil ? "" : option.label)
                .accessibilityLabel(option.label)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Paper.line, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .animation(.easeOut(duration: 0.2), value: selection)
        .fixedSize()
    }
}

/// The quiet button beside an InkStyle one: ink text on a soft paper tint.
struct QuietStyle: ButtonStyle {
    var small = false
    func makeBody(configuration: Configuration) -> some View { Quiet(configuration: configuration, small: small) }

    private struct Quiet: View {
        let configuration: Configuration
        let small: Bool
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .font(.system(size: small ? 12 : 13, weight: .medium))
                .foregroundStyle(Paper.ink)
                .padding(.horizontal, small ? 10 : 14).frame(height: small ? 24 : 32)
                .background(Paper.line, in: RoundedRectangle(cornerRadius: small ? 7 : 10, style: .continuous))
                .opacity(enabled ? 1 : 0.4)
                .contentShape(Rectangle())
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

/// A Paper tick box: a soft square that fills terracotta with a white tick.
struct PaperCheck: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Check(configuration: configuration) }

    private struct Check: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            let on = configuration.isOn
            Button { configuration.isOn.toggle() } label: {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(on ? Paper.fill : Paper.field)
                    .overlay(RoundedRectangle(cornerRadius: 4.5, style: .continuous).strokeBorder(on ? .clear : Paper.ink.opacity(0.28)))
                    .overlay {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                            .scaleEffect(on ? 1 : 0.5).opacity(on ? 1 : 0)
                    }
                    .frame(width: 16, height: 16)
                    .opacity(enabled ? 1 : 0.4)
                    .animation(.spring(duration: 0.2, bounce: 0.3), value: on)
            }
            .buttonStyle(PressStyle())
            .accessibilityValue(on ? "On" : "Off")
        }
    }
}

/// Working on it: an amber arc turning, in place of the grey system spinner.
struct Spinner: View {
    var size: CGFloat = 14
    @State private var turning = false
    var body: some View {
        Circle().trim(from: 0, to: 0.7)
            .stroke(Paper.accent, style: StrokeStyle(lineWidth: max(1.5, size / 8), lineCap: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(turning ? 360 : 0))
            .animation(.linear(duration: 0.8).repeatForever(autoreverses: false), value: turning)
            .onAppear { turning = true }
            .accessibilityLabel("Working")
    }
}

/// How far along: an accent bar in a soft track, in place of the system progress bar.
struct Bar: View {
    let value: Double
    var tint = Paper.accent
    var body: some View {
        Capsule().fill(Paper.line)
            .overlay(alignment: .leading) {
                GeometryReader { g in Capsule().fill(tint).frame(width: max(6, g.size.width * min(max(value, 0), 1))) }
            }
            .frame(height: 6)
            .accessibilityValue("\(Int(value * 100)) percent")
    }
}

/// A small coloured label: "Kept", "Safe", "Your call".
struct Badge: View {
    let text: String
    let tint: Color
    var body: some View {
        Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(tint.opacity(0.13), in: Capsule())
    }
}

/// Save Tabs as Workspace: a Paper sheet in place of a system alert.
struct SaveWorkspace: View {
    let browser: Browser
    @AppStorage("workspaces") private var json = "[]"
    @State private var name = ""
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    private var tabs: [Start] { browser.window.map(Windows.tabs(of:)) ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Mascot(size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Save \(plural(tabs.count, "tab")) as a workspace").font(.serif(19))
                    Text("Reopen it any time from the Workspaces menu.").font(.system(size: 13)).foregroundStyle(.secondary)
                }
            }
            TextField("Name, like \u{201C}Client work\u{201D}", text: $name)
                .textFieldStyle(.plain).font(.system(size: 14))
                .padding(.horizontal, 12).frame(height: 36)
                .background(Paper.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(focused ? Paper.accent.opacity(0.6) : Paper.line))
                .focused($focused)
                .onSubmit(save)
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(QuietStyle()).keyboardShortcut(.cancelAction)
                Button("Save", action: save).buttonStyle(InkStyle()).keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 400)
        .background(Paper.pane)
        .onAppear {
            name = tabs.first.map { URL(fileURLWithPath: $0.path).lastPathComponent } ?? ""
            focused = true
        }
    }

    /// Saving under a name that exists replaces it.
    private func save() {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        json = Workspace.encode(Workspace.load(json).filter { $0.name != name } + [Workspace(name: name, tabs: tabs)])
        browser.toast = Toast(text: "Saved \u{201C}\(name)\u{201D}")
        dismiss()
    }
}
