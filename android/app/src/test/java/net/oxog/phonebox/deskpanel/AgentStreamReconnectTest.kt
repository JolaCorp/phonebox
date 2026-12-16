package net.oxog.phonebox.deskpanel

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.IOException
import java.io.InputStream
import java.io.SequenceInputStream
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** Fast reconnect behavior for [AgentStream] and [NetworkChangeTracker]. */
class AgentStreamReconnectTest {

    private class BlockingInputStream : InputStream() {
        val closed = AtomicBoolean(false)
        private val gate = CountDownLatch(1)

        override fun read(): Int {
            try {
                gate.await()
            } catch (_: InterruptedException) {
                throw IOException("interrupted")
            }
            throw IOException("closed")
        }

        override fun read(b: ByteArray, off: Int, len: Int): Int {
            try {
                gate.await()
            } catch (_: InterruptedException) {
                throw IOException("interrupted")
            }
            throw IOException("closed")
        }

        override fun close() {
            closed.set(true)
            gate.countDown()
        }
    }

    @Test
    fun reconnectNowInterruptsLongBackoffAndRetriesImmediately() {
        val attempts = AtomicInteger(0)
        val firstFailed = CountDownLatch(1)
        val secondAttempt = CountDownLatch(1)
        val stream = AgentStream.forTest(
            openStream = { _, _, _ ->
                if (attempts.incrementAndGet() >= 2) secondAttempt.countDown()
                null
            },
            retryMinMs = 30_000L,
            retryMaxMs = 30_000L,
            onFailure = { firstFailed.countDown() },
        ) { _, _ -> }
        try {
            stream.start()
            assertTrue("first attempt should fail promptly", firstFailed.await(3, TimeUnit.SECONDS))
            val startedAt = System.nanoTime()
            assertTrue(stream.reconnectNow())
            assertTrue("replacement attempt should run immediately", secondAttempt.await(3, TimeUnit.SECONDS))
            val elapsedMs = (System.nanoTime() - startedAt) / 1_000_000L
            assertTrue("expected immediate reconnect without 30 s wait, took ${elapsedMs}ms", elapsedMs < 3_000L)
        } finally {
            stream.stop()
        }
    }

    @Test
    fun reconnectNowDropsWedgedStreamDeliversCloseAndConnectsReplacement() {
        val wedged = BlockingInputStream()
        val secondHold = BlockingInputStream()
        val events = CopyOnWriteArrayList<Pair<String, String>>()
        val firstOpened = CountDownLatch(1)
        val secondFrame = CountDownLatch(1)
        val attempts = AtomicInteger(0)
        val stream = AgentStream.forTest(
            openStream = { _, _, _ ->
                when (attempts.incrementAndGet()) {
                    1 -> AgentLink.Stream(
                        AgentLink.Route.WIFI,
                        AgentLink.Reply(200, "text/event-stream", wedged),
                        "pc-1",
                    )
                    2 -> {
                        val sse = "event: state\ndata: {\"ok\":true}\n\n".toByteArray(Charsets.UTF_8)
                        val combined = SequenceInputStream(ByteArrayInputStream(sse), secondHold)
                        AgentLink.Stream(
                            AgentLink.Route.WIFI,
                            AgentLink.Reply(200, "text/event-stream", combined),
                            "pc-1",
                        )
                    }
                    else -> null
                }
            },
            retryMinMs = 30_000L,
            retryMaxMs = 30_000L,
        ) { event, data ->
            events.add(event to data)
            if (event == "open" && attempts.get() == 1) firstOpened.countDown()
            if (event == "state") secondFrame.countDown()
        }
        try {
            stream.start()
            assertTrue("initial stream should open", firstOpened.await(3, TimeUnit.SECONDS))
            assertTrue(stream.reconnectNow())
            assertTrue("wedged stream must be closed", wedged.closed.get())
            assertTrue("replacement stream must deliver state frame", secondFrame.await(3, TimeUnit.SECONDS))
            assertEquals(
                listOf(
                    "open" to "{\"route\":\"wifi\"}",
                    "close" to "{}",
                    "open" to "{\"route\":\"wifi\"}",
                    "state" to "{\"ok\":true}",
                ),
                events.toList(),
            )
        } finally {
            stream.stop()
            secondHold.close()
        }
    }

