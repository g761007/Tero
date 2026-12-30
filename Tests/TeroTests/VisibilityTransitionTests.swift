import XCTest
@testable import Tero

private final class PresentationProgressProvider: NSObject, TeroTabInteractiveContentProvider {
    let view = UIView()
    var samples: [(CGFloat, Bool)] = []
    var onProgress: (() -> Void)?
    func makeContentView() -> UIView { view }
    func updateContentView(_ contentView: UIView, presentationProgress: CGFloat, animated: Bool) {
        samples.append((presentationProgress, animated))
        onProgress?()
    }
}

final class VisibilityTransitionTests: TeroTabBarControllerTestCase {
    private func setup(provider: PresentationProgressProvider? = nil) -> TeroTabBarController {
        let config = TeroTabBarConfiguration()
        config.style = .floatingGlass
        config.motion.minimizeDuration = 0.25
        config.motion.restoreDuration = 0.15
        let controller = makeController(configuration: config)
        let tabs = (0..<4).map { makeTab("t\($0)") }
        tabs[0].item.contentProvider = provider
        controller.setTabs(tabs, selectedIdentifier: "t0", animated: false)
        present(controller)
        return controller
    }
    private func advance(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    /// 讓 `CADisplayLink.timestamp` 回傳測試指定的時間，直到這個測試結束。
    ///
    /// 可見度動畫以它推算走到哪裡。照真實時間等 0.1 秒的話，主執行緒一卡，
    /// 量到的就是起點或終點，分不出是機器慢還是動畫沒有中間過程。
    private func overrideDisplayLinkTime(_ time: @escaping () -> CFTimeInterval) throws {
        let method = try XCTUnwrap(class_getInstanceMethod(CADisplayLink.self, #selector(getter: CADisplayLink.timestamp)))
        let block: @convention(block) (CADisplayLink) -> CFTimeInterval = { _ in time() }
        let original = method_setImplementation(method, imp_implementationWithBlock(block))
        addTeardownBlock { method_setImplementation(method, original) }
    }

    func test_intermediateGeometryAndProviderProgressThenReverseWithoutJump() throws {
        guard #available(iOS 26, *) else { throw XCTSkip() }
        let provider = PresentationProgressProvider()
        let controller = setup(provider: provider)
        // 時間由測試撥動，所以長度可以任意。取 1000 秒，真實時間卡上幾秒也不到 1%。
        let duration: TimeInterval = 1000
        let configuration = controller.currentConfiguration()
        configuration.motion.minimizeDuration = duration
        configuration.motion.restoreDuration = duration
        controller.applyConfiguration(configuration, animated: false)
        controller.view.layoutIfNeeded()
        let height = controller.tabBar.bounds.height
        let travel = height - configuration.floatingGlassAppearance.minimizedHeight

        var segmentStart = CACurrentMediaTime()
        var now = segmentStart
        try overrideDisplayLinkTime { now }

        /// 撥到這一段的 `fraction`，等那個時刻的回報，並確認高度與回報的進度一致。
        func progress(at fraction: Double, line: UInt = #line) throws -> CGFloat {
            now = segmentStart + duration * fraction
            provider.samples = []
            waitUntil("撥動之後的回報", timeout: 30, line: line) { !provider.samples.isEmpty }
            let progress = try XCTUnwrap(provider.samples.last?.0, line: line)
            XCTAssertEqual(controller.tabBar.bounds.height, height - travel * progress, accuracy: 0.5,
                           "高度跟著同一個進度走", line: line)
            return progress
        }
        func eased(_ t: Double) -> CGFloat { CGFloat(t * t * (3 - 2 * t)) }

        controller.setTabBarPresentationState(.minimized, animated: true)
        for fraction in [0.1, 0.2, 0.3, 0.4] {
            XCTAssertEqual(try progress(at: fraction), eased(fraction), accuracy: 0.02, "有中間過程，不直接到終點")
        }

        let intermediate = controller.tabBar.bounds.height
        let reversedFrom = try progress(at: 0.4)
        XCTAssertLessThan(intermediate, height)
        XCTAssertGreaterThan(intermediate, configuration.floatingGlassAppearance.minimizedHeight)

        // 反轉的當下與接手的第一格，時間都還沒前進，位置就不該動。
        segmentStart = CACurrentMediaTime()
        provider.samples = []
        controller.setTabBarPresentationState(.expanded, animated: true)
        XCTAssertEqual(controller.tabBar.bounds.height, intermediate, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(provider.samples.last?.0), reversedFrom, accuracy: 0.001)
        XCTAssertEqual(try progress(at: 0), reversedFrom, accuracy: 0.001)
        XCTAssertEqual(controller.tabBar.bounds.height, intermediate, accuracy: 0.01)

        for fraction in [0.1, 0.2, 0.3, 0.4] {
            XCTAssertEqual(try progress(at: fraction), reversedFrom * (1 - eased(fraction)), accuracy: 0.02,
                           "從反轉的位置一路走回去")
        }
        XCTAssertEqual(try progress(at: 1.1), 0)
        XCTAssertEqual(controller.tabBar.bounds.height, height, accuracy: 0.1)
    }

    func test_minimizeAndSelectionResizeFinishOnSameItem() throws {
        guard #available(iOS 26, *) else { throw XCTSkip() }
        let controller = setup()
        controller.selectTab(withIdentifier: "t2", animated: true)
        controller.setTabBarPresentationState(.minimized, animated: true)
        advance(0.08)
        window.frame.size.width = 320
        controller.view.frame = window.bounds
        controller.view.layoutIfNeeded()
        advance(0.7)
        let item = try XCTUnwrap(tabBarControl(for: "t2", in: controller))
        let selection = try XCTUnwrap(item.superview?.subviews.compactMap { $0 as? TeroTabSelectionIndicatorView }.first)
        XCTAssertEqual(selection.frame.midX, item.frame.midX, accuracy: 1)
        XCTAssertEqual(controller.tabBar.bounds.height, controller.currentConfiguration().floatingGlassAppearance.minimizedHeight, accuracy: 1)
        XCTAssertEqual(controller.tabBar.transform, .identity)
    }

    func test_compactHitTargetExtendsVerticallyAndHiddenNeverHits() throws {
        guard #available(iOS 26, *) else { throw XCTSkip() }
        let controller = setup()
        controller.setTabBarPresentationState(.minimized, animated: false)
        let item = try XCTUnwrap(tabBarControl(for: "t0", in: controller))
        let rect = item.convert(item.bounds, to: controller.tabBar)
        let point = CGPoint(x: rect.midX, y: rect.midY - 21)
        XCTAssertIdentical(controller.tabBar.hitTest(point, with: nil), item)
        XCTAssertTrue(item.point(inside: controller.tabBar.convert(point, to: item), with: nil))
        controller.setTabBarPresentationState(.hidden, animated: false)
        XCTAssertNil(controller.tabBar.hitTest(point, with: nil))
    }

    func test_reduceMotionSettlesVisibilityAndStopsProviderAnimation() throws {
        guard #available(iOS 26, *) else { throw XCTSkip() }
        let provider = PresentationProgressProvider()
        let controller = setup(provider: provider)
        controller.setTabBarPresentationState(.minimized, animated: true)
        advance(0.06)
        overrideAccessibility(reduceMotion: true)
        NotificationCenter.default.post(name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        XCTAssertEqual(controller.tabBar.minimizationProgress, 1)
        XCTAssertEqual(provider.samples.last?.1, false)
    }

    func test_providerCanReplaceTabsDuringProgressWithoutOldWrites() throws {
        guard #available(iOS 26, *) else { throw XCTSkip() }
        let provider = PresentationProgressProvider()
        let controller = setup(provider: provider)
        provider.onProgress = { [weak controller, weak provider] in
            guard let controller else { return }
            provider?.onProgress = nil
            controller.setTabs([self.makeTab("replacement")], selectedIdentifier: nil, animated: false)
        }
        controller.setTabBarPresentationState(.minimized, animated: true)
        advance(0.4)
        XCTAssertEqual(controller.selectedTab?.identifier, "replacement")
        XCTAssertEqual(controller.tabBarPresentationState, .expanded)
    }

    func test_hiddenAndRestoreHaveContinuousIndependentVisibility() {
        let controller = setup()
        let y = controller.tabBar.frame.minY
        controller.setTabBarPresentationState(.hidden, animated: true)
        XCTAssertEqual(controller.tabBar.frame.minY, y, accuracy: 1)
        advance(0.06)
        XCTAssertGreaterThan(controller.tabBar.frame.minY, y)
        controller.setTabBarPresentationState(.expanded, animated: true)
        advance(0.3)
        XCTAssertEqual(controller.tabBar.frame.minY, y, accuracy: 1)
    }

    func test_reduceMotionDuringHideImmediatelySettlesVisibility() {
        let controller = setup()
        controller.setTabBarPresentationState(.hidden, animated: true)
        advance(0.04)
        overrideAccessibility(reduceMotion: true)
        NotificationCenter.default.post(name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        XCTAssertGreaterThanOrEqual(controller.tabBar.frame.minY, controller.view.bounds.maxY)
    }

    func test_addingTallActionUpdatesGeometryAndReservedInset() throws {
        guard #available(iOS 26, *) else { throw XCTSkip() }
        let controller = setup()
        let config = controller.currentConfiguration()
        config.floatingGlassAppearance.actionSize = CGSize(width: 56, height: 80)
        controller.applyConfiguration(config, animated: false)
        controller.setActionItem(TeroTabActionItem(identifier: "compose", image: nil), animated: false)
        controller.view.layoutIfNeeded()
        XCTAssertEqual(controller.tabBar.bounds.height, 80, accuracy: 1)
        // Bar 落在 home indicator 帶子裡的那一段已經在視窗的 safe area 裡，要扣掉。
        let reserved = 80 + config.floatingGlassAppearance.bottomInset
        XCTAssertEqual(controller.children[0].additionalSafeAreaInsets.bottom,
                       max(0, reserved - controller.view.safeAreaInsets.bottom), accuracy: 1)
    }

    func test_sameHiddenRequestStillRemovesScrollReservedInset() {
        let controller = setup()
        controller.applyScrollDrivenPresentationState(.hidden, animated: false)
        XCTAssertGreaterThan(controller.children[0].additionalSafeAreaInsets.bottom, 0)
        controller.setTabBarPresentationState(.hidden, animated: false)
        XCTAssertEqual(controller.children[0].additionalSafeAreaInsets.bottom, 0)
    }
}
