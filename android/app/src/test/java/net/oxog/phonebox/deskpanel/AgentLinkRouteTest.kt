package net.oxog.phonebox.deskpanel

import android.content.Context
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AgentLinkRouteTest {
    private fun pairedContext(): Context {
        val context = RuntimeEnvironment.getApplication()
        val computers = JSONArray()
            .put(AgentLink.Pc("A", "A", emptyList(), 8766, "").json())
            .put(AgentLink.Pc("B", "B", emptyList(), 8766, "").json())
        context.getSharedPreferences(AgentLink.PAIRING_PREFS, Context.MODE_PRIVATE).edit()
            .putString("pcs", computers.toString()).putString("active", "A").apply()
        return context
    }

    @Test
    fun directWifiStandbyStaysEnabledAcrossTransientDisconnectsOnSameComputer() {
        val modes = mutableListOf<String>()
        lateinit var link: AgentLink
        link = AgentLink(pairedContext()) {
            modes.add(StandbyPolicy.modeForConnection("off", true, link.lastConnectedRoute, true))
        }

        link.recordRoute(AgentLink.Route.WIFI, "A")
        assertEquals(listOf(StandbyPolicy.WIFI_DATA), modes)
        assertEquals(AgentLink.Route.WIFI, link.lastConnectedRoute)

        link.recordRoute(AgentLink.Route.NONE)
        assertEquals(AgentLink.Route.WIFI, link.lastConnectedRoute)
        link.recordRoute(AgentLink.Route.WIFI, "A")
        assertEquals(listOf(StandbyPolicy.WIFI_DATA), modes)
    }

    @Test
    fun selectingAnOfflineComputerResetsThePreviousComputersWifiRoute() {
        val modes = mutableListOf<String>()
        lateinit var link: AgentLink
        link = AgentLink(pairedContext()) {
            modes.add(StandbyPolicy.modeForConnection("off", true, link.lastConnectedRoute, true))
        }

        link.recordRoute(AgentLink.Route.WIFI, "A")
        link.recordRoute(AgentLink.Route.NONE)
        assertEquals(AgentLink.Route.WIFI, link.lastConnectedRoute)
        assertTrue(link.select("B"))
        assertEquals(listOf(StandbyPolicy.WIFI_DATA, StandbyPolicy.WIFI_DATA), modes)
        assertEquals(AgentLink.Route.NONE, link.lastConnectedRoute)

        link.recordRoute(AgentLink.Route.WIFI, "A") // A's late response cannot change B's standby.
        assertEquals(AgentLink.Route.NONE, link.lastConnectedRoute)
        link.recordRoute(AgentLink.Route.WIFI, "B")
        link.recordRoute(AgentLink.Route.NONE)
        assertEquals(AgentLink.Route.WIFI, link.lastConnectedRoute)
    }
}
