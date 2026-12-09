import Foundation
import Testing
@testable import Bindle

/// Workspaces survive a save and load; windows saved before split panes existed still open.
@Test func workspacesRoundTrip() throws {
    let ws = [Workspace(name: "Client work", tabs: [Start(path: "/Users"), Start(path: "/tmp", right: "/Applications")])]
    let back = Workspace.load(Workspace.encode(ws))
    #expect(back == ws)
    #expect(back[0].tabs[1].right == "/Applications")
    let old = try JSONDecoder().decode(Start.self, from: Data(#"{"path":"/Users","id":"\#(UUID())"}"#.utf8))
    #expect(old.right == nil)
    #expect(Workspace.load("not json").isEmpty)
}
