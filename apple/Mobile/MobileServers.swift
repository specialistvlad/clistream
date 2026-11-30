import SwiftUI

struct MobileServers: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var actions: MobileLifecycle
  let selected: String?
  let activate: (WorkspaceSession) -> Void
  @ObservedObject var invitations: MobileInvitations
  @Environment(\.closedHinge) private var closedHinge
  @Environment(\.regularWorkspace) private var regular
  @Environment(\.dynamicTypeSize) private var textSize
  @ScaledMetric(relativeTo: .body) private var connectionLabelSize: CGFloat = 17
  @AppStorage("workspace-list") private var flat = false
  @AppStorage("workspace-group") private var grouping = "Server"
  @State private var query = ""
  @State private var pendingServerReveal: String?
  @State private var collapsed = Set<[String]>()
  @State private var renaming: ServerProfile?
  @State private var name = ""

  private var isDuo: Bool {
    // A regular-width phone is the Duo inner layout.
    regular && UIDevice.current.userInterfaceIdiom == .phone
  }

  private var matches: [WorkspaceSession] {
    workspace.sessions.filter {
      query.isEmpty || $0.item.Name.localizedCaseInsensitiveContains(query)
    }
  }

  var body: some View {
    Group {
      if workspace.profiles.isEmpty {
        ContentUnavailableView {
          Label {
            Text("No Servers")
          } icon: {
            Image(systemName: "network").foregroundStyle(.tint)
          }
        } description: {
          Text(
            "Scan the QR code that clistreamd shows, or paste its invitation. An invitation lasts three minutes unless its server made it longer."
          )
        }
      } else {
        adaptiveList.searchable(
          text: $query, placement: !regular ? .toolbar : .sidebar, prompt: "Search")
      }
    }
    .navigationTitle(regular ? "" : "Servers")
    .navigationBarTitleDisplayMode(closedHinge ? .inline : .automatic)
    .safeAreaInset(edge: .trailing, spacing: 0) {
      if closedHinge && !regular && invitations.page == nil {
        VStack {
          serverButtons
          ProjectLink()
          Spacer()
        }.labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large)
          .accessibilityElement(children: .contain).accessibilityIdentifier("duo-server-tools")
      }
    }
    .toolbar {
      if invitations.page == nil && !regular && !workspace.profiles.isEmpty {
        DefaultToolbarItem(kind: .search, placement: .bottomBar)
      }
      if invitations.page == nil && (!closedHinge || regular) {
        if !regular { ToolbarItem(placement: .topBarLeading) { ProjectLink() } }
        ToolbarItemGroup(placement: .topBarTrailing) { serverButtons }
        if regular && !isDuo {
          ToolbarSpacer(.fixed, placement: .topBarTrailing)
          ToolbarItem(placement: .topBarTrailing) { ProjectLink() }
        }
      }
    }
    .sheet(item: $renaming, content: renameSheet)
  }

  @ViewBuilder private var adaptiveList: some View {
    ScrollViewReader { reader in
      Group {
        if regular { servers.listStyle(.sidebar) } else { servers.listStyle(.insetGrouped) }
      }.onChange(of: workspace.profiles.map(\.id)) { previous, current in
        guard grouping == "Server",
          let added = current.first(where: { !previous.contains($0) }) else { return }
        pendingServerReveal = workspace.rows[added] == nil ? added : nil
        reader.scrollTo(added, anchor: .top)
      }.onChange(of: workspace.rows.keys.sorted()) { _, loaded in
        guard let pendingServerReveal, loaded.contains(pendingServerReveal) else { return }
        self.pendingServerReveal = nil
        if grouping == "Server" && query.isEmpty {
          reader.scrollTo(pendingServerReveal, anchor: .top)
        }
      }
    }
  }

  private var servers: some View {
    List(
      selection: Binding(
        get: { selected },
        set: { id in
          if let row = workspace.sessions.first(where: { $0.id == id }) { activate(row) }
        })
    ) {
      if grouping == "Server" {
        ForEach(workspace.profiles) { server in
          let rows = matches.filter { $0.server.id == server.id }
          if query.isEmpty || !rows.isEmpty {
            Section(isExpanded: expanded([server.id])) {
              if let message = workspace.serverWork[server.id] {
                ActionProgress(message)
              } else if let error = workspace.errors[server.id], !error.isEmpty {
                let layout = textSize.isAccessibilitySize
                  ? AnyLayout(VStackLayout(alignment: .leading))
                  : AnyLayout(HStackLayout())
                layout {
                  Label("Offline", systemImage: "wifi.slash")
                    .font(.system(size: connectionLabelSize)).foregroundStyle(.secondary)
                  if !textSize.isAccessibilitySize { Spacer() }
                  Button { workspace.retry(server) } label: {
                    Text("Retry").font(.system(size: connectionLabelSize)).fixedSize()
                  }.buttonStyle(.borderless).accessibilityIdentifier("retry-server")
                }
              } else if workspace.rows[server.id]?.isEmpty == true {
                Text("No active sessions").foregroundStyle(.secondary)
              }
              if flat {
                ForEach(rows) { leaf($0, detail: $0.item.Host) }
              } else {
                ForEach(Set(rows.map(\.item.Host)).sorted(), id: \.self) { host in
                  let children = rows.filter { $0.item.Host == host }
                  DisclosureGroup(isExpanded: expanded([server.id, host])) {
                    ForEach(children) { leaf($0) }
                  } label: {
                    hostLabel(host, os: children.first?.item.OS ?? "")
                  }
                }
              }
            } header: {
              serverHeader(server, isExpanded: expanded([server.id]))
            }.id(server.id)
          }
        }
      } else {
        let byHost = grouping == "Host"
        let groups = Dictionary(grouping: matches) { byHost ? $0.item.Host : $0.item.Name }
        ForEach(groups.keys.sorted(), id: \.self) { group in
          let rows = groups[group] ?? []
          Section(isExpanded: expanded([grouping, group])) {
            ForEach(workspace.profiles) { server in
              let children = rows.filter { $0.server.id == server.id }
              if !children.isEmpty {
                if flat {
                  ForEach(children) { leaf($0, detail: server.name) }
                } else {
                  DisclosureGroup(isExpanded: expanded([grouping, group, server.id])) {
                    ForEach(children) { leaf($0, detail: byHost ? "" : $0.item.Host) }
                  } label: {
                    serverHeader(server, isExpanded: expanded([grouping, group, server.id]))
                  }
                }
              }
            }
          } header: {
            Text(group).accessibilityIdentifier("workspace-group-" + grouping + "-" + group)
          }
        }
      }
    }.accessibilityIdentifier("workspace-servers-list")
      .safeAreaInset(edge: .bottom) {
        if grouping != "Server" {
          ForEach(workspace.profiles.filter { workspace.serverWork[$0.id] != nil }) { server in
            if let message = workspace.serverWork[server.id] {
              ActionProgress(server.name + ": " + message).padding(4)
            }
          }
        }
      }
  }

  @ViewBuilder private var serverButtons: some View {
    Button("Scan QR Code", systemImage: "qrcode.viewfinder", action: invitations.scan)
      .accessibilityIdentifier("workspace-scan")
    Button("Add Server", systemImage: "plus") { invitations.add() }.keyboardShortcut("k")
      .accessibilityIdentifier("workspace-add-server")
    Menu("Layout and grouping", systemImage: "list.bullet.indent") {
      Picker("Layout", selection: $flat) {
        Text("Tree").tag(false)
        Text("List").tag(true)
      }
      Picker("Group by", selection: $grouping) {
        ForEach(["Server", "Host", "CLI Name"], id: \.self) { Text($0) }
      }
      Menu("Rename Server…") {
        ForEach(workspace.profiles) { server in Button(server.name) { rename(server) } }
      }
    }.accessibilityIdentifier("workspace-view-options")
  }

  private func renameSheet(_ server: ServerProfile) -> some View {
    MobileFormSheet(
      title: "Rename Server", confirmation: "Save",
      enabled: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      cancel: { renaming = nil },
      confirm: {
        workspace.rename(server, to: name)
        renaming = nil
      }
    ) { TextField("Name", text: $name).accessibilityIdentifier("server-name-field") }
  }

  private func expanded(_ path: [String]) -> Binding<Bool> {
    Binding(
      get: { !query.isEmpty || !collapsed.contains(path) },
      set: {
        if $0 { collapsed.remove(path) } else { collapsed.insert(path) }
      })
  }
  private func rename(_ server: ServerProfile) {
    name = server.name
    renaming = server
  }
  private func serverHeader(_ server: ServerProfile, isExpanded: Binding<Bool>) -> some View {
    Menu {
      Button("Rename…", systemImage: "pencil") { rename(server) }
      Button("Remove Server…", systemImage: "trash", role: .destructive) {
        actions.confirmation = .remove(server)
      }.accessibilityIdentifier("server-remove")
    } label: {
      HStack {
        Text(server.name)
        Spacer()
        TimelineView(.periodic(from: .now, by: 2)) { _ in
          if let us = workspace.samples[server.id] {
            Text(Self.latency(us)).monospacedDigit().font(.caption)
          }
        }
      }.contentShape(Rectangle())
    } primaryAction: {
      isExpanded.wrappedValue.toggle()
    }
    .menuIndicator(.hidden)
    .buttonStyle(.plain)
    .textCase(nil)
    .accessibilityLabel("Server " + server.name)
    .accessibilityValue(workspace.samples[server.id].map(Self.latency) ?? "")
    .accessibilityIdentifier("workspace-server-" + server.id)
  }
  static func latency(_ us: Int64) -> String {
    us < 1000 ? "<1 ms" : "\(Int((Double(us) / 1000).rounded())) ms"
  }
  private func hostLabel(_ host: String, os: String) -> some View {
    HStack {
      Label(host, systemImage: os == "darwin" ? "laptopcomputer" : "desktopcomputer")
        .accessibilityLabel("Host " + host)
      Spacer()
      Text(os == "darwin" ? "macOS" : os.capitalized).font(.caption).foregroundStyle(.secondary)
    }.accessibilityIdentifier("workspace-host-" + host)
  }
  private func leaf(_ row: WorkspaceSession, detail: String = "") -> some View {
    Group {
      if regular {
        NavigationLink(value: row.id) { sessionLabel(row, detail: detail) }
      } else {
        Button {
          activate(row)
        } label: {
          sessionLabel(row, detail: detail)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
    }.accessibilityIdentifier("session-" + row.item.id)
      .swipeActions(edge: .trailing, allowsFullSwipe: false) {
        if (row.item.revision ?? 0) > 0 && !workspace.revoked(row.server),
          workspace.sessionWork[row.id] == nil, workspace.existingTerminal(row)?.attachmentProgress == nil {
          if row.item.running {
            Button("Stop", systemImage: "stop.fill", role: .destructive) {
              Task { await actions.perform(.stop, row, in: workspace) }
            }
          }
          Button(
            row.item.running ? "Restart" : "Start",
            systemImage: row.item.running ? "arrow.counterclockwise" : "play"
          ) {
            Task { await actions.perform(row.item.running ? .restart : .start, row, in: workspace) }
          }.tint(.accentColor)
        }
      }
  }

  private func sessionLabel(_ row: WorkspaceSession, detail: String) -> some View {
    let item = row.item
    let caption = if !item.running {
      item.exitCode.map { "Exit \($0)" } ?? "Stopped"
    } else if (item.revision ?? 0) == 0 {
      "Attach only"
    } else {
      detail
    }
    return HStack {
      Image(systemName: "terminal").foregroundStyle(item.running ? Color.accentColor : .secondary)
      Text(item.Name)
      Spacer()
      if let message = workspace.sessionWork[row.id] { ActionProgress(message) }
      else if !caption.isEmpty { Text(caption).font(.caption).foregroundStyle(.secondary) }
      if !regular {
        Image(systemName: "chevron.right")
          .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
          .accessibilityHidden(true)
      }
    }
  }
}
