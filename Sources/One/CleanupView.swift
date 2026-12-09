import SwiftUI

/// ⇧⌘K: what can go, why, and one button to move it to the Trash (with Undo).
struct CleanupView: View {
    let browser: Browser
    @State private var model = CleanupModel()
    @State private var hereOnly = false
    @State private var selected: Finding.Kind?
    @State private var undo: (text: String, restore: () -> Void)?
    @Environment(\.dismiss) private var dismiss

    private var roots: [URL] { hereOnly ? [browser.url] : Cleanup.homeRoots }
    private var current: Finding? { model.findings?.first { $0.kind == selected } ?? model.findings?.first }
    private var total: Int64 { model.findings?.reduce(0) { $0 + $1.bytes } ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rule()
            Group {
                if let findings = model.findings {
                    if findings.isEmpty {
                        Note(mood: .happy, title: "All tidy", text: "No duplicates or clutter found.")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        HStack(spacing: 0) {
                            cards(findings).frame(width: 250)
                            Rule(vertical: true)
                            if let current { FindingDetail(finding: current, model: model, browser: browser, close: { dismiss() }) }
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        Mascot(size: 56, mood: .calm)
                        Text("Having a look around\u{2026}").font(.serif(19))
                        Text(model.status).foregroundStyle(.secondary).monospacedDigit()
                        Spinner(size: 16)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
            if current != nil || undo != nil { Rule(); footer(current) }
        }
        .frame(width: 880, height: 600)
        .background(Paper.pane)
        // A sheet doesn't inherit the window's tint. Filled controls (the scan picker, ticked boxes) take the asset's
        // accent: by night Paper.accent is amber, too light to carry their white labels and ticks.
        .tint(Color.accentColor)
        .task(id: hereOnly) { model.scan(roots) }
        .onDisappear { model.cancel() }
        .animation(.easeOut(duration: 0.2), value: model.findings)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Clean Up").font(.serif(26))
                Text(model.findings == nil ? "Scanning…" : total > 0 ? "Up to \(bytes(total)) can be freed" : "Nothing to free")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            Segmented(options: [.init(label: "Your folders", value: false), .init(label: browser.url.lastPathComponent, value: true)],
                      selection: $hereOnly)
                .help("Your folders: Desktop, Documents, Downloads, Pictures, Movies, Music")
            Button("Done") { dismiss() }.buttonStyle(QuietStyle(small: true)).keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
    }

    private func cards(_ findings: [Finding]) -> some View {
        ScrollView {
          VStack(spacing: 4) {
            ForEach(findings) { f in
              Button { selected = f.kind; undo = nil } label: {
                HStack(spacing: 10) {
                    Image(systemName: f.icon)
                        .frame(width: 30, height: 30)
                        .foregroundStyle(.white)
                        .background(f.safe ? Color(hsl: 140, light: (0.35, 0.45), dark: (0.30, 0.40)) : Color(hsl: 30, light: (0.70, 0.52), dark: (0.60, 0.50)),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.title).fontWeight(.medium)
                        Text("\(plural(f.kind == .duplicates ? f.files.count - f.groups.count : f.files.count)) · \(bytes(f.bytes))")
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Spacer()
                    Badge(text: f.safe ? "Safe" : "Your call", tint: f.safe ? Paper.positive : Paper.warning)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(f.kind == current?.kind ? Paper.selection : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(Rectangle())
              }
              .buttonStyle(PressStyle())
              .accessibilityAddTraits(f.kind == current?.kind ? .isSelected : [])
            }
          }
          .padding(10)
        }
        .background(Paper.card.opacity(0.6))
    }

    /// Also shown after the last card is cleared, so Undo stays reachable.
    private func footer(_ finding: Finding?) -> some View {
        let picked = finding?.files.filter { model.marked.contains($0.url) } ?? []
        return HStack(spacing: 12) {
            if let undo {
                Text(undo.text).foregroundStyle(.secondary)
                Button("Undo") { undo.restore(); self.undo = nil; model.scan(roots) }
                    .buttonStyle(PressStyle()).fontWeight(.semibold).foregroundStyle(Paper.accent)
            } else {
                Text(picked.isEmpty ? "Tick files to remove them" : "\(plural(picked.count)) selected · \(bytes(picked.reduce(0) { $0 + $1.size }))")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            Button {
                // Whatever card it comes from, never the last copy of a duplicate: a file can sit on two cards at once.
                var urls = Set(picked.map(\.url))
                var kept = 0
                for group in model.findings?.first(where: { $0.kind == .duplicates })?.groups ?? [] where group.allSatisfy({ urls.contains($0.url) }) {
                    urls.remove(group[0].url)
                    kept += 1
                }
                guard let restore = browser.trash(Array(urls)) else { return }
                undo = ("Moved \(plural(urls.count)) to Trash" + (kept > 0 ? ", kept one copy of \(plural(kept, "duplicate"))" : ""), restore)
                model.remove(urls)
            } label: {
                Text("Move to Trash")
            }
            .buttonStyle(InkStyle())
            .disabled(picked.isEmpty)
        }
        .padding(.horizontal, 20).frame(height: 48)
    }
}

private struct FindingDetail: View {
    let finding: Finding
    @Bindable var model: CleanupModel
    let browser: Browser
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(finding.reason).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 16)
                    Button("Select All") {
                        finding.groups.forEach { g in
                            if keepsFirst { model.marked.remove(g[0].url) }
                            g.dropFirst(keepsFirst ? 1 : 0).forEach { model.marked.insert($0.url) }
                        }
                    }
                    .buttonStyle(QuietStyle(small: true))
                    Button("None") { finding.files.forEach { model.marked.remove($0.url) } }
                        .buttonStyle(QuietStyle(small: true))
                }

                ForEach(Array(finding.groups.enumerated()), id: \.offset) { _, group in
                    VStack(alignment: .leading, spacing: 2) {
                        if keepsFirst {
                            Text("\(group[0].url.lastPathComponent)  ·  \(group.count) copies of \(bytes(group[0].size))")
                                .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                .padding(.horizontal, 8).padding(.bottom, 2)
                        }
                        ForEach(group) { file in row(file, group: group) }
                    }
                }
            }
            .padding(20)
        }
    }

    private var keepsFirst: Bool { finding.kind == .duplicates }

    private func row(_ file: FileInfo, group: [FileInfo]) -> some View {
        let on = model.marked.contains(file.url)
        // Never let every copy of a duplicate go: the last unticked copy can't be ticked.
        let lastCopy = keepsFirst && !on && group.filter { !model.marked.contains($0.url) }.count == 1
        return HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { on }, set: { if $0 { model.marked.insert(file.url) } else { model.marked.remove(file.url) } }))
                .toggleStyle(PaperCheck()).labelsHidden().disabled(lastCopy)
            Thumb(url: file.url, side: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(file.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text(file.url.deletingLastPathComponent().friendlyPath).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.head)
            }
            Spacer(minLength: 8)
            if lastCopy {
                Badge(text: "Kept", tint: Paper.positive)
            }
            Text(bytes(file.size)).monospacedDigit().foregroundStyle(.secondary).frame(width: 70, alignment: .trailing)
            Text((file.added ?? file.modified).formatted(date: .abbreviated, time: .omitted))
                .foregroundStyle(.tertiary).frame(width: 90, alignment: .trailing)
            Button { browser.go(file.url.deletingLastPathComponent(), select: file.url); close() } label: {
                Image(systemName: "arrow.forward.circle")
            }
            .buttonStyle(PressStyle()).foregroundStyle(.secondary).help("Show in Bindle")
        }
        .font(.callout)
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(on ? Paper.selection : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
