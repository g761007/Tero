import UIKit

/// 無障礙字級（AX1 到 AX5）下圖示與標題的尺寸。Consumer 不應依賴此型別。
///
/// 一般字級（xSmall 到 xxxLarge）沒有這個值，版面完全照 Appearance 的數字走。
/// Item 視圖與 Bar 的高度都從這裡取數字，兩邊才不會各算各的。
internal struct TeroLargeTextMetrics {

    /// 標題最多放大到 App 指定字級的兩倍。
    ///
    /// 不設上限的話，10pt 的標題在 AX5 是 36pt，四個分頁的格位連兩個字都放不下。
    /// 兩倍是 WCAG 1.4.4 要求的放大幅度，在最小的 iPhone 上短標題也還放得下。
    private static let titleScaleLimit: CGFloat = 2

    /// 內容與格位邊緣的最小距離，等於 FloatingGlass 預設值在一般字級的上下留白。
    internal static let padding: CGFloat = 6

    /// 圖示放大的倍率。
    internal let iconScale: CGFloat
    private let traits: UITraitCollection

    /// 一般字級回傳 `nil`。
    internal init?(_ traits: UITraitCollection) {
        switch traits.preferredContentSizeCategory {
        case .accessibilityMedium: iconScale = 1.1
        case .accessibilityLarge: iconScale = 1.2
        case .accessibilityExtraLarge: iconScale = 1.3
        case .accessibilityExtraExtraLarge: iconScale = 1.4
        case .accessibilityExtraExtraExtraLarge: iconScale = 1.5
        default: return nil
        }
        self.traits = traits
    }

    internal func titleFont(_ font: UIFont) -> UIFont {
        UIFontMetrics(forTextStyle: .caption2).scaledFont(
            for: font, maximumPointSize: font.pointSize * Self.titleScaleLimit, compatibleWith: traits
        )
    }

    /// 兩種狀態的字型可能不同高，取高的那個，切換選取時才不會切到字。
    internal func titleHeight(_ appearance: TeroTabItemAppearance) -> CGFloat {
        ceil(max(titleFont(appearance.titleFont).lineHeight, titleFont(appearance.selectedTitleFont).lineHeight))
    }

    /// 等比放大，寬不超過 `maximumWidth`；放不下時最少維持 App 指定的大小。
    internal func iconSize(_ size: CGSize, maximumWidth: CGFloat = .greatestFiniteMagnitude) -> CGSize {
        guard size.width > 0 else { return size }
        let scale = min(iconScale, maximumWidth / size.width)
        guard scale > 1 else { return size }
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    /// 一格需要的高度，含上下留白。
    internal func slotHeight(hasImage: Bool, hasTitle: Bool, appearance: TeroTabItemAppearance) -> CGFloat {
        let icon = hasImage ? iconSize(appearance.contentSize).height : 0
        let title = hasTitle ? titleHeight(appearance) : 0
        let spacing = hasImage && hasTitle ? appearance.titleSpacing : 0
        return ceil(icon + spacing + title + Self.padding * 2)
    }

    /// 標題可以縮到多小。
    ///
    /// `scale` 是相對於 App 指定字級的下限。換算之後，放大的標題最小會縮到和預設字級一樣小，不會更小。
    internal func minimumTitleScale(_ font: UIFont, scale: CGFloat) -> CGFloat {
        scale * font.pointSize / titleFont(font).pointSize
    }

    /// 標題左右各留多少。
    ///
    /// 大字級的標題常常佔滿整格，留白才不會和隔壁的標題相連，也不會碰到膠囊的圓角。
    /// 縮到下限還是放不下時不留：可用的寬度與一般字級相同，預設字級放得下的標題就不會被截斷。
    /// 兩種狀態的字型取較寬的那個，切換選取時留白才不會變。
    internal func titleInset(
        _ title: String?, width: CGFloat, appearance: TeroTabItemAppearance, minimumScale: CGFloat
    ) -> CGFloat {
        let narrowest = [appearance.titleFont, appearance.selectedTitleFont].map { font in
            ((title ?? "") as NSString).size(
                withAttributes: [.font: font.withSize(font.pointSize * minimumScale)]
            ).width
        }.max() ?? 0
        return ceil(narrowest) <= width - Self.padding * 2 ? Self.padding : 0
    }
}
