import XCTest
@testable import Tero

/// `TeroTabBadgeAppearance` 的外框、錨點，以及沒設這些時與 2.2 完全相同的版面與繪製。
///
/// 視覺是用 `layer.render(in:)` 把 Badge 視圖本身畫成點陣圖再取樣：測試視窗不在螢幕上，
/// `drawHierarchy` 只會給一張白圖，但單一 layer 樹的背景色與圓角畫得出來。
final class BadgeAppearanceTests: TeroTabBarControllerTestCase {

    private var isFloatingAvailable: Bool {
        if #available(iOS 26, *) { return true }
        return false
    }

    /// `makeTab` 沒有圖示，Badge 會掛在 Item 中間那半格上；這裡要量的是掛在圖示上的位置。
    private func makeIconTab(_ identifier: String) -> TeroTab {
        let item = TeroTabItem(title: identifier, image: UIImage(systemName: "house"), selectedImage: nil)
        item.accessibilityIdentifier = "tab.\(identifier)"
        return TeroTab(identifier: identifier, viewController: UIViewController(), item: item)
    }

    private func makePresentedController(
        tabCount: Int = 3,
        configure: (TeroTabBarConfiguration) -> Void = { _ in }
    ) -> TeroTabBarController {
        let configuration = TeroTabBarConfiguration.defaultConfiguration()
        configure(configuration)
        let controller = makeController(configuration: configuration)
        controller.setTabs((0..<tabCount).map { makeIconTab("t\($0)") }, selectedIdentifier: "t0", animated: false)
        present(controller)
        controller.view.layoutIfNeeded()
        return controller
    }

    private func badgeView(for identifier: String, in controller: TeroTabBarController) -> TeroTabBadgeView? {
        tabBarControl(for: identifier, in: controller)?.subviews.compactMap { $0 as? TeroTabBadgeView }.first
    }

    /// 圖示未縮放的版面矩形：Badge 的錨點。以 bounds + center 算，不讀帶 transform 的 frame。
    private func iconRect(for identifier: String, in controller: TeroTabBarController) -> CGRect? {
        guard let icon = tabBarControl(for: identifier, in: controller)?.subviews
            .first(where: { $0 is UIImageView && !$0.isHidden }) else { return nil }
        return CGRect(
            x: icon.center.x - icon.bounds.width / 2,
            y: icon.center.y - icon.bounds.height / 2,
            width: icon.bounds.width,
            height: icon.bounds.height
        )
    }

    private func clamp(_ value: CGFloat, _ upper: CGFloat) -> CGFloat {
        min(max(value, 0), max(0, upper))
    }

    /// 2.2 的定位公式，原樣抄下來：水平置中在圖示的後緣，35% 的高度凸出圖示上緣，
    /// 再夾進 Item 的 bounds。沒設錨點與外框的設定必須落在這裡算出來的位置。
    private func legacyFrame(size: CGSize, offset: CGPoint, anchor: CGRect, in bounds: CGRect, rightToLeft: Bool) -> CGRect {
        let anchorX = rightToLeft ? anchor.minX : anchor.maxX
        let offsetX = rightToLeft ? -offset.x : offset.x
        let rawX = anchorX - size.width / 2 + offsetX
        let rawY = anchor.minY - size.height * 0.35 + offset.y
        return CGRect(
            x: clamp(rawX, bounds.width - size.width).rounded(),
            y: clamp(rawY, bounds.height - size.height).rounded(),
            width: size.width,
            height: size.height
        )
    }

