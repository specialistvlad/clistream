import SwiftUI

struct DesktopServerRow: View {
  let server: ServerProfile
  @ObservedObject var state: DesktopSelection
  let workspace: Workspace
  let progress: String?
  let connectionStatus: String?
  @State private var latency: String?

  private var nickname: String? { server.name == server.address ? nil : server.name }
  private var status: String { progress ?? connectionStatus ?? latency ?? "Connected" }

  var body: some View {
    Group {
      if state.renaming == server.id {
        VStack(alignment: .leading, spacing: 2) {
          address
          InlineServerName(name: server.name) { value in
            if let value { workspace.rename(server, to: value) }
            state.renaming = nil
          }
        }
      } else {
        HStack(spacing: 6) {
          VStack(alignment: .leading, spacing: 2) {
            address
            if let nickname {
              Text(nickname).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
          }
          Spacer(minLength: 0)
          if let progress {
            ViewThatFits(in: .horizontal) {
              ActionProgress(progress).lineLimit(1).fixedSize()
              ProgressView().controlSize(.small).accessibilityLabel(progress)
            }
          } else {
            Text(status).font(.caption).monospacedDigit()
              .foregroundStyle(.secondary).fixedSize()
          }
        }
        .contentShape(Rectangle())
        .help(server.address)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Server " + server.address)
        .accessibilityValue([nickname, status].compactMap { $0 }.joined(separator: ", "))
        .accessibilityIdentifier("server-" + server.id)
        .contextMenu {
          Button("Rename…") { state.rename(server) }
          Button("Reconnect") { workspace.retry(server) }.disabled(progress != nil)
          Divider()
          desktopMenuButton("Remove Server…", symbol: "trash") { state.alert = .remove(server) }
        }
      }
    }
    .onReceive(workspace.latencySamples.map { $0[server.id].map(DesktopTerminal.latency) }.removeDuplicates()) {
      latency = $0
    }
  }

  private var address: some View {
    Text(server.address).lineLimit(1).truncationMode(.middle)
  }
}

private struct InlineServerName: View {
  @State private var draft: String
  @FocusState private var focused: Bool
  let finish: (String?) -> Void

  init(name: String, finish: @escaping (String?) -> Void) {
    _draft = State(initialValue: name)
    self.finish = finish
  }

  var body: some View {
    TextField("Server name", text: $draft)
      .textFieldStyle(.roundedBorder)
      .labelsHidden()
      .focused($focused)
      .accessibilityLabel("Server name")
      .accessibilityIdentifier("server-name-field")
      .onSubmit { finish(draft) }
      .onExitCommand { finish(nil) }
      .onAppear { focused = true }
  }
}
