import SwiftUI

struct TerminalGrid: Decodable, Equatable {
  let Cols: Int
  let Rows: Int
  let Revision: UInt64
  let Mode: String

  var sizeLabel: String { "\(Cols) × \(Rows)" }
  var followsThisView: Bool { Mode == "following-this-view" }
  var fixed: Bool { Mode == "fixed" }
  var label: String {
    sizeLabel + " · " + (fixed ? "Fixed" : followsThisView ? "Following this view" : "Following another view")
  }
}

struct TerminalViewport: Equatable {
  private(set) var zoom: CGFloat?
  private(set) var anchor: CGPoint?

  var fitting: Bool { zoom == nil }

  static func fittedScale(_ canvas: CGSize, in viewport: CGSize) -> CGFloat {
    guard canvas.width > 0, canvas.height > 0, viewport.width > 0, viewport.height > 0 else { return 1 }
    return min(viewport.width / canvas.width, viewport.height / canvas.height)
  }

  func frame(for canvas: CGSize, in viewport: CGSize) -> CGRect {
    let scale = zoom ?? Self.fittedScale(canvas, in: viewport)
    let scaled = CGSize(width: canvas.width * scale, height: canvas.height * scale)
    let center = anchor ?? CGPoint(x: canvas.width / 2, y: canvas.height / 2)
    func origin(_ center: CGFloat, _ available: CGFloat, _ extent: CGFloat) -> CGFloat {
      if extent <= available { return (available - extent) / 2 }
      return min(0, max(available - extent, available / 2 - center * scale))
    }
    return CGRect(
      x: origin(center.x, viewport.width, scaled.width),
      y: origin(center.y, viewport.height, scaled.height),
      width: scaled.width, height: scaled.height)
  }

  mutating func fit() {
    zoom = nil
    anchor = nil
  }

  mutating func center() { anchor = nil }

  mutating func reconcile(canvas: CGSize, viewport: CGSize) {
    if anchor != nil, canvas.width > 0, canvas.height > 0, viewport.width > 0, viewport.height > 0 {
      clampAnchor(canvas, viewport)
    }
  }

  mutating func magnify(_ change: CGFloat, around point: CGPoint, canvas: CGSize, viewport: CGSize) {
    guard canvas.width > 0 && canvas.height > 0 else { return }
    let old = zoom ?? Self.fittedScale(canvas, in: viewport)
    let frame = frame(for: canvas, in: viewport)
    let scale = min(max(old * change, min(old, 0.1)), max(old, 4))
    let content = CGPoint(x: (point.x - frame.minX) / old, y: (point.y - frame.minY) / old)
    zoom = scale
    anchor = CGPoint(
      x: content.x + (viewport.width / 2 - point.x) / scale,
      y: content.y + (viewport.height / 2 - point.y) / scale)
    clampAnchor(canvas, viewport)
  }

  mutating func pan(_ delta: CGSize, canvas: CGSize, viewport: CGSize) {
    guard let zoom else { return }
    let frame = frame(for: canvas, in: viewport)
    anchor = CGPoint(
      x: (viewport.width / 2 - frame.minX + delta.width) / zoom,
      y: (viewport.height / 2 - frame.minY + delta.height) / zoom)
    clampAnchor(canvas, viewport)
  }

  private mutating func clampAnchor(_ canvas: CGSize, _ viewport: CGSize) {
    guard let zoom else { return }
    let frame = frame(for: canvas, in: viewport)
    anchor = CGPoint(x: (viewport.width / 2 - frame.minX) / zoom, y: (viewport.height / 2 - frame.minY) / zoom)
  }
}

enum SharedGridAction: String {
  case set = "set-grid"
  case follow = "follow-grid"
  case update = "update-grid"
  case keep = "keep-grid"
}

struct TerminalViewMenu: View {
  @ObservedObject var connection: Connection

  var body: some View {
    Menu("Terminal View", systemImage: "viewfinder") {
      TerminalViewChoices(connection: connection)
    }
    .accessibilityIdentifier("terminal-view-menu")
    .accessibilityValue([connection.viewport.fitting ? "Fit" : "Zoomed", connection.grid?.label]
      .compactMap { $0 }.joined(separator: " · "))
  }
}

struct TerminalViewChoices: View {
  @ObservedObject var connection: Connection

  var body: some View {
    Section {
      Button("Fit") { connection.viewport.fit() }.accessibilityIdentifier("terminal-fit")
      Button("Zoom In") { connection.zoomTerminal(1.25) }.accessibilityIdentifier("terminal-zoom-in")
      Button("Zoom Out") { connection.zoomTerminal(0.8) }.accessibilityIdentifier("terminal-zoom-out")
      Button("Center View") { connection.viewport.center() }.disabled(connection.viewport.fitting)
      Menu("Pan") {
        Button("Left") { connection.panTerminal(CGSize(width: -64, height: 0)) }
        Button("Right") { connection.panTerminal(CGSize(width: 64, height: 0)) }
        Button("Up") { connection.panTerminal(CGSize(width: 0, height: -64)) }
        Button("Down") { connection.panTerminal(CGSize(width: 0, height: 64)) }
      }.disabled(connection.viewport.fitting)
    }.disabled(connection.grid == nil)
    if !connection.readOnly {
      Section("Shared Terminal Size") {
        if let grid = connection.grid { Text(grid.label) }
        Button("Use This View’s Size") { connection.changeGrid(.set) }
          .accessibilityIdentifier("terminal-set-grid")
        Button("Follow This View") { connection.changeGrid(.follow) }
          .disabled(connection.grid?.followsThisView == true)
          .accessibilityIdentifier("terminal-follow-grid")
        Button("Keep Current Size") { connection.changeGrid(.keep) }
          .disabled(connection.grid?.fixed != false)
          .accessibilityIdentifier("terminal-keep-grid")
      }.disabled(!connection.gridLive || !connection.attached || connection.gridPending)
    }
  }
}
