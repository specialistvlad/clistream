import Combine
import Foundation

@MainActor
protocol TerminalRenderer: AnyObject {
  func receive(_ bytes: Data)
  func applyGrid(_ grid: TerminalGrid)
  var columns: Int { get }
  var rows: Int { get }
}

extension TerminalRenderer {
  func applyGrid(_ grid: TerminalGrid) {}
}

@MainActor
final class Connection: ObservableObject {
  let readOnly: Bool
  let profile: String?
  init(readOnly: Bool = false, profile: String? = nil) {
    self.readOnly = readOnly
    self.profile = profile
  }
  let focusInput = PassthroughSubject<Void, Never>()
  var latency: Int64?
  func measureLatency() async {
    guard let key = handle else {
      latency = nil
      return
    }
    let reply = await Core.request(["Op": "stats", "Handle": key])
    if handle == key { latency = reply.RTTMicros }
  }

  @Published private(set) var pairingGeneration = UUID()
  @Published private(set) var paired = false
  @Published var pairingError: String?
  @Published private(set) var listError = ""
  var listTitle: String {
    !listError.isEmpty
      ? "Connection unavailable" : (paired ? "No active sessions" : "Pair a server")
  }
  var listDetail: String {
    !listError.isEmpty
      ? listError
      : (paired
        ? "Start a supervisor and refresh the list." : "Open a server invitation or choose Pair.")
  }
  @Published var sessions: [SessionInfo] = []
  @Published var selected: SessionInfo?
  @Published var status = ""
  @Published var forwarding = [String: String]()
  @Published private(set) var changingForwards = Set<String>()
  @Published private(set) var attachmentProgress: String?
  @Published private(set) var renderID = UUID()
  @Published private(set) var eofPending = false
  @Published private(set) var eofSent = false
  @Published private(set) var forwardErrors: [String: String] = [:]
  @Published private(set) var grid: TerminalGrid?
  @Published private(set) var gridLive = false
  @Published private(set) var gridPending = false
  @Published private(set) var gridError: String?
  @Published var viewport = TerminalViewport()
  private var viewportSize = CGSize.zero
  private var windowSize = CGSize.zero
  private var layoutVariant = 0
  private var layoutOrientation = 0
  private var referenceCell = CGSize.zero
  private var followTask: Task<Void, Never>?
  private var followSize: CGSize?
  private var gridAcknowledged: UInt64?
  private var armingFollow = false
  private var drainingReplay = false
  private enum TerminalFrame {
    case grid(TerminalGrid)
    case bytes(Data)
    case live
  }
  @Published var stdout = Data()
  private(set) var renderer: (any TerminalRenderer)?
  private var refreshTicket = UUID()
  private var pending: [TerminalFrame] = []
  private var pendingBytes = 0
  @Published private var handle: String?
  var attached: Bool { handle != nil }
  private var forwards = [String: String]()
  private var generation = UUID()
  private let inputQueue = DispatchQueue(label: "com.vlk.clistream.input")
  var directory: String {
    get throws {
      if let profile { return profile }
      var dir = try FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
      ).appendingPathComponent("CLIStream", isDirectory: true)
      dir = try FinderWorkspace.enrollmentRoot(legacy: dir)
      try FileManager.default.createDirectory(
        at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      var attributes = URLResourceValues()
      attributes.isExcludedFromBackup = true
      try dir.setResourceValues(attributes)
      return dir.path
    }
  }

  func pair(_ link: String) async {
    do {
      let r = await Core.request(["Op": "pair", "Link": link, "Dir": try directory])
      if let error = r.Error {
        listError = error + ". Request a fresh invitation from the running server."
        status = listError
        pairingError = listError
        return
      }
      pairingError = nil
      pairingGeneration = UUID()
      leave()
      await refresh()
    } catch { pairingError = error.localizedDescription }
  }

  func watchSupervisors() async {
    while !Task.isCancelled {
      await refresh()
      do { try await Task.sleep(for: .seconds(2)) } catch { return }
    }
  }

  @discardableResult func refresh() async -> [SessionInfo]? {
    let ticket = UUID()
    refreshTicket = ticket
    do {
      let dir = try directory
      guard FileManager.default.fileExists(atPath: dir + "/server.json") else { return nil }
      paired = true
      let r = await Core.request(["Op": "supervisors", "Dir": dir])
      if let error = r.Error {
        guard refreshTicket == ticket else { return nil }
        listError =
          error.contains("client authorization required")
          ? "Device access was revoked. Pair again with a fresh invitation." : error
        status = listError
        return nil
      }
      let observed = (r.Supervisors ?? []).map { row in
        var item = row.Info
        item.supervisor = row.ID
        item.revision = row.Revision
        item.editable = row.EditableCommand
        item.hasResult = row.RunResult
        item.workspace = row.Workspace
        item.exitCode = row.Exit
        return item
      }
      if refreshTicket == ticket {
        sessions = observed
        listError = ""
        latency = r.RTTMicros
        status = observed.isEmpty ? "No active sessions" : ""
      }
      // A lifecycle action consumes its own post-acknowledgement listing.
      // Another reader may have superseded publication to our UI cache.
      return observed
    } catch {
      if refreshTicket == ticket { status = error.localizedDescription }
      return nil
    }
  }

