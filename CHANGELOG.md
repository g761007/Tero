# Changelog

Notable changes to Tero, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and version numbers follow the rules in the README's [API stability](README.md#api-stability) section.

## [2.4.1] - 2026-12-30

### Fixed

These fixes apply only with `swipeSelectionMode = .drag`, which is off by default. With `.disabled` or `.swipe`, every delegate call and its order are the same as in 2.4.0.

- Dragging to a nearby tab and releasing no longer jumps back to the tab the drag started on. The drag selected the tab under the finger, and then the button that was pressed counted the same release as a tap, because a system button accepts a release up to about 70pt outside its edge. Tabs up to about 140pt wide could jump back even from the middle of the next tab, wider ones when released in its near part.
- A release is reported to the delegate once. The same second tap also doubled the calls for an ordinary tap, so three things change for an app that uses `.drag`:
  - Tapping another tab calls `didSelect` only. Before, `didReselect` for the same tab followed at once, so an app that scrolls to the top or pops to the root in `didReselect` did that on every tab change.
  - Tapping the current tab calls `didReselect` once instead of twice.
  - A tab that `shouldSelect` rejects is asked about once instead of twice.

  For the same reason, More and a Classic action item no longer open or trigger when the finger was dragged from them to a tab, and releasing over More, a disabled tab or a rejected tab no longer reports `didReselect` for the tab the drag started on.
- Tapping a Classic action item only triggers the action. Before, it also selected the tab nearest to the action, so pressing it could change tabs. Releasing a drag over the action item now selects nothing and calls no delegate method, where it used to select that nearest tab. With FloatingGlass the action has its own capsule, and nothing changes there.
- The selection outline returns to the selected tab when a drag or a tap ends on More, a disabled tab or a tab that `shouldSelect` rejects. Before, the selection stayed but the outline and the highlighted icon were left on the item under the finger.

## [2.4.0] - 2026-12-30

### Changed

At the accessibility text sizes, AX1 to AX5, the tab bar's icons and height grow with the titles. Before, only the titles grew, without a limit, so at the largest sizes they filled the bar, pushed the icons against its top edge and ran past its bottom edge. The seven regular sizes, xSmall to xxxLarge, look and lay out exactly as they did in 2.3.

- Titles stop growing at twice the point size of `titleFont` or `selectedTitleFont`. A title that fits its tab at the default text size is no longer truncated at a larger accessibility size: it shrinks to fit instead, to no less than the smallest size it could already have at the default text size (7pt for a 10pt font).
- Icons and custom content are `contentSize` scaled by 1.1 at AX1 up to 1.5 at AX5, and at most the width of the tab less 6pt on each side, but never smaller than you configured. If your app already enlarges `contentSize` for accessibility sizes, go back to the number for regular sizes; otherwise it is enlarged twice.
- `barHeight` (Classic) and `expandedHeight` (FloatingGlass) are a minimum at these sizes. The bar grows only if the icon and title do not fit with 6pt above and below. With the default settings and titled tabs, both styles are 70pt at AX1 and 82pt at AX5.
- The room reserved for the bar in each screen's safe area follows its height, also when the text size changes while the app is running. If you lay content out from `barHeight` or `expandedHeight` yourself, use the safe area or the bar's frame instead; a height you already enlarge for accessibility sizes is kept if the content fits in it.
- There is no setting to turn this off.

### Added

- `accessibilityHint` on `TeroTabItem`, `TeroTabActionItem` and `TeroTabMoreItem` reaches the control VoiceOver reads, in both styles, from Swift and Objective-C. It is inherited from `NSObject`, so it could already be set, but it was dropped. If your app sets one today, VoiceOver starts reading it after this update. Without one nothing changes: there is no default hint. After changing the hint of a tab or the action, call `reloadTab(withIdentifier:animated:)` or `reloadAllTabs(animated:)`; for More, change `moreItem` in the configuration and call `applyConfiguration(_:animated:)`. Tabs collected in the More menu do not carry their hints.

### Fixed

- A FloatingGlass bar that was minimized when the text size changed to an accessibility size stayed minimized until something else laid the screen out. It now expands right away, and so does the room reserved for it.

## [2.3.0] - 2026-12-16

### Added

A badge can hang from any corner of the tab's icon and carry an outline. Three settings on `TeroTabBadgeAppearance`, shared by dot and value badges: a configuration that sets none of them looks and lays out exactly as it did in 2.2.

