import XCTest
@testable import Tero

/// 大字級的排版：一般字級一律照設定的數字，無障礙字級時圖示、標題與 Bar 的高度一起長。
final class LargeTextLayoutTests: TeroTabBarControllerTestCase {

    private static let regularSizes: [UIContentSizeCategory] = [
        .extraSmall, .small, .medium, .large, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge
    ]
    private static let accessibilitySizes: [UIContentSizeCategory] = [
        .accessibilityMedium, .accessibilityLarge, .accessibilityExtraLarge,
        .accessibilityExtraExtraLarge, .accessibilityExtraExtraExtraLarge
    ]
    private let largest = UIContentSizeCategory.accessibilityExtraExtraExtraLarge
    private let styles: [TeroTabBarStyle] = [.classic, .floatingGlass]

    private var host: UIViewController!

    override func tearDown() {
        host = nil
        super.tearDown()
    }

    // MARK: Helpers

    private func makeTabs(_ titles: [String?], hasImage: Bool = true) -> [TeroTab] {
        titles.enumerated().map { index, title in
            let tab = makeTab("t\(index)")
            tab.item.title = title
            tab.item.image = hasImage ? UIImage(systemName: "house") : nil
            return tab
        }
    }

    private func makeAction() -> TeroTabActionItem {
        let action = TeroTabActionItem(identifier: "action", image: UIImage(systemName: "plus"))
        action.accessibilityIdentifier = "tab.action"
        return action
    }

    private func show(
        style: TeroTabBarStyle,
        size: UIContentSizeCategory,
        tabs: [TeroTab]? = nil,
        action: Bool = false,
        width: CGFloat = 390,
        configure: (TeroTabBarConfiguration) -> Void = { _ in }
    ) -> TeroTabBarController {
        let configuration = TeroTabBarConfiguration.defaultConfiguration()
        configuration.style = style
        configure(configuration)
        let controller = makeController(configuration: configuration)
        controller.setTabs(tabs ?? makeTabs(["首頁", "Search", "通知", "Settings"]), selectedIdentifier: "t0", animated: false)
        if action { controller.setActionItem(makeAction(), animated: false) }

        window.frame.size = CGSize(width: width, height: 844)
        host = UIViewController()
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.addChild(controller)
        controller.view.frame = host.view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.addSubview(controller.view)
        controller.didMove(toParent: host)
        setTextSize(size, for: controller)
        return controller
    }

    /// 與使用者在設定裡改字級相同：trait 變了，沒有人呼叫 Tero。
    private func setTextSize(_ size: UIContentSizeCategory, for controller: TeroTabBarController) {
        host.setOverrideTraitCollection(
            UITraitCollection(traitsFrom: [
                UITraitCollection(horizontalSizeClass: .compact),
                UITraitCollection(preferredContentSizeCategory: size)
            ]),
            forChild: controller
        )
        settle(controller)
    }

    private func settle(_ controller: TeroTabBarController) {
        // 高度由 trait 變化觸發，再走一輪 layout 才落定。
        for _ in 0..<2 {
            RunLoop.current.run(until: Date())
            controller.view.layoutIfNeeded()
        }
    }

    private struct Parts {
        let control: UIControl
        let icon: UIImageView?
        let title: UILabel?
    }

    private func parts(
        _ identifier: String, in controller: TeroTabBarController,
        file: StaticString = #filePath, line: UInt = #line
    ) throws -> Parts {
        let control = try XCTUnwrap(tabBarControl(for: identifier, in: controller), file: file, line: line)
        return Parts(
            control: control,
            icon: control.subviews.compactMap { $0 as? UIImageView }.first { !$0.isHidden },
            title: control.subviews.compactMap { $0 as? UILabel }.first { !$0.isHidden }
        )
    }

    /// Bar 扣掉 home indicator 之後的內容高度。
    private func contentHeight(_ controller: TeroTabBarController) -> CGFloat {
        controller.tabBarStyle == .classic
            ? controller.tabBar.frame.height - controller.view.safeAreaInsets.bottom
            : controller.tabBar.frame.height
    }

    /// 內容頁讓出的底部，從 controller 的底邊量起。
    private func reservedBottom(_ controller: TeroTabBarController) -> CGFloat {
        controller.selectedViewController!.view.safeAreaInsets.bottom
    }

    private func barTop(_ controller: TeroTabBarController) -> CGFloat {
        controller.view.bounds.height - controller.tabBar.frame.minY
    }

