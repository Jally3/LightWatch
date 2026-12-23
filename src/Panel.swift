import AppKit
import ServiceManagement

final class Surface: NSView {
  override var isFlipped: Bool { true }
  var fill: NSColor = .clear
  override func draw(_ dirtyRect: NSRect) {
    fill.setFill()
    NSBezierPath(roundedRect: bounds, xRadius: 13, yRadius: 13).fill()
  }
}
final class Spark: NSView {
  var color = NSColor.systemTeal
  var data: [Double] = [] { didSet { needsDisplay = true } }
  override func draw(_ dirtyRect: NSRect) {
    let path = NSBezierPath()
    let y: (Double) -> Double = { 2 + min(100, max(0, $0)) * (self.bounds.height - 4) / 100 }
    let width = bounds.width
    color.withAlphaComponent(0.15).setFill()
    NSRect(x: 0, y: 1, width: width, height: 1).fill()
    guard let last = data.last else { return }
    let left = width - 3 - Double(data.count - 1) * (width - 6) / 59
    for (i, v) in data.enumerated() {
      let pt = NSPoint(x: left + Double(i) * (width - 6) / 59, y: y(v))
      if i == 0 { path.move(to: pt) } else { path.line(to: pt) }
    }
    color.setStroke()
    path.lineWidth = 1.8
    path.lineJoinStyle = .round
    path.stroke()
    color.setFill()
    NSBezierPath(ovalIn: NSRect(x: width - 6, y: y(last) - 2.5, width: 5, height: 5)).fill()
  }
}
final class Panel: NSViewController {
  weak var app: Monitor!
  let main = Surface(), prefs = Surface(), archive = Surface(), cpuChart = Spark(),
    ramChart = Spark()
  var head = NSTextField(), cpu = NSTextField(), ram = NSTextField(), foot = NSTextField(),
    status = NSTextField()
  var tabs = NSSegmentedControl(), names = [NSTextField](), ids = [NSTextField](),
    vals = [NSTextField](), buttons = [NSButton]()
  var fields = [NSPopUpButton](), login = NSButton(), notifications = NSButton(),
    notice = NSTextField()
  var rows = [Row]()
  var settings = false
  var alertButton = NSButton()
  let report = NSTextView.scrollableTextView()
  let teal = NSColor.systemTeal, blue = NSColor.systemBlue
  @discardableResult func label(
    _ parent: NSView, _ s: String, _ x: Int, _ y: Int, _ w: Int, _ size: CGFloat = 13,
    _ weight: NSFont.Weight = .regular, _ color: NSColor = .labelColor
  ) -> NSTextField {
    let l = NSTextField(labelWithString: s)
    l.font = NSFont.systemFont(ofSize: size, weight: weight)
    l.textColor = color
    l.lineBreakMode = .byTruncatingTail
    l.maximumNumberOfLines = 1
    l.frame = NSRect(x: x, y: y, width: w, height: Int(size * 1.5 + 3))
    parent.addSubview(l)
    return l
  }
  @discardableResult func button(
    _ p: NSView, _ title: String, _ x: Int, _ y: Int, _ w: Int, _ action: Selector,
    _ icon: String? = nil
  ) -> NSButton {
    let b = NSButton(title: title, target: self, action: action)
    b.isBordered = false
    b.bezelStyle = .inline
    b.font = .systemFont(ofSize: 13, weight: .medium)
    b.contentTintColor = .controlAccentColor
    if let name = icon {
      b.image = NSImage(systemSymbolName: name, accessibilityDescription: title)
      b.toolTip = title
      b.imagePosition = .imageOnly
    }
    b.frame = NSRect(x: x, y: y, width: w, height: 28)
    p.addSubview(b)
    return b
  }
  func line(_ p: NSView, _ y: Int) {
    let l = NSBox(frame: NSRect(x: 18, y: y, width: 330, height: 1))
    l.boxType = .separator
    p.addSubview(l)
  }
  func metric(_ x: Int, _ title: String, _ chart: Spark, _ color: NSColor) -> NSTextField {
    let box = Surface(frame: NSRect(x: x, y: 54, width: 160, height: 102))
    box.fill = color.withAlphaComponent(0.085)
    main.addSubview(box)
    label(box, title, 11, 9, 140, 12, .medium, .secondaryLabelColor)
    chart.frame = NSRect(x: 11, y: 63, width: 138, height: 30)
    chart.color = color
    box.addSubview(chart)
    chart.toolTip = "近 5 分钟 · 每 5 秒采样"
    return label(box, "—", 10, 27, 146, 23, .semibold)
  }
  override func loadView() {
    view = Surface(frame: NSRect(x: 0, y: 0, width: 366, height: 524))
    for p in [main, prefs, archive] {
      p.frame = view.bounds
      view.addSubview(p)
    }
    prefs.isHidden = true
    archive.isHidden = true
    button(archive, "返回", 10, 11, 56, #selector(back))
    label(archive, "近期异常", 139, 14, 95, 15, .semibold)
    button(archive, "完整日志", 261, 11, 94, #selector(fullLog))
    report.frame = NSRect(x: 13, y: 54, width: 340, height: 452)
    archive.addSubview(report)
    if let text = report.documentView as? NSTextView {
      text.isEditable = false
      text.textContainerInset = NSSize(width: 7, height: 9)
      text.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
      text.textContainer?.lineBreakMode = .byCharWrapping
    }
    let mark = NSImageView(frame: NSRect(x: 17, y: 14, width: 23, height: 23))
    mark.image = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: nil)
    mark.imageScaling = .scaleProportionallyUpOrDown
    mark.contentTintColor = teal
    main.addSubview(mark)
    label(main, "LightWatch", 46, 14, 102, 16, .semibold)
    head = label(main, "采样中", 153, 17, 154, 12, .medium, .secondaryLabelColor)
    button(main, "设置", 317, 11, 34, #selector(toggleSettings), "gearshape")
    cpu = metric(18, "整机 CPU", cpuChart, blue)
    ram = metric(188, "已用内存 · 估算", ramChart, teal)
    foot = label(main, "", 18, 167, 330, 12, .regular, .secondaryLabelColor)
    label(main, "进程排行", 18, 203, 110, 14, .semibold)
    tabs = NSSegmentedControl(
      labels: ["CPU", "内存"], trackingMode: .selectOne, target: self, action: #selector(refresh))
    tabs.frame = NSRect(x: 213, y: 196, width: 136, height: 30)
    tabs.selectedSegment = 0
    main.addSubview(tabs)
    for (t, x) in [("进程", 18), ("PID", 181), ("占用", 262), ("取样", 318)] {
      label(main, t, x, 237, 48, 11, .medium, .secondaryLabelColor)
    }
    for i in 0..<5 {
      let y = 261 + 31 * i
      names.append(label(main, "", 18, y, 157, 13, .medium))
      ids.append(label(main, "", 181, y + 1, 52, 12, .regular, .secondaryLabelColor))
      let v = label(main, "", 231, y, 72, 13, .medium)
      v.alignment = .right
      vals.append(v)
      let b = button(main, "采集 3 秒调用栈", 314, y - 6, 34, #selector(sample(_:)), "waveform")
      b.tag = i
      buttons.append(b)
    }
    line(main, 419)
    alertButton = button(main, "异常记录", 12, 427, 90, #selector(history))
    status = label(main, "", 18, 457, 330, 12, .regular, .secondaryLabelColor)
    button(main, "日志目录", 257, 427, 96, #selector(directory))
    line(main, 482)
    button(main, "活动监视器", 10, 489, 95, #selector(activity))
    button(main, "退出 LightWatch", 221, 489, 138, #selector(quit))
    label(prefs, "监控设置", 18, 14, 180, 17, .semibold)
    button(prefs, "完成", 290, 10, 60, #selector(toggleSettings))
    let options = [
      ("单进程 CPU（单核 100%）", [50, 70, 80, 90, 100, 150, 200], "%"),
      ("单进程内存", [1, 2, 3, 4, 6, 8, 12, 16], " GB"), ("单进程持续时间", [15, 30, 60, 120, 300], " 秒"),
      ("整机 CPU（持续 2 分钟）", [60, 70, 80, 85, 90, 95], "%"),
    ]
    let c = Config.load()
    for (i, (title, values, unit)) in options.enumerated() {
      let y = 65 + i * 44
      label(prefs, title, 18, y, 229)
      let b = NSPopUpButton(
        frame: NSRect(x: 243, y: y - 6, width: 108, height: 30), pullsDown: false)
      for v in values {
        b.addItem(withTitle: "\(v)" + unit)
        b.lastItem?.tag = v
      }
      b.selectItem(withTag: [c.cpu, c.memory, c.duration, c.overall][i])
      b.target = self
      b.action = #selector(changed)
      prefs.addSubview(b)
      fields.append(b)
    }
    label(prefs, "内存压力偏高持续 60 秒、严重持续 10 秒时提醒。", 18, 241, 333, 12, .regular, .secondaryLabelColor)
    label(prefs, "同一异常 10 分钟内只通知一次，仍会记录变化。", 18, 264, 333, 12, .regular, .secondaryLabelColor)
    line(prefs, 301)
    login = NSButton(checkboxWithTitle: "登录时自动启动", target: self, action: #selector(launch))
    login.frame = NSRect(x: 18, y: 315, width: 170, height: 27)
    prefs.addSubview(login)
    notifications = button(prefs, "通知设置", 248, 314, 102, #selector(permission))
    button(prefs, "发送测试通知", 11, 353, 112, #selector(test))
    notice = label(prefs, "", 18, 391, 330, 12, .medium, .secondaryLabelColor)
    line(prefs, 428)
    label(prefs, "每 5 秒读取一次，仅保存在本机。", 18, 444, 332, 12, .regular, .secondaryLabelColor)
    label(prefs, "只监控和提醒，不会暂停或终止任何进程。", 18, 469, 332, 12, .regular, .secondaryLabelColor)
  }
  @objc func refresh() {
    let f = app.frame
    let hot = app.issues.count
    head.stringValue = hot > 0 ? "●  \(hot) 项异常" : "监控中  ·  每 5 秒"
    head.textColor = hot > 0 ? .systemOrange : .secondaryLabelColor
    cpu.stringValue = percent(f.cpu)
    ram.stringValue = f.used == 0 ? "—" : String(format: "%.1f GB", Double(f.used) / Double(GB))
    cpuChart.data = app.cpuHistory
    ramChart.data = app.memHistory
    foot.stringValue =
      "压力\(level(f.pressure))    ·    总内存 \(totalRAM/GB) GB    ·    Swap \(mem(f.swap))"
    foot.textColor =
      f.pressure == 4 ? .systemRed : (f.pressure == 2 ? .systemOrange : .secondaryLabelColor)
    let byCPU = tabs.selectedSegment == 0
    rows = byCPU ? f.topCPU : f.topRAM
    for i in 0..<5 {
      let r = i < rows.count ? rows[i] : nil
      names[i].stringValue = r?.name ?? ""
      names[i].toolTip = r?.details
      ids[i].stringValue = r.map { String($0.id.pid) } ?? ""
      vals[i].stringValue = r.map { byCPU ? percent($0.cpu) : mem($0.bytes) } ?? ""
      buttons[i].isHidden = r == nil
      buttons[i].isEnabled = !app.sampling
      buttons[i].toolTip = r.map { "对 \($0.name)（\($0.id.pid)）取样 3 秒" }
    }
    let summary = app.issues.map { $0.heading + " · 峰值 " + $0.maxText }.joined(separator: "\n")
    status.stringValue =
      app.message
      ?? (app.logProblem
        ? "异常日志写入失败"
        : !f.problem.isEmpty
          ? f.problem
          : (app.issues.first?.heading ?? (app.denied ? "通知未开启 · 可在设置中允许" : "当前没有持续异常")))
    status.toolTip = summary.isEmpty ? status.stringValue : summary
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    notice.stringValue = app.message ?? (app.denied ? "通知未开启，请到系统设置中允许。" : "调整阈值后，持续时间重新计算。")
  }
  @objc func toggleSettings() {
    settings.toggle()
    prefs.isHidden = !settings
    main.isHidden = settings
    app.checkPermission()
    refresh()
  }
  @objc func changed() {
    for (b, k) in zip(fields, ["cpu", "ram", "time", "overall"]) {
      defaults.set(b.selectedTag(), forKey: k)
    }
    app.restart()
  }
  @objc func launch() {
    do {
      if login.state == .on {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      if SMAppService.mainApp.status == .requiresApproval {
        SMAppService.openSystemSettingsLoginItems()
      }
    } catch { app.flash("无法修改登录项，请在系统设置中检查") }
    refresh()
  }
  @objc func permission() {
    if let u = URL(
      string:
        "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=local.qingshao.monitor"
    ) {
      NSWorkspace.shared.open(u)
    }
  }
  @objc func test() { app.notify("LightWatch · 测试通知", "通知正常。此测试不会写入异常记录。") }
  @objc func sample(_ sender: NSButton) {
    if sender.tag < rows.count { app.sample(rows[sender.tag]) }
  }
  @objc func back() {
    archive.isHidden = true
    main.isHidden = false
    refresh()
  }
  @objc func history() {
    main.isHidden = true
    archive.isHidden = false
    guard let text = report.documentView as? NSTextView else { return }
    let live = app.issues.map { "正在持续 · " + $0.heading + " · 峰值 " + $0.maxText }.joined(
      separator: "\n")
    var past = "暂无异常记录。"
    if let file = try? FileHandle(forReadingFrom: logURL) {
      defer { try? file.close() }
      let end = (try? file.seekToEnd()) ?? 0
      if end > 65536 { try? file.seek(toOffset: end - 65536) }
      let data = (try? file.read(upToCount: 65536)) ?? Data()
      let split = String(decoding: data, as: UTF8.self).components(separatedBy: "\n──── ")
        .dropFirst()
      if !split.isEmpty { past = split.reversed().map { "──── " + $0 }.joined(separator: "\n") }
    }
    text.string = (live.isEmpty ? "" : live + "\n\n") + past
    text.scrollToBeginningOfDocument(nil)
  }
  @objc func fullLog() {
    if FileManager.default.fileExists(atPath: logURL.path) {
      NSWorkspace.shared.open(logURL)
    } else {
      app.flash("尚无异常记录")
    }
  }
  @objc func directory() {
    do {
      try Journal().prepare()
      NSWorkspace.shared.open(folder)
    } catch { app.flash("无法打开日志目录") }
  }
  @objc func activity() {
    NSWorkspace.shared.open(
      URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
  }
  @objc func quit() { NSApp.terminate(nil) }
}
