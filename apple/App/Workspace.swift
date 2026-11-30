import Combine
import SwiftUI

struct ServerProfile: Identifiable {
  let id: String
  let address: String
  let pin: String
  let directory: String
  var name: String
}

struct WorkspaceSession: Identifiable {
  let server: ServerProfile
  let item: SessionInfo
  var id: String { server.id + "/" + item.id }
}

@MainActor final class Workspace: ObservableObject {
  static let shared = Workspace()
  let pairing: Connection
  init(directory: String? = nil) { pairing = Connection(profile: directory) }
  deinit { for task in watchers.values { task.cancel() } }
  @Published private(set) var profiles = [ServerProfile]()
  @Published private(set) var rows = [String: [SessionInfo]]()
  @Published private(set) var errors = [String: String]()
  #if os(macOS)
    // Latency updates belong to the two labels displaying them. Invalidating
    // the entire window here also rebuilds its focused menu and outline.
    let latencySamples = CurrentValueSubject<[String: Int64], Never>([:])
    var samples: [String: Int64] { latencySamples.value }
  #else
    // The sidebar and terminal read latency on their own timers so each sample
    // can update the labels without rebuilding an open menu.
    private(set) var samples = [String: Int64]()
  #endif
  @Published private(set) var sessionWork: [String: String] = [:]
  @Published private(set) var serverWork: [String: String] = [:]
  private var pairingAddresses = Set<String>()
  #if os(macOS)
    @Published var openingSessions = Set<String>()
  #endif

  func begin(_ message: String, for row: WorkspaceSession) -> Bool {
    guard sessionWork[row.id] == nil else { return false }
    sessionWork[row.id] = message
    return true
  }
  func finish(_ row: WorkspaceSession) { sessionWork.removeValue(forKey: row.id) }

  private var probes: [String: UUID] = [:]
  private var watchers = [String: Task<Void, Never>]()
  private var terminals = [String: Connection]()
  var sessions: [WorkspaceSession] {
    profiles.flatMap { server in
      (rows[server.id] ?? []).map { WorkspaceSession(server: server, item: $0) }
    }
  }