    /// 2.2 的 `.value` 尺寸：文字加預設內距，不小於預設的 18×18。
    private func legacyValueSize(_ text: String) -> CGSize {
        let textSize = (text as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 11, weight: .semibold)])
        return CGSize(width: max(18, ceil(textSize.width) + 10), height: max(18, ceil(textSize.height) + 4))
    }

    /// 把 `view` 自己的 layer 樹畫成 4 倍點陣圖，取 `point`（以 point 為單位）那一格的 RGBA。
    private func renderedRGBA(of view: UIView, at point: CGPoint) -> [CGFloat] {
        let scale: CGFloat = 4
        let width = Int(view.bounds.width * scale), height = Int(view.bounds.height * scale)
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: scale, y: -scale)
            view.layer.render(in: context)
        }
        let index = (Int(point.y * scale) * width + Int(point.x * scale)) * 4
        let alpha = CGFloat(data[index + 3]) / 255
        guard alpha > 0 else { return [0, 0, 0, 0] }
        return (0..<3).map { CGFloat(data[index + $0]) / 255 / alpha } + [alpha]
    }

    private func rgba(_ color: UIColor, in view: UIView) -> [CGFloat] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.resolvedColor(with: view.traitCollection).getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b, a]
    }

    private func assertColor(
        _ actual: [CGFloat], _ expected: [CGFloat], _ message: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        for (a, e) in zip(actual, expected) {
            XCTAssertEqual(a, e, accuracy: 4.0 / 255, "\(message)：\(actual) ≠ \(expected)", file: file, line: line)
        }
    }

    // MARK: 沒設新屬性時與 2.2 相同

    /// 三種 Badge（圓點、文字、帶位移的文字）在每一種版面下的 frame 與顏色。
    ///
    /// 顏色只在 Classic 取樣：FloatingGlass 的 Badge 在玻璃的 contentView 裡，視窗不上螢幕時
    /// UIKit 不把 `backgroundColor` 寫進 layer（`layer.backgroundColor` 是 nil），畫出來全透明。
    private func assertLegacyBadges(
        in controller: TeroTabBarController, rightToLeft: Bool, samplesPixels: Bool = true, _ context: String
    ) {
        let expectations: [(String, CGSize, CGPoint)] = [
            ("t0", CGSize(width: 8, height: 8), .zero),
            ("t1", legacyValueSize("99+"), .zero),
            ("t2", legacyValueSize("7"), CGPoint(x: 3, y: -2)),
        ]
        for (identifier, size, offset) in expectations {
            guard let control = tabBarControl(for: identifier, in: controller),
                  let badge = badgeView(for: identifier, in: controller),
                  let anchor = iconRect(for: identifier, in: controller) else {
                return XCTFail("\(context)：找不到 \(identifier) 的 Badge 或圖示")
            }
            let expected = legacyFrame(size: size, offset: offset, anchor: anchor, in: control.bounds, rightToLeft: rightToLeft)
            XCTAssertEqual(badge.frame, expected, "\(context) \(identifier)：位置或尺寸與 2.2 不同")

            XCTAssertEqual(badge.resolved?.backgroundColor, .systemRed, "\(context) \(identifier)")
            guard samplesPixels else { continue }
            let fillPoint = identifier == "t0"
                ? CGPoint(x: badge.bounds.midX, y: badge.bounds.midY)
                : CGPoint(x: 2.5, y: badge.bounds.midY) // 文字在中間，取左側的底色
            assertColor(renderedRGBA(of: badge, at: fillPoint), rgba(.systemRed, in: badge), "\(context) \(identifier) 的底色")
            XCTAssertEqual(renderedRGBA(of: badge, at: .zero)[3], 0, accuracy: 0.01, "\(context) \(identifier)：圓角外應是透明的")
        }
    }

    private func setLegacyBadges(on controller: TeroTabBarController) {
        controller.setBadge(.dot(), forTabWithIdentifier: "t0", animated: false)
        controller.setBadge(.value("99+"), forTabWithIdentifier: "t1", animated: false)
        let shifted = TeroTabBadge.value("7")
        shifted.offset = CGPoint(x: 3, y: -2)
        controller.setBadge(shifted, forTabWithIdentifier: "t2", animated: false)
        controller.view.layoutIfNeeded()
    }

    func test_defaultAppearanceKeepsTheClassicLayoutAndColours() {
        let controller = makePresentedController()
        setLegacyBadges(on: controller)
        assertLegacyBadges(in: controller, rightToLeft: false, "Classic LTR")

        controller.tabBar.semanticContentAttribute = .forceRightToLeft
        controller.reloadAllTabs(animated: false)
        controller.tabBar.layoutIfNeeded()
        assertLegacyBadges(in: controller, rightToLeft: true, "Classic RTL")
    }

    func test_defaultAppearanceKeepsTheFloatingLayoutExpandedAndMinimized() throws {
        try XCTSkipUnless(isFloatingAvailable)
        let controller = makePresentedController { $0.style = .floatingGlass }
        setLegacyBadges(on: controller)
        assertLegacyBadges(in: controller, rightToLeft: false, samplesPixels: false, "FloatingGlass 展開")

        XCTAssertTrue(controller.setTabBarPresentationState(.minimized, animated: false))
        controller.view.layoutIfNeeded()
        assertLegacyBadges(in: controller, rightToLeft: false, samplesPixels: false, "FloatingGlass 最小化")
    }

    func test_defaultAppearanceStillClampsALongBadgeOnANarrowItem() {
        let controller = makePresentedController(tabCount: 5)
        controller.setBadge(.value("1234"), forTabWithIdentifier: "t4", animated: false)
        controller.view.layoutIfNeeded()

        guard let control = tabBarControl(for: "t4", in: controller),
              let badge = badgeView(for: "t4", in: controller),
              let anchor = iconRect(for: "t4", in: controller) else { return XCTFail() }
        XCTAssertEqual(
            badge.frame,
            legacyFrame(size: legacyValueSize("1234"), offset: .zero, anchor: anchor, in: control.bounds, rightToLeft: false)
        )
    }

    // MARK: 外框與錨點

    private static let designRed = UIColor(red: 0xD0 / 255, green: 0x24 / 255, blue: 0x24 / 255, alpha: 1)
    private static let pageBackground = UIColor(red: 0xFF / 255, green: 0xF1 / 255, blue: 0xF7 / 255, alpha: 1)

    /// 6pt 的紅點、1pt 背景色外框、掛在圖示右下：一個採用者 App 的設計稿。
    private func applyOutlinedDot(to configuration: TeroTabBarConfiguration) {
        configuration.badgeAppearance.dotSize = CGSize(width: 6, height: 6)
        configuration.badgeAppearance.backgroundColor = Self.designRed
        configuration.badgeAppearance.borderWidth = 1
        configuration.badgeAppearance.borderColor = Self.pageBackground
        configuration.badgeAppearance.anchor = .bottomTrailing
    }

    /// 去掉外框之後的圓點本身。
    private func dotRect(of badge: TeroTabBadgeView, border: CGFloat) -> CGRect {
        badge.frame.insetBy(dx: border, dy: border)
    }

    /// 圓點水平置中在 `edgeX`，高度的 35% 凸出圖示的上緣或下緣。frame 會取整，容許半點。
    private func assertDot(
        _ dot: CGRect, centredOn edgeX: CGFloat, icon: CGRect, top: Bool, offset: CGPoint = .zero, _ message: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(dot.midX, edgeX + offset.x, accuracy: 0.5, "\(message)：水平位置", file: file, line: line)
        if top {
            XCTAssertEqual(dot.minY, icon.minY - dot.height * 0.35 + offset.y, accuracy: 0.5, "\(message)：上緣", file: file, line: line)
        } else {
            XCTAssertEqual(dot.maxY, icon.maxY + dot.height * 0.35 + offset.y, accuracy: 0.5, "\(message)：下緣", file: file, line: line)
        }
    }

    func test_newSettingsDefaultToTheOldLook() {
        let appearance = TeroTabBadgeAppearance()
        XCTAssertEqual(appearance.borderWidth, 0)
        XCTAssertEqual(appearance.anchor, .topTrailing)
    }

    func test_borderIsDrawnOutsideTheDotInItsOwnColour() {
        let controller = makePresentedController(configure: applyOutlinedDot)
        controller.setBadge(.dot(), forTabWithIdentifier: "t1", animated: false)
        controller.view.layoutIfNeeded()

        guard let badge = badgeView(for: "t1", in: controller) else { return XCTFail() }
        XCTAssertEqual(badge.bounds.size, CGSize(width: 8, height: 8), "6pt 的圓點每邊多 1pt 外框")
        assertColor(renderedRGBA(of: badge, at: CGPoint(x: 4, y: 4)), rgba(Self.designRed, in: badge), "中心是圓點的顏色")
        assertColor(renderedRGBA(of: badge, at: CGPoint(x: 0.5, y: 4)), rgba(Self.pageBackground, in: badge), "最外 1pt 是外框色")
        assertColor(renderedRGBA(of: badge, at: CGPoint(x: 1.5, y: 4)), rgba(Self.designRed, in: badge), "外框內側就是圓點")
        XCTAssertEqual(renderedRGBA(of: badge, at: .zero)[3], 0, accuracy: 0.01, "外框外是圓的，不是方的")
    }

    func test_borderAlsoSurroundsAValueBadge() {
        let controller = makePresentedController(configure: applyOutlinedDot)
        controller.setBadge(.value("99+"), forTabWithIdentifier: "t1", animated: false)
        controller.view.layoutIfNeeded()

        guard let badge = badgeView(for: "t1", in: controller) else { return XCTFail() }
        let size = legacyValueSize("99+")
        XCTAssertEqual(badge.bounds.size, CGSize(width: size.width + 2, height: size.height + 2))
        assertColor(renderedRGBA(of: badge, at: CGPoint(x: 0.5, y: badge.bounds.midY)), rgba(Self.pageBackground, in: badge), "外框")
        assertColor(renderedRGBA(of: badge, at: CGPoint(x: 3, y: badge.bounds.midY)), rgba(Self.designRed, in: badge), "底色")
    }

    func test_anchorsPlaceTheDotOnEachCornerOfTheIcon() {
        let cases: [(TeroTabBadgeAnchor, trailing: Bool, top: Bool)] = [
            (.topTrailing, true, true), (.bottomTrailing, true, false),
            (.topLeading, false, true), (.bottomLeading, false, false),
        ]
        for (anchor, trailing, top) in cases {
            for rightToLeft in [false, true] {
                let controller = makePresentedController { configuration in
                    self.applyOutlinedDot(to: configuration)
                    configuration.badgeAppearance.anchor = anchor
                }
                if rightToLeft { controller.tabBar.semanticContentAttribute = .forceRightToLeft }
                controller.setBadge(.dot(), forTabWithIdentifier: "t1", animated: false)
                controller.reloadAllTabs(animated: false)
                controller.view.layoutIfNeeded()

                guard let badge = badgeView(for: "t1", in: controller),
                      let icon = iconRect(for: "t1", in: controller) else { return XCTFail() }
                let edgeX = (trailing != rightToLeft) ? icon.maxX : icon.minX
                assertDot(dotRect(of: badge, border: 1), centredOn: edgeX, icon: icon, top: top,
                          "\(anchor.rawValue) \(rightToLeft ? "RTL" : "LTR")")
            }
        }
    }

    func test_offsetMovesTheBadgeFromItsAnchorAndMirrorsInRightToLeft() {
        for rightToLeft in [false, true] {
            let controller = makePresentedController { configuration in
                self.applyOutlinedDot(to: configuration)
                configuration.badgeAppearance.offset = CGPoint(x: 2, y: -1)
            }
            if rightToLeft { controller.tabBar.semanticContentAttribute = .forceRightToLeft }
            controller.setBadge(.dot(), forTabWithIdentifier: "t1", animated: false)
            controller.reloadAllTabs(animated: false)
            controller.view.layoutIfNeeded()

            guard let badge = badgeView(for: "t1", in: controller),
                  let icon = iconRect(for: "t1", in: controller) else { return XCTFail() }
            assertDot(
                dotRect(of: badge, border: 1),
                centredOn: rightToLeft ? icon.minX : icon.maxX,
                icon: icon, top: false,
                offset: CGPoint(x: rightToLeft ? -2 : 2, y: -1),
                rightToLeft ? "RTL" : "LTR"
            )
        }
    }

    func test_clampingKeepsTheBorderInsideTheItem() {
        let controller = makePresentedController { configuration in
            self.applyOutlinedDot(to: configuration)
            configuration.badgeAppearance.offset = CGPoint(x: 500, y: 500)
        }
        controller.setBadge(.dot(), forTabWithIdentifier: "t1", animated: false)
        controller.view.layoutIfNeeded()

        guard let control = tabBarControl(for: "t1", in: controller),
              let badge = badgeView(for: "t1", in: controller) else { return XCTFail() }
        XCTAssertEqual(badge.frame.maxX, control.bounds.maxX, accuracy: 0.5)
        XCTAssertEqual(badge.frame.maxY, control.bounds.maxY, accuracy: 0.5)
    }

    /// 採用者的 Bar 從 54pt 收成 46pt：標題淡出、圖示重新置中，圓點跟著圖示的右下角走，大小不變。
    func test_outlinedDotFollowsTheIconWhenTheFloatingBarMinimizes() throws {
        try XCTSkipUnless(isFloatingAvailable)
        let controller = makePresentedController { configuration in
            configuration.style = .floatingGlass
            configuration.floatingGlassAppearance.expandedHeight = 54
            configuration.floatingGlassAppearance.minimizedHeight = 46
            self.applyOutlinedDot(to: configuration)
        }
        controller.setBadge(.dot(), forTabWithIdentifier: "t1", animated: false)
        controller.view.layoutIfNeeded()

        var icons: [CGRect] = []
        for state in [TeroTabBarPresentationState.expanded, .minimized] {
            if state == .minimized {
                XCTAssertTrue(controller.setTabBarPresentationState(.minimized, animated: false))
                controller.view.layoutIfNeeded()
            }
            guard let control = tabBarControl(for: "t1", in: controller),
                  let badge = badgeView(for: "t1", in: controller),
                  let icon = iconRect(for: "t1", in: controller) else { return XCTFail() }
            icons.append(icon)
            XCTAssertEqual(badge.bounds.size, CGSize(width: 8, height: 8), "\(state.rawValue)")
            assertDot(dotRect(of: badge, border: 1), centredOn: icon.maxX, icon: icon, top: false, "state \(state.rawValue)")
            XCTAssertTrue(control.bounds.insetBy(dx: -0.5, dy: -0.5).contains(badge.frame), "state \(state.rawValue)")
        }
        XCTAssertNotEqual(icons[0], icons[1], "最小化時圖示應換位置，否則這個測試沒量到收合")
    }

    func test_applyingConfigurationRestylesABadgeAlreadyOnScreen() {
        let controller = makePresentedController()
        controller.setBadge(.dot(), forTabWithIdentifier: "t1", animated: false)
        controller.view.layoutIfNeeded()
        XCTAssertEqual(badgeView(for: "t1", in: controller)?.bounds.size, CGSize(width: 8, height: 8))

        let configuration = controller.currentConfiguration()
        applyOutlinedDot(to: configuration)
        controller.applyConfiguration(configuration, animated: false)
        controller.view.layoutIfNeeded()

        guard let badge = badgeView(for: "t1", in: controller),
              let icon = iconRect(for: "t1", in: controller) else { return XCTFail() }
        XCTAssertEqual(badge.bounds.size, CGSize(width: 8, height: 8), "6 + 1 + 1")
        assertDot(dotRect(of: badge, border: 1), centredOn: icon.maxX, icon: icon, top: false, "套用後")
        assertColor(renderedRGBA(of: badge, at: CGPoint(x: 0.5, y: 4)), rgba(Self.pageBackground, in: badge), "外框")
    }

    // MARK: Objective-C

    func test_objectiveCBadgeProxiesForwardToBadgeAppearance() {
        let configuration = TeroTabBarConfiguration.defaultConfiguration()
        let font = UIFont.systemFont(ofSize: 9)

        configuration.badgeBackgroundColor = Self.designRed
        configuration.badgeTextColor = .black
        configuration.badgeFont = font
        configuration.badgeMinimumSize = CGSize(width: 16, height: 16)
        configuration.badgeDotSize = CGSize(width: 6, height: 6)
        configuration.badgeContentInsets = UIEdgeInsets(top: 1, left: 4, bottom: 1, right: 4)
        configuration.badgeOffset = CGPoint(x: 1, y: 2)
        configuration.badgeAnchor = .bottomTrailing
        configuration.badgeBorderWidth = 1
        configuration.badgeBorderColor = Self.pageBackground

        let appearance = configuration.badgeAppearance
        XCTAssertEqual(appearance.backgroundColor, Self.designRed)
        XCTAssertEqual(appearance.textColor, .black)
        XCTAssertEqual(appearance.font, font)
        XCTAssertEqual(appearance.minimumSize, CGSize(width: 16, height: 16))
        XCTAssertEqual(appearance.dotSize, CGSize(width: 6, height: 6))
        XCTAssertEqual(appearance.contentInsets, UIEdgeInsets(top: 1, left: 4, bottom: 1, right: 4))
        XCTAssertEqual(appearance.offset, CGPoint(x: 1, y: 2))
        XCTAssertEqual(appearance.anchor, .bottomTrailing)
        XCTAssertEqual(appearance.borderWidth, 1)
        XCTAssertEqual(appearance.borderColor, Self.pageBackground)

        XCTAssertEqual(configuration.badgeAnchor, .bottomTrailing)
        XCTAssertEqual(configuration.badgeBorderWidth, 1)
        XCTAssertEqual(configuration.badgeDotSize, CGSize(width: 6, height: 6))

        guard let copy = configuration.copy() as? TeroTabBarConfiguration else { return XCTFail() }
        configuration.badgeBorderWidth = 3
        configuration.badgeAnchor = .topLeading
        XCTAssertEqual(copy.badgeBorderWidth, 1, "深拷貝之後改原物件不影響拷貝")
        XCTAssertEqual(copy.badgeAnchor, .bottomTrailing)
    }
}
