import XCTest
@testable import Tero

/// 讓測試決定動畫走到哪個時刻，取樣因此不受機器快慢影響。
///
/// 照真實時間等一下再量的話，主執行緒一卡，量到的就是起點、終點或另一個時刻，
/// 分不出是機器慢還是動畫錯了。
extension TeroTabBarControllerTestCase {

    /// 讓 `CADisplayLink.timestamp` 回傳測試指定的時間。最小化與隱藏以它推算進度。
    ///
    /// 測試結束時還原，中途失敗或丟出錯誤也一樣。
    func overrideDisplayLinkTime() throws -> DisplayLinkClock {
        let clock = DisplayLinkClock()
        let method = try XCTUnwrap(class_getInstanceMethod(CADisplayLink.self, #selector(getter: CADisplayLink.timestamp)))
        let block: @convention(block) (CADisplayLink) -> CFTimeInterval = { _ in clock.now }
        let original = method_setImplementation(method, imp_implementationWithBlock(block))
        addTeardownBlock { method_setImplementation(method, original) }
        return clock
    }

    /// 執行 `advance`，等 `value` 跟著變，回傳新的值。等不到代表動畫沒有前進，測試到此為止。
    func newValue(
        of value: () -> CGFloat?,
        after advance: () -> Void,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> CGFloat {
        let previous = value()
        advance()
        guard waitUntil("推進之後的新值", timeout: 30, file: file, line: line, { value() != previous }) else {
            throw AnimationDidNotAdvance()
        }
        return try XCTUnwrap(value(), file: file, line: line)
    }
}

struct AnimationDidNotAdvance: Error {}

/// 由測試撥動的 `CADisplayLink` 時間，一次管一段動畫。
final class DisplayLinkClock {

    /// 要撥動的動畫，長度都設成這個值。
    ///
    /// 時間不會自己走，所以長度可以任意。產品記下的開始時刻會比 `beginSegment()` 晚一點；
    /// 取 1000 秒，中間就算卡上幾秒也不到 1%。
    static let duration: TimeInterval = 1000

    private(set) var now = CACurrentMediaTime()
    private lazy var start = now

    /// 在開始一段動畫之前呼叫。
    func beginSegment() {
        start = CACurrentMediaTime()
        now = start
    }

    /// 撥到這一段的 `fraction`。
    func move(to fraction: Double) {
        now = start + Self.duration * fraction
    }

    /// 可見度動畫走到 `fraction` 時的進度。
    static func eased(_ fraction: Double) -> CGFloat {
        CGFloat(fraction * fraction * (3 - 2 * fraction))
    }
}