    /// 標題縮到下限時的寬度。大於 label 就會被截斷。
    private func narrowestWidth(of label: UILabel) -> CGFloat {
        let font = label.font.withSize(label.font.pointSize * label.minimumScaleFactor)
        return ((label.text ?? "") as NSString).size(withAttributes: [.font: font]).width
    }

    // MARK: 一般字級

    func test_regularTextSizesKeepTheConfiguredHeightIconAndFont() throws {
        for style in styles {
            for size in Self.regularSizes {
                let controller = show(style: style, size: size)
                let appearance = controller.currentConfiguration()
                let expected = controller.tabBarStyle == .classic
                    ? appearance.classicAppearance.barHeight : appearance.floatingGlassAppearance.expandedHeight
                let tab = try parts("t1", in: controller)
                let label = try XCTUnwrap(tab.title)
                let font = UIFontMetrics(forTextStyle: .caption2).scaledFont(
                    for: appearance.itemAppearance.titleFont,
                    compatibleWith: UITraitCollection(preferredContentSizeCategory: size)
                )

                XCTAssertEqual(contentHeight(controller), expected, "\(size.rawValue)")
                XCTAssertEqual(tab.icon?.bounds.size, appearance.itemAppearance.contentSize, "\(size.rawValue)")
                XCTAssertEqual(label.font, font, "\(size.rawValue)")
                XCTAssertEqual(label.frame.width, tab.control.bounds.width, "\(size.rawValue)")
                XCTAssertEqual(label.minimumScaleFactor, 0.7, accuracy: 0.001, "\(size.rawValue)")
            }
        }
    }

    // MARK: 無障礙字級

    func test_accessibilitySizesKeepIconAndTitleInsideTheBarWithoutOverlap() throws {
        for style in styles {
            for action in [false, true] {
                for width in [320, 375, 390] as [CGFloat] {
                    for size in Self.accessibilitySizes {
                        let context = "\(style.rawValue) action=\(action) \(width) \(size.rawValue)"
                        let controller = show(style: style, size: size, action: action, width: width)
                        for index in 0..<4 {
                            let tab = try parts("t\(index)", in: controller)
                            let icon = try XCTUnwrap(tab.icon)
                            let label = try XCTUnwrap(tab.title)

                            XCTAssertGreaterThanOrEqual(icon.center.y - icon.bounds.height / 2, 5, context)
                            XCTAssertLessThanOrEqual(icon.center.y + icon.bounds.height / 2, label.frame.minY, context)
                            XCTAssertLessThanOrEqual(label.frame.maxY, tab.control.bounds.height - 5, context)
                            XCTAssertGreaterThanOrEqual(label.frame.height, label.font.lineHeight, context)
                            XCTAssertLessThanOrEqual(icon.bounds.width, tab.control.bounds.width, context)
                            XCTAssertLessThanOrEqual(narrowestWidth(of: label), label.bounds.width, context)
                        }
                        if action {
                            let button = try parts("action", in: controller)
                            let icon = try XCTUnwrap(button.icon)
                            let side = min(button.control.bounds.width, button.control.bounds.height)
                            XCTAssertLessThan(icon.bounds.height, side, context)
                        }
                    }
                }
            }
        }
    }

    func test_iconTitleAndBarGrowWithTheTextSize() throws {
        for style in styles {
            var previous = (icon: CGFloat(0), title: CGFloat(0), bar: CGFloat(0))
            for size in [.extraExtraExtraLarge] + Self.accessibilitySizes {
                let controller = show(style: style, size: size)
                let tab = try parts("t0", in: controller)
                let current = (
                    icon: try XCTUnwrap(tab.icon).bounds.height,
                    title: try XCTUnwrap(tab.title).font.pointSize,
                    bar: contentHeight(controller)
                )
                XCTAssertGreaterThan(current.icon, previous.icon, size.rawValue)
                XCTAssertGreaterThanOrEqual(current.title, previous.title, size.rawValue)
                XCTAssertGreaterThan(current.bar, previous.bar, size.rawValue)
                previous = current
            }
            XCTAssertEqual(previous.title, 20, accuracy: 0.01, "10pt 的標題最多放大到兩倍")
        }
    }