  func leave() {
    generation = UUID()
    let closing = [handle].compactMap { $0 } + Array(forwards.values)
    handle = nil
    latency = nil
    attachmentProgress = nil
    eofPending = false
    eofSent = false
    forwardErrors.removeAll()
    selected = nil
    forwards.removeAll()
    forwarding.removeAll()
    changingForwards.removeAll()
    renderer = nil
    pending.removeAll()
    pendingBytes = 0
    grid = nil
    gridLive = false
    gridPending = false
    gridError = nil
    resetGridRequest()
    stdout = Data()
    status = ""
    // Flush accepted keystrokes and pointer reports before closing their stream.
    inputQueue.async {
      for key in closing { _ = Core.call(["Op": "close", "Handle": key]) }
    }
  }

  func attach(_ item: SessionInfo, waitForStream: Bool = true) async {
    guard attachmentProgress == nil else { return }
    guard item.running else {
      leave()
      selected = item
      status = "Stopped"
      let ticket = generation
      if item.hasResult == true {
        attachmentProgress = "Loading final output…"
        let result = await manage(.result, item: item)
        guard generation == ticket else { return }
        attachmentProgress = nil
        stdout = result.Data ?? Data()
        status =
          result.Exit.map { "Process exited with status " + String($0) } ?? result.Error ?? status
      }
      return
    }
    let ticket = generation
    attachmentProgress = "Connecting to session…"
    do {
      let r = await Core.request([
        "Op": readOnly ? "preview" : "attach", "Dir": try directory, "ID": item.ID,
      ])
      guard ticket == generation else {
        if let key = r.Handle { _ = await Core.request(["Op": "close", "Handle": key]) }
        return
      }
      guard let key = r.Handle else {
        attachmentProgress = nil
        if selected == nil { selected = item }
        status = r.Error ?? "Attach failed"
        return
      }
      // Keep the last render visible while dialing. A successful attach
      // replaces it with the new stream and its replay.
      leave()
      let streamTicket = generation
      renderID = streamTicket
      selected = item
      handle = key
      if item.Mode == "pty" { attachmentProgress = "Loading terminal…" }
      if waitForStream {
        await readStream(key, item: item, ticket: streamTicket)
      } else {
        Task { await readStream(key, item: item, ticket: streamTicket) }
      }
    } catch {
      guard ticket == generation else { return }
      attachmentProgress = nil
      if selected == nil { selected = item }
      status = error.localizedDescription
    }
  }

  private func readStream(_ key: String, item: SessionInfo, ticket: UUID) async {
    var childExited = false
    while handle == key {
      let event = await Core.request(["Op": "next", "Handle": key])
      guard handle == key else { return }
      if let error = event.Error {
        status = error
        break
      }
      if let exit = event.Exit {
        childExited = true
        status = "Process exited with status \(exit)"
        break
      }
      if let next = event.Grid {
        let changed = grid?.Cols != next.Cols || grid?.Rows != next.Rows
        grid = next
        deliver(.grid(next))
        if changed { viewport.reconcile(canvas: canvasSize, viewport: viewportSize) }
        if event.Live == true {
          gridLive = true
          deliver(.live)
          attachmentProgress = nil
        }
        if let revision = gridAcknowledged, next.Revision >= revision { finishGridRequest() }
      }
      if let data = event.Data {
        var bytes = data
        if item.Mode == "pipe" {
          bytes = Data()
          for byte in data {
            if byte == 10 { bytes.append(13) }
            bytes.append(byte)
          }
        }
        deliver(.bytes(bytes))
      }
    }
    if handle == key {
      let finalStatus = status
      let closing = Array(forwards.values) + [key]
      handle = nil
      attachmentProgress = nil
      resetGridRequest()
      gridLive = false
      gridPending = false
      eofPending = false
      changingForwards.removeAll()
      forwards.removeAll()
      forwarding.removeAll()
      for id in closing { _ = await Core.request(["Op": "close", "Handle": id]) }
      guard ticket == generation else { return }
      // The child sends its exit on the output stream before the supervisor
      // publishes its next revision to the broker.
      let deadline = ContinuousClock.now + .seconds(6)
      repeat {
        guard ticket == generation else { return }
        await refresh()
        guard ticket == generation else { return }
        guard childExited, listError.isEmpty, (item.revision ?? 0) > 0,
          sessions.contains(where: { $0.id == item.id && $0.ID == item.ID }),
          ContinuousClock.now < deadline
        else { break }
        try? await Task.sleep(for: .milliseconds(150))
      } while !Task.isCancelled
      guard ticket == generation else { return }
      if let current = sessions.first(where: { $0.id == item.id }), !current.running {
        selected = current
        if current.hasResult == true {
          attachmentProgress = "Loading final output…"
          let result = await manage(.result, item: current)
          guard ticket == generation else { return }
          attachmentProgress = nil
          if let data = result.Data { stdout = data }
          if let error = result.Error { status = error; return }
        }
      }
      status = finalStatus
    }
  }

