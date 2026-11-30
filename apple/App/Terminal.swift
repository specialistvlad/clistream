import SwiftTerm
import SwiftUI

extension TerminalView: TerminalRenderer {
  func receive(_ bytes: Data) { feed(byteArray: Array(bytes)[...]) }
  var columns: Int { getTerminal().cols }
  var rows: Int { getTerminal().rows }
  var gridCellSize: CGSize {
    var size = getOptimalFrameSize().size
    #if os(macOS)
      if subviews.contains(where: { $0 is NSScroller && !$0.isHidden }) {
        size.width -= NSScroller.scrollerWidth(for: .regular, scrollerStyle: scrollerStyle)
      }
    #endif
    return CGSize(width: size.width / CGFloat(max(1, columns)), height: size.height / CGFloat(max(1, rows)))
  }

  func applyGrid(_ grid: TerminalGrid) {
    let terminal = getTerminal()
    if terminal.cols != grid.Cols || terminal.rows != grid.Rows {
      terminal.resize(cols: grid.Cols, rows: grid.Rows)
    }
    let optimal = getOptimalFrameSize().size
    let exact = CGSize(width: optimal.width.nextUp, height: optimal.height.nextUp)
    if frame.size != exact {
      #if os(macOS)
        setFrameSize(exact)
      #else
        frame.size = exact
      #endif
    }
    #if os(macOS)
      superview?.superview?.needsLayout = true
      needsDisplay = true
    #else
      superview?.superview?.setNeedsLayout()
      setNeedsDisplay()
    #endif
  }
}

final class TerminalDelegate: NSObject, TerminalViewDelegate {
  let connection: Connection
  init(_ connection: Connection) { self.connection = connection }
  func send(source: TerminalView, data: ArraySlice<UInt8>) {
    let bytes = Data(data)
    MainActor.assumeIsolated {
      #if os(macOS)
        if connection.selected?.Mode == "pipe", bytes == Data([13]),
          let event = NSApp.currentEvent, event.type == .keyDown, [36, 76].contains(event.keyCode) {
          connection.send(.bytes(Data([10])))
          return
        }
      #endif
      connection.send(.bytes(bytes))
    }
  }
  func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {}
  func setTerminalTitle(source: TerminalView, title: String) {}
  func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
  func scrolled(source: TerminalView, position: Double) {}
  func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {}
  func bell(source: TerminalView) {}
  func clipboardCopy(source: TerminalView, content: Data) {}
  func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {}
  func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
}

private func visibleText(in view: TerminalView) -> String {
  let terminal = view.getTerminal()
  return (0..<terminal.rows).compactMap {
    terminal.getLine(row: $0)?.translateToString(trimRight: true)
  }
  .joined(separator: "\n").trimmingCharacters(in: .newlines)
}

