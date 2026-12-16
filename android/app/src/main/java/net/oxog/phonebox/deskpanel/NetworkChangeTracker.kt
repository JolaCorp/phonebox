package net.oxog.phonebox.deskpanel

/**
 * Decides which ConnectivityManager callback events represent a meaningful Wi-Fi/VPN connectivity
 * change that should trigger an immediate reconnect, filtering out initial registration callbacks
 * and noisy capability updates (such as Wi-Fi signal-strength fluctuations).
 */
internal class NetworkChangeTracker {

    enum class Kind { WIFI, VPN }

    data class NetworkState(
        val kind: Kind,
        val usable: Boolean = true,
        val linkSignature: String = "",
    )

    private val active = HashMap<String, NetworkState>()
    private var seeded = false
    private var hadLoss = false

    /**
     * Replaces the known active networks with a baseline snapshot (for example when registering
     * callbacks on resume). Returns true when a previous baseline existed and the new baseline
     * differs in a way that should trigger a reconnect (a network appeared, disappeared, changed
     * IP/interface, or recovered after loss).
     */
    fun seed(baseline: Map<String, NetworkState>): Boolean {
        val changed = seeded && (hadLoss || active != baseline)
        seeded = true
        active.clear()
        active.putAll(baseline)
        if (baseline.values.any { it.usable }) hadLoss = false
        return changed && baseline.values.any { it.usable }
    }

    /** Records an onAvailable callback; returns true when this is a new network or recovery after loss. */
    fun onAvailable(id: String, kind: Kind): Boolean {
        val existing = active[id]
        if (existing != null && existing.kind == kind && existing.usable && !hadLoss) {
            return false
        }
        active[id] = existing?.copy(kind = kind, usable = true) ?: NetworkState(kind = kind, usable = true)
        hadLoss = false
        return true
    }

    /**
     * Records an onCapabilitiesChanged callback. Transitions in usability (such as suspended <-> active)
     * or newly observed usable networks trigger reconnect; RSSI/bandwidth churn is ignored.
     */
    fun onCapabilitiesChanged(id: String, kind: Kind, usable: Boolean): Boolean {
        val existing = active[id]
        if (existing == null) {
            active[id] = NetworkState(kind = kind, usable = usable)
            if (usable) hadLoss = false
            return usable
        }
        if (existing.kind == kind && existing.usable == usable) {
            return false
        }
        active[id] = existing.copy(kind = kind, usable = usable)
        if (usable) {
            hadLoss = false
            return true
        }
        hadLoss = true
        return active.values.any { it.usable }
    }

    /**
     * Records an onLinkPropertiesChanged callback. Returns true when the interface or IP addresses
     * actually changed (or a newly available network receives its first assigned IP/interface).
     */
    fun onLinkPropertiesChanged(id: String, kind: Kind, linkSignature: String): Boolean {
        val existing = active[id]
        if (existing == null) {
            active[id] = NetworkState(kind = kind, usable = true, linkSignature = linkSignature)
            hadLoss = false
            return true
        }
        if (existing.kind == kind && existing.linkSignature == linkSignature) {
            return false
        }
        val hadSignature = existing.linkSignature.isNotEmpty()
        active[id] = existing.copy(kind = kind, linkSignature = linkSignature)
        return existing.usable && (linkSignature.isNotEmpty() || hadSignature)
    }

    /**
     * Records an onLost callback. Returns true when another allowed Wi-Fi/VPN network is still usable
     * so we immediately fail over off the lost transport (e.g. Wi-Fi lost while Tailscale is still up).
     */
    fun onLost(id: String): Boolean {
        if (active.remove(id) == null) return false
        hadLoss = true
        return active.values.any { it.usable }
    }

    fun hasUsableNetwork(): Boolean = active.values.any { it.usable }

    companion object {
        fun linkSignature(interfaceName: String?, addresses: List<String>): String {
            val iface = interfaceName.orEmpty().trim()
            val sorted = addresses.map { it.trim() }.filter { it.isNotEmpty() }.sorted().joinToString(",")
            return if (iface.isEmpty() && sorted.isEmpty()) "" else "$iface|$sorted"
        }
    }
}
