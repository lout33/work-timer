import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var timer: Timer?
    let currentFile: String = {
        if let env = ProcessInfo.processInfo.environment["WORK_TIMER_DIR"] {
            return (env as NSString).appendingPathComponent("current.txt")
        }
        let execDir = (ProcessInfo.processInfo.arguments[0] as NSString).deletingLastPathComponent
        return (execDir as NSString).appendingPathComponent("../current.txt")
    }()
    let logFile: String = {
        if let env = ProcessInfo.processInfo.environment["WORK_TIMER_DIR"] {
            return (env as NSString).appendingPathComponent("log.md")
        }
        let execDir = (ProcessInfo.processInfo.arguments[0] as NSString).deletingLastPathComponent
        return (execDir as NSString).appendingPathComponent("../log.md")
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateDisplay()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateDisplay()
        }
        RunLoop.current.add(timer!, forMode: .common)
    }

    struct TaskInfo {
        let project: String
        let startTime: Int
        let endTime: Int
        let duration: Int
        let taskName: String
        let estimate: Int
    }

    func readCurrent() -> TaskInfo? {
        guard FileManager.default.fileExists(atPath: currentFile),
              let content = try? String(contentsOfFile: currentFile, encoding: .utf8) else {
            return nil
        }
        let parts = content.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count >= 6,
              let startTime = Int(parts[1]),
              let endTime = Int(parts[2]),
              let duration = Int(parts[3]),
              let estimate = Int(parts[5]) else {
            return nil
        }
        return TaskInfo(
            project: String(parts[0]),
            startTime: startTime,
            endTime: endTime,
            duration: duration,
            taskName: String(parts[4]),
            estimate: estimate
        )
    }

    func formatMinSec(_ totalSeconds: Int) -> String {
        let m = totalSeconds / 60
        let s = totalSeconds % 60
        return String(format: "%d:%02d", m, s)
    }

    func formatDuration(_ minutes: Int) -> String {
        if minutes >= 60 {
            let h = minutes / 60
            let m = minutes % 60
            return m == 0 ? "\(h)h" : "\(h)h\(m)m"
        }
        return "\(minutes)m"
    }

    func todayTotal() -> Int {
        guard FileManager.default.fileExists(atPath: logFile),
              let content = try? String(contentsOfFile: logFile, encoding: .utf8) else {
            return 0
        }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let today = df.string(from: Date())
        let lines = content.components(separatedBy: .newlines)
        var inToday = false
        var total = 0

        for line in lines {
            if line.contains("## \(today)") {
                inToday = true
                continue
            }
            if inToday && line.hasPrefix("## 20") {
                break
            }
            if inToday && line.hasPrefix("- ") {
                if let range = line.range(of: #"actual (\d+)h(\d+)m"#, options: .regularExpression) {
                    let match = line[range]
                    let nums = match.split(separator: " ")[1]
                    if let hRange = nums.range(of: #"\d+(?=h)"#, options: .regularExpression),
                       let mRange = nums.range(of: #"\d+(?=m)"#, options: .regularExpression) {
                        total += (Int(nums[hRange]) ?? 0) * 60 + (Int(nums[mRange]) ?? 0)
                    }
                } else if let range = line.range(of: #"actual (\d+)h\]"#, options: .regularExpression) {
                    let match = String(line[range])
                    if let num = Int(match.filter { $0.isNumber }) {
                        total += num * 60
                    }
                } else if let range = line.range(of: #"actual (\d+)m"#, options: .regularExpression) {
                    let match = String(line[range])
                    if let num = Int(match.filter { $0.isNumber }) {
                        total += num
                    }
                } else if let range = line.range(of: #"\((\d+)m\)"#, options: .regularExpression) {
                    let match = String(line[range])
                    if let num = Int(match.filter { $0.isNumber }) {
                        total += num
                    }
                }
            }
        }
        return total
    }

    func buildMenu(task: TaskInfo?) -> NSMenu {
        let menu = NSMenu()

        if let task = task {
            let now = Int(Date().timeIntervalSince1970)
            let elapsed = (now - task.startTime) / 60

            let header = NSMenuItem(title: task.taskName.isEmpty ? "Working" : task.taskName, action: nil, keyEquivalent: "")
            header.attributedTitle = NSAttributedString(string: header.title, attributes: [.font: NSFont.boldSystemFont(ofSize: 14)])
            menu.addItem(header)

            if !task.taskName.isEmpty {
                let proj = NSMenuItem(title: task.project, action: nil, keyEquivalent: "")
                proj.attributedTitle = NSAttributedString(string: task.project, attributes: [.foregroundColor: NSColor.secondaryLabelColor, .font: NSFont.systemFont(ofSize: 12)])
                menu.addItem(proj)
            }

            menu.addItem(NSMenuItem(title: "Elapsed: \(formatDuration(elapsed)) / Est: \(formatDuration(task.estimate))", action: nil, keyEquivalent: ""))
            menu.addItem(NSMenuItem.separator())

            let stopItem = NSMenuItem(title: "Stop", action: #selector(stopTimer), keyEquivalent: "s")
            stopItem.target = self
            menu.addItem(stopItem)
        } else {
            let todayMin = todayTotal()
            menu.addItem(NSMenuItem(title: "Today: \(formatDuration(todayMin))", action: nil, keyEquivalent: ""))
            menu.addItem(NSMenuItem.separator())
            menu.addItem(NSMenuItem(title: "Idle -- start via PEPE", action: nil, keyEquivalent: ""))
        }

        menu.addItem(NSMenuItem.separator())

        let logItem = NSMenuItem(title: "Open Log", action: #selector(openLog), keyEquivalent: "l")
        logItem.target = self
        menu.addItem(logItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    func updateDisplay() {
        let task = readCurrent()

        if let task = task {
            let now = Int(Date().timeIntervalSince1970)
            let remaining = task.endTime - now

            if remaining <= 0 {
                statusItem.button?.title = "🔴+\(formatMinSec(-remaining))"
            } else {
                statusItem.button?.title = "🔴\(formatMinSec(remaining))"
            }
        } else {
            statusItem.button?.title = "⚪"
        }

        statusItem.menu = buildMenu(task: task)
    }

    @objc func stopTimer() {
        guard let task = readCurrent() else { return }
        let now = Int(Date().timeIntervalSince1970)
        let elapsed = (now - task.startTime) / 60
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        let startFmt = df.string(from: Date(timeIntervalSince1970: Double(task.startTime)))
        let endFmt = df.string(from: Date())

        let dayFmt = DateFormatter()
        dayFmt.dateFormat = "yyyy-MM-dd"
        let today = dayFmt.string(from: Date())

        let estFmt = formatDuration(task.estimate)
        let actualFmt = formatDuration(max(elapsed, 1))
        let taskLabel = task.taskName.isEmpty ? task.project : "\(task.taskName) (\(task.project))"

        var logContent = (try? String(contentsOfFile: logFile, encoding: .utf8)) ?? ""
        if !logContent.contains("## \(today)") {
            logContent += "\n## \(today)\n\n"
        }
        logContent += "- \(startFmt)-\(endFmt) \(taskLabel) [est \(estFmt) / actual \(actualFmt)] stopped\n"
        try? logContent.write(toFile: logFile, atomically: true, encoding: .utf8)

        try? FileManager.default.removeItem(atPath: currentFile)
        let pidPath = (currentFile as NSString).deletingLastPathComponent + "/timer.pid"
        try? FileManager.default.removeItem(atPath: pidPath)

        updateDisplay()
    }

    @objc func openLog() {
        NSWorkspace.shared.open(URL(fileURLWithPath: logFile))
    }

    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