- `anchor`: `TeroTabBadgeAnchor` — `.topTrailing`, the default and the only position before, `.bottomTrailing`, `.topLeading` or `.bottomLeading`. The badge is centred on the icon's leading or trailing edge with 35% of its height past the top or bottom edge; leading and trailing mirror in right-to-left layouts. `offset` now moves the badge from that point. The anchor follows the icon while the bar minimizes.
- `borderWidth` and `borderColor`: an outline drawn outside the badge, so the dot keeps its size and position and the badge grows by `borderWidth` on every side. In the colour behind the bar it reads as a gap cut into the icon's stroke. The badge, outline included, is still kept inside its item.
- Objective-C sets every field of `badgeAppearance` through ten `badge…` properties on `TeroTabBarConfiguration`, the anchor through `TeroTabBadgeAnchor`. Before, `badgeAppearance` was Swift only.

## [2.2.0] - 2026-11-25

### Added

FloatingGlass can draw its capsules with a blur instead of Liquid Glass, and give them a rim and a drop shadow. Four groups of settings on `TeroFloatingGlassAppearance`, each independent and off by default: a configuration that sets none of them looks exactly as it did in 2.1. ([#13](https://github.com/g761007/Tero/issues/13))

- `material`: `.liquidGlass`, the default, or `.blur` — a `UIBlurEffect` of `blurEffectStyle` with `blurFillColor` on top. Liquid Glass adapts to the content behind it, and a tint only makes its colour thicker or thinner; a blur looks the same over any content. With `.blur` the two capsules do not merge, so `glassTintMode`, `glassTintColor` and `glassContainerSpacing` have no effect, and Reduce Transparency falls back to `blurFillColor` made opaque, or to `systemBackground`.
- `rimWidth`, `rimColors`, `rimStartPoint` and `rimEndPoint`: a gradient rim along the inner edge of both capsules, drawn above the tabs. It takes no touches, follows the capsules while the bar minimizes, and is not mirrored in right-to-left layouts, since the points are the direction of the light.
- `shadowOpacity`, `shadowColor`, `shadowOffset` and `shadowRadius`: a drop shadow cast by both capsules. It is drawn only outside them, so it does not show through a translucent capsule and grey it.
- `contentInsets`: room between the tabs capsule's edge and the tabs, physical left and right as with Classic's `contentInsets`, scaled with the bar when it minimizes. A tap that lands in it goes to the nearest tab instead of through the bar.
- Objective-C sets all twelve through `floatingGlass…` properties on `TeroTabBarConfiguration`, and the material through `TeroFloatingGlassMaterial`.

## [2.1.3] - 2026-11-25

### Fixed

- Cancelling an interactive pop no longer leaves the navigation chrome hidden behind the page. The page being dragged was raised above everything in the container, the chrome included, and a cancelled gesture left it there: the chrome kept its alpha, frame and superview, but the page covered it until the next push or pop.
- During a pop, animated or interactive, the chrome stays above both pages, so the two chromes cross-fade with the transition, or with the finger, from the first frame. Before, the outgoing page covered the chrome as soon as the pop began, and the cross-fade showed only where the page had already slid away.
- A page keeps its layout while a push or pop moves it. Only the top page used to reserve room for its chrome, so the page being covered by a push, the page sliding out of a pop, and the page dragged back in by an interactive pop lost that room mid-transition: their content jumped up by the chrome's height, under the chrome, and jumped back when the transition ended. Every page in the container now reserves the expanded height of its own chrome, so `additionalSafeAreaInsets.top` of a page below the top is no longer reset to 0.
- The same holds at the bottom under a `TeroTabBarController`. The room for the tab bar was reserved on the navigation container as a whole, so both pages of a transition shared one value: the screen's until the transition settled, then the destination's. Swiping back from a screen that hides the tab bar laid the screen underneath out without the tab bar for the whole gesture, so content aligned to the bottom safe area sat behind the tab bar, and pushing a screen that hides the tab bar left room for it until the push ended, so a bottom input bar dropped when the push settled. Each page in a navigation container now reserves room for the tab bar by its own visibility policy, from the start of a transition to its end. The container's own `additionalSafeAreaInsets.bottom` no longer includes the tab bar; each page's does. A page's total `safeAreaInsets.bottom` at rest is unchanged.

## [2.1.2] - 2026-10-22

### Changed

- The synthesised back button and mirrored image bar button items are as large as UIKit's glass bar buttons: at least 44×44, with an SF Symbol drawn at 17pt and large scale — semibold for the default back chevron, medium otherwise. Before, a button was only as large as its image, so the glass shrank to a small capsule around it. An image larger than 44×44 still sets the size, and a symbol's own point size still wins. Text items and `customView`s are unchanged.
- A `backButtonImage` smaller than 44×44 now sits centred in a 44×44 button, as a bar button item's image does, instead of setting the button's size.

## [2.1.1] - 2026-10-21

### Added

- `TeroNavigationBar.backButtonImage`: the icon of the synthesised back button. `nil`, the default, keeps the SF Symbol `chevron.backward`. The image is drawn by the same rule as a mirrored bar button item's image: `.automatic` takes the bar's tint and `.alwaysOriginal` keeps its own colours. Setting it also changes a back button that is already on screen.

## [2.1.0] - 2026-09-24

### Changed

- **Breaking, Objective-C only:** four `Bool` properties follow UIKit's naming in Objective-C. The Swift names are unchanged. ([#3](https://github.com/g761007/Tero/issues/3))

  | Class | Before | After |
  |---|---|---|
  | `TeroNavigationContainer` | `isInteractivePopGestureEnabled`, `setIsInteractivePopGestureEnabled:` | `interactivePopGestureEnabled` (getter `isInteractivePopGestureEnabled`), `setInteractivePopGestureEnabled:` |
  | `TeroNavigationContainer` | `isScrollEdgeEffectEnabled`, `setIsScrollEdgeEffectEnabled:` | `scrollEdgeEffectEnabled` (getter `isScrollEdgeEffectEnabled`), `setScrollEdgeEffectEnabled:` |
  | `TeroTabItem` | `isEnabled`, `setIsEnabled:` | `enabled` (getter `isEnabled`), `setEnabled:` |
  | `TeroTabActionItem` | `isEnabled`, `setIsEnabled:` | `enabled` (getter `isEnabled`), `setEnabled:` |

  Reading through an old name still compiles. An assignment such as `container.isInteractivePopGestureEnabled = NO;` no longer does, and clang names the missing `setIs…:` setter; write `container.interactivePopGestureEnabled = NO;`.
- A root screen never shows a mirrored back button. `TeroNavigationBar.bind(to:backAction:)` synthesises a back button only when the screen has one to go back to; inside a `TeroNavigationContainer` the container decides, and keeps the answer current as the stack changes, so every screen can pass the same `backAction`. A root that passed a `backAction` loses its back button; use `leftBarButtonItem` for a close button, as with UIKit. ([#1](https://github.com/g761007/Tero/issues/1))
- Mirrored `.automatic` images take the bar's tint, as they do in `UINavigationBar`. Use `.alwaysOriginal` to keep an image's own colours. SF Symbols are unaffected, and so are `TeroNavigationButton`s you create yourself. ([#2](https://github.com/g761007/Tero/issues/2))
- The empty-button diagnostic names the three usual sources and how to fix each, including `hidesBackButton` for the old empty-left-item way of hiding the back button. ([#5](https://github.com/g761007/Tero/issues/5))

### Added

- `UIViewController.teroNavigationContainer`: the nearest `TeroNavigationContainer` up the parent chain, the counterpart of `navigationController`, which is `nil` inside a Tero hierarchy. ([#4](https://github.com/g761007/Tero/issues/4))
- The READMEs show a cross-fade and a drop-down menu that work without custom transitions. ([#6](https://github.com/g761007/Tero/issues/6))

## [2.0.0] - 2026-09-23

First release from this repository.

[2.4.1]: https://github.com/g761007/Tero/compare/2.4.0...2.4.1
[2.4.0]: https://github.com/g761007/Tero/compare/2.3.0...2.4.0
[2.3.0]: https://github.com/g761007/Tero/compare/2.2.0...2.3.0
[2.2.0]: https://github.com/g761007/Tero/compare/2.1.3...2.2.0
[2.1.3]: https://github.com/g761007/Tero/compare/2.1.2...2.1.3
[2.1.2]: https://github.com/g761007/Tero/compare/2.1.1...2.1.2
[2.1.1]: https://github.com/g761007/Tero/compare/2.1.0...2.1.1
[2.1.0]: https://github.com/g761007/Tero/compare/2.0.0...2.1.0
[2.0.0]: https://github.com/g761007/Tero/tree/2.0.0
