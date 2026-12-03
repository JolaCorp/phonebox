package net.oxog.phonebox.deskpanel

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ScreenKeepAwakePolicyTest {
    @Test
    fun standbyOffAlwaysKeepsAwakeAndShowsOverLockScreenWhileResumed() {
        assertTrue(ScreenKeepAwakePolicy.shouldKeepScreenAwake("off", hostAlive = true))
        assertTrue(ScreenKeepAwakePolicy.shouldKeepScreenAwake("off", hostAlive = false))
        assertTrue(ScreenKeepAwakePolicy.shouldShowOverLockScreen("off", hostAlive = true))
        assertTrue(ScreenKeepAwakePolicy.shouldShowOverLockScreen("off", hostAlive = false))
        assertTrue(ScreenKeepAwakePolicy.shouldHoldForegroundWakeLock("off", hostAlive = true, resumed = true))
        assertTrue(ScreenKeepAwakePolicy.shouldHoldForegroundWakeLock("off", hostAlive = false, resumed = true))
    }

    @Test
    fun powerAndDataModesHoldWhileHostAliveAndReleaseWhenHostAbsent() {
        for (mode in listOf("power", "data")) {
            assertTrue(mode, ScreenKeepAwakePolicy.shouldKeepScreenAwake(mode, hostAlive = true))
            assertTrue(mode, ScreenKeepAwakePolicy.shouldShowOverLockScreen(mode, hostAlive = true))
            assertTrue(mode, ScreenKeepAwakePolicy.shouldHoldForegroundWakeLock(mode, hostAlive = true, resumed = true))

            assertFalse(mode, ScreenKeepAwakePolicy.shouldKeepScreenAwake(mode, hostAlive = false))
            assertFalse(mode, ScreenKeepAwakePolicy.shouldShowOverLockScreen(mode, hostAlive = false))
            assertFalse(mode, ScreenKeepAwakePolicy.shouldHoldForegroundWakeLock(mode, hostAlive = false, resumed = true))
        }
    }

    @Test
    fun foregroundWakeLockIsNeverHeldWhenPausedOrInBackground() {
        for (mode in listOf("off", "power", "data")) {
            for (alive in listOf(true, false)) {
                assertFalse(
                    "$mode alive=$alive",
                    ScreenKeepAwakePolicy.shouldHoldForegroundWakeLock(mode, hostAlive = alive, resumed = false)
                )
            }
        }
    }
}
