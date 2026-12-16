// discord-direct-launch: keeps Discord visible to AeroSpace.
//
// /Applications/Discord.app (since Discord 0.0.427) is only a launcher. It
// starts the real app from
// ~/Library/Application Support/discord/app-<version>/Discord.app, and after
// that handoff macOS lists the app with a pid of -1. AeroSpace reaches every
// app through its pid, so it never sees Discord: the window is not tiled, and
// it stays on screen on every workspace.
//
// This agent waits for an app launch. When Discord comes up without a pid, it
// stops the real app and opens that same bundle directly, which gives it a
// real pid. That is one restart per launch, a second or two after Discord
// opens. It never stops a Discord process older than two minutes, and does
// nothing while some Discord already has a real pid: opening the launcher
// again (the Dock, a Stream Deck button) adds a pid-less record next to it.
// Discord restarting itself through the launcher to apply an update is fixed
// the same way. At most three reopens in five minutes, so it cannot loop.
//
// Built and run by dotfiles_install_discord_watcher() in scripts/dotfiles.sh.

import AppKit
import Darwin

let discordID = "com.hnc.Discord"

/// The agent never stops a Discord process older than this. One that has
/// been open for a while may be in a call.
let maxProcessAge: TimeInterval = 120

/// After a reopen, give the new Discord this long to register before acting
/// on any pid-less record again.
let settleTime: TimeInterval = 5

/// At most this many reopens in `fixWindow`, in case a reopen keeps ending
/// with no pid.
let maxFixes = 3
let fixWindow: TimeInterval = 300

var recentFixes: [Date] = []
var settleUntil = Date.distantPast

func log(_ message: String) {
  print("\(ISO8601DateFormatter().string(from: Date())) \(message)")
  fflush(stdout)
}

/// The Discord that macOS lists without a pid, once the launcher has handed
/// off to the real app. While the launcher itself runs, the bundle URL is
/// still /Applications/Discord.app, and that is left alone.
func discordWithoutPid() -> NSRunningApplication? {
  NSRunningApplication.runningApplications(withBundleIdentifier: discordID).first { app in
    guard app.processIdentifier == -1, let url = app.bundleURL else { return false }
    return !url.path.hasPrefix("/Applications/")
  }
}

/// Every process whose executable is exactly `path`.
func pids(runningExecutable path: String) -> [pid_t] {
  let capacity = Int(proc_listallpids(nil, 0)) + 64
  var all = [pid_t](repeating: 0, count: capacity)
  let count = Int(proc_listallpids(&all, Int32(capacity * MemoryLayout<pid_t>.size)))
  var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
  return all.prefix(max(count, 0)).filter { pid in
    pid > 0 && proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 && String(cString: buffer) == path
  }
}

/// When the process started, or nil if it can't be read.
func startTime(of pid: pid_t) -> Date? {
  var info = proc_bsdinfo()
  let size = Int32(MemoryLayout<proc_bsdinfo>.size)
  guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
  return Date(timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec) + TimeInterval(info.pbi_start_tvusec) / 1_000_000)
}

enum Outcome { case done, retry }

func reopenDirectly(_ app: NSRunningApplication) -> Outcome {
  guard let bundle = app.bundleURL else { return .done }
  // A Discord this agent just opened may not be listed yet.
  if Date() < settleUntil { return .retry }
  // Opening the launcher while Discord already runs (the Dock, a Stream Deck
  // button, NSWorkspace.launchApplication) adds a second, pid-less record
  // next to the Discord that works. That Discord must not be touched.
  if let working = NSRunningApplication.runningApplications(withBundleIdentifier: discordID)
    .first(where: { $0.processIdentifier > 0 }) {
    log("A pid-less Discord record appeared, but Discord already runs with pid \(working.processIdentifier); leaving it")
    return .done
  }
  recentFixes = recentFixes.filter { Date().timeIntervalSince($0) < fixWindow }
  guard recentFixes.count < maxFixes else {
    log("Discord has no pid, but it was already reopened \(maxFixes) times in \(Int(fixWindow))s; leaving it")
    return .done
  }

  let executable = Bundle(url: bundle)?.executableURL?.path
    ?? bundle.appendingPathComponent("Contents/MacOS/Discord").path
  let running = pids(runningExecutable: executable)
  guard !running.isEmpty else {
    log("Discord has no pid, and no process runs \(executable)")
    return .done
  }
  for pid in running {
    guard let started = startTime(of: pid), Date().timeIntervalSince(started) <= maxProcessAge else {
      log("Discord has no pid, but process \(pid) is older than \(Int(maxProcessAge))s or unreadable; leaving it")
      return .done
    }
  }

  log("Discord opened through its launcher with no pid; reopening \(bundle.path)")
  recentFixes.append(Date())
  // A signal, not an Apple Event: an Apple Event would need an Automation
  // permission prompt for this agent.
  for pid in running { kill(pid, SIGTERM) }
  let deadline = Date().addingTimeInterval(15)
  while Date() < deadline, !pids(runningExecutable: executable).isEmpty {
    Thread.sleep(forTimeInterval: 0.25)
  }
  guard pids(runningExecutable: executable).isEmpty else {
    log("Discord did not exit within 15s; leaving it")
    return .done
  }

  settleUntil = Date().addingTimeInterval(settleTime)
  let configuration = NSWorkspace.OpenConfiguration()
  configuration.activates = true
  NSWorkspace.shared.openApplication(at: bundle, configuration: configuration) { reopened, error in
    if let error {
      log("Reopening Discord failed: \(error.localizedDescription)")
    } else {
      log("Reopened Discord with pid \(reopened?.processIdentifier ?? -1)")
    }
  }
  return .done
}

/// The launcher hands off a second or two after the launch notification, and
/// Discord can restart itself through the launcher right after a reopen to
/// apply an update. Keep looking for a pid-less Discord for a minute.
func watchForHandoff(attempt: Int = 0) {
  if let app = discordWithoutPid(), reopenDirectly(app) == .done { return }
  guard attempt < 120 else { return }  // 60s
  DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { watchForHandoff(attempt: attempt + 1) }
}

NSWorkspace.shared.notificationCenter.addObserver(
  forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
) { note in
  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
  guard app?.bundleIdentifier == discordID else { return }
  watchForHandoff()
}

log("Watching for Discord launches")
// Discord may have opened before this agent started, at login for example.
watchForHandoff(attempt: 110)
RunLoop.main.run()
