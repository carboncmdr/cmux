import Darwin
import Foundation

/// The login-window lock mechanisms this adapter drives, in fallback order.
///
/// macOS 26 removed the `CGSession` helper from `User.menu` entirely (not
/// relocated: `find /System/Library /usr/bin -name CGSession` is empty), which
/// silently turned `lockMacNow()` into a no-op there — `SystemCommandRunner`
/// launches the process and ignores a missing tool. `SACLockScreenImmediate` in
/// `login.framework` is still exported and locks synchronously without
/// privileges or accessibility permission, so it is tried first on every OS.
struct SystemLoginLock: SleepyLoginLocking {
    /// Framework exporting `SACLockScreenImmediate` (present since long before
    /// macOS 26; private, hence the `dlopen`/`dlsym` lookup instead of linking).
    static let loginFrameworkPath = "/System/Library/PrivateFrameworks/login.framework/Versions/A/login"
    /// The `CGSession -suspend` helper older releases still ship.
    static let legacySessionHelperPath = "/System/Library/CoreServices/Menu Extras/User.menu/Contents/Resources/CGSession"

    func lockThroughLoginFramework() -> Bool {
        guard let handle = dlopen(Self.loginFrameworkPath, RTLD_NOW) else { return false }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, "SACLockScreenImmediate") else { return false }
        // `int SACLockScreenImmediate(void)`: 0 means the lock request was taken.
        // A non-zero return (or an unexpected convention) just costs one extra
        // harmless fallback step, so reporting failure here is the safer bias.
        typealias LockFunction = @convention(c) () -> Int32
        return unsafeBitCast(symbol, to: LockFunction.self)() == 0
    }

    func hasLegacySessionHelper() -> Bool {
        FileManager.default.isExecutableFile(atPath: Self.legacySessionHelperPath)
    }
}

/// App power-action adapter for Sleepy Mode, constructed by the composition root
/// (`SleepyModeController`) and injected into the scene. It owns no global
/// state; system effects go through an injected `SleepyCommandRunning`, the
/// login-window lock through an injected `SleepyLoginLocking`, and the
/// remembered pre-low-power mode lives in an injected `UserDefaults`, so the
/// behavior can be exercised with fakes and isolated defaults.
///
/// `@MainActor`-isolated so the Low Power restore state has one serialized
/// mutation path: every overlay window shares this single injected instance, and
/// the in-flight guard below runs synchronously on the main actor before any
/// `await`, so concurrent toggles (e.g. buttons on two displays) cannot
/// interleave the `switchedToLowThisSession` / saved-mode mutation.
@MainActor
final class SleepyPowerControls: SleepyPowerControlling {
    private let runner: SleepyCommandRunning
    private let defaults: UserDefaults
    private let loginLock: SleepyLoginLocking
    private let previousModeKey = "sleepyMode.preLowPowerMode"
    /// True only after THIS instance switched the Mac from a non-low mode into
    /// Low Power. Gates the restore so a value left by a prior run (or a Mac that
    /// was already in Low Power) is never applied system-wide.
    private var switchedToLowThisSession = false
    /// The `pmset` source flag (`-b`/`-c`/`-u`) we applied Low Power to, so the
    /// restore targets the same profile even if the active source later changes.
    private var loweredSourceFlag: String?
    /// Single-flight guard: set true synchronously before the first `await` in
    /// `setLowPowerMode`, so overlapping callers are dropped rather than racing.
    private var isMutatingLowPower = false

    init(
        runner: SleepyCommandRunning = SystemCommandRunner(),
        defaults: UserDefaults = .standard,
        loginLock: SleepyLoginLocking = SystemLoginLock()
    ) {
        self.runner = runner
        self.defaults = defaults
        self.loginLock = loginLock
    }

    /// Turns the display off now (the system idle-sleep assertion still holds, so
    /// this is an explicit manual sleep, not idle sleep).
    func sleepDisplayNow() async {
        await runner.run("/usr/bin/pmset", ["displaysleepnow"])
    }

    /// Engages the real macOS login lock (returning to the session requires the
    /// account password / Touch ID) — Apple's loginwindow, not our overlay.
    ///
    /// `CGSession -suspend` (the only path on older releases) no longer exists on
    /// macOS 26, so try the private `SACLockScreenImmediate` first, then the
    /// legacy helper where it still ships, and finally display sleep — which only
    /// locks when "require password immediately" is set, hence last.
    func lockMacNow() async {
        if loginLock.lockThroughLoginFramework() { return }
        if loginLock.hasLegacySessionHelper() {
            await runner.run(SystemLoginLock.legacySessionHelperPath, ["-suspend"])
            return
        }
        await runner.run("/usr/bin/pmset", ["displaysleepnow"])
    }

