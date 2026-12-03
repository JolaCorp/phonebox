package net.oxog.phonebox.deskpanel

/**
 * Foreground display keep-awake and lock-screen bypass rules for [MainActivity].
 * Keeps the panel visible while running unless power standby explicitly judges the host absent.
 */
object ScreenKeepAwakePolicy {
    fun shouldKeepScreenAwake(standbyMode: String, hostAlive: Boolean): Boolean =
        standbyMode == "off" || hostAlive

    fun shouldHoldForegroundWakeLock(standbyMode: String, hostAlive: Boolean, resumed: Boolean): Boolean =
        resumed && shouldKeepScreenAwake(standbyMode, hostAlive)

    fun shouldShowOverLockScreen(standbyMode: String, hostAlive: Boolean): Boolean =
        shouldKeepScreenAwake(standbyMode, hostAlive)
}