#if os(macOS)
  private final class AccessibleTerminal: TerminalView {
    private var keyMonitor: Any?
    var focusOnMount = false

    func focusIfMounted() {
      guard focusOnMount, let window else { return }
      DispatchQueue.main.async { [weak self, weak window] in
        guard let self, let window, self.window === window, self.focusOnMount else { return }
        self.focusOnMount = false
        window.makeFirstResponder(self)
      }
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil }
      guard window != nil else { return }
      focusIfMounted()
      // AppKit dispatches key equivalents before sending keyDown to the
      // first responder. Only consume conventional control letters belonging
      // to this terminal. SwiftTerm handles negotiated keyboard protocols.
      keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
        guard let self, let window = self.window, event.window === window,
          window.firstResponder === self, self.getTerminal().keyboardEnhancementFlags.isEmpty,
          event.modifierFlags.intersection([.command, .option, .control, .shift]) == .control
        else { return event }
        if let byte = event.characters?.utf8.first, event.characters?.utf8.count == 1,
          (1...26).contains(byte) {
          self.send([byte])
          return nil
        }
        guard let letter = event.charactersIgnoringModifiers?.lowercased().utf8,
          letter.count == 1, let byte = letter.first, (97...122).contains(byte)
        else { return event }
        self.send([byte - 96])
        return nil
      }
    }
    override func mouseDown(with event: NSEvent) {
      window?.makeFirstResponder(self)
      super.mouseDown(with: event)
    }
    override func viewDidChangeEffectiveAppearance() {
      super.viewDidChangeEffectiveAppearance()
      effectiveAppearance.performAsCurrentDrawingAppearance {
        configureNativeColors()
        caretColor = .textColor
        selectedTextBackgroundColor = .selectedTextBackgroundColor
      }
      needsDisplay = true
    }
    override func accessibilityValue() -> Any? { visibleText(in: self) }
  }

  final class TerminalHost: NSView {
    let terminal: TerminalView
    let connection: Connection
    let canvas = NSView()
    var allowsAutomaticSizing = true
    override var isFlipped: Bool { true }

    init(terminal: TerminalView, connection: Connection) {
      self.terminal = terminal
      self.connection = connection
      super.init(frame: .zero)
      wantsLayer = true
      layer?.masksToBounds = true
      addSubview(canvas)
      canvas.addSubview(terminal)
      if connection.selected?.Mode == "pty" {
        addGestureRecognizer(NSMagnificationGestureRecognizer(target: self, action: #selector(pinch(_:))))
      }
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
      super.layout()
      guard connection.selected?.Mode == "pty" else {
        canvas.frame = bounds
        canvas.bounds = bounds
        terminal.frame = bounds
        return
      }
      let size = terminal.frame.size
      guard size.width > 0, size.height > 0 else { return }
      canvas.frame = connection.viewport.frame(for: size, in: bounds.size)
      canvas.bounds = CGRect(origin: .zero, size: size)
      let view = bounds.size
      let window = window?.contentLayoutRect.size ?? .zero
      let cell = terminal.gridCellSize
      let allowed = allowsAutomaticSizing
      DispatchQueue.main.async { [weak self] in
        self?.connection.terminalLayout(view: view, window: window, cell: cell, allowsAutomaticSizing: allowed)
      }
    }

    @objc private func pinch(_ recognizer: NSMagnificationGestureRecognizer) {
      connection.zoomTerminal(1 + recognizer.magnification, around: recognizer.location(in: self))
      recognizer.magnification = 0
    }
  }

  struct LiveTerminal: NSViewRepresentable {
    @ObservedObject var connection: Connection
    var suppressCursor = false
    var allowsAutomaticSizing = true
    func makeCoordinator() -> TerminalDelegate { TerminalDelegate(connection) }
    func makeNSView(context: Context) -> TerminalHost {
      let view = connection.terminal ?? AccessibleTerminal(
        frame: .zero, font: .monospacedSystemFont(ofSize: 12.5, weight: .regular))
      if connection.terminal == nil { view.getTerminal().setCursorStyle(.steadyBlock) }
      view.terminalDelegate = context.coordinator
      view.setAccessibilityElement(true)
      view.setAccessibilityRole(.textArea)
      view.setAccessibilityLabel("Terminal")
      view.setAccessibilityIdentifier("session-terminal")
      let host = TerminalHost(terminal: view, connection: connection)
      host.allowsAutomaticSizing = allowsAutomaticSizing
      connection.install(view)
      if let terminal = view as? AccessibleTerminal {
        terminal.focusOnMount = !connection.readOnly
        terminal.focusIfMounted()
      }
      return host
    }
    func updateNSView(_ host: TerminalHost, context: Context) {
      host.allowsAutomaticSizing = allowsAutomaticSizing
      host.needsLayout = true
      // The Metal renderer reads the emulator's cursor state during a redraw.
      if suppressCursor { host.terminal.getTerminal().hideCursor() }
    }
  }
#else
  private final class TouchTerminal: TerminalView {
    override func didMoveToWindow() {
      super.didMoveToWindow()
      guard let window else {
        if isFirstResponder { _ = resignFirstResponder() }
        return
      }
      if !(inputAccessoryView is TerminalKeyBar) { inputAccessoryView = TerminalKeyBar(terminal: self) }
      applyPalette()
      applyTextSize()
      DispatchQueue.main.async { [weak self, weak window] in
        guard let self, let window, self.window === window else { return }
        _ = self.becomeFirstResponder()
      }
    }

    override init(frame: CGRect) {
      super.init(frame: frame)
      registerForTraitChanges(UITraitCollection.systemTraitsAffectingColorAppearance) {
        (view: TouchTerminal, _) in view.applyPalette()
      }
      registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitHorizontalSizeClass.self]) {
        (view: TouchTerminal, _) in view.applyTextSize()
      }
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    private func applyPalette() {
      let foreground = UIColor.label.resolvedColor(with: traitCollection)
      let background = UIColor.systemBackground.resolvedColor(with: traitCollection)
      nativeForegroundColor = foreground
      nativeBackgroundColor = background
      backgroundColor = background
      caretColor = foreground
      caretTextColor = background
      setNeedsDisplay()
    }

    private func applyTextSize() {
      if let connection = (terminalDelegate as? TerminalDelegate)?.connection,
        connection.selected?.Mode == "pty" { return }
      let base = UIFont.monospacedSystemFont(ofSize: traitCollection.horizontalSizeClass == .regular ? 13 : 12, weight: .regular)
      let scaled = UIFontMetrics(forTextStyle: .body).scaledFont(for: base, compatibleWith: traitCollection)
      if font != scaled { font = scaled }
    }

    private lazy var controlLetters: [UIKeyCommand] = (97...122).map { code in
      let command = UIKeyCommand(
        input: String(UnicodeScalar(code)!), modifierFlags: .control,
        action: #selector(sendControlLetter(_:)))
      command.wantsPriorityOverSystemBehavior = true
      return command
    }

    override var keyCommands: [UIKeyCommand]? {
      let inherited = super.keyCommands ?? []
      guard isFirstResponder else { return inherited }
      // Applications that negotiate enhanced keyboard reporting own their
      // modifier encoding. In a conventional PTY these are ASCII controls.
      return getTerminal().keyboardEnhancementFlags.isEmpty ? inherited + controlLetters : inherited
    }

    @objc private func sendControlLetter(_ command: UIKeyCommand) {
      guard let byte = command.input?.utf8.first, (97...122).contains(byte) else { return }
      send(txt: String(UnicodeScalar(byte - 96)))
    }

    override var accessibilityValue: String? {
      get { visibleText(in: self) }
      set { super.accessibilityValue = newValue }
    }

    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
      if recognizer is UITapGestureRecognizer, !isFirstResponder, allowMouseReporting,
        getTerminal().mouseMode != .off
      {
        _ = becomeFirstResponder()
      }
      return super.gestureRecognizerShouldBegin(recognizer)
    }
  }

  final class TerminalHost: UIView {
    let terminal: TerminalView
    let connection: Connection
    let canvas = UIView()
    var allowsAutomaticSizing = true
    var layoutVariant = 0

    init(terminal: TerminalView, connection: Connection) {
      self.terminal = terminal
      self.connection = connection
      super.init(frame: .zero)
      clipsToBounds = true
      addSubview(canvas)
      canvas.addSubview(terminal)
      if connection.selected?.Mode == "pty" {
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
        pan.minimumNumberOfTouches = 2
        pan.maximumNumberOfTouches = 2
        addGestureRecognizer(pan)
      }
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
      super.layoutSubviews()
      guard connection.selected?.Mode == "pty" else {
        canvas.transform = .identity
        canvas.frame = bounds
        terminal.frame = bounds
        return
      }
      let size = terminal.frame.size
      guard size.width > 0, size.height > 0 else { return }
      let frame = connection.viewport.frame(for: size, in: bounds.size)
      canvas.bounds = CGRect(origin: .zero, size: size)
      canvas.center = CGPoint(x: frame.midX, y: frame.midY)
      canvas.transform = CGAffineTransform(scaleX: frame.width / size.width, y: frame.height / size.height)
      let view = bounds.size
      let orientation = window?.windowScene?.effectiveGeometry.interfaceOrientation.rawValue ?? 0
      let window = window?.bounds.size ?? .zero
      let cell = terminal.gridCellSize
      let allowed = allowsAutomaticSizing
      let variant = layoutVariant
      DispatchQueue.main.async { [weak self] in
        self?.connection.terminalLayout(
          view: view, window: window, cell: cell, allowsAutomaticSizing: allowed,
          variant: variant, orientation: orientation)
      }
    }

    @objc private func pinch(_ recognizer: UIPinchGestureRecognizer) {
      connection.zoomTerminal(recognizer.scale, around: recognizer.location(in: self))
      recognizer.scale = 1
    }

    @objc private func pan(_ recognizer: UIPanGestureRecognizer) {
      let delta = recognizer.translation(in: self)
      connection.panTerminal(CGSize(width: -delta.x, height: -delta.y))
      recognizer.setTranslation(.zero, in: self)
    }
  }

  struct LiveTerminal: UIViewRepresentable {
    @ObservedObject var connection: Connection
    var allowsAutomaticSizing = true
    var layoutVariant = 0
    func makeCoordinator() -> TerminalDelegate { TerminalDelegate(connection) }
    func makeUIView(context: Context) -> TerminalHost {
      let view = connection.terminal ?? TouchTerminal(frame: .zero)
      if connection.terminal == nil {
        // A steady initial caret also respects Reduce Motion. A child can
        // subsequently select its own cursor style with DECSCUSR.
        view.getTerminal().setCursorStyle(.steadyBlock)
      }
      view.returnByteSequence = connection.selected?.Mode == "pipe" ? [10] : [13]
      view.terminalDelegate = context.coordinator
      if connection.selected?.Mode == "pty" {
        // SwiftUI already accounts for keyboards and safe areas in the host.
        view.contentInsetAdjustmentBehavior = .never
        // SwiftTerm resets modes on a font change. Set the reference font
        // before installing the renderer and consuming any retained output.
        let reference = UIFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
        if view.font != reference { view.font = reference }
      }
      view.accessibilityLabel = "Terminal"
      view.accessibilityIdentifier = "session-terminal"
      let host = TerminalHost(terminal: view, connection: connection)
      host.allowsAutomaticSizing = allowsAutomaticSizing
      host.layoutVariant = layoutVariant
      connection.install(view)
      return host
    }
    func updateUIView(_ host: TerminalHost, context: Context) {
      host.allowsAutomaticSizing = allowsAutomaticSizing
      host.layoutVariant = layoutVariant
      host.setNeedsLayout()
    }
  }
#endif

extension Connection {
  var terminal: TerminalView? { renderer as? TerminalView }
  func focusTerminal() {
    #if os(macOS)
      if let terminal { terminal.window?.makeFirstResponder(terminal) }
    #else
      _ = terminal?.becomeFirstResponder()
    #endif
  }

  #if os(iOS)
    func sendArrow(_ suffix: String) {
      guard let terminal else { return }
      terminal.send(
        txt: (terminal.getTerminal().applicationCursor ? "\u{1b}O" : "\u{1b}[") + suffix)
    }
  #endif
}