    /// 預設字級下放得進格位的標題，放大之後不能反而被截斷。
    func test_titleThatFitsAtTheDefaultSizeIsNotTruncatedAtTheLargest() throws {
        for style in styles {
            let titles = ["Notifications", "Leaderboard", "Preferences", "Collections"]
            let regular = show(style: style, size: .large, tabs: makeTabs(titles), action: true, width: 375)
            let fits = try (0..<4).map { index -> Bool in
                let label = try XCTUnwrap(parts("t\(index)", in: regular).title)
                return narrowestWidth(of: label) <= label.bounds.width
            }
            XCTAssertTrue(fits.contains(true), "前提：至少有一個標題在預設字級放得下")

            let large = show(style: style, size: largest, tabs: makeTabs(titles), action: true, width: 375)
            for index in 0..<4 where fits[index] {
                let label = try XCTUnwrap(parts("t\(index)", in: large).title)
                XCTAssertLessThanOrEqual(narrowestWidth(of: label), label.bounds.width + 0.5, titles[index])
            }
        }
    }

    /// 長標題再怎麼縮，也不能比預設字級的下限還小；切換選取時寬度也不能跳。
    func test_titlesNeverShrinkBelowTheDefaultSizeLimit() throws {
        let titles = ["Notifications", "我的最愛清單", "Leaderboard", "設定"]
        for style in styles {
            for width in [320, 390] as [CGFloat] {
                for size in Self.accessibilitySizes {
                    let context = "\(style.rawValue) \(width) \(size.rawValue)"
                    let controller = show(
                        style: style, size: size, tabs: makeTabs(titles), action: true, width: width
                    ) { $0.itemAppearance.selectedTitleFont = .systemFont(ofSize: 11, weight: .semibold) }
                    let labels = try (0..<4).map { try XCTUnwrap(parts("t\($0)", in: controller).title) }
                    let widths = labels.map(\.frame.width)
                    for (index, label) in labels.enumerated() {
                        let configured: CGFloat = index == 0 ? 11 : 10
                        XCTAssertEqual(
                            label.font.pointSize * label.minimumScaleFactor, configured * 0.7, accuracy: 0.01, context
                        )
                    }
                    // 短標題維持留白，不會和隔壁的標題相連。
                    let slot = try parts("t3", in: controller).control.bounds.width
                    XCTAssertEqual(widths[3], slot - 12, accuracy: 0.01, context)

                    controller.selectTab(withIdentifier: "t2", animated: false)
                    settle(controller)
                    XCTAssertEqual(labels.map(\.frame.width), widths, context)
                    XCTAssertEqual(labels[2].font.pointSize * labels[2].minimumScaleFactor, 7.7, accuracy: 0.01, context)
                    XCTAssertEqual(labels[0].font.pointSize * labels[0].minimumScaleFactor, 7, accuracy: 0.01, context)
                }
            }
        }
    }

    func test_iconOnlyTabsDoNotReserveRoomForATitle() throws {
        for style in styles {
            let titled = contentHeight(show(style: style, size: largest))
            let controller = show(style: style, size: largest, tabs: makeTabs([nil, nil, nil]))
            let tab = try parts("t0", in: controller)

            XCTAssertLessThan(contentHeight(controller), titled)
            XCTAssertNil(tab.title)
            XCTAssertEqual(tab.icon?.bounds.size, CGSize(width: 42, height: 42))
            XCTAssertEqual(try XCTUnwrap(tab.icon).center.y, tab.control.bounds.midY, accuracy: 1)
        }
    }

    /// 分頁都沒有標題，只有「更多」有：高度要照「更多」算。
    func test_titledMoreFitsWhenTheTabsHaveOnlyIcons() throws {
        for style in styles {
            let controller = show(style: style, size: largest, tabs: makeTabs([nil, nil, nil, nil])) {
                $0.compact.maximumVisibleItems = 3
                $0.moreItem.title = "更多"
                $0.moreItem.image = UIImage(systemName: "ellipsis")
            }
            let more = try parts("more", in: controller)
            let icon = try XCTUnwrap(more.icon)
            let label = try XCTUnwrap(more.title)

            XCTAssertNil(try parts("t0", in: controller).title, "前提：分頁沒有標題")
            XCTAssertGreaterThanOrEqual(icon.center.y - icon.bounds.height / 2, 5)
            XCTAssertLessThanOrEqual(icon.center.y + icon.bounds.height / 2, label.frame.minY)
            XCTAssertLessThanOrEqual(label.frame.maxY, more.control.bounds.height - 5)
            XCTAssertGreaterThanOrEqual(label.frame.height, label.font.lineHeight)
            XCTAssertLessThanOrEqual(narrowestWidth(of: label), label.bounds.width)
        }
    }