    func isLowPowerOn() async -> Bool {
        await currentEnergyMode() == .low
    }

    /// Enables/disables Low Power Mode. On 3-mode Macs, enabling remembers the
    /// mode you were on and disabling restores it; on binary Macs it toggles
    /// `lowpowermode`. Returns the re-read state after the change applies.
    @discardableResult
    func setLowPowerMode(_ enabled: Bool) async -> Bool {
        // Drop overlapping toggles (the guard is atomic on the main actor before
        // any suspension), so the system-wide power mode has one serial owner.
        if isMutatingLowPower { return await isLowPowerOn() }
        isMutatingLowPower = true
        defer { isMutatingLowPower = false }
        // Target only the active power source (`-b`/`-c`/`-u`), never `-a`, so we
        // don't overwrite the user's settings for the inactive profiles. Remember
        // the source we changed so the restore targets that same profile.
        let usesPowerMode = await supportsPowerMode()
        if enabled {
            let source = await activeSourceFlag()
            if usesPowerMode {
                let current = await currentEnergyMode()
                let ok = await runner.runPrivileged("/usr/bin/pmset", [source, "powermode", String(SleepyEnergyMode.low.rawValue)])
                // Only record the restore snapshot once the change actually
                // applied (a cancelled prompt / failed pmset leaves state as-is).
                if ok, current != .low {
                    defaults.set(current.rawValue, forKey: previousModeKey)
                    switchedToLowThisSession = true
                    loweredSourceFlag = source
                }
            } else {
                let wasLow = await isLowPowerOn()
                let ok = await runner.runPrivileged("/usr/bin/pmset", [source, "lowpowermode", "1"])
                if ok, !wasLow { loweredSourceFlag = source }
            }
        } else {
            // Restore the profile we changed (fall back to the active source).
            let source: String
            if let loweredSourceFlag {
                source = loweredSourceFlag
            } else {
                source = await activeSourceFlag()
            }
            if usesPowerMode {
                // Only restore a mode we actually switched away from this session;
                // otherwise fall back to Automatic rather than a stale stored value.
                var restore = SleepyEnergyMode.automatic
                if switchedToLowThisSession,
                   let storedRaw = defaults.object(forKey: previousModeKey) as? Int,
                   let stored = SleepyEnergyMode(rawValue: storedRaw), stored != .low {
                    restore = stored
                }
                let ok = await runner.runPrivileged("/usr/bin/pmset", [source, "powermode", String(restore.rawValue)])
                // Keep the snapshot if the restore failed (e.g. cancelled prompt)
                // so a later retry can still recover the original mode.
                if ok {
                    defaults.removeObject(forKey: previousModeKey)
                    switchedToLowThisSession = false
                    loweredSourceFlag = nil
                }
            } else {
                let ok = await runner.runPrivileged("/usr/bin/pmset", [source, "lowpowermode", "0"])
                if ok { loweredSourceFlag = nil }
            }
        }
        return await isLowPowerOn()
    }

    /// The `pmset` flag for the currently active power source (`-b` battery,
    /// `-c` charger/AC, `-u` UPS), so changes touch only that profile. Defaults
    /// to `-c` (AC) for desktops or when the source can't be determined.
    private func activeSourceFlag() async -> String {
        guard let out = await runner.capture("/usr/bin/pmset", ["-g", "ps"]) else { return "-c" }
        if out.contains("Battery Power") { return "-b" }
        if out.contains("UPS Power") { return "-u" }
        return "-c"
    }

    private func currentEnergyMode() async -> SleepyEnergyMode {
        guard let out = await runner.capture("/usr/bin/pmset", ["-g"]) else { return .automatic }
        for rawLine in out.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("powermode"),
               let value = line.split(separator: " ").compactMap({ Int($0) }).first,
               let mode = SleepyEnergyMode(rawValue: value) {
                return mode
            }
        }
        for rawLine in out.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("lowpowermode") {
                return line.split(separator: " ").compactMap({ Int($0) }).first == 1 ? .low : .automatic
            }
        }
        return .automatic
    }

    /// True on Macs exposing the 3-way `powermode`; matches a line whose key is
    /// exactly `powermode`, not the `lowpowermode` substring.
    private func supportsPowerMode() async -> Bool {
        guard let out = await runner.capture("/usr/bin/pmset", ["-g"]) else { return false }
        for rawLine in out.split(separator: "\n") where rawLine.trimmingCharacters(in: .whitespaces).hasPrefix("powermode") {
            return true
        }
        return false
    }
}
