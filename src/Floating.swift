import AppKit

/// AppKit screen coordinates, with the origin at the bottom left.
struct CapsulePlacement: Codable {
  let display: String
  private let x, y: CGFloat

  init(display: String, origin: CGPoint, in screen: CGRect, size: CGSize) {
    self.display = display
    let safe = screen.insetBy(dx: 8, dy: 8)
    func fraction(_ offset: CGFloat, _ span: CGFloat) -> CGFloat {
      if offset <= 12 || span <= 0 { return 0 }
      if offset >= span - 12 { return 1 }
      return offset / span
    }
    x = fraction(origin.x - safe.minX, safe.width - size.width)
    y = fraction(origin.y - safe.minY, safe.height - size.height)
  }

  func origin(in screens: [String: CGRect], fallback: CGRect, size: CGSize) -> CGPoint {
    let safe = (screens[display] ?? fallback).insetBy(dx: 8, dy: 8)
    return CGPoint(
      x: (safe.minX + min(1, max(0, x)) * max(0, safe.width - size.width)).rounded(),
      y: (safe.minY + min(1, max(0, y)) * max(0, safe.height - size.height)).rounded())
  }

  static func isDrag(from start: CGPoint, to end: CGPoint) -> Bool {
    hypot(end.x - start.x, end.y - start.y) >= 4
  }

  static func edge(for frame: CGRect, in screen: CGRect) -> NSRectEdge {
    // Allow space for the 366 x 524 detail view, its arrow and shadow.
    let below = frame.minY - screen.minY, above = screen.maxY - frame.maxY
    let left = frame.minX - screen.minX, right = screen.maxX - frame.maxX
    if max(below, above) < 550 && max(left, right) >= 392 {
      return left > right ? .minX : .maxX
    }
    return below > above ? .minY : .maxY
  }
}

private extension NSScreen {
  var placementID: String {
    guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
      let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue()
    else { return localizedName }
    return CFUUIDCreateString(nil, uuid) as String
  }
}

private final class CapsuleButton: NSButton {
  private var start: CGPoint?
  private var original = CGPoint.zero
  private var dragging = false

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    guard let window else { return }
    start = window.convertPoint(toScreen: event.locationInWindow)
    original = window.frame.origin
    dragging = false
  }

  override func mouseDragged(with event: NSEvent) {
    guard let window = window as? FloatingMonitor else { return }
    move(window, to: window.convertPoint(toScreen: event.locationInWindow))
  }

  private func move(_ window: FloatingMonitor, to point: CGPoint) {
    guard let start else { return }
    if !dragging {
      guard CapsulePlacement.isDrag(from: start, to: point) else { return }
      dragging = true
      window.onDrag?()
    }
    window.setFrameOrigin(CGPoint(x: original.x + point.x - start.x, y: original.y + point.y - start.y))
  }

  override func mouseUp(with event: NSEvent) {
    guard let window = window as? FloatingMonitor, start != nil else { return }
    // A quick release can arrive without a final mouseDragged event.
    let point = window.convertPoint(toScreen: event.locationInWindow)
    move(window, to: point)
    start = nil
    if dragging {
      window.finishDrag(at: point)
    } else if let action {
      sendAction(action, to: target)
    }
    dragging = false
  }
}

final class FloatingMonitor: NSPanel {
  let button: NSButton = CapsuleButton()
  let indicator = NSImageView()
  private let cpuValue = NSTextField(labelWithString: "—")
  private let ramValue = NSTextField(labelWithString: "—")
  private let toggle: () -> Void
  private let positionKey = "capsulePlacement"
  var onDrag: (() -> Void)?
  override var canBecomeMain: Bool { false }
  override var canBecomeKey: Bool { false }

