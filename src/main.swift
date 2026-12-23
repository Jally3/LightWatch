import AppKit
import UserNotifications

final class Monitor: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
  let probe = Probe(), detector = Detector(), journal = Journal()
  let worker = DispatchQueue(label: "local.lightwatch.read", qos: .utility)
  let panel = Panel(), pop = NSPopover()
  var capsule: FloatingMonitor?
  var frame = Frame(), cpuHistory = [Double](), memHistory = [Double](), issues = [Issue]()
  var message: String?, denied = false, sampling = false, reading = false, sleeping = false
  var timer: Timer?, prior: Double?, generation = 0
  var logProblem = false
  var clock: Double { ProcessInfo.processInfo.systemUptime }
  func applicationDidFinishLaunching(_ n: Notification) {
    NSApp.setActivationPolicy(.accessory)
    panel.app = self
    if let i = CommandLine.arguments.firstIndex(of: "--render"), i + 1 < CommandLine.arguments.count
    {
      preview(CommandLine.arguments[i + 1])
      NSApp.terminate(nil)
      return
    }
    if CommandLine.arguments.contains("--notification-status") {
      UNUserNotificationCenter.current().getNotificationSettings { s in
        DispatchQueue.main.async {
          print("Notifications:", s.authorizationStatus.rawValue, "style:", s.alertStyle.rawValue)
          NSApp.terminate(nil)
        }
      }
      return
    }
    if NSRunningApplication.runningApplications(withBundleIdentifier: "local.qingshao.monitor")
      .contains(where: { $0.processIdentifier != getpid() && !$0.isTerminated })
    {
      NSApp.terminate(nil)
      return
    }
    pop.behavior = .transient
    pop.animates = false
    pop.contentViewController = panel
    let control = FloatingMonitor { [weak self] in self?.toggle() }
    control.onDrag = { [weak self] in self?.pop.close() }
    capsule = control
    control.orderFrontRegardless()
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
      DispatchQueue.main.async {
        self.denied = !ok
        self.update()
      }
    }
    let nc = NSWorkspace.shared.notificationCenter
    nc.addObserver(
      self, selector: #selector(sleepNow), name: NSWorkspace.willSleepNotification, object: nil)
    nc.addObserver(
      self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
    tick()
    let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.tick() }
    t.tolerance = 0.35
    RunLoop.main.add(t, forMode: .common)
    timer = t
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if capsule != nil { show() }
    return true
  }
  func applicationWillTerminate(_ n: Notification) {
    if capsule != nil {
      finish()
      worker.sync {}
    }
  }
  func finish() {
    generation += 1
    record(detector.interrupt(prior ?? clock), frame)
    prior = nil
    issues = []
    cpuHistory = []
    memHistory = []
    worker.async { self.probe.reset() }
  }
  @objc func sleepNow() {
    sleeping = true
    finish()
  }
  @objc func wake() {
    sleeping = false
    capsule?.restorePosition()
    restart()
  }
  func restart() {
    finish()
    tick()
  }
  func record(_ e: [Event], _ f: Frame) {
    guard !e.isEmpty else { return }
    worker.async {
      do {
        try self.journal.write(e, f)
        DispatchQueue.main.async { self.logProblem = false }
      } catch {
        DispatchQueue.main.async {
          self.logProblem = true
          self.flash("写入日志失败，请检查磁盘空间与权限")
        }
      }
    }
  }
  func tick() {
    guard !sleeping && !reading else { return }
    if let t = prior, clock - t > 12 { finish() }
    let version = generation
    reading = true
    worker.async {
      let result = self.probe.read()
      DispatchQueue.main.async {
        self.reading = false
        guard self.generation == version else { return }
        self.receive(result)
      }
    }
  }
  func receive(_ f: Frame) {
    frame = f
    let t = clock
    let dt = t - (prior ?? t)
    prior = t
    let e = detector.step(f, Config.load(), t, dt)
    issues = detector.alerts
    record(e, f)
    let banners = detector.forBanner(e, t)
    if let first = banners.first {
      let extra = banners.count > 1 ? " 等 \(banners.count) 项" : ""
      let leaders = (first.issue.code == "pressure" ? f.topRAM : f.topCPU).prefix(2).map { $0.name }
      let detail = first.issue.row == nil ? " · 排名前两位 " + leaders.joined(separator: "、") : ""
      notify(
        first.issue.heading + extra, "持续 \(first.elapsed) 秒，峰值 \(first.issue.maxText)" + detail)
    }
    if f.cpu >= 0 { cpuHistory = Array((cpuHistory + [f.cpu]).suffix(60)) }
    memHistory = Array((memHistory + [100 * Double(f.used) / Double(totalRAM)]).suffix(60))
    update()
  }
  func update() {
    let warn = !issues.isEmpty || logProblem || !frame.problem.isEmpty
    let details =
      ([frame.overview] + issues.map { $0.heading } + (denied ? ["未获通知权限"] : [])
      + (logProblem ? ["日志写入失败"] : [])).joined(separator: "\n")
    capsule?.update(cpu: frame.cpu, used: frame.used, warning: warn, details: details)
    if pop.isShown { panel.refresh() }
  }
  func toggle() { if pop.isShown { pop.performClose(nil) } else { show() } }
  func show() {
    guard let capsule else { return }
    capsule.orderFrontRegardless()
    checkPermission()
    _ = panel.view
    if !panel.archive.isHidden { panel.history() } else { panel.refresh() }
    NSApp.activate(ignoringOtherApps: true)
    pop.show(relativeTo: capsule.button.bounds, of: capsule.button, preferredEdge: capsule.detailEdge)
    pop.contentViewController?.view.window?.makeKey()
  }
  func flash(_ s: String) {
    message = s
    update()
    DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
      if self.message == s {
        self.message = nil
        self.update()
      }
    }
  }
  func checkPermission() {
    UNUserNotificationCenter.current().getNotificationSettings { s in
      DispatchQueue.main.async {
        self.denied = s.authorizationStatus == .denied || s.authorizationStatus == .notDetermined
        self.update()
      }
    }
  }
  func notify(_ title: String, _ body: String) {
    let c = UNMutableNotificationContent()
    c.title = title
    c.body = body
    c.sound = .default
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)
    ) { error in
      if error != nil {
        DispatchQueue.main.async {
          self.flash("未能发送通知，请检查系统通知权限")
          self.checkPermission()
        }
      }
    }
  }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void
  ) { done([.banner, .list, .sound]) }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler done: @escaping () -> Void
  ) {
    DispatchQueue.main.async {
      self.show()
      done()
    }
  }
  func sample(_ row: Row) {
    guard !sampling else { return }
    sampling = true
    flash("正在取样 \(row.name)…")
    DispatchQueue.global(qos: .utility).async {
      do {
        try Journal().prepare()
        let path = folder.appendingPathComponent(
          "取样-\(row.id.pid)-\(Int(Date().timeIntervalSince1970)).txt")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
        p.arguments = [String(row.id.pid), "3", "5", "-file", path.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard row.id.info().parent >= 0 else { throw CocoaError(.fileNoSuchFile) }
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0, FileManager.default.fileExists(atPath: path.path) else {
          throw CocoaError(.fileReadNoPermission)
        }
        DispatchQueue.main.async {
          self.sampling = false
          self.flash("取样完成，已保存到日志目录")
          NSWorkspace.shared.open(path)
        }
      } catch {
        DispatchQueue.main.async {
          self.sampling = false
          self.flash("取样失败，进程已退出或受系统保护")
        }
      }
    }
  }
  func preview(_ base: String) {
    _ = panel.view
    (panel.view as? Surface)?.fill = .windowBackgroundColor
    frame = Frame(cpu: 23, used: 18 * GB, swap: 2 * GB, pressure: 1)
    frame.topCPU = ["Example", "Editor Helper", "Simulator", "Mail", "WindowServer"].enumerated()
      .map {
        Row(
          id: Key(pid: Int32(13450 + $0.offset), birth: 1), cpu: 93 / Double($0.offset + 1),
          bytes: GB, name: $0.element)
      }
    cpuHistory = (0..<60).map { 22 + 12 * sin(Double($0) / 3) }
    memHistory = (0..<60).map { 70 + 3 * sin(Double($0) / 5) }
    let win = NSWindow(
      contentRect: panel.view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
    win.contentView = panel.view
    for name in ["main", "settings"] {
      panel.main.isHidden = name == "settings"
      panel.prefs.isHidden = name == "main"
      panel.refresh()
      panel.view.layoutSubtreeIfNeeded()
      let v = panel.view
      let r = v.bounds
      if let rep = v.bitmapImageRepForCachingDisplay(in: r) {
        v.cacheDisplay(in: r, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(
          to: URL(fileURLWithPath: base + name + ".png"))
      }
    }
  }
}
let delegate = Monitor()
let app = NSApplication.shared
app.delegate = delegate
app.run()
