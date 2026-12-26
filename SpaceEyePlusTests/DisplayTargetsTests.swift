//
//  DisplayTargetsTests.swift
//  SpaceEyePlusTests
//

import XCTest

final class DisplayTargetsTests: XCTestCase {
    private let builtIn = DisplayInfo(
        id: 1, label: "Built-in Retina Display", width: 3584, height: 2240, isInternal: true
    )
    private let dell = DisplayInfo(id: 2, label: "DELL U2720Q", width: 3840, height: 2160, isInternal: false)
    private let unnamed = DisplayInfo(id: 4, label: "", width: 1920, height: 1080, isInternal: false)

    private var secondDell: DisplayInfo { with(dell) { $0.id = 3 } }

    private func with(_ display: DisplayInfo, _ change: (inout DisplayInfo) -> Void) -> DisplayInfo {
        var copy = display
        change(&copy)
        return copy
    }

    private func choice(_ display: DisplayInfo, _ isEnabled: Bool) -> DisplayChoice {
        DisplayChoice(display, isEnabled: isEnabled)
    }

    // MARK: sanitizeTargetMode

    func testKeepsAValidMode() {
        XCTAssertEqual(sanitizeTargetMode("selected"), .selected)
        XCTAssertEqual(sanitizeTargetMode("all"), .all)
    }

    func testUsesEveryDisplayAndDesktopWhenNothingValidIsStored() {
        XCTAssertEqual(sanitizeTargetMode(nil), .all)
        XCTAssertEqual(sanitizeTargetMode("some"), .all)
    }

    // MARK: Saved choices

    func testChoicesSurviveBeingSaved() throws {
        let saved = [choice(builtIn, true), choice(dell, false)]
        let data = try JSONEncoder().encode(saved)
        XCTAssertEqual(try JSONDecoder().decode([DisplayChoice].self, from: data), saved)
    }

    // MARK: matchDisplayChoices

    func testMatchesDisplaysById() {
        let saved = [choice(dell, false), choice(builtIn, true)]
        XCTAssertEqual(matchDisplayChoices([builtIn, dell], saved), [1, 0])
    }

    func testLeavesDisplaysThatWereNeverSeenUnmatched() {
        XCTAssertEqual(matchDisplayChoices([builtIn, dell], [choice(builtIn, true)]), [0, nil])
    }

    func testRecognizesADisplayWhoseIdHasChanged() {
        // The built-in display of a laptop gets a new ID when it switches graphics cards
        let saved = [choice(builtIn, true), choice(dell, false)]
        XCTAssertEqual(matchDisplayChoices([with(builtIn) { $0.id = 99 }, dell], saved), [0, 1])
    }

    func testPrefersAnExactIdOverADisplayThatLooksTheSame() {
        let saved = [choice(dell, false), choice(secondDell, true)]
        // Listed in the opposite order to the saved choices
        XCTAssertEqual(matchDisplayChoices([secondDell, dell], saved), [1, 0])
    }

    func testNeverMatchesTwoDisplaysWithTheSameChoice() {
        let saved = [choice(dell, true)]
        XCTAssertEqual(
            matchDisplayChoices([with(dell) { $0.id = 50 }, with(dell) { $0.id = 51 }], saved),
            [0, nil]
        )
    }

    func testDoesNotMistakeADifferentKindOfDisplayForASavedOne() {
        let saved = [choice(dell, true)]
        XCTAssertEqual(
            matchDisplayChoices([with(dell) { $0.id = 50; $0.label = "LG HDR 4K" }], saved),
            [nil]
        )
        XCTAssertEqual(
            matchDisplayChoices([with(dell) { $0.id = 50; $0.isInternal = true }], saved),
            [nil]
        )
    }

    func testGoesBySizeAsWellForDisplaysThatHaveNoName() {
        let saved = [choice(unnamed, true)]
        XCTAssertEqual(matchDisplayChoices([with(unnamed) { $0.id = 50 }], saved), [0])
        XCTAssertEqual(matchDisplayChoices([with(unnamed) { $0.id = 50; $0.width = 2560 }], saved), [nil])
    }

    // MARK: getEnabledDisplays

    func testUsesEveryDisplayWhenNotChoosingDisplays() {
        let saved = [choice(builtIn, false), choice(dell, true)]
        XCTAssertEqual(getEnabledDisplays(mode: .all, displays: [builtIn, dell], saved: saved), [true, true])
    }

