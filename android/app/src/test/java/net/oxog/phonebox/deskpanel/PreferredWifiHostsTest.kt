package net.oxog.phonebox.deskpanel

import org.junit.Assert.assertEquals
import org.junit.Test

class PreferredWifiHostsTest {
    @Test
    fun nextRequestTriesTheWorkingFallbackFirst() {
        val preferred = AgentLink.PreferredWifiHosts()
        val hosts = listOf("first", "fallback")
        assertEquals(hosts, preferred.order("A", hosts))

        preferred.remember("A", hosts, "fallback")
        assertEquals(listOf("fallback", "first"), preferred.order("A", hosts))
        assertEquals(listOf("manual", "fallback"), preferred.order("A", listOf("manual", "fallback")))
    }

    @Test
    fun lateReplyForOneComputerKeepsTheOtherComputersPreference() {
        val preferred = AgentLink.PreferredWifiHosts()
        val hosts = listOf("first", "fallback")
        preferred.remember("B", hosts, "fallback")
        preferred.remember("A", hosts, "first")

        assertEquals(listOf("fallback", "first"), preferred.order("B", hosts))
        assertEquals(hosts, preferred.order("A", hosts))

        preferred.forget("B")
        assertEquals(hosts, preferred.order("B", hosts))
    }

    @Test
    fun forgetHostEvictsDeadPreferredHostWithoutTouchingDifferentOrOtherComputerHosts() {
        val preferred = AgentLink.PreferredWifiHosts()
        val hosts = listOf("192.168.1.20", "100.64.0.5")
        preferred.remember("A", hosts, "100.64.0.5")
        preferred.remember("B", hosts, "100.64.0.5")

        // Evicting a non-matching host leaves A's preference intact.
        preferred.forgetHost("A", "192.168.1.20")
        assertEquals(listOf("100.64.0.5", "192.168.1.20"), preferred.order("A", hosts))

        // Evicting the failing preferred host restores configured order for A only.
        preferred.forgetHost("A", "100.64.0.5")
        assertEquals(hosts, preferred.order("A", hosts))
        assertEquals(listOf("100.64.0.5", "192.168.1.20"), preferred.order("B", hosts))

        preferred.clear()
        assertEquals(hosts, preferred.order("B", hosts))
    }
}
