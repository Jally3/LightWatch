import Foundation

let GB: UInt64 = 1 << 30
let totalRAM = ProcessInfo.processInfo.physicalMemory
let defaults = UserDefaults.standard
let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Logs/QingShao")
let logURL = folder.appendingPathComponent("异常记录.txt")
func mem(_ n: UInt64) -> String {
  n >= GB ? String(format: "%.2f GB", Double(n) / Double(GB)) : "\(n >> 20) MB"
}
func percent(_ n: Double) -> String { n < 0 ? "—" : "\(Int(n.rounded()))%" }
func level(_ p: Int32) -> String {
  switch p {
  case 1: return "正常"
  case 2: return "偏高"
  case 4: return "严重"
  default: return "未知"
  }
}
struct Config {
  var cpu = 90, duration = 60, memory = 4, overall = 85
  static func load() -> Config {
    func read(_ k: String, _ def: Int) -> Int {
      let v = defaults.integer(forKey: k)
      return v > 0 ? v : def
    }
    return Config(
      cpu: read("cpu", 90), duration: read("time", 60), memory: read("ram", 4),
      overall: read("overall", 85))
  }
}
struct Key: Hashable {
  let pid: Int32, birth: UInt64
  func info() -> (name: String, parent: Int32, path: String) {
    var a = [CChar](repeating: 0, count: 256)
    var b = [CChar](repeating: 0, count: 4096)
    let pp = identify(pid, birth, &a, 256, &b, 4096)
    let path = String(cString: b)
    let name = String(cString: a)
    let full = (path as NSString).lastPathComponent
    return (
      pp < 0
        ? "已退出"
        : (!full.isEmpty && (name.isEmpty || full.hasPrefix(name))
          ? full : (name.isEmpty ? "进程 \(pid)" : name)), pp, path
    )
  }
}
struct Row {
  let id: Key, cpu: Double, bytes: UInt64
  var name = "", parent: Int32 = 0, path = ""
  mutating func resolve() {
    let i = id.info()
    name = i.name
    parent = i.parent
    path = i.path
  }
  var details: String {
    "\(name)  PID \(id.pid)  PPID \(parent)  CPU \(percent(cpu))  内存 \(mem(bytes))  \(path)"
  }
}
struct Frame {
  var cpu: Double = -1, used: UInt64 = 0, swap: UInt64 = 0, pressure: Int32 = 0
  var rows = [Row](), topCPU = [Row](), topRAM = [Row]()
  var problem = ""
  var overview: String {
    "整机 CPU \(percent(cpu))  内存约 \(mem(used))  压力\(level(pressure))  Swap \(mem(swap))"
  }
}
final class Probe {
  var prior = [Key: UInt64](), last: Machine?
  var buffer = [Reading](repeating: Reading(), count: 4096)
  func reset() {
    prior.removeAll()
    last = nil
  }
  func read() -> Frame {
    let now = state()
    let prev = last
    last = now
    var f = Frame(used: now.used, swap: now.swap, pressure: now.pressure)
    if let p = prev, p.valid > 0 && now.valid > 0 {
      let busy = Double(now.busy &- p.busy)
      let idle = Double(now.idle &- p.idle)
      if busy + idle > 0 { f.cpu = 100 * busy / (busy + idle) }
    }
    var count = collect(&buffer, Int32(buffer.count))
    while count == -2 && buffer.count < 131072 {
      buffer += [Reading](repeating: Reading(), count: buffer.count)
      count = collect(&buffer, Int32(buffer.count))
    }
    if count <= 0 {
      f.problem = "无法读取进程"
      prior.removeAll()
      return f
    }
    var next = [Key: UInt64](minimumCapacity: Int(count))
    f.rows.reserveCapacity(Int(count))
    for i in 0..<Int(count) {
      let r = buffer[i]
      let id = Key(pid: r.pid, birth: r.birth)
      var cpu = -1.0
      if let old = prior[id], let p = prev, now.ticks > p.ticks && r.cpu >= old {
        cpu = 100 * Double(r.cpu - old) / Double(now.ticks - p.ticks)
      }
      next[id] = r.cpu
      f.rows.append(Row(id: id, cpu: cpu, bytes: r.bytes))
    }
    prior = next
    func top(_ order: (Row, Row) -> Bool) -> [Row] {
      f.rows.sorted(by: order).prefix(5).map {
        var r = $0
        r.resolve()
        return r
      }
    }
    f.topCPU = top { $0.cpu > $1.cpu }
    f.topRAM = top { $0.bytes > $1.bytes }
    return f
  }
}
struct Issue {
  let code: String, label: String, start: Double
  var row: Row?, peak: Double, fired = false
  var title: String { row.map { "\($0.name) (\($0.id.pid)) · " } ?? "" }
  var heading: String { title + label }
  var maxText: String {
    code.hasPrefix("ram")
      ? mem(UInt64(peak)) : (code == "pressure" ? level(Int32(peak)) : percent(peak))
  }
}
struct Event {
  let issue: Issue, action: String, elapsed: Int
  var text: String { "\(action)  \(issue.heading)  ·  \(elapsed) 秒  ·  峰值 \(issue.maxText)" }
}
final class Detector {
  var active = [String: Issue](), notified = [String: Double]()
  var alerts: [Issue] { active.values.filter { $0.fired }.sorted { $0.start < $1.start } }
  func interrupt(_ time: Double) -> [Event] {
    let e = alerts.map { Event(issue: $0, action: "监控中断", elapsed: max(0, Int(time - $0.start))) }
    active.removeAll()
    return e
  }
  func step(_ f: Frame, _ c: Config, _ time: Double, _ delta: Double) -> [Event] {
    var current = [String: Issue]()
    var events = [Event]()
    func check(
      _ kind: String, _ label: String, _ value: Double, _ duration: Int, _ row: Row? = nil,
      _ interval: Bool = false
    ) {
      let key = kind + (row.map { "-\($0.id.pid)-\($0.id.birth)" } ?? "")
      var s =
        active[key]
        ?? Issue(
          code: key, label: label, start: time - (interval ? delta : 0), row: row, peak: value)
      let worse = kind == "pressure" && s.peak < 4 && value == 4
      s.peak = max(s.peak, value)
      let age = time - s.start
      if var r = row {
        if let prev = s.row, !prev.name.isEmpty {
          r.name = prev.name
          r.parent = prev.parent
          r.path = prev.path
        } else {
          r.resolve()
        }
        s.row = r
      }
      if (!s.fired && age + 0.05 >= Double(duration)) || (s.fired && worse) {
        s.fired = true
        events.append(Event(issue: s, action: worse ? "严重" : "告警", elapsed: Int(age.rounded())))
      }
      current[key] = s
    }
    if f.cpu >= Double(c.overall) { check("system", "整机 CPU 偏高", f.cpu, 120, nil, true) }
    if f.pressure == 2 || f.pressure == 4 {
      check("pressure", "系统内存压力", Double(f.pressure), f.pressure == 4 ? 10 : 60)
    }
    for r in f.rows {
      if r.cpu >= Double(c.cpu) { check("cpu", "进程 CPU 偏高", r.cpu, c.duration, r, true) }
      if r.bytes >= UInt64(c.memory) * GB { check("ram", "进程内存偏高", Double(r.bytes), c.duration, r) }
    }
    for (k, s) in active where s.fired && current[k] == nil {
      events.append(Event(issue: s, action: "结束或失去读数", elapsed: Int(time - s.start)))
    }
    active = current
    return events
  }
  func forBanner(_ events: [Event], _ t: Double) -> [Event] {
    notified = notified.filter { t - $0.value < 600 }
    return events.filter { e in
      guard e.action == "告警" || e.action == "严重" else { return false }
      let k = e.issue.code
      if notified[k] != nil && e.action != "严重" { return false }
      notified[k] = t
      return true
    }
  }
}
final class Journal {
  let dir: URL, file: URL
  let format = ISO8601DateFormatter()
  init(_ base: URL = folder) {
    dir = base
    file = base.appendingPathComponent(logURL.lastPathComponent)
    format.timeZone = .current
  }
  func prepare() throws {
    try FileManager.default.createDirectory(
      at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  }
  func write(_ events: [Event], _ f: Frame) throws {
    guard !events.isEmpty else { return }
    try prepare()
    let fm = FileManager.default
    if let size = (try? fm.attributesOfItem(atPath: file.path)[.size]) as? NSNumber,
      size.intValue >= 2 * 1024 * 1024
    {
      let backup = dir.appendingPathComponent("上一份记录.txt")
      if fm.fileExists(atPath: backup.path) { try fm.removeItem(at: backup) }
      try fm.moveItem(at: file, to: backup)
    }
    var lines = ["\n──── \(format.string(from:Date())) ────", f.overview]
    for e in events {
      lines.append(e.text)
      if let r = e.issue.row { lines.append("  " + r.details) }
    }
    if events.contains(where: { $0.action == "告警" || $0.action == "严重" }) {
      lines +=
        ["CPU 前五（单核 100%）"] + f.topCPU.map { $0.details } + ["内存前五"] + f.topRAM.map { $0.details }
    }
    if !fm.fileExists(atPath: file.path) {
      fm.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
    }
    let handle = try FileHandle(forWritingTo: file)
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: Data((lines.joined(separator: "\n") + "\n").utf8))
  }
}