    func testUsesTheSavedChoicesWhenChoosingDisplays() {
        let saved = [choice(builtIn, false), choice(dell, true)]
        XCTAssertEqual(getEnabledDisplays(mode: .selected, displays: [builtIn, dell], saved: saved), [false, true])
    }

    func testLeavesADisplayOffUntilTheUserTurnsItOn() {
        let saved = [choice(builtIn, false), choice(dell, true)]
        XCTAssertEqual(
            getEnabledDisplays(mode: .selected, displays: [builtIn, dell, unnamed], saved: saved),
            [false, true, false]
        )
    }

    // MARK: saveDisplayChoice

    func testAddsAChoiceForADisplayThatHasNone() {
        XCTAssertEqual(
            saveDisplayChoice(displays: [builtIn, dell], saved: [choice(builtIn, true)], displayId: dell.id, isEnabled: true),
            [choice(builtIn, true), choice(dell, true)]
        )
    }

    func testReplacesTheExistingChoiceForADisplay() {
        let saved = [choice(builtIn, true), choice(dell, true)]
        XCTAssertEqual(
            saveDisplayChoice(displays: [builtIn, dell], saved: saved, displayId: dell.id, isEnabled: false),
            [choice(builtIn, true), choice(dell, false)]
        )
    }

    func testUpdatesTheSavedIdOfADisplayWhoseIdHasChanged() {
        let moved = with(builtIn) { $0.id = 99 }
        XCTAssertEqual(
            saveDisplayChoice(displays: [moved], saved: [choice(builtIn, true)], displayId: 99, isEnabled: false),
            [choice(moved, false)]
        )
    }

    func testKeepsTheChoicesOfDisplaysThatAreNotConnected() {
        let saved = [choice(builtIn, true), choice(dell, false)]
        XCTAssertEqual(
            saveDisplayChoice(displays: [builtIn], saved: saved, displayId: builtIn.id, isEnabled: false),
            [choice(builtIn, false), choice(dell, false)]
        )
    }

    func testIgnoresADisplayThatIsNotConnected() {
        let saved = [choice(builtIn, true)]
        XCTAssertEqual(saveDisplayChoice(displays: [builtIn], saved: saved, displayId: dell.id, isEnabled: true), saved)
    }

    // MARK: enableUnknownDisplays

    func testTurnsOnDisplaysThatHaveNoChoiceYet() {
        XCTAssertEqual(
            enableUnknownDisplays(displays: [builtIn, dell], saved: []),
            [choice(builtIn, true), choice(dell, true)]
        )
    }

    func testKeepsTheChoicesAlreadyMade() {
        XCTAssertEqual(
            enableUnknownDisplays(displays: [builtIn, dell], saved: [choice(dell, false)]),
            [choice(dell, false), choice(builtIn, true)]
        )
    }

    // MARK: shouldSetWallpaper

    private func check(
        mode: WallpaperTargetMode = .selected,
        isEnabled: Bool = true,
        hasDesktops: Bool = true,
        isShowingOurWallpaper: Bool = false,
        isRequested: Bool = false
    ) -> WallpaperTargetCheck {
        WallpaperTargetCheck(
            mode: mode,
            isEnabled: isEnabled,
            hasDesktops: hasDesktops,
            isShowingOurWallpaper: isShowingOurWallpaper,
            isRequested: isRequested
        )
    }

    func testAlwaysSetsTheWallpaperWhenUsingEveryDisplayAndDesktop() {
        XCTAssertTrue(shouldSetWallpaper(check(mode: .all)))
        XCTAssertTrue(shouldSetWallpaper(check(mode: .all, isEnabled: false)))
    }

    func testNeverTouchesADisplayThatIsTurnedOff() {
        XCTAssertFalse(shouldSetWallpaper(check(isEnabled: false, isShowingOurWallpaper: true, isRequested: true)))
    }

    func testLeavesADesktopShowingAWallpaperTheUserChoseAlone() {
        XCTAssertFalse(shouldSetWallpaper(check()))
    }

    func testKeepsADesktopAlreadyShowingSpaceEyeUpToDate() {
        XCTAssertTrue(shouldSetWallpaper(check(isShowingOurWallpaper: true)))
    }

    func testTakesOverTheCurrentDesktopWhenTheUserAsks() {
        XCTAssertTrue(shouldSetWallpaper(check(isRequested: true)))
    }

    func testUsesEveryDisplayThatIsTurnedOnWhereThereAreNoDesktops() {
        XCTAssertTrue(shouldSetWallpaper(check(hasDesktops: false)))
        XCTAssertFalse(shouldSetWallpaper(check(isEnabled: false, hasDesktops: false)))
    }
}
