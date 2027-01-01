//
//  GuideSteps.swift
//  SpaceEye
//
//  The steps of adding the widget, which differ between versions of iOS.
//

import SwiftUI

/// The version of iOS the guide describes.
struct GuideSystem: Equatable {
    var major: Int
    var minor = 0

    static var current: GuideSystem {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return GuideSystem(major: version.majorVersion, minor: version.minorVersion)
    }

    /// The Home Screen has an Edit menu with Add Widget in it, rather than a + button
    var hasEditMenu: Bool { major >= 18 }
    /// The menu of an app's icon can turn the icon into a widget
    var turnsIconsIntoWidgets: Bool { major >= 18 }
    /// Edit and Done are a paintbrush and a checkmark
    var hasSymbolButtons: Bool { major >= 27 }
    /// Customize asks whether to change the Lock Screen or the Home Screen
    var asksWhichScreen: Bool { major < 26 }
    /// The widgets of the Lock Screen are near the bottom, rather than below the clock
    var hasLockScreenWidgetsAtBottom: Bool { major >= 26 }
    /// StandBy is made up of faces, which are customized like a Lock Screen
    var hasStandByFaces: Bool { (major, minor) >= (27, 3) }
}

/// Where the widget can be added.
enum GuidePlace: CaseIterable, Identifiable {
    case homeScreen, lockScreen, standBy

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .homeScreen: return "Home Screen"
        case .lockScreen: return "Lock Screen"
        case .standBy: return "StandBy"
        }
    }
}

/// The screens there are mockups of.
enum GuideScene {
    case homeHold, homeEdit, homeSearch, homeSize, homeDone
    case lockHold, lockCustomize, lockAdd, lockChoose, lockDone
    case standByCharge, standByHold, standByAdd, standByDone
}

struct GuideStep {
    let scene: GuideScene
    /// What to do, in Markdown: names of buttons are bold
    let text: LocalizedStringResource
    /// Something to know about the step
    var note: LocalizedStringResource?

    var attributedText: AttributedString {
        AttributedString(localized: text)
    }

    static func steps(for place: GuidePlace, on system: GuideSystem) -> [GuideStep] {
        switch place {
        case .homeScreen: return homeScreen(system)
        case .lockScreen: return lockScreen(system)
        case .standBy: return standBy(system)
        }
    }

    /// iOS can take its time to offer the widgets of an app that was just installed. Starting it
    /// again is what gets them into the list.
    private static let missingFromList: LocalizedStringResource =
        "Don't see SpaceEye? Restart your iPhone, then look again."

    private static func homeScreen(_ system: GuideSystem) -> [GuideStep] {
        let edit: LocalizedStringResource
        if system.hasSymbolButtons {
            edit = "Tap the **paintbrush** in the top corner, then **Add Widget**."
        } else if system.hasEditMenu {
            edit = "Tap **Edit** in the top corner, then **Add Widget**."
        } else {
            edit = "Tap the **+** button in the top corner."
        }
        return [
            GuideStep(
                scene: .homeHold, text: "Touch and hold an empty part of the Home Screen until the apps jiggle.",
                note: system.turnsIconsIntoWidgets
                    ? "There is a shortcut: touch and hold the SpaceEye icon, then tap one of the widget sizes in its menu. The icon turns into the widget, which still opens SpaceEye."
                    : nil
            ),
            GuideStep(scene: .homeEdit, text: edit),
            GuideStep(scene: .homeSearch, text: "Search for **SpaceEye** and tap it.", note: missingFromList),
            GuideStep(scene: .homeSize, text: "Swipe to the size you want, then tap **Add Widget**."),
            GuideStep(
                scene: .homeDone,
                text: system.hasSymbolButtons
                    ? "Drag the widget to where you want it, then tap the **checkmark**."
                    : "Drag the widget to where you want it, then tap **Done**.",
                note: "The widget shows the view you choose in SpaceEye. To give a widget a view of its own, touch and hold it and tap Edit Widget."
            ),
        ]
    }

    private static func lockScreen(_ system: GuideSystem) -> [GuideStep] {
        [
            GuideStep(
                scene: .lockHold, text: "Unlock your iPhone, then touch and hold the Lock Screen.",
                note: "To get to the Lock Screen while your iPhone is unlocked, swipe down from the top edge."
            ),
            GuideStep(
                scene: .lockCustomize,
                text: system.asksWhichScreen ? "Tap **Customize**, then **Lock Screen**." : "Tap **Customize**."
            ),
            GuideStep(
                scene: .lockAdd,
                text: system.hasLockScreenWidgetsAtBottom
                    ? "Tap **Add Widgets**, near the bottom of the screen."
                    : "Tap **Add Widgets**, below the clock.",
                note: "If there are widgets already, tap those. There is room for four small widgets, or two wide ones."
            ),
            GuideStep(
                scene: .lockChoose, text: "Tap **SpaceEye** in the list, then the widget you want.", note: missingFromList
            ),
            GuideStep(
                scene: .lockDone,
                text: system.hasSymbolButtons
                    ? "Close the list, then tap **Done** or the **checkmark**."
                    : "Close the list, then tap **Done**.",
                note: "The Lock Screen shows its widgets in a single color."
            ),
        ]
    }

    private static func standBy(_ system: GuideSystem) -> [GuideStep] {
        let charge = GuideStep(
            scene: .standByCharge, text: "Put your iPhone on its side while it is locked and charging, so StandBy appears."
        )
        if system.hasStandByFaces {
            return [
                charge,
                GuideStep(
                    scene: .standByHold,
                    text: "Unlock it, touch and hold the screen, swipe to a face with widgets, and tap **Customize**."
                ),
                GuideStep(
                    scene: .standByAdd, text: "Tap a widget or the **+** button, and choose **SpaceEye**.",
                    note: missingFromList
                ),
                GuideStep(scene: .standByDone, text: "Tap the **checkmark**."),
            ]
        }
        return [
            charge,
            GuideStep(
                scene: .standByHold, text: "Unlock it, then touch and hold one of the two widgets.",
                note: "If StandBy shows a clock or photos, swipe left or right to get to the widgets."
            ),
            GuideStep(
                scene: .standByAdd, text: "Tap the **+** button, search for **SpaceEye**, and tap **Add Widget**.",
                note: missingFromList
            ),
            GuideStep(
                scene: .standByDone,
                text: system.hasSymbolButtons ? "Tap **Done** or the **checkmark**." : "Tap **Done**.",
                note: "StandBy shows the small widget at a large size, which suits a full disk view."
            ),
        ]
    }
}