    // MARK: App 自己的設定

    func test_configuredHeightIsAFloorNotACeiling() {
        for style in styles {
            func height(_ configured: CGFloat) -> CGFloat {
                contentHeight(show(style: style, size: largest) {
                    $0.classicAppearance.barHeight = configured
                    $0.floatingGlassAppearance.expandedHeight = configured
                })
            }
            let needed = height(49)
            XCTAssertGreaterThan(needed, 49)
            XCTAssertEqual(height(120), 120, "放得下就照 App 的高度，不再往上加")
            XCTAssertEqual(height(60), needed, "放不下時只長到剛好放得下")
        }
    }

    func test_configuredIconSizeFontAndInsetsAreTheBaseline() throws {
        for style in styles {
            let insets = UIEdgeInsets(top: 5, left: 0, bottom: 3, right: 0)
            func make(_ insets: UIEdgeInsets) -> TeroTabBarController {
                show(style: style, size: largest) {
                    $0.itemAppearance.contentSize = CGSize(width: 24, height: 20)
                    $0.itemAppearance.titleFont = .systemFont(ofSize: 12)
                    $0.itemAppearance.selectedTitleFont = .systemFont(ofSize: 12, weight: .bold)
                    $0.classicAppearance.contentInsets = insets
                    $0.floatingGlassAppearance.contentInsets = insets
                }
            }
            let plain = contentHeight(make(.zero))
            let controller = make(insets)
            let tab = try parts("t1", in: controller)

            XCTAssertEqual(tab.icon?.bounds.size, CGSize(width: 36, height: 30))
            XCTAssertEqual(try XCTUnwrap(tab.title).font.pointSize, 24, accuracy: 0.01)
            XCTAssertEqual(contentHeight(controller), plain + 8, "內距照 App 的設定，另外加上去")
        }
    }

    func test_wideIconStaysInsideItsSlot() throws {
        var limited = 0, kept = 0
        for style in styles {
            for width in [320, 390] as [CGFloat] {
                let context = "\(style.rawValue) \(width)"
                let configured = CGSize(width: 48, height: 24)
                let controller = show(style: style, size: largest, action: true, width: width) {
                    $0.itemAppearance.contentSize = configured
                }
                let tab = try parts("t0", in: controller)
                let icon = try XCTUnwrap(tab.icon).bounds.size
                let room = tab.control.bounds.width - 12
                if room > configured.width {
                    limited += 1
                    XCTAssertGreaterThan(icon.width, configured.width, context)
                    XCTAssertLessThanOrEqual(icon.width, room, context)
                    XCTAssertEqual(icon.width / icon.height, 2, accuracy: 0.1, context)
                } else {
                    kept += 1
                    XCTAssertEqual(icon, configured, "\(context)：App 指定的大小不能縮小")
                }
            }
        }
        XCTAssertGreaterThan(limited, 0, "前提：至少有一格放得下比原本大的圖示")
        XCTAssertGreaterThan(kept, 0, "前提：至少有一格比 App 指定的圖示窄")
    }

    func test_glassActionIconKeepsItsOwnLimit() throws {
        let controller = show(style: .floatingGlass, size: largest, action: true)
        try XCTSkipUnless(controller.tabBarStyle == .floatingGlass, "FloatingGlass 需要 iOS 26")
        let action = try parts("action", in: controller)
        let side = min(action.control.bounds.width, action.control.bounds.height)
        XCTAssertEqual(try XCTUnwrap(action.icon).bounds.width, min(42, side * 0.7), accuracy: 0.5)
    }

    func test_selectionOutlineCoversTheEnlargedContent() throws {
        for style in styles {
            for selectionSize in [CGSize.zero, CGSize(width: 64, height: 44)] {
                let tabs = makeTabs(["首頁", "通知", "設定"])
                tabs[0].item.selectionSize = selectionSize
                let controller = show(style: style, size: .large, tabs: tabs) {
                    $0.itemAppearance.selectionIndicatorStyle = .always
                }
                // Classic 的外框要等選取變過一次才會定位。
                controller.selectTab(withIdentifier: "t1", animated: false)
                controller.selectTab(withIdentifier: "t0", animated: false)
                settle(controller)
                let tab = try parts("t0", in: controller)
                let outline = try XCTUnwrap(
                    tab.control.superview?.subviews.compactMap { $0 as? TeroTabSelectionIndicatorView }.first
                )
                let initial = outline.frame
                XCTAssertGreaterThan(initial.height, 0)

                setTextSize(largest, for: controller)
                let icon = try XCTUnwrap(tab.icon).frame
                let title = try XCTUnwrap(tab.title).frame
                XCTAssertLessThanOrEqual(outline.frame.minY, icon.minY)
                XCTAssertGreaterThanOrEqual(outline.frame.maxY, title.maxY - 1)
                XCTAssertLessThanOrEqual(outline.frame.height, tab.control.bounds.height)
                XCTAssertLessThanOrEqual(outline.layer.cornerRadius, min(outline.frame.width, outline.frame.height) / 2)

                setTextSize(.large, for: controller)
                XCTAssertEqual(outline.frame, initial, "切回來要回到原本的外框")
            }
        }
    }

