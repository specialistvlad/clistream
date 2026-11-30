import SwiftUI

struct DesktopSidebar: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var state: DesktopSelection
  let flat: Bool
  @Environment(\.openWindow) private var openWindow
  @Environment(\.colorScheme) private var appearance
  @State private var collapsed = Set<String>()

  private func matches(_ server: ServerProfile) -> [WorkspaceSession] {
    (workspace.rows[server.id] ?? [])
      .filter { state.query.isEmpty || $0.Name.localizedCaseInsensitiveContains(state.query) }
      .sorted { ($0.Name, $0.id) < ($1.Name, $1.id) }
      .map { WorkspaceSession(server: server, item: $0) }
  }
  private func expanded(_ key: String) -> Binding<Bool> {
    Binding(get: { !collapsed.contains(key) || !state.query.isEmpty }, set: {
      if $0 { collapsed.remove(key) } else { collapsed.insert(key) }
    })
  }
  var body: some View {
    List(selection: Binding(get: { state.selection }, set: { value in
      guard state.renaming == nil else { return }
      switch value {
      case .session(let id):
        if let row = workspace.sessions.first(where: { $0.id == id }) { state.activate(row) }
      case .server, .none: state.selection = value
      }
    })) {
      if workspace.profiles.isEmpty {
        Text("Add a server to see its CLI apps.").foregroundStyle(.secondary)
      }
      ForEach(workspace.profiles) { server in
        let rows = matches(server)
        if state.query.isEmpty || !rows.isEmpty {
          if flat {
            serverRow(server).tag(SidebarSelection.server(server.id))
            contents(server, rows: rows)
          } else {
            DisclosureGroup(isExpanded: expanded(server.id)) {
              contents(server, rows: rows)
            } label: {
              serverRow(server)
            }
            .tag(SidebarSelection.server(server.id))
          }
        }
      }
    }
    .listStyle(.sidebar)
    .accessibilityIdentifier("workspace-servers-list")
    .onKeyPress(.return) {
      guard state.renaming == nil, case .server(let id) = state.selection,
        let server = workspace.profiles.first(where: { $0.id == id }) else { return .ignored }
      state.rename(server)
      return .handled
    }
  }

  @ViewBuilder private func contents(_ server: ServerProfile, rows: [WorkspaceSession]) -> some View {
    let offline = !(workspace.errors[server.id] ?? "").isEmpty
    if offline {
      if workspace.revoked(server) {
        Button("Pair Again…") { state.pair("") }
          .buttonStyle(.borderless).accessibilityIdentifier("repair-server")
      } else {
        Button("Retry") { workspace.retry(server) }.buttonStyle(.borderless)
          .disabled(workspace.serverWork[server.id] != nil).accessibilityIdentifier("retry-server")
      }
    }
    if !offline && workspace.serverWork[server.id] == nil && workspace.rows[server.id]?.isEmpty == true {
      Text("No active sessions").foregroundStyle(.secondary)
    }
    if !offline || workspace.revoked(server) { leaves(rows) }
  }

  private func serverRow(_ server: ServerProfile) -> some View {
    let unavailable = !(workspace.errors[server.id] ?? "").isEmpty
    return DesktopServerRow(server: server, state: state, workspace: workspace,
      progress: workspace.serverWork[server.id],
      connectionStatus: unavailable ? (workspace.revoked(server) ? "Access revoked" : "Offline") : nil)
  }

  private func leaves(_ rows: [WorkspaceSession]) -> some View {
    ForEach(rows) { row in
      let item = row.item
      let revoked = workspace.revoked(row.server)
      let duplicates = workspace.rows[row.server.id]?.filter { $0.Name == item.Name } ?? []
      HStack {
        Image(systemName: "terminal")
          .foregroundStyle(item.running && !revoked ? Color.accentColor : DesktopStatusColor.stopped(appearance))
        Text(item.Name)
        Spacer()
        if let message = workspace.sessionWork[row.id] ?? (state.isOpening(row) ? "Opening window…" : nil) {
          ActionProgress(message)
        } else if !revoked {
          let status = !item.running ? item.exitCode.map { "Exit " + String($0) } ?? "Stopped"
            : (item.revision ?? 0) == 0 ? "Attach only" : nil
          let sameHost = duplicates.filter { $0.Host == item.Host }.count > 1
          let differentHost = duplicates.contains { $0.Host != item.Host }
          let caption = [status, sameHost ? String(item.id.prefix(8)) : nil, differentHost ? item.Host : nil]
            .compactMap { $0 }.joined(separator: " · ")
          if !caption.isEmpty { Text(caption).font(.caption).foregroundStyle(.secondary) }
        }
      }
      .tag(SidebarSelection.session(row.id))
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("session-" + item.id)
      .contentShape(Rectangle())
      .contextMenu {
        let busy = workspace.sessionWork[row.id] != nil || workspace.existingTerminal(row)?.attachmentProgress != nil
        Button("Open in New Tab") { state.open(row, tab: true, using: openWindow) }.disabled(state.isOpening(row))
        Button("Open in New Window") { state.open(row, tab: false, using: openWindow) }.disabled(state.isOpening(row))
        if !busy && !revoked && (item.revision ?? 0) > 0 {
          Divider()
          desktopMenuButton(item.running ? "Restart" : "Start", symbol: item.running ? "arrow.counterclockwise" : "play.fill") {
            state.perform(item.running ? .restart : .start, on: row, using: openWindow)
          }
          if item.running {
            desktopMenuButton("Stop", symbol: "stop") { state.perform(.stop, on: row, using: openWindow) }
          }
          if item.editable == true {
            desktopMenuButton("Edit Arguments…", symbol: "pencil") { state.perform(.edit, on: row, using: openWindow) }
          }
        }
        if !busy, item.Mode == "pipe", let terminal = workspace.existingTerminal(row), terminal.attached, !terminal.eofSent, !terminal.eofPending {
          desktopMenuButton("Send EOF", symbol: "text.append") { state.perform(.eof, on: row, using: openWindow) }
        }
        if !busy && (revoked || (item.running && workspace.existingTerminal(row)?.attached != true)) {
          desktopMenuButton("Reconnect", symbol: "arrow.clockwise") { state.perform(.reconnect, on: row, using: openWindow) }
        }
        Divider()
        if !busy && !revoked && item.workspace == true {
          desktopMenuButton("Show in Finder", symbol: "folder") { state.perform(.finder, on: row, using: openWindow) }
        }
        desktopMenuButton("Show Ports", symbol: "sidebar.right") { state.perform(.ports, on: row, using: openWindow) }
      }
    }
  }
}

/// A native toolbar search field keeps its cancel button and search accessibility role.
struct DesktopSearchField: NSViewRepresentable {
  @Binding var query: String
  final class Coordinator: NSObject, NSSearchFieldDelegate {
    var field: DesktopSearchField
    init(_ field: DesktopSearchField) { self.field = field }
    func controlTextDidChange(_ notification: Notification) {
      if let control = notification.object as? NSSearchField { field.query = control.stringValue }
    }
    @objc func submit(_ control: NSSearchField) { field.query = control.stringValue }
  }
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeNSView(context: Context) -> NSSearchField {
    let view = NSSearchField()
    view.placeholderString = "Search"
    view.delegate = context.coordinator
    view.target = context.coordinator
    view.action = #selector(Coordinator.submit(_:))
    view.sendsSearchStringImmediately = true
    view.setAccessibilityLabel("Search CLIs")
    view.setAccessibilityIdentifier("workspace-search")
    return view
  }
  func updateNSView(_ view: NSSearchField, context: Context) {
    context.coordinator.field = self
    if view.stringValue != query { view.stringValue = query }
  }
}
