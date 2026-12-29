import XCTest
@testable import Tero

/// `accessibilityHint` 與 `accessibilityLabel` 走同一條路：設在來源物件上，傳到旁白真正讀的控制項。
final class AccessibilityHintTests: TeroTabBarControllerTestCase {

    private let styles: [TeroTabBarStyle] = [.classic, .floatingGlass]

    private func makePresentedController(
        style: TeroTabBarStyle,
        maximumVisibleItems: Int = 5,
        moreHint: String? = nil
    ) -> TeroTabBarController {
        let configuration = TeroTabBarConfiguration.defaultConfiguration()
        configuration.style = style
        configuration.compact.maximumVisibleItems = maximumVisibleItems
        configuration.moreItem.accessibilityHint = moreHint
        let controller = makeController(configuration: configuration)
        let hinted = makeTab("hinted")
        hinted.item.accessibilityHint = "顯示最新的訊息"
        controller.setTabs([hinted, makeTab("plain"), makeTab("t2"), makeTab("t3")],
                           selectedIdentifier: "hinted", animated: false)
        present(controller)
        return controller
    }

    private func makeAction(hint: String?) -> TeroTabActionItem {
        let action = TeroTabActionItem(identifier: "action", image: UIImage(systemName: "plus"))
        action.accessibilityIdentifier = "tab.action"
        action.accessibilityHint = hint
        return action
    }

    func test_tabHintReachesTheControl() {
        for style in styles {
            let controller = makePresentedController(style: style)

            XCTAssertEqual(tabBarControl(for: "hinted", in: controller)?.accessibilityHint, "顯示最新的訊息")
        }
    }

    func test_actionHintReachesTheControl() {
        for style in styles {
            let controller = makePresentedController(style: style)
            controller.setActionItem(makeAction(hint: "開啟撰寫畫面"), animated: false)

            XCTAssertEqual(tabBarControl(for: "action", in: controller)?.accessibilityHint, "開啟撰寫畫面")
        }
    }

    func test_moreHintSurvivesTheConfigurationSnapshotAndReachesTheControl() {
        let controller = makePresentedController(style: .classic, maximumVisibleItems: 3, moreHint: "其餘分頁")

        XCTAssertEqual(controller.currentConfiguration().moreItem.accessibilityHint, "其餘分頁")
        XCTAssertEqual(tabBarControl(for: "more", in: controller)?.accessibilityHint, "其餘分頁")
    }

    /// 設定存的是複本，所以改原本的物件再 reload 不會生效，要重新套用設定。
    func test_changingTheMoreHintAtRuntimeNeedsApplyConfiguration() {
        for style in styles {
            let controller = makePresentedController(style: style, maximumVisibleItems: 3, moreHint: "其餘分頁")
            let configuration = controller.currentConfiguration()
            configuration.moreItem.accessibilityHint = "顯示其他分頁"
            controller.reloadAllTabs(animated: false)
            XCTAssertEqual(tabBarControl(for: "more", in: controller)?.accessibilityHint, "其餘分頁")

            controller.applyConfiguration(configuration, animated: false)
            XCTAssertEqual(tabBarControl(for: "more", in: controller)?.accessibilityHint, "顯示其他分頁")
        }
    }

    func test_noHintMeansNil() throws {
        for style in styles {
            let controller = makePresentedController(style: style, maximumVisibleItems: 3)
            controller.setActionItem(makeAction(hint: nil), animated: false)

            for identifier in ["plain", "action", "more"] {
                let control = try XCTUnwrap(tabBarControl(for: identifier, in: controller), identifier)
                XCTAssertNil(control.accessibilityHint, "\(identifier)：沒有設定就不給預設文字")
            }
        }
    }

    func test_changingAndClearingTheHintAtRuntime() {
        let controller = makePresentedController(style: .classic)
        let item = controller.tabs[0].item

        item.accessibilityHint = "新的提示"
        controller.reloadTab(withIdentifier: "hinted", animated: false)
        XCTAssertEqual(tabBarControl(for: "hinted", in: controller)?.accessibilityHint, "新的提示")

        item.accessibilityHint = nil
        controller.reloadTab(withIdentifier: "hinted", animated: false)
        XCTAssertNil(tabBarControl(for: "hinted", in: controller)?.accessibilityHint)

        let action = makeAction(hint: "開啟撰寫畫面")
        controller.setActionItem(action, animated: false)
        XCTAssertEqual(tabBarControl(for: "action", in: controller)?.accessibilityHint, "開啟撰寫畫面")
        action.accessibilityHint = nil
        controller.reloadAllTabs(animated: false)
        XCTAssertNil(tabBarControl(for: "action", in: controller)?.accessibilityHint)
    }
}