  func manage(_ action: SessionAction, item: SessionInfo, command: [Data]? = nil) async -> Reply {
    do {
      return await Core.action(
        action, directory: try directory, target: item, arguments: command,
        columns: renderer?.columns, rows: renderer?.rows)
    } catch { return Reply(Error: error.localizedDescription) }
  }

  func changeRun(_ action: SessionAction, item: SessionInfo, arguments: [Data]?) async -> String? {
    let ticket = generation
    let reply = await manage(action, item: item, command: arguments)
    guard generation == ticket else { return nil }
    if let error = reply.Error {
      await refresh()
      return error
    }
    // Stop the old reader before its exit event can replace the new run's state.
    leave()
    selected = item
    let replacement = generation
    let observed = await refresh()
    guard replacement == generation else { return nil }
    guard let current = observed?.first(where: { $0.id == item.id }) else {
      status = listError.isEmpty ? "The supervisor is unavailable." : listError
      return status
    }
    if let acknowledged = reply.Run, current.ID != acknowledged {
      status = "The supervisor changed again. Reconnect to its current run."
      return status
    }
    await attach(current, waitForStream: false)
    return current.running && !attached && !status.isEmpty ? status : nil
  }

  func reconnect(_ item: SessionInfo) async {
    let ticket = generation
    await refresh()
    guard ticket == generation else { return }
    guard listError.isEmpty, let current = sessions.first(where: { $0.id == item.id }) else {
      status = listError.isEmpty ? "This supervisor is unavailable." : listError
      return
    }
    await attach(current, waitForStream: false)
  }

  func install(_ view: any TerminalRenderer) {
    renderer = view
    if !pending.isEmpty {
      drainingReplay = selected?.Mode == "pty"
      let frames = pending
      pending.removeAll()
      pendingBytes = 0
      for frame in frames { deliver(frame) }
      drainingReplay = false
    }
  }

  private func deliver(_ frame: TerminalFrame) {
    guard let renderer else {
      pending.append(frame)
      if case .bytes(let bytes) = frame { pendingBytes += bytes.count }
      if pendingBytes > 1024 * 1024 || pending.count > 4098 { trimTerminalReplay() }
      return
    }
    switch frame {
    case .grid(let grid): renderer.applyGrid(grid)
    case .bytes(let bytes): renderer.receive(bytes)
    case .live: drainingReplay = false
    }
  }

  private func trimTerminalReplay() {
    var anchor: TerminalGrid?
    var live = false
    var remove = 0
    while remove < pending.count && (pendingBytes > 768 * 1024 || pending.count - remove > 3072) {
      switch pending[remove] {
      case .grid(let grid): anchor = grid
      case .bytes(let bytes): pendingBytes -= bytes.count
      case .live: live = true
      }
      remove += 1
    }
    pending.removeFirst(remove)
    if live { pending.insert(.live, at: 0) }
    if let anchor { pending.insert(.grid(anchor), at: 0) }
  }

  func terminalLayout(
    view: CGSize, window: CGSize, cell: CGSize, allowsAutomaticSizing: Bool,
    variant: Int = 0, orientation: Int = 0
  ) {
    guard view.width > 0, view.height > 0, cell.width > 0, cell.height > 0 else { return }
    viewportSize = view
    referenceCell = cell
    guard allowsAutomaticSizing, window != .zero,
      window != windowSize || variant != layoutVariant || orientation != layoutOrientation
    else { return }
    let hadWindow = windowSize != .zero
    windowSize = window
    layoutVariant = variant
    layoutOrientation = orientation
    guard hadWindow, grid?.followsThisView == true || armingFollow else { return }
    followSize = view
    followTask?.cancel()
    followTask = Task { [weak self] in
      do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
      guard let self else { return }
      followTask = nil
      sendSettledGrid()
    }
  }

