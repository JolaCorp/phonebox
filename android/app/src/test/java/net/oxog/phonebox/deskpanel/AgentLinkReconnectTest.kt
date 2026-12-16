package net.oxog.phonebox.deskpanel

import android.content.Context
import android.view.ViewGroup
import android.webkit.WebView
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Reconnect state resets, wireless-only route invariants, and MainActivity network callback lifecycle. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AgentLinkReconnectTest {

    private fun pairedContext(): Context {
        val context = RuntimeEnvironment.getApplication()
        val pin = "a".repeat(64)
        val computers = JSONArray()
            .put(AgentLink.Pc(pin, "Mac", listOf("192.168.1.20", "100.64.0.5"), 8766, "tok").json())
        context.getSharedPreferences(AgentLink.PAIRING_PREFS, Context.MODE_PRIVATE).edit()
            .clear()
            .putString("pcs", computers.toString())
            .putString("active", pin)
            .apply()
        return context
    }

    @Test
    fun resetConnectionClearsPreferredHostsAndResetsCachedSocketFactory() {
        val pin = "a".repeat(64)
        val hosts = listOf("192.168.1.20", "100.64.0.5")
        val link = AgentLink(pairedContext())
        try {
            link.preferredHosts.remember(pin, hosts, "100.64.0.5")
            assertEquals(listOf("100.64.0.5", "192.168.1.20"), link.preferredHosts.order(pin, hosts))

            val f1 = link.cachedFactory(pin)
            assertTrue(link.hasCachedFactory())
            assertSame(f1, link.cachedFactory(pin))

            link.resetConnection()

            assertFalse(link.hasCachedFactory())
            assertEquals(hosts, link.preferredHosts.order(pin, hosts))
            val f2 = link.cachedFactory(pin)
            assertNotSame("resetConnection must drop cached TLS socket factory", f1, f2)
        } finally {
            link.close()
        }
    }

    @Test
    fun resetSocketsDropsCachedSocketFactoryWhileKeepingPreferredHosts() {
        val pin = "a".repeat(64)
        val hosts = listOf("192.168.1.20", "100.64.0.5")
        val link = AgentLink(pairedContext())
        try {
            link.preferredHosts.remember(pin, hosts, "100.64.0.5")
            val f1 = link.cachedFactory(pin)

            link.resetSockets()

            assertFalse(link.hasCachedFactory())
            assertEquals(listOf("100.64.0.5", "192.168.1.20"), link.preferredHosts.order(pin, hosts))
            assertNotSame(f1, link.cachedFactory(pin))
        } finally {
            link.close()
        }
    }

    @Test
    fun wirelessOnlyRouteInvariantsExcludeUsbBareCellularAndEthernet() {
        assertEquals(listOf("WIFI", "NONE"), AgentLink.Route.values().map { it.name })
        assertTrue("Route enum must not contain USB", AgentLink.Route.values().none { it.name == "USB" })

        // Neither Wi-Fi nor VPN (e.g. bare cellular or wired Ethernet only): strictly blocked.
        assertEquals(
            emptyList<AgentLink.TransportRoute>(),
            AgentLink.routesForHost("192.168.1.20", hasWifi = false, hasVpn = false, onLocalWifiSubnet = false),
        )
        assertEquals(
            emptyList<AgentLink.TransportRoute>(),
            AgentLink.routesForHost("100.64.0.5", hasWifi = false, hasVpn = false, onLocalWifiSubnet = false),
        )

        // Tailscale / Tacete CGNAT (100.64/10) requires VPN; never sent over plain Wi-Fi.
        assertEquals(
            emptyList<AgentLink.TransportRoute>(),
            AgentLink.routesForHost("100.64.0.5", hasWifi = true, hasVpn = false, onLocalWifiSubnet = false),
        )
        assertEquals(
            listOf(AgentLink.TransportRoute.VPN),
            AgentLink.routesForHost("100.64.0.5", hasWifi = true, hasVpn = true, onLocalWifiSubnet = false),
        )

        // Local Wi-Fi subnet prefers Wi-Fi then VPN; remote private subnet prefers VPN then Wi-Fi.
        assertEquals(
            listOf(AgentLink.TransportRoute.WIFI, AgentLink.TransportRoute.VPN),
            AgentLink.routesForHost("192.168.1.20", hasWifi = true, hasVpn = true, onLocalWifiSubnet = true),
        )
        assertEquals(
            listOf(AgentLink.TransportRoute.VPN, AgentLink.TransportRoute.WIFI),
            AgentLink.routesForHost("10.0.5.10", hasWifi = true, hasVpn = true, onLocalWifiSubnet = false),
        )
    }

    @Test
    fun mainActivityLifecycleAndBridgeReconnect() {
        val controller = Robolectric.buildActivity(MainActivity::class.java).create().start().resume()
        try {
            val activity = controller.get()
            assertTrue("Wi-Fi and VPN callbacks should be registered while resumed", activity.hasRegisteredNetworkCallbacks())

            val content = activity.findViewById<ViewGroup>(android.R.id.content)
            val web = content.getChildAt(0) as WebView
            val bridge: Any = shadowOf(web).getJavascriptInterface("Android")
            val keyField = MainActivity::class.java.getDeclaredField("bridgeKey").apply { isAccessible = true }
            val linkField = MainActivity::class.java.getDeclaredField("link").apply { isAccessible = true }
            val validKey = keyField.get(activity) as String
            val link = linkField.get(activity) as AgentLink
            val reconnectMethod = bridge.javaClass.getMethod("reconnect", String::class.java)

            val pin = "b".repeat(64)
            link.cachedFactory(pin)
            assertTrue(link.hasCachedFactory())

            // Wrong bridge key must fail closed.
            reconnectMethod.invoke(bridge, "wrong-key")
            assertTrue("wrong key must not reset connection", link.hasCachedFactory())
            assertNotEquals("window.onNetworkChanged && window.onNetworkChanged()", shadowOf(web).lastEvaluatedJavascript)

            // Valid bridge key resets cached socket factory and notifies panel JS.
            reconnectMethod.invoke(bridge, validKey)
            assertFalse("valid key must clear cached socket factory", link.hasCachedFactory())
            assertEquals("window.onNetworkChanged && window.onNetworkChanged()", shadowOf(web).lastEvaluatedJavascript)

            controller.pause()
            assertFalse("callbacks must unregister on pause", activity.hasAnyRegisteredNetworkCallback())

            controller.resume()
            assertTrue("callbacks must re-register on resume", activity.hasRegisteredNetworkCallbacks())

            controller.pause()
            assertFalse("callbacks must remain unregistered after second pause", activity.hasAnyRegisteredNetworkCallback())
        } finally {
            controller.destroy()
            assertFalse("callbacks must be unregistered after destroy", controller.get().hasAnyRegisteredNetworkCallback())
        }
    }
}