  init(toggle: @escaping () -> Void) {
    self.toggle = toggle
    super.init(contentRect: NSRect(x: 0, y: 0, width: 188, height: 34),
               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    title = "LightWatch"
    isReleasedWhenClosed = false
    isFloatingPanel = true
    level = .floating
    collectionBehavior = [
      .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]
    hidesOnDeactivate = false
    backgroundColor = .clear
    isOpaque = false
    hasShadow = true
    animationBehavior = .none

    let glass = NSVisualEffectView(frame: NSRect(origin: .zero, size: frame.size))
    glass.material = .popover
    glass.blendingMode = .behindWindow
    glass.state = .active
    glass.wantsLayer = true
    glass.layer?.cornerRadius = frame.height / 2
    glass.layer?.masksToBounds = true
    glass.layer?.borderWidth = 0.75
    glass.layer?.borderColor = NSColor.white.withAlphaComponent(0.28).cgColor
    contentView = glass

    indicator.frame = NSRect(x: 10, y: 8, width: 18, height: 18)
    indicator.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
    glass.addSubview(indicator)
    let divider = NSBox(frame: NSRect(x: 99, y: 10, width: 1, height: 14))
    divider.boxType = .separator
    glass.addSubview(divider)
    for (caption, x, value, width) in [("CPU", 30, cpuValue, 42), ("RAM", 107, ramValue, 47)] {
      let label = NSTextField(labelWithString: caption)
      label.frame = NSRect(x: x, y: 10, width: 27, height: 14)
      label.font = .systemFont(ofSize: 10, weight: .semibold)
      label.textColor = .secondaryLabelColor
      glass.addSubview(label)
      value.frame = NSRect(x: x + 25, y: 9, width: width, height: 16)
      value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
      value.alignment = .center
      glass.addSubview(value)
    }
    button.frame = glass.bounds
    button.isBordered = false
    button.isTransparent = true
    button.title = ""
    button.target = self
    button.action = #selector(pressed)
    button.setAccessibilityHelp("单击查看监控详情，拖动调整位置")
    glass.addSubview(button)
    update(cpu: -1, used: 0, warning: false, details: "正在采样…")
    restorePosition()
    NotificationCenter.default.addObserver(
      self, selector: #selector(screenChanged(_:)),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
  }

  @objc private func pressed() { toggle() }

  func update(cpu: Double, used: UInt64, warning: Bool, details: String) {
    let load = percent(cpu)
    let memory = used > 0 ? String(format: "%.1fG", Double(used) / Double(GB)) : "—"
    if cpuValue.stringValue != load { cpuValue.stringValue = load }
    if ramValue.stringValue != memory { ramValue.stringValue = memory }
    let symbol = warning ? "exclamationmark.triangle.fill" : "waveform.path.ecg"
    indicator.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    indicator.contentTintColor = warning ? .systemOrange : .systemTeal
    button.toolTip = details
    button.setAccessibilityLabel("LightWatch\(warning ? "异常" : "")，CPU \(load)，RAM \(memory)")
  }

  @objc private func screenChanged(_ notification: Notification) { restorePosition() }

  func restorePosition() {
    guard let primary = NSScreen.screens.first else { return }
    let safe = primary.visibleFrame
    var screens = [String: CGRect]()
    for screen in NSScreen.screens { screens[screen.placementID] = screen.visibleFrame }
    let saved = defaults.data(forKey: positionKey).flatMap {
      try? JSONDecoder().decode(CapsulePlacement.self, from: $0)
    }
    let initial = CGPoint(x: safe.maxX - frame.width - 16, y: safe.maxY - frame.height - 16)
    setFrameOrigin(saved?.origin(in: screens, fallback: safe, size: frame.size) ?? initial)
  }

  fileprivate func finishDrag(at point: CGPoint) {
    guard let target = NSScreen.screens.first(where: { $0.frame.contains(point) })
      ?? screen ?? NSScreen.screens.first else { return }
    let placement = CapsulePlacement(display: target.placementID, origin: frame.origin,
                                     in: target.visibleFrame, size: frame.size)
    if let data = try? JSONEncoder().encode(placement) {
      defaults.set(data, forKey: positionKey)
    }
    setFrameOrigin(placement.origin(in: [:], fallback: target.visibleFrame, size: frame.size))
  }

  var detailEdge: NSRectEdge {
    CapsulePlacement.edge(for: frame, in: screen?.visibleFrame ?? frame)
  }
}
