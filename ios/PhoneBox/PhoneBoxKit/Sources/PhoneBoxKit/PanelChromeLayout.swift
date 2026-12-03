import Foundation

/// Computes how the iOS panel WebView and its paired-computers options button share the screen.
///
/// The iOS app hides the status bar (`UIStatusBarHidden = true`), so on notched and Dynamic Island iPhones the
/// trailing side of the top safe area (portrait) or the top of the trailing safe area (landscape) is empty.
/// Placing the 44×44 options button inside that existing safe area removes the dedicated top toolbar strip,
/// moving the panel up into the reclaimed space while keeping every widget clear of the Dynamic Island, notch,
/// rounded display corners, and Home Indicator.
///
/// `panelTopInset` is additional top padding applied inside the system safe area so the WebView keeps SwiftUI's
/// native container and keyboard safe-area handling. `buttonTopPadding` and `buttonTrailingPadding` position the
/// options button from the full-screen top-trailing edges.
public struct PanelChromeLayout: Equatable, Sendable {
    public enum ButtonPlacement: Equatable, Sendable {
        /// Tucked inside the top-trailing safe area (portrait iPhones with a notch or Dynamic Island).
        case topSafeArea
        /// Tucked inside the top of the trailing safe area (landscape iPhones with a notch or Dynamic Island).
        case trailingSafeArea
        /// Dedicated slim top strip when neither top nor trailing safe area can fit the 44 pt button (iPhone SE, iPad).
        case topBar
    }

    /// Apple HIG minimum touch target for the paired-computers options button.
    public static let buttonSize: Double = 44
    /// Trailing margin inside the top safe area so the button clears rounded display corners and the notch/Dynamic Island.
    public static let topSafeAreaButtonTrailing: Double = 14
    /// Top margin inside the trailing safe area in landscape so the button clears rounded display corners (up to R ≈ 62 pt)
    /// while staying well above any vertically centered notch or Dynamic Island.
    public static let trailingSafeAreaButtonTop: Double = 24
    /// Trailing margin for the fallback top-bar mode.
    public static let topBarButtonTrailing: Double = 4

    /// Additional top padding applied to the panel inside the system safe area (`0` when the options button fits
    /// inside an existing safe area; `buttonSize` when a fallback top bar is needed).
    public let panelTopInset: Double
    /// Distance from the physical top edge of the screen to the top of the 44×44 options button.
    public let buttonTopPadding: Double
    /// Distance from the physical trailing edge of the screen to the trailing edge of the 44×44 options button.
    public let buttonTrailingPadding: Double
    public let buttonPlacement: ButtonPlacement

    public init(
        panelTopInset: Double,
        buttonTopPadding: Double,
        buttonTrailingPadding: Double,
        buttonPlacement: ButtonPlacement
    ) {
        self.panelTopInset = panelTopInset
        self.buttonTopPadding = buttonTopPadding
        self.buttonTrailingPadding = buttonTrailingPadding
        self.buttonPlacement = buttonPlacement
    }

    public static func resolve(
        topSafeArea: Double,
        trailingSafeArea: Double
    ) -> PanelChromeLayout {
        let top = sanitize(topSafeArea)
        let trailing = sanitize(trailingSafeArea)

        if top >= buttonSize {
            // Portrait Face ID iPhone (notch 44–50 pt, Dynamic Island 59–62 pt).
            // Center the 44 pt button vertically inside the top safe area so it aligns with the Dynamic Island or
            // notch ear while clearing the rounded corner, reclaiming the full 44 pt toolbar height.
            return PanelChromeLayout(
                panelTopInset: 0,
                buttonTopPadding: (top - buttonSize) / 2,
                buttonTrailingPadding: max(trailing, topSafeAreaButtonTrailing),
                buttonPlacement: .topSafeArea
            )
        }

        if trailing >= buttonSize {
            // Landscape Face ID iPhone (top safe area is 0; leading/trailing safe areas are 44–62 pt).
            // Pin the button to the inner edge of the trailing safe area below the rounded corner curve,
            // staying clear of both the display bezel and any centered Dynamic Island or notch.
            return PanelChromeLayout(
                panelTopInset: 0,
                buttonTopPadding: max(top, trailingSafeAreaButtonTop),
                buttonTrailingPadding: trailing - buttonSize,
                buttonPlacement: .trailingSafeArea
            )
        }

        // Non-notched iPhone (SE / iPhone 8) or iPad: reserve a 44 pt strip above the panel so the button never
        // covers top-right panel controls (process close button, rules pause button, offline pill).
        return PanelChromeLayout(
            panelTopInset: buttonSize,
            buttonTopPadding: top,
            buttonTrailingPadding: trailing + topBarButtonTrailing,
            buttonPlacement: .topBar
        )
    }

    private static func sanitize(_ value: Double) -> Double {
        value.isFinite ? max(0, value) : 0
    }
}
