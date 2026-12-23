import AppKit

@main struct Test {
  static func placement() throws {
    let primary = CGRect(x: 0, y: 60, width: 1500, height: 890)
    let left = CGRect(x: -1200, y: -200, width: 1200, height: 1000)
    let size = CGSize(width: 188, height: 34)
    let corner = CapsulePlacement(display: "left", origin: CGPoint(x: -1190, y: 751),
                                  in: left, size: size)
    let saved = try JSONDecoder().decode(CapsulePlacement.self, from: JSONEncoder().encode(corner))
    precondition(saved.origin(in: ["left": left], fallback: primary, size: size)
      == CGPoint(x: -1192, y: 758))
    precondition(saved.origin(in: [:], fallback: primary, size: size) == CGPoint(x: 8, y: 908))
    let middle = CapsulePlacement(display: "left", origin: CGPoint(x: -694, y: 283),
                                  in: left, size: size)
    precondition(middle.origin(in: [:], fallback: primary, size: size) == CGPoint(x: 656, y: 488))
    let outside = CapsulePlacement(display: "main", origin: CGPoint(x: 1520, y: -50),
                                   in: primary, size: size)
    precondition(outside.origin(in: [:], fallback: primary, size: size) == CGPoint(x: 1304, y: 68))
    precondition(!CapsulePlacement.isDrag(from: .zero, to: CGPoint(x: 2, y: 2)))
    precondition(CapsulePlacement.isDrag(from: .zero, to: CGPoint(x: 4, y: 0)))
    let top = CGRect(x: 1304, y: 908, width: 188, height: 34)
    precondition(CapsulePlacement.edge(for: top, in: primary) == .minY)
    precondition(CapsulePlacement.edge(for: top.offsetBy(dx: 0, dy: -840), in: primary) == .maxY)
    precondition(CapsulePlacement.edge(for: top.offsetBy(dx: 0, dy: -420), in: primary) == .minX)
    let narrow = CGRect(x: 0, y: 0, width: 680, height: 700)
    let right = CGRect(x: 100, y: 350, width: 188, height: 34)
    precondition(CapsulePlacement.edge(for: right, in: narrow) == .maxX)
    precondition(CapsulePlacement.edge(for: right.offsetBy(dx: 292, dy: 0), in: narrow) == .minX)
    precondition(CapsulePlacement.edge(for: right.offsetBy(dx: 1, dy: 0), in: narrow) == .minY)
    print("Placement, display fallback, snap, drag threshold and popover edges OK")
  }
  @MainActor static func floatingControl() {
    _ = NSApplication.shared
    defaults.removeObject(forKey: "capsulePlacement")
    defer { defaults.removeObject(forKey: "capsulePlacement") }
    var clicks = 0
    let capsule = FloatingMonitor { clicks += 1 }
    precondition(capsule.level >= .floating && !capsule.hidesOnDeactivate)
    precondition(capsule.styleMask.contains(.nonactivatingPanel) && !capsule.canBecomeMain)
    guard capsule.collectionBehavior.contains([
      .canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications]) else {
      print("Missing other applications' full-screen space support")
      exit(1)
    }
    capsule.update(cpu: 99.6, used: 24 * GB, warning: false, details: "正常")
    precondition(capsule.button.accessibilityLabel()?.contains("100%") == true)
    precondition(capsule.button.accessibilityLabel()?.contains("24.0G") == true)
    let labels = capsule.contentView!.subviews.compactMap { $0 as? NSTextField }
    guard labels.contains(where: { $0.stringValue == "100%" }),
      labels.allSatisfy({ $0.intrinsicContentSize.width <= $0.frame.width }) else {
      print("Capsule clips its peak reading")
      exit(1)
    }
    let normal = capsule.indicator.image
    capsule.update(cpu: -1, used: 0, warning: true, details: "异常")
    precondition(capsule.indicator.image != nil && capsule.indicator.image != normal)
    precondition(capsule.button.accessibilityLabel()?.contains("异常") == true)
    precondition(capsule.button.toolTip == "异常")
    capsule.button.performClick(nil)
    precondition(clicks == 1)
    let center = CGPoint(x: 94, y: 17)
    precondition(capsule.contentView?.hitTest(center) === capsule.button)
    func event(_ type: NSEvent.EventType, _ dx: CGFloat) -> NSEvent {
      NSEvent.mouseEvent(with: type, location: CGPoint(x: center.x + dx, y: center.y),
                         modifierFlags: [], timestamp: 0, windowNumber: capsule.windowNumber,
                         context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    capsule.button.mouseDown(with: event(.leftMouseDown, 0))
    capsule.button.mouseDragged(with: event(.leftMouseDragged, 1))
    capsule.button.mouseUp(with: event(.leftMouseUp, 1))
    precondition(clicks == 2)
    let before = capsule.frame
    capsule.button.mouseDown(with: event(.leftMouseDown, 0))
    capsule.button.mouseDragged(with: event(.leftMouseDragged, -60))
    capsule.button.mouseUp(with: event(.leftMouseUp, 0))
    precondition(clicks == 2 && capsule.frame.minX == before.minX - 60)
    capsule.setFrameOrigin(.zero)
    capsule.restorePosition()
    precondition(capsule.frame.minX == before.minX - 60)
    capsule.button.mouseDown(with: event(.leftMouseDown, 0))
    capsule.button.mouseUp(with: event(.leftMouseUp, -12))
    guard clicks == 2 && capsule.frame.minX == before.minX - 72 else {
      print("Quick drag release: clicks", clicks, "movement", capsule.frame.minX - before.minX)
      exit(1)
    }
    capsule.button.mouseDown(with: event(.leftMouseDown, 0))
    capsule.button.mouseDragged(with: event(.leftMouseDragged, -15))
    capsule.button.mouseUp(with: event(.leftMouseUp, -8))
    precondition(clicks == 2 && capsule.frame.minX == before.minX - 95)
    capsule.setFrameOrigin(.zero)
    NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification,
                                    object: NSApp)
    precondition(capsule.frame.minX == before.minX - 95)
    print("Floating level, Spaces, display, warning and click OK")
  }
  @MainActor static func main() throws {
    try placement()
    floatingControl()
    let d = Detector()
    let c = Config()
    let id = Key(pid: getpid(), birth: 55)
    func frame(_ cpu: Double, _ bytes: UInt64 = 0, _ level: Int32 = 1, _ whole: Double = 30)
      -> Frame
    {
      Frame(cpu: whole, pressure: level, rows: [Row(id: id, cpu: cpu, bytes: bytes, name: "test")])
    }
    for i in 1...11 { precondition(d.step(frame(97), c, Double(5 * i), 5).isEmpty) }
    let e = d.step(frame(98), c, 60, 5)
    precondition(e.count == 1 && e[0].elapsed == 60 && d.forBanner(e, 60).count == 1)
    precondition(d.step(frame(112), c, 65, 5).isEmpty)
    precondition(d.step(frame(0), c, 70, 5).first?.issue.peak == 112 && d.alerts.isEmpty)
    precondition(d.forBanner(e, 120).isEmpty && d.forBanner(e, 660).count == 1)
    for i in 0...11 {
      precondition(d.step(frame(0, 5 * GB, 2, 90), c, 100 + Double(5 * i), 5).isEmpty)
    }
    let m = d.step(frame(0, 5 * GB, 2, 90), c, 160, 5)
    precondition(m.count == 2 && d.step(frame(0, 5 * GB, 4, 90), c, 165, 5).first?.action == "严重")
    precondition(d.step(frame(0, 5 * GB, 4, 90), c, 215, 5).count == 1)
    precondition(d.interrupt(215).count == 3)
    let j = Journal(URL(fileURLWithPath: CommandLine.arguments[1]))
    try j.write(m, frame(0, 5 * GB, 2))
    let content = try String(contentsOf: j.file, encoding: .utf8)
    precondition(content.contains("5.00 GB") && content.contains("系统内存压力"))
    print("Events, peak, cooldown, pressure escalation, interrupt, journal OK")
    let p = Probe()
    let a = p.read()
    print(a.overview, a.rows.count)
    let t = Date()
    while Date().timeIntervalSince(t) < 1.2 {}
    let f = p.read()
    print(
      f.overview, f.rows.count, f.topCPU.map { "\($0.name) \(percent($0.cpu))" },
      f.topRAM.map { "\($0.name) \(mem($0.bytes))" })
    let cpu = f.rows.first { $0.id.pid == getpid() }?.cpu ?? -1
    print("1 busy thread", cpu)
    precondition(cpu > 55 && cpu < 120 && f.rows.count > 10 && f.cpu >= 0 && f.used > 0)
  }
}