    // MARK: 執行中改變

    func test_changingTheTextSizeUpdatesTheHeightAndTheContentInset() {
        for style in styles {
            let controller = show(style: style, size: .large)
            let initial = (height: contentHeight(controller), reserved: reservedBottom(controller))

            setTextSize(largest, for: controller)
            XCTAssertGreaterThan(contentHeight(controller), initial.height)
            XCTAssertEqual(reservedBottom(controller), barTop(controller), accuracy: 0.5, "內容的底邊貼齊 Bar 的頂邊")

            setTextSize(.large, for: controller)
            XCTAssertEqual(contentHeight(controller), initial.height)
            XCTAssertEqual(reservedBottom(controller), initial.reserved)
        }
    }

    func test_pagesInANavigationContainerFollowTheHeight() throws {
        let page = UIViewController()
        let tabs = makeTabs(["首頁", "通知"])
        let first = TeroTab(
            identifier: "t0", viewController: TeroNavigationContainer(rootViewController: page), item: tabs[0].item
        )
        let controller = show(style: .floatingGlass, size: .large, tabs: [first, tabs[1]])

        setTextSize(largest, for: controller)

        XCTAssertEqual(page.view.safeAreaInsets.bottom, barTop(controller), accuracy: 0.5)
    }

    func test_rotatingKeepsTheContentClearOfTheBar() throws {
        for style in styles {
            let controller = show(style: style, size: largest)
            let portrait = contentHeight(controller)

            window.frame.size = CGSize(width: 844, height: 390)
            settle(controller)

            XCTAssertEqual(contentHeight(controller), portrait)
            XCTAssertEqual(reservedBottom(controller), barTop(controller), accuracy: 0.5)
            let tab = try parts("t0", in: controller)
            XCTAssertLessThanOrEqual(try XCTUnwrap(tab.title).frame.maxY, tab.control.bounds.height)
        }
    }

    func test_hiddenBarComesBackAtTheNewHeight() {
        for style in styles {
            let controller = show(style: style, size: .large)
            controller.setTabBarPresentationState(.hidden, animated: false)
            setTextSize(largest, for: controller)
            XCTAssertGreaterThanOrEqual(controller.tabBar.frame.minY, controller.view.bounds.height, "隱藏時整條在畫面外")

            controller.setTabBarPresentationState(.expanded, animated: false)
            settle(controller)

            XCTAssertGreaterThan(contentHeight(controller), 56)
            XCTAssertEqual(reservedBottom(controller), barTop(controller), accuracy: 0.5)
        }
    }

    func test_minimizedBarExpandsWhenTheTextSizeBecomesAnAccessibilitySize() throws {
        let controller = show(style: .floatingGlass, size: .large)
        try XCTSkipUnless(controller.tabBarStyle == .floatingGlass, "FloatingGlass 需要 iOS 26")
        XCTAssertTrue(controller.setTabBarPresentationState(.minimized, animated: false))

        setTextSize(largest, for: controller)

        XCTAssertEqual(controller.tabBarPresentationState, .expanded)
        XCTAssertGreaterThan(contentHeight(controller), 56)
        XCTAssertGreaterThanOrEqual(reservedBottom(controller), barTop(controller) - 0.5)
    }

    func test_titlesAddedAtRuntimeGrowTheBar() {
        for style in styles {
            let controller = show(style: style, size: largest, tabs: makeTabs([nil, nil]))
            let iconOnly = contentHeight(controller)

            controller.tabs[1].item.title = "通知"
            controller.reloadTab(withIdentifier: "t1", animated: false)
            settle(controller)

            XCTAssertGreaterThan(contentHeight(controller), iconOnly)
            XCTAssertEqual(reservedBottom(controller), barTop(controller), accuracy: 0.5)
        }
    }
}