  var canvasSize: CGSize {
    guard let grid else { return .zero }
    return CGSize(width: referenceCell.width * CGFloat(grid.Cols), height: referenceCell.height * CGFloat(grid.Rows))
  }

  func zoomTerminal(_ factor: CGFloat, around location: CGPoint? = nil) {
    viewport.magnify(factor, around: location ?? CGPoint(x: viewportSize.width / 2, y: viewportSize.height / 2),
      canvas: canvasSize, viewport: viewportSize)
  }

  func panTerminal(_ offset: CGSize) {
    viewport.pan(offset, canvas: canvasSize, viewport: viewportSize)
  }

  func changeGrid(_ action: SharedGridAction) {
    requestGrid(action, viewSize: viewportSize)
  }

  private func sendSettledGrid() {
    guard !gridPending, let size = followSize else { return }
    followSize = nil
    requestGrid(.update, viewSize: size)
  }

  private func resetGridRequest() {
    followTask?.cancel()
    followTask = nil
    followSize = nil
    gridAcknowledged = nil
    armingFollow = false
  }

  private func finishGridRequest() {
    gridAcknowledged = nil
    armingFollow = false
    gridPending = false
    if followTask == nil { sendSettledGrid() }
  }

  private func requestGrid(_ action: SharedGridAction, viewSize: CGSize) {
    guard !readOnly, let key = handle, let grid, gridLive, !gridPending,
      referenceCell.width > 0, referenceCell.height > 0
    else { return }
    let cols = Int((viewSize.width / referenceCell.width).rounded(.down)).clamped(to: 2...512)
    let rows = Int((viewSize.height / referenceCell.height).rounded(.down)).clamped(to: 1...256)
    if action == .update && (!grid.followsThisView || (cols == grid.Cols && rows == grid.Rows)) { return }
    gridPending = true
    armingFollow = action == .follow
    gridError = nil
    Task {
      #if DEBUG
        if action == .set && CommandLine.arguments.contains("--ui-test-slow-grid") {
          try? await Task.sleep(for: .seconds(3))
        }
      #endif
      guard handle == key else { return }
      let result = await Core.request([
        "Op": action.rawValue, "Handle": key, "Revision": grid.Revision, "Cols": cols, "Rows": rows,
      ])
      guard handle == key else { return }
      gridError = result.Error
      if result.Error == nil, let confirmed = result.Grid, (self.grid?.Revision ?? 0) < confirmed.Revision {
        gridAcknowledged = confirmed.Revision
      } else {
        finishGridRequest()
      }
    }
  }

  func send(_ input: TerminalInput) {
    guard !readOnly, let key = handle else { return }
    if selected?.Mode == "pty" && (!gridLive || drainingReplay) { return }
    let isEOF: Bool
    if case .eof = input {
      guard !eofPending, !eofSent else { return }
      eofPending = true
      isEOF = true
    } else { isEOF = false }
    let request = input.fields(handle: key)
    inputQueue.async {
      let r = Core.call(request)
      guard isEOF || r.Error != nil else { return }
      Task { @MainActor in
        guard self.handle == key else { return }
        if isEOF {
          self.eofPending = false
          self.eofSent = r.Error == nil
        }
        if let error = r.Error { self.status = error }
      }
    }
  }

  func setForward(_ name: String, enabled: Bool, item: SessionInfo) async {
    guard attached, enabled != (forwards[name] != nil), changingForwards.insert(name).inserted else { return }
    forwardErrors.removeValue(forKey: name)
    let ticket = generation
    defer { if ticket == generation { changingForwards.remove(name) } }
    if !enabled, let key = forwards[name] {
      let reply = await Core.request(["Op": "close", "Handle": key])
      guard ticket == generation else { return }
      if let error = reply.Error { forwardErrors[name] = error }
      else {
        forwards.removeValue(forKey: name)
        forwarding.removeValue(forKey: name)
      }
      return
    }
    do {
      let r = await Core.request([
        "Op": "forward", "Dir": try directory, "ID": item.ID, "Name": name,
      ])
      if let key = r.Handle, let address = r.Address {
        guard ticket == generation, attached, forwards[name] == nil else {
          _ = await Core.request(["Op": "close", "Handle": key])
          return
        }
        forwards[name] = key
        forwarding[name] = address
      } else if ticket == generation {
        forwardErrors[name] = r.Error ?? "Forward failed"
      }
    } catch { if ticket == generation { forwardErrors[name] = error.localizedDescription } }
  }
}

private extension Int {
  func clamped(to limits: ClosedRange<Int>) -> Int {
    Swift.min(limits.upperBound, Swift.max(limits.lowerBound, self))
  }
}
