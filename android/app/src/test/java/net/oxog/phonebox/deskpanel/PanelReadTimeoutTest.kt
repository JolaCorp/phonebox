package net.oxog.phonebox.deskpanel

import org.junit.Assert.assertEquals
import org.junit.Test

/** The bridge waits for the agent as long as the panel's request does, within bounds (#720). */
class PanelReadTimeoutTest {
    @Test
    fun aPanelDeadlineSetsTheReadTimeout() {
        assertEquals(15000, AgentLink.panelReadTimeout("15000"))
        assertEquals(15000, AgentLink.panelReadTimeout(" 15000 "))
    }

    @Test
    fun withoutAUsableDeadlineTheDefaultStays() {
        assertEquals(AgentLink.REQUEST_READ_TIMEOUT, AgentLink.panelReadTimeout(null))
        assertEquals(AgentLink.REQUEST_READ_TIMEOUT, AgentLink.panelReadTimeout(""))
        assertEquals(AgentLink.REQUEST_READ_TIMEOUT, AgentLink.panelReadTimeout("soon"))
    }

    @Test
    fun theDeadlineIsKeptWithinBounds() {
        // a short panel deadline never makes the bridge give up sooner than it always did
        assertEquals(AgentLink.REQUEST_READ_TIMEOUT, AgentLink.panelReadTimeout("2500"))
        assertEquals(AgentLink.REQUEST_READ_TIMEOUT, AgentLink.panelReadTimeout("-1"))
        assertEquals(AgentLink.MAX_REQUEST_READ_TIMEOUT, AgentLink.panelReadTimeout("600000"))
    }

    @Test
    fun onlyTheHomeAssistantVoiceRouteGetsTheFortySecondDeadline() {
        assertEquals(
            AgentLink.VOICE_REQUEST_READ_TIMEOUT,
            AgentLink.panelReadTimeout("600000", "/api/conversation/process?text=hello")
        )
        assertEquals(
            AgentLink.MAX_REQUEST_READ_TIMEOUT,
            AgentLink.panelReadTimeout("600000", "/api/state")
        )
        assertEquals(
            AgentLink.VOICE_REQUEST_READ_TIMEOUT,
            AgentLink.panelReadTimeout(null, "/api/conversation/process")
        )
    }

    @Test
    fun voicePostsKeepTheirReadTimeoutButRegularPostsRetainTheirExistingDeadline() {
        assertEquals(
            AgentLink.VOICE_REQUEST_READ_TIMEOUT,
            AgentLink.postReadTimeout("/api/conversation/process", AgentLink.VOICE_REQUEST_READ_TIMEOUT, true)
        )
        assertEquals(30000, AgentLink.postReadTimeout("/api/state", 20000, true))
        assertEquals(15000, AgentLink.postReadTimeout("/api/state", 15000, false))
    }

    @Test
    fun pairingOnlyAcceptsPrivateWifiAddresses() {
        assertEquals(true, AgentLink.PairLink.isLocalAddress("192.168.1.20"))
        assertEquals(false, AgentLink.PairLink.isLocalAddress("100.64.0.1"))
        assertEquals(false, AgentLink.PairLink.isLocalAddress("127.0.0.1"))
    }
}