    @Test
    fun reconnectNowWhenStoppedReturnsFalseAndStartsNothing() {
        val attempts = AtomicInteger(0)
        val stream = AgentStream.forTest(
            openStream = { _, _, _ ->
                attempts.incrementAndGet()
                null
            },
        ) { _, _ -> }
        assertFalse(stream.reconnectNow())
        assertEquals(0, attempts.get())
    }

    @Test
    fun customCloseBodyIsUsedByReconnectNowAndStop() {
        val first = BlockingInputStream()
        val second = BlockingInputStream()
        val opened = AtomicInteger(0)
        val firstOpened = CountDownLatch(1)
        val secondOpened = CountDownLatch(1)
        val closeCalls = CopyOnWriteArrayList<java.io.Closeable>()
        val stream = AgentStream.forTest(
            openStream = { _, _, _ ->
                when (opened.incrementAndGet()) {
                    1 -> AgentLink.Stream(AgentLink.Route.WIFI, AgentLink.Reply(200, "text/event-stream", first), "pc-1")
                    2 -> AgentLink.Stream(AgentLink.Route.WIFI, AgentLink.Reply(200, "text/event-stream", second), "pc-1")
                    else -> null
                }
            },
            closeBody = { body ->
                closeCalls.add(body)
                try { body.close() } catch (_: Exception) {}
            },
        ) { event, _ ->
            if (event == "open") {
                if (opened.get() == 1) firstOpened.countDown()
                if (opened.get() == 2) secondOpened.countDown()
            }
        }
        try {
            stream.start()
            assertTrue(firstOpened.await(3, TimeUnit.SECONDS))
            assertTrue(stream.reconnectNow())
            assertTrue(secondOpened.await(3, TimeUnit.SECONDS))
        } finally {
            stream.stop()
        }
        assertEquals(listOf<java.io.Closeable>(first, second), closeCalls.toList())
        assertTrue(first.closed.get())
        assertTrue(second.closed.get())
    }

    @Test
    fun defaultStreamDoesNotForceWifiRotationInWirelessOnlyFork() {
        val attempts = AtomicInteger(0)
        val twoFrames = CountDownLatch(2)
        val hold = BlockingInputStream()
        val stream = AgentStream.forTest(
            openStream = { _, _, _ ->
                if (attempts.incrementAndGet() == 1) {
                    val delayed = object : InputStream() {
                        private val chunks = arrayOf(
                            "event: state\ndata: {\"n\":1}\n\n".toByteArray(Charsets.UTF_8),
                            "event: state\ndata: {\"n\":2}\n\n".toByteArray(Charsets.UTF_8),
                        )
                        private var index = 0
                        override fun read(): Int {
                            val b = ByteArray(1)
                            val n = read(b, 0, 1)
                            return if (n <= 0) -1 else b[0].toInt() and 0xFF
                        }
                        override fun read(b: ByteArray, off: Int, len: Int): Int {
                            if (index >= chunks.size) return hold.read(b, off, len)
                            if (index == 0) Thread.sleep(25)
                            val chunk = chunks[index++]
                            val n = minOf(len, chunk.size)
                            System.arraycopy(chunk, 0, b, off, n)
                            return n
                        }
                        override fun close() {
                            hold.close()
                        }
                    }
                    AgentLink.Stream(AgentLink.Route.WIFI, AgentLink.Reply(200, "text/event-stream", delayed), "pc-1")
                } else null
            },
            wifiRotateMs = 5L,
        ) { event, _ ->
            if (event == "state") twoFrames.countDown()
        }
        try {
            stream.start()
            assertTrue("should receive both frames on one stream", twoFrames.await(3, TimeUnit.SECONDS))
            assertEquals("wireless-only default must not rotate after wifiRotateMs", 1, attempts.get())
        } finally {
            stream.stop()
            hold.close()
        }
    }

