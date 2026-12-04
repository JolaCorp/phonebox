package net.oxog.phonebox.deskpanel

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WebViewHeaderTest {
    @Test
    fun resolvesChromiumVersionFromUserAgentForHuaweiWebView() {
        val ua = "Mozilla/5.0 (Linux; Android 10; MGA-LX3) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/99.0.4844.88 Mobile Safari/537.36"
        assertEquals(
            "com.huawei.webview/99.0.4844.88",
            WebViewHeader.format("com.huawei.webview", "14.0.2.322") { ua }
        )
    }

    @Test
    fun fallsBackToPackageVersionWhenUserAgentMissingOrUnrecognized() {
        assertEquals(
            "com.huawei.webview/14.0.2.322",
            WebViewHeader.format("com.huawei.webview", "14.0.2.322") { null }
        )
        assertEquals(
            "com.huawei.webview/14.0.2.322",
            WebViewHeader.format("com.huawei.webview", "14.0.2.322") { "CustomWebView/1.0" }
        )
    }

    @Test
    fun keepsStandardWebViewVersionWithoutQueryingUserAgent() {
        var queried = false
        val formatted = WebViewHeader.format("com.google.android.webview", "134.0.6998.135") {
            queried = true
            "Mozilla/5.0 Chrome/134.0.6998.135"
        }
        assertFalse(queried)
        assertEquals("com.google.android.webview/134.0.6998.135", formatted)
    }

    @Test
    fun detectsOsLockedHuaweiProviderCaseInsensitively() {
        assertTrue(WebViewHeader.isOsLockedWebView("com.huawei.webview"))
        assertTrue(WebViewHeader.isOsLockedWebView("COM.HUAWEI.WEBVIEW"))
        assertFalse(WebViewHeader.isOsLockedWebView("com.google.android.webview"))
        assertFalse(WebViewHeader.isOsLockedWebView(null))
        assertNull(WebViewHeader.extractChromiumVersion(null))
    }
}
