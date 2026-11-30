import Combine
import SwiftUI

/// These are the three app-drawn status colors in the approved Mac design.
enum DesktopStatusColor {
  static func connected(_ appearance: ColorScheme) -> Color {
    appearance == .dark ? Color(red: 48/255, green: 209/255, blue: 88/255)
      : Color(red: 40/255, green: 200/255, blue: 64/255)
  }
  static func stopped(_ appearance: ColorScheme) -> Color {
    Color(white: appearance == .dark ? 108/255 : 166/255)
  }
  static func warning(_ appearance: ColorScheme) -> Color {
    appearance == .dark ? Color(red: 1, green: 193/255, blue: 46/255)
      : Color(red: 245/255, green: 163/255, blue: 0)
  }
}

struct DesktopTerminal: View {
  let row: WorkspaceSession
  @ObservedObject var workspace: Workspace
  @ObservedObject var connection: Connection
  @ObservedObject var state: DesktopSelection
  let actions: DesktopContext
  @Environment(\.colorScheme) private var appearance

  static func latency(_ sample: Int64) -> String {
    sample < 1000 ? "<1 ms" : String(Int((Double(sample) / 1000).rounded())) + " ms"
  }
  var body: some View {
    let item = row.item
    let online = !actions.revoked && (connection.attached || !item.running && workspace.errors[row.server.id] == "")
    VStack(spacing: 0) {
      Group {
        if !item.running {
          ScrollView([.vertical, .horizontal]) {
            Text(String(decoding: connection.stdout, as: UTF8.self))
              .font(.system(.body, design: .monospaced)).textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        } else if connection.selected != nil {
          LiveTerminal(connection: connection, suppressCursor: actions.revoked, allowsAutomaticSizing: !state.ports)
            .id(connection.renderID)
        } else { Color.clear }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .padding(.horizontal, 16).padding(.vertical, 10)
      .background(Color(nsColor: .textBackgroundColor))
      if let message = workspace.sessionWork[row.id] ?? connection.attachmentProgress
        ?? (connection.gridPending ? "Updating shared terminal…" : connection.eofPending ? "Sending EOF…" : nil) {
        ActionProgress(message).padding(8)
      }
      if let error = connection.gridError {
        Text(error).font(.callout).foregroundStyle(.secondary).padding(6)
      }
      if actions.revoked {
        strip(symbol: "exclamationmark.triangle.fill", warning: true,
          text: "This device’s access to " + row.server.name + " was revoked. Pair again with a fresh invitation.",
          action: "Pair Again…") { state.pair("") }
      } else if !item.running {
        let message = item.exitCode.map { "Exited with status " + String($0) } ?? "Stopped"
        strip(symbol: "stop", warning: false, text: message + " · showing the last run’s output", action: "Start", edit: row.item.editable == true ? { actions.perform(.edit) } : nil) {
          actions.perform(.start)
        }
      } else if !connection.status.isEmpty {
        Text(connection.status).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
      }
      Divider()
      HStack(spacing: 6) {
        Circle().fill(online ? DesktopStatusColor.connected(appearance) : DesktopStatusColor.stopped(appearance))
          .frame(width: 8, height: 8).accessibilityHidden(true)
        DesktopConnectionStatus(workspace: workspace, server: row.server.id, online: online)
        Spacer()
        Text((connection.attached && item.running ? connection.grid?.label : nil)
          ?? ((item.Mode == "pipe" ? "Pipe" : "PTY") + (item.running ? "" : " · Stopped")))
          .accessibilityIdentifier("terminal-grid-status")
      }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12).frame(minHeight: 26)
    }
    .onReceive(connection.focusInput) { connection.focusTerminal() }
    .onChange(of: item.ID) { previous, next in
      // A different client can replace the child while this window watches it.
      if let selected = connection.selected, selected.ID == previous && next != previous {
        workspace.activate(row)
      }
    }
  }
  private func strip(symbol: String, warning: Bool, text: String, action: String, edit: (() -> Void)? = nil, perform: @escaping () -> Void) -> some View {
    VStack(spacing: 0) {
      Divider()
      HStack {
        Image(systemName: symbol).foregroundStyle(warning ? DesktopStatusColor.warning(appearance) : Color.secondary)
        Text(text)
        Spacer()
        Button(action, action: perform).controlSize(.small).disabled(actions.busy)
        if let edit {
          Button("Edit Arguments…", systemImage: "pencil", action: edit).controlSize(.small).disabled(actions.busy)
        }
      }.font(.callout).padding(.horizontal, 16).padding(.vertical, 6)
    }
  }
}

private struct DesktopConnectionStatus: View {
  let workspace: Workspace
  let server: String
  let online: Bool
  @State private var latency: String?

  var body: some View {
    Text(online ? "Connected" + (latency.map { " · " + $0 } ?? "") : "Disconnected")
      .accessibilityIdentifier("desktop-session-status")
      .onReceive(workspace.latencySamples.map { $0[server].map(DesktopTerminal.latency) }.removeDuplicates()) {
        latency = $0
      }
  }
}

struct DesktopPorts: View {
  @Environment(\.openURL) private var openURL
  @ObservedObject var connection: Connection
  let item: SessionInfo
  var body: some View {
    Form {
      Section {
        ForEach((item.Ports ?? [:]).keys.sorted(), id: \.self) { name in
          VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(get: { connection.forwarding[name] != nil }, set: { enabled in
              Task { await connection.setForward(name, enabled: enabled, item: item) }
            })) {
              VStack(alignment: .leading) {
                Text(name)
                Text([item.Ports?[name]?.uppercased(), item.PortAddresses?[name]].compactMap { $0 }.joined(separator: " · "))
                  .font(.caption).foregroundStyle(.secondary)
              }
            }
            .toggleStyle(.switch).controlSize(.mini)
            .disabled(!connection.attached || connection.changingForwards.contains(name)).accessibilityIdentifier("forward-" + name)
            if connection.changingForwards.contains(name) {
            ActionProgress(connection.forwarding[name] == nil ? "Opening forward…" : "Closing forward…")
          }
          if let error = connection.forwardErrors[name] {
            Text(error).font(.caption).foregroundStyle(.red)
          }
          if let address = connection.forwarding[name], !connection.changingForwards.contains(name) {
              HStack {
                Text(address).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                  .accessibilityIdentifier("forward-address-" + name)
                Spacer()
                Button("Copy") {
                  NSPasteboard.general.clearContents()
                  NSPasteboard.general.setString(address, forType: .string)
                }.controlSize(.small)
                if let url = ForwardLink.url(protocolName: item.Ports?[name], address: address) {
                  Button("Open") { openURL(url) }
                    .controlSize(.small).accessibilityIdentifier("forward-open-" + name)
                }
              }
            }
          }
        }
        if item.Ports?.isEmpty != false { Text("This session has no shared ports.").foregroundStyle(.secondary) }
      } header: {
        Text("Ports").font(.headline).accessibilityAddTraits(.isHeader)
      } footer: {
        if item.Ports?.isEmpty == false { Text("Forwards keep running when you close this inspector.") }
      }
    }.formStyle(.grouped)
  }
}
