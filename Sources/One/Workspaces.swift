import SwiftUI

/// A named set of tabs, each a folder and, if it was split, the folder in its second pane.
struct Workspace: Codable, Hashable {
    var name: String
    var tabs: [Start]

    static func load(_ json: String) -> [Workspace] { (try? JSONDecoder().decode([Workspace].self, from: Data(json.utf8))) ?? [] }
    static func encode(_ list: [Workspace]) -> String { String(decoding: (try? JSONEncoder().encode(list)) ?? Data("[]".utf8), as: UTF8.self) }
}

/// The Workspaces menu: save the front window's tabs under a name, reopen them with ⌃1…⌃9.
struct WorkspaceMenu: View {
    let browser: Browser?
    @AppStorage("workspaces") private var json = "[]"
    private var list: [Workspace] { Workspace.load(json) }

    var body: some View {
        Button("Save Tabs as Workspace…") { save() }
            .keyboardShortcut("s", modifiers: [.control, .command])
            .disabled(browser?.window == nil)
        if !list.isEmpty {
            Divider()
            ForEach(Array(list.enumerated()), id: \.element.name) { i, ws in
                let button = Button("\(ws.name)  (\(plural(ws.tabs.count, "tab")))") { Windows.open(ws) }
                if i < 9 { button.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .control) } else { button }
            }
            Divider()
            Menu("Remove") {
                ForEach(list, id: \.name) { ws in Button(ws.name) { json = Workspace.encode(list.filter { $0.name != ws.name }) } }
            }
        }
    }

    /// Asks for a name in a Paper sheet (SaveWorkspace); saving under a name that exists replaces it.
    private func save() { browser?.savingWorkspace = true }
}
