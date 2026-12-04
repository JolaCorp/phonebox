package net.oxog.phonebox.deskpanel

/**
 * Formats `X-PhoneBox-WebView` and identifies OS-locked WebView providers (such as Huawei's `com.huawei.webview`,
 * whose `versionName` reports EMUI's 14.x app version rather than its bundled Chromium engine milestone).
 */
object WebViewHeader {
    private val CHROME_VERSION_RE = Regex("""Chrome/(\d+(?:\.\d+)*)""")
    private val LEADING_MAJOR_RE = Regex("""^(\d+)(?:[.\-+]|$)""")

    fun isOsLockedWebView(packageName: String?): Boolean =
        packageName.equals("com.huawei.webview", ignoreCase = true)

    fun extractChromiumVersion(userAgent: String?): String? =
        if (userAgent.isNullOrBlank()) null else CHROME_VERSION_RE.find(userAgent)?.groupValues?.get(1)

    fun format(packageName: String, versionName: String?, userAgentProvider: () -> String? = { null }): String {
        val rawVersion = versionName?.trim().orEmpty()
        val major = LEADING_MAJOR_RE.find(rawVersion)?.groupValues?.get(1)?.toIntOrNull()
        val resolvedVersion = if (isOsLockedWebView(packageName) || major == null || major < 30) {
            extractChromiumVersion(userAgentProvider()) ?: rawVersion
        } else {
            rawVersion
        }
        return "$packageName/$resolvedVersion".filter { it in ' '..'~' }.trim().take(80)
    }
}
