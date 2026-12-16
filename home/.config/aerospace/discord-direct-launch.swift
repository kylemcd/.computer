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
// real pid. That is one restart per launch, a few seconds after Discord opens.
// A Discord that has a real pid is never touched.
//
// Built and run by dotfiles_install_discord_watcher() in scripts/dotfiles.sh.

import AppKit
import Darwin

let discordID = "com.hnc.Discord"

/// Only a launch this recent is fixed. A Discord that has been open for a
/// while may be in a call, so the agent leaves it alone.
let maxLaunchAge: TimeInterval = 120

var lastFix = Date.distantPast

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

func reopenDirectly(_ app: NSRunningApplication) {
  guard let bundle = app.bundleURL else { return }
  if let launched = app.launchDate, Date().timeIntervalSince(launched) > maxLaunchAge {
    log("Discord has no pid, but it opened \(Int(Date().timeIntervalSince(launched)))s ago; leaving it")
    return
  }
  // A reopen that still ends with no pid must not turn into a restart loop.
  guard Date().timeIntervalSince(lastFix) > 60 else {
    log("Discord has no pid again within a minute of a reopen; leaving it")
    return
  }
  lastFix = Date()

  let executable = Bundle(url: bundle)?.executableURL?.path
    ?? bundle.appendingPathComponent("Contents/MacOS/Discord").path
  let running = pids(runningExecutable: executable)
  guard !running.isEmpty else {
    log("Discord has no pid, and no process runs \(executable)")
    return
  }

  log("Discord opened through its launcher with no pid; reopening \(bundle.path)")
  // A signal, not an Apple Event: an Apple Event would need an Automation
  // permission prompt for this agent.
  for pid in running { kill(pid, SIGTERM) }
  let deadline = Date().addingTimeInterval(15)
  while Date() < deadline, !pids(runningExecutable: executable).isEmpty {
    Thread.sleep(forTimeInterval: 0.25)
  }
  guard pids(runningExecutable: executable).isEmpty else {
    log("Discord did not exit within 15s; leaving it")
    return
  }

  let configuration = NSWorkspace.OpenConfiguration()
  configuration.activates = true
  NSWorkspace.shared.openApplication(at: bundle, configuration: configuration) { reopened, error in
    if let error {
      log("Reopening Discord failed: \(error.localizedDescription)")
    } else {
      log("Reopened Discord with pid \(reopened?.processIdentifier ?? -1)")
    }
  }
}

/// The launcher hands off a second or two after the launch notification, so
/// look for the pid-less Discord for a while before giving up.
func watchForHandoff(attempt: Int = 0) {
  if let app = discordWithoutPid() {
    reopenDirectly(app)
    return
  }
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
