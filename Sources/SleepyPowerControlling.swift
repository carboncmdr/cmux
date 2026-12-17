import Foundation

/// Power actions for the Sleepy Mode control buttons.
protocol SleepyPowerControlling: Sendable {
    /// Turns the display off now (system idle-sleep assertion still holds).
    func sleepDisplayNow() async
    /// Engages the real macOS login lock (loginwindow, not our overlay):
    /// `SACLockScreenImmediate`, falling back to the legacy `CGSession -suspend`
    /// helper, then to display sleep.
    func lockMacNow() async
    /// Whether Low Power Mode is currently on.
    func isLowPowerOn() async -> Bool
    /// Enables/disables Low Power Mode; returns the re-read state.
    @discardableResult func setLowPowerMode(_ enabled: Bool) async -> Bool
}

/// Seam over the login-window lock mechanisms, so the fallback chain in
/// `SleepyPowerControls.lockMacNow()` can be exercised with a fake instead of
/// locking the machine that runs the tests.
protocol SleepyLoginLocking: Sendable {
    /// Locks immediately through `login.framework`'s `SACLockScreenImmediate`,
    /// still present on macOS 26 (where the `CGSession` helper is gone). Returns
    /// false when the private symbol cannot be loaded or the call reports failure,
    /// so the caller falls back.
    func lockThroughLoginFramework() -> Bool
    /// Whether the pre-macOS-26 `CGSession -suspend` helper is still installed.
    func hasLegacySessionHelper() -> Bool
}