  private func savedProfiles(in root: URL) throws -> [ServerProfile] {
    let folder = root.appendingPathComponent("Servers")
    let fm = FileManager.default
    try fm.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let directories = [root] + (try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
    let saved = directories.compactMap { directory -> (ServerProfile, Date)? in
      guard let enrollment = try? FinderStorage.Enrollment.load(in: directory),
        let id = try? enrollment.storedID(in: directory, legacyRoot: directory == root)
      else { return nil }
      let record = directory.appendingPathComponent("server.json")
      let modified = (try? record.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
      let profile = ServerProfile(id: id, address: enrollment.Address, pin: enrollment.Pin,
        directory: directory.path, name: UserDefaults.standard.string(forKey: "server-name-" + id)
          ?? enrollment.Address)
      return (profile, modified ?? .distantPast)
    }
    // Older versions allowed multiple keys at the same address. Adopt the
    // last enrolled one and keep its existing ID and device credentials.
    let recent = UserDefaults.standard.string(forKey: "last-paired-server")
    return saved.sorted { lhs, rhs in
      if (lhs.0.id == recent) != (rhs.0.id == recent) { return lhs.0.id == recent }
      if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
      return (lhs.0.id, lhs.0.directory) < (rhs.0.id, rhs.0.directory)
    }.map(\.0)
  }

  func load() {
    do {
      let root = URL(fileURLWithPath: try pairing.directory)
      for profile in try savedProfiles(in: root)
      where !profiles.contains(where: { $0.address == profile.address || $0.id == profile.id }) {
        profiles.append(profile)
        serverWork[profile.id] = "Finding sessions…"
        watch(profile)
      }
      if let recent = UserDefaults.standard.string(forKey: "last-paired-server"),
        let index = profiles.firstIndex(where: { $0.id == recent }), index != 0
      {
        let profile = profiles.remove(at: index)
        profiles.insert(profile, at: 0)
      }
      updateFinder()
    } catch { pairing.pairingError = error.localizedDescription }
  }
  func rename(_ profile: ServerProfile, to value: String) {
    let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, let i = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
    profiles[i].name = name
    UserDefaults.standard.set(name, forKey: "server-name-" + profile.id)
    updateFinder()
  }
  @discardableResult func enroll(_ link: String) async -> String? {
    let info = Core.inspect(link)
    guard info.Error == nil, let address = info.Address,
      let pin = info.Pin, FinderStorage.Enrollment.validID(pin) else {
      return info.Error ?? "Invalid server invitation"
    }
    guard pairingAddresses.insert(address).inserted else { return "Pairing is already in progress for this server." }
    defer { pairingAddresses.remove(address) }
    #if DEBUG
      if CommandLine.arguments.contains("--ui-test-slow-pairing") {
        try? await Task.sleep(for: .seconds(3))
      }
    #endif
    do {
      load()
      let root = URL(fileURLWithPath: try pairing.directory)
      let existing = try savedProfiles(in: root).first { saved in
        saved.address == address && saved.pin == pin
          && !profiles.contains(where: { $0.id == saved.id && $0.directory != saved.directory })
      }
      let enrollment = FinderStorage.Enrollment(Address: address, Pin: pin)
      let id = existing?.id ?? enrollment.id
      let directory = try existing?.directory ?? FinderStorage.credentialDirectory(id, in: root).path
      let reply = await Core.request(["Op": "pair", "Dir": directory, "Link": link])
      if let error = reply.Error { return error }

      let previous = profiles.first { $0.address == address }
      if let previous, previous.id != id { forget(previous) }
      let name = previous?.name ?? existing?.name ?? address
      UserDefaults.standard.set(name == address ? nil : name, forKey: "server-name-" + id)
      profiles.removeAll { $0.address == address }
      let updated = ServerProfile(id: id, address: address, pin: pin, directory: directory, name: name)
      profiles.insert(updated, at: 0)
      UserDefaults.standard.set(id, forKey: "last-paired-server")
      if rows[id] == nil {
        serverWork[id] = "Finding sessions…"
      }
      watch(updated, resumeAttachments: true)
      updateFinder()
      return nil
    } catch { return error.localizedDescription }
  }
  func retry(_ profile: ServerProfile) {
    guard serverWork[profile.id] == nil else { return }
    serverWork[profile.id] = "Reconnecting…"
    if probes[profile.id] == nil { watch(profile) }
  }
  func refreshAfterAction(_ profile: ServerProfile) {
    if profiles.contains(where: { $0.id == profile.id }),
      probes[profile.id] == nil, serverWork[profile.id] == nil { watch(profile) }
  }
  private func watch(_ profile: ServerProfile, resumeAttachments: Bool = false) {
    watchers[profile.id]?.cancel()
    watchers[profile.id] = Task { [weak self] in
      let connection = Connection(profile: profile.directory)
      var resume = resumeAttachments
      while !Task.isCancelled {
        let ticket = UUID()
        self?.probes[profile.id] = ticket
        await connection.refresh()
        if self?.probes[profile.id] == ticket { self?.probes.removeValue(forKey: profile.id) }
        guard !Task.isCancelled else { return }
        if self?.serverWork[profile.id] != nil { self?.serverWork.removeValue(forKey: profile.id) }
        self?.receive(connection, from: profile, resumeAttachments: resume)
        if connection.listError.isEmpty { resume = false }
        try? await Task.sleep(for: .seconds(2))
      }
    }
  }
  private func receive(_ connection: Connection, from profile: ServerProfile, resumeAttachments: Bool) {
    guard watchers[profile.id] != nil else { return }
    let restored = connection.listError.isEmpty && (resumeAttachments || revoked(profile))
    let errorChanged = errors[profile.id] != connection.listError
    let rowsChanged = connection.listError.isEmpty && rows[profile.id] != connection.sessions
    if errorChanged { errors[profile.id] = connection.listError }
    if rowsChanged { rows[profile.id] = connection.sessions }
    if errorChanged || rowsChanged { updateFinder() }
    if restored {
      // Pairing can return directly to an open terminal on any Apple device.
      for item in connection.sessions where item.running {
        let id = WorkspaceSession(server: profile, item: item).id
        if let terminal = terminals[id], terminal.selected != nil, !terminal.attached {
          Task { await terminal.attach(item) }
        }
      }
    }
    let sample = connection.listError.isEmpty ? connection.latency : nil
    setSample(sample, for: profile.id)
  }

  func revoked(_ server: ServerProfile) -> Bool {
    errors[server.id]?.localizedCaseInsensitiveContains("revoked") == true
  }

  private func setSample(_ sample: Int64?, for server: String) {
    guard samples[server] != sample else { return }
    #if os(macOS)
      latencySamples.value[server] = sample
    #else
      samples[server] = sample
    #endif
  }

  private func updateFinder() {
      guard pairing.profile == nil else { return }
      do {
        try FinderWorkspace.update(servers: profiles, sessions: sessions, errors: errors)
      } catch {
        // A Finder registration failure must not interrupt a live terminal.
        NSLog("CLIStream Finder catalog: %@", error.localizedDescription)
      }
  }

  func remove(_ profile: ServerProfile) throws {
    guard profiles.contains(where: { $0.id == profile.id }) else { return }
    guard !pairingAddresses.contains(profile.address) else { throw CocoaError(.fileWriteFileExists) }
    let root = URL(fileURLWithPath: try pairing.directory).standardizedFileURL
    // Remove saved alternatives as well so forgetting an address cannot
    // reactivate an older enrollment on the following launch.
    for saved in try savedProfiles(in: root)
    where saved.address == profile.address && saved.directory != profile.directory {
      try removeCredentials(saved, in: root)
    }
    try removeCredentials(profile, in: root)
    forget(profile)
    profiles.removeAll { $0.id == profile.id }
    if UserDefaults.standard.string(forKey: "last-paired-server") == profile.id {
      UserDefaults.standard.removeObject(forKey: "last-paired-server")
    }
    updateFinder()
  }

  private func removeCredentials(_ profile: ServerProfile, in root: URL) throws {
    let directory = URL(fileURLWithPath: profile.directory).standardizedFileURL
    let fm = FileManager.default
    if directory.path == root.path {
      // A legacy profile shares this directory with all subsequent enrollments.
      for file in ["server.json", "key.pem"] {
        let url = directory.appendingPathComponent(file)
        if fm.fileExists(atPath: url.path) { try fm.removeItem(at: url) }
      }
    } else {
      guard directory.deletingLastPathComponent().path == root.appendingPathComponent("Servers").path
      else { throw CocoaError(.fileWriteNoPermission) }
      if fm.fileExists(atPath: directory.path) { try fm.removeItem(at: directory) }
    }
    UserDefaults.standard.removeObject(forKey: "server-name-" + profile.id)
  }

  private func forget(_ profile: ServerProfile) {
    watchers.removeValue(forKey: profile.id)?.cancel()
    serverWork.removeValue(forKey: profile.id)
    probes.removeValue(forKey: profile.id)
    for id in Array(terminals.keys) where id.hasPrefix(profile.id + "/") { detach(id) }
    rows.removeValue(forKey: profile.id)
    setSample(nil, for: profile.id)
    errors.removeValue(forKey: profile.id)
  }

  func existingTerminal(_ row: WorkspaceSession) -> Connection? { terminals[row.id] }

  func terminal(_ row: WorkspaceSession) -> Connection {
    if let current = terminals[row.id] { return current }
    let current = Connection(profile: row.server.directory)
    terminals[row.id] = current
    Task { await current.attach(row.item) }
    return current
  }
  func activate(_ row: WorkspaceSession) {
    let current = terminal(row)
    if current.attachmentProgress == nil, sessionWork[row.id] == nil, let previous = current.selected,
      previous.ID != row.item.ID || (row.item.running && !current.attached)
    {
      Task { await current.attach(row.item) }
    }
  }
  #if os(macOS)
    func focus(_ id: String?) {
      guard let id, let connection = terminals[id] else { return }
      connection.focusTerminal()
      connection.focusInput.send()
    }
  #endif
  func detach(_ id: String) { terminals.removeValue(forKey: id)?.leave() }
}