    @Test
    fun networkChangeTrackerFiltersInitialAndNoisyUpdatesAndTriggersOnRealChanges() {
        val tracker = NetworkChangeTracker()
        val homeSig = NetworkChangeTracker.linkSignature("wlan0", listOf("192.168.1.50/24"))
        val vpnSig = NetworkChangeTracker.linkSignature("tun0", listOf("100.64.0.10/32"))

        // Initial baseline on cold start must not trigger a spurious reconnect.
        assertFalse(tracker.seed(mapOf("WIFI:100" to NetworkChangeTracker.NetworkState(NetworkChangeTracker.Kind.WIFI, true, homeSig))))
        assertFalse(tracker.onAvailable("WIFI:100", NetworkChangeTracker.Kind.WIFI))
        // Repeated RSSI / bandwidth capability updates with unchanged usability are ignored.
        assertFalse(tracker.onCapabilitiesChanged("WIFI:100", NetworkChangeTracker.Kind.WIFI, true))
        assertFalse(tracker.onLinkPropertiesChanged("WIFI:100", NetworkChangeTracker.Kind.WIFI, homeSig))

        // Bringing up Tailscale/WireGuard triggers reconnect.
        assertTrue(tracker.onAvailable("VPN:200", NetworkChangeTracker.Kind.VPN))
        assertTrue(tracker.onLinkPropertiesChanged("VPN:200", NetworkChangeTracker.Kind.VPN, vpnSig))
        assertFalse(tracker.onLinkPropertiesChanged("VPN:200", NetworkChangeTracker.Kind.VPN, vpnSig))

        // Losing Wi-Fi while VPN remains up triggers immediate failover to VPN.
        assertTrue(tracker.onLost("WIFI:100"))
        assertTrue(tracker.hasUsableNetwork())

        // Losing VPN leaves no usable allowed network (wait for recovery).
        assertFalse(tracker.onLost("VPN:200"))
        assertFalse(tracker.hasUsableNetwork())

        // Returning into Wi-Fi range triggers immediate reconnect.
        assertTrue(tracker.onAvailable("WIFI:101", NetworkChangeTracker.Kind.WIFI))
        val officeSig = NetworkChangeTracker.linkSignature("wlan0", listOf("10.0.0.42/24"))
        assertTrue(tracker.onLinkPropertiesChanged("WIFI:101", NetworkChangeTracker.Kind.WIFI, officeSig))
    }

    @Test
    fun networkChangeTrackerDetectsPauseResumeChangesAndSuspendedRecovery() {
        val tracker = NetworkChangeTracker()
        val homeSig = NetworkChangeTracker.linkSignature("wlan0", listOf("192.168.1.50/24"))
        val vpnSig = NetworkChangeTracker.linkSignature("tun0", listOf("100.64.0.10/32"))

        // App starts offline, then resumes online on Wi-Fi.
        assertFalse(tracker.seed(emptyMap()))
        assertTrue(tracker.seed(mapOf("WIFI:100" to NetworkChangeTracker.NetworkState(NetworkChangeTracker.Kind.WIFI, true, homeSig))))

        // Resuming on the exact same Wi-Fi reports no network change.
        assertFalse(tracker.seed(mapOf("WIFI:100" to NetworkChangeTracker.NetworkState(NetworkChangeTracker.Kind.WIFI, true, homeSig))))

        // Resuming after switching to VPN while paused triggers reconnect.
        assertTrue(tracker.seed(mapOf("VPN:200" to NetworkChangeTracker.NetworkState(NetworkChangeTracker.Kind.VPN, true, vpnSig))))

        // Suspended -> unsuspended on the sole network triggers reconnect on recovery.
        assertFalse(tracker.onCapabilitiesChanged("VPN:200", NetworkChangeTracker.Kind.VPN, false))
        assertTrue(tracker.onCapabilitiesChanged("VPN:200", NetworkChangeTracker.Kind.VPN, true))
    }
}
