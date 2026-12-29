//
//  GuideMockup.swift
//  SpaceEye
//
//  The mockups in the widget guide: the screens of iOS that adding the
//  widget goes through, reduced to what matters for a step.
//

import SwiftUI

struct GuideMockup: View {
    let scene: GuideScene
    let system: GuideSystem

    var body: some View {
        switch scene {
        case .homeHold: homeHold
        case .homeEdit: homeEdit
        case .homeSearch: homeSearch
        case .homeSize: homeSize
        case .homeDone: homeDone
        case .lockHold: lockHold
        case .lockCustomize: lockCustomize
        case .lockAdd: lockAdd
        case .lockChoose: lockChoose
        case .lockDone: lockDone
        case .standByCharge: standByCharge
        case .standByHold: standByHold
        case .standByAdd: standByAdd
        case .standByDone: standByDone
        }
    }

    // MARK: - Home Screen

    private static let columns: [CGFloat] = [66, 156, 246, 336]

    /// Rows of icons, the first of them at a height
    private func icons(rows: Int, from y: CGFloat, isEdited: Bool) -> some View {
        ForEach(0..<(rows * 4), id: \.self) { index in
            let icon = MockAppIcon(index: index, isEdited: isEdited)
            Group {
                if isEdited { icon.jiggling(index) } else { icon }
            }
            .at(Self.columns[index % 4], y + CGFloat(index / 4) * 92)
        }
    }

    private func donePill(isHighlighted: Bool = false) -> some View {
        Group {
            if system.hasSymbolButtons {
                MockPill(symbol: "checkmark", isHighlighted: isHighlighted)
            } else {
                MockPill(title: "Done", isHighlighted: isHighlighted)
            }
        }
        .at(338, 38)
    }

    private func editPill(isHighlighted: Bool = false) -> some View {
        Group {
            if system.hasSymbolButtons {
                MockPill(symbol: "paintbrush.fill", isHighlighted: isHighlighted)
            } else if system.hasEditMenu {
                MockPill(title: "Edit", isHighlighted: isHighlighted)
            } else {
                MockPill(symbol: "plus", isHighlighted: isHighlighted)
            }
        }
        .at(64, 38)
    }

    private var homeHold: some View {
        MockPhone(.top) {
            StageLoop(seconds: [2.0, 2.2]) { stage in
                ZStack {
                    MockWallpaper()
                    if stage == 0 {
                        MockStatusBar().at(201, 32)
                    } else {
                        editPill()
                        donePill()
                    }
                    icons(rows: 2, from: 124, isEdited: stage == 1)
                    TouchCue(kind: .hold).at(201, 335)
                }
            }
        }
    }

    private var homeEdit: some View {
        MockPhone(.top) {
            // Before iOS 18 the button opens the list of widgets itself
            StageLoop(seconds: system.hasEditMenu ? [1.7, 2.6] : [3]) { stage in
                let showsMenu = system.hasEditMenu && stage == 1
                ZStack {
                    MockWallpaper()
                    icons(rows: 3, from: 124, isEdited: true)
                    editPill(isHighlighted: !showsMenu)
                    donePill()
                    if showsMenu {
                        editMenu
                            .transition(.scale(scale: 0.4, anchor: .topLeading).combined(with: .opacity))
                    }
                    TouchCue(kind: .tap)
                        .at(showsMenu ? 246 : 92, showsMenu ? 106 : 68)
                }
            }
        }
    }

    private var editMenu: some View {
        VStack(alignment: .leading, spacing: 4) {
            menuRow("widget.small.badge.plus", "Add Widget", isHighlighted: true)
            menuRow("apps.iphone", "Customize")
            menuRow("photo", "Edit Wallpaper")
            menuRow("rectangle.portrait.on.rectangle.portrait", "Edit Pages")
        }
        .padding(10)
        .frame(width: 250)
        .background(Color(white: 0.17), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
        .at(161, 165)
    }

    private func menuRow(_ symbol: String, _ title: LocalizedStringKey, isHighlighted: Bool = false) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).frame(width: 26)
            Text(title)
            Spacer(minLength: 0)
        }
        .font(.system(size: 17, weight: isHighlighted ? .semibold : .regular))
        .foregroundStyle(.white.opacity(isHighlighted ? 1 : 0.55))
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(isHighlighted ? Color.accentColor : .clear, in: Capsule())
    }

    /// The sheet with the widgets of all apps
    private func gallerySheet(top: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        ZStack(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous)
                .fill(Color(white: 0.13))
            Capsule().fill(Color(white: 0.4)).frame(width: 38, height: 5).padding(.top, 8)
            content()
        }
        .padding(.top, top)
    }

    private var homeSearch: some View {
        MockPhone(.top) {
            StageLoop(seconds: [0.7, 0.4, 0.4, 2.8]) { stage in
                let typed = ["", "Spa", "SpaceE", "SpaceEye"][stage]
                ZStack {
                    MockWallpaper()
                    icons(rows: 1, from: 110, isEdited: false).opacity(0.5)
                    gallerySheet(top: 92) {
                        VStack(spacing: 20) {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.6))
                                (typed.isEmpty ? Text("Search Widgets") : Text(verbatim: typed))
                                    .foregroundStyle(.white.opacity(typed.isEmpty ? 0.5 : 1))
                                    // Typing doesn't fade
                                    .contentTransition(.identity)
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: 19))
                            .padding(.horizontal, 16)
                            .frame(height: 48)
                            .background(Color(white: 0.24), in: Capsule())

                            if stage == 3 {
                                HStack(spacing: 16) {
                                    MockSpaceEyeIcon(size: 56)
                                    Text("SpaceEye").font(.system(size: 20, weight: .semibold))
                                    Spacer(minLength: 0)
                                }
                                .padding(12)
                                .background(Color.accentColor.opacity(0.35), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                                .overlay(alignment: .trailing) { TouchCue(kind: .tap).padding(.trailing, 34) }
                                .transition(.opacity)
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .padding(.top, 34)
                    }
                }
            }
        }
    }

    private var homeSize: some View {
        MockPhone(.bottom) {
            StageLoop(seconds: [1.6, 1.6, 2.6]) { stage in
                ZStack {
                    Color(white: 0.13)
                    VStack(spacing: 6) {
                        Text("Live Earth").font(.system(size: 28, weight: .bold))
                        Text("The latest image of the Earth\nfrom a weather satellite.")
                            .font(.system(size: 16))
                            .foregroundStyle(.white.opacity(0.55))
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white)
                    .at(201, 88)

                    // The three sizes side by side, the one in the middle being the one to add
                    let widths: [CGFloat] = [150, 300, 176]
                    let heights: [CGFloat] = [150, 142, 184]
                    let centers: [CGFloat] = [0, 265, 543]
                    ForEach(0..<3, id: \.self) { index in
                        MockWidget(width: widths[index], height: heights[index])
                            .scaleEffect(index == stage ? 1 : 0.88)
                            .opacity(index == stage ? 1 : 0.5)
                            .at(201 + centers[index] - centers[stage], 246)
                    }

                    HStack(spacing: 9) {
                        ForEach(0..<3, id: \.self) { index in
                            Circle().fill(.white.opacity(index == stage ? 1 : 0.35)).frame(width: 8, height: 8)
                        }
                    }
                    .at(201, 366)

                    Label("Add Widget", systemImage: "plus.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 346, height: 52)
                        .background(Color.accentColor, in: Capsule())
                        .at(201, 414)
                    if stage == 2 {
                        TouchCue(kind: .tap).at(306, 430)
                    }
                }
            }
        }
    }

    private var homeDone: some View {
        MockPhone(.top) {
            ZStack {
                MockWallpaper()
                editPill()
                donePill(isHighlighted: true)
                MockWidget(width: 334, height: 158)
                    .overlay(alignment: .topLeading) { MockRemoveBadge().offset(x: -9, y: -9) }
                    .jiggling(1, degrees: 0.5)
                    .at(201, 168)
                icons(rows: 2, from: 302, isEdited: true)
                TouchCue(kind: .tap).at(364, 70)
            }
        }
    }

    // MARK: - Lock Screen

    private func clock(size: CGFloat = 96) -> some View {
        VStack(spacing: -4) {
            Text("Monday, June 1").font(.system(size: size * 0.23, weight: .semibold))
            Text(verbatim: "9:41").font(.system(size: size, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(.white.opacity(0.92))
    }

    /// The box around the widgets of the Lock Screen while it is customized
    private func widgetBox(isHighlighted: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        content()
            .foregroundStyle(.white)
            .frame(width: 350, height: 88)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(isHighlighted ? Color.accentColor.opacity(0.4) : Color.white.opacity(0.06))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(isHighlighted ? Color.accentColor : Color.white.opacity(0.5), lineWidth: 3)
            }
    }

    private var addWidgetsLabel: some View {
        Label("ADD WIDGETS", systemImage: "plus.circle.fill")
            .font(.system(size: 16, weight: .semibold))
    }

    private var placedWidgets: some View {
        HStack {
            MockLockScreenWidget(isWide: true)
            Spacer(minLength: 0)
            MockLockScreenWidget()
        }
        .padding(.horizontal, 10)
    }

    private var lockHold: some View {
        MockPhone(.top) {
            ZStack {
                MockWallpaper()
                MockStatusBar().at(201, 32)
                clock().at(201, 148)
                TouchCue(kind: .hold).at(201, 320)
            }
        }
    }

    private var lockCustomize: some View {
        MockPhone(.bottom) {
            ZStack {
                Color.black
                ZStack {
                    MockWallpaper()
                    clock(size: 62).at(134, 150)
                }
                .frame(width: 268, height: 420)
                .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 36, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 2)
                }
                .at(201, 132)
                Text("Customize")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 186, height: 50)
                    .background(Color.accentColor, in: Capsule())
                    .at(201, 402)
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(Color(white: 0.17), in: Circle())
                    .at(338, 402)
                TouchCue(kind: .tap).at(278, 424)
            }
        }
    }

    @ViewBuilder
    private var lockAdd: some View {
        if system.hasLockScreenWidgetsAtBottom {
            MockPhone(.bottom) {
                ZStack {
                    MockWallpaper()
                    widgetBox(isHighlighted: true) { addWidgetsLabel }.at(201, 262)
                    ForEach(["flashlight.off.fill", "camera.fill"], id: \.self) { symbol in
                        Image(systemName: symbol)
                            .font(.system(size: 24))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 60, height: 60)
                            .background(.white.opacity(0.12), in: Circle())
                            .at(symbol == "camera.fill" ? 326 : 76, 372)
                    }
                    TouchCue(kind: .tap).at(322, 284)
                }
            }
        } else {
            MockPhone(.top) {
                ZStack {
                    MockWallpaper()
                    MockPill(title: "Cancel").at(76, 38)
                    MockPill(title: "Done").at(332, 38)
                    clock().at(201, 156)
                    widgetBox(isHighlighted: true) { addWidgetsLabel }.at(201, 290)
                    TouchCue(kind: .tap).at(322, 312)
                }
            }
        }
    }

    private var lockChoose: some View {
        MockPhone(.bottom) {
            StageLoop(seconds: [2.2, 2.6]) { stage in
                ZStack {
                    MockWallpaper()
                    ZStack(alignment: .top) {
                        RoundedRectangle(cornerRadius: 44, style: .continuous).fill(Color(white: 0.15))
                        if stage == 0 {
                            widgetList.transition(.opacity)
                        } else {
                            widgetChoices.transition(.opacity)
                        }
                    }
                    .frame(width: 382, height: 400)
                    .at(201, 270)
                }
            }
        }
    }

    /// The list of apps that have widgets for the Lock Screen
    private var widgetList: some View {
        VStack(spacing: 12) {
            Text("Add Widgets")
                .font(.system(size: 17, weight: .semibold))
                .padding(.top, 26)
                .padding(.bottom, 6)
            ForEach(0..<4, id: \.self) { index in
                let isSpaceEye = index == 2
                HStack(spacing: 16) {
                    if isSpaceEye {
                        MockSpaceEyeIcon(size: 48)
                        Text("SpaceEye").font(.system(size: 19, weight: .semibold))
                    } else {
                        MockAppIcon(index: index + 3).scaleEffect(0.75).frame(width: 48, height: 48)
                        Capsule().fill(.white.opacity(0.25)).frame(width: index == 1 ? 120 : 90, height: 11)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .frame(height: 64)
                .background(
                    isSpaceEye ? Color.accentColor.opacity(0.4) : .clear,
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                )
                .overlay(alignment: .trailing) {
                    if isSpaceEye { TouchCue(kind: .tap).padding(.trailing, 40) }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
    }

    private var widgetChoices: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                MockSpaceEyeIcon(size: 34)
                Text("SpaceEye").font(.system(size: 17, weight: .semibold))
                Spacer(minLength: 0)
                Image(systemName: "xmark").font(.system(size: 18, weight: .medium))
            }
            .padding(24)
            Text("Live Earth").font(.system(size: 26, weight: .bold)).padding(.top, 4)
            HStack(spacing: 18) {
                MockLockScreenWidget()
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                MockLockScreenWidget(isWide: true)
                    .background(Color.accentColor.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .bottomTrailing) { TouchCue(kind: .tap).offset(x: 12, y: 20) }
            }
            .padding(.top, 48)
        }
        .foregroundStyle(.white)
    }

    private var lockDone: some View {
        MockPhone(.top) {
            ZStack {
                MockWallpaper()
                MockPill(title: "Cancel").at(76, 38)
                MockPill(title: "Done", isHighlighted: true).at(332, 38)
                clock().at(201, 156)
                widgetBox { placedWidgets }.at(201, 290)
                TouchCue(kind: .tap).at(364, 70)
            }
        }
    }

    // MARK: - StandBy

    private static let tile = CGSize(width: 260, height: 238)

    /// One of the two halves of the screen in StandBy
    private func standByTile(isEdited: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        content()
            .frame(width: Self.tile.width, height: Self.tile.height)
            .background(Color(white: 0.13))
            .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
            .scaleEffect(isEdited ? 0.82 : 1)
    }

    private var standByClock: some View {
        Text(verbatim: "9:41")
            .font(.system(size: 92, weight: .bold, design: .rounded))
            .foregroundStyle(.orange)
    }

    private var standByCalendar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("MONDAY").font(.system(size: 22, weight: .bold)).foregroundStyle(.red)
            Text(verbatim: "1").font(.system(size: 92, weight: .medium)).foregroundStyle(.white)
            Capsule().fill(.white.opacity(0.2)).frame(width: 150, height: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(28)
    }

    private static let left = CGPoint(x: 188, y: 143)
    private static let right = CGPoint(x: 464, y: 143)

    private var standByCharge: some View {
        MockStandByPhone {
            ZStack {
                standByTile { standByCalendar }.position(Self.left)
                standByTile { standByClock }.position(Self.right)
            }
        }
    }

    private var standByHold: some View {
        MockStandByPhone {
            if system.hasStandByFaces {
                // Held, a face gets smaller and has Customize under it, as a Lock Screen does
                StageLoop(seconds: [2.0, 2.6]) { stage in
                    ZStack {
                        ZStack {
                            standByTile { standByCalendar }.position(Self.left)
                            standByTile { standByClock }.position(Self.right)
                        }
                        .scaleEffect(stage == 0 ? 1 : 0.7, anchor: .top)
                        .offset(y: stage == 0 ? 0 : 10)
                        if stage == 1 {
                            Text("Customize")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 180, height: 46)
                                .background(Color.accentColor, in: Capsule())
                                .at(310, 246)
                        }
                        TouchCue(kind: stage == 0 ? .hold : .tap).at(stage == 0 ? 200 : 392, stage == 0 ? 160 : 256)
                    }
                }
            } else {
                ZStack {
                    standByTile { standByCalendar }.position(Self.left)
                    standByTile { standByClock }.position(Self.right)
                    TouchCue(kind: .hold).scaleEffect(1.2).at(210, 165)
                }
            }
        }
    }

    private var standByAdd: some View {
        MockStandByPhone {
            StageLoop(seconds: [2.0, 2.8]) { stage in
                ZStack {
                    standByTile(isEdited: true) { standByCalendar }
                        .jiggling(0, degrees: 0.8)
                        .position(Self.left)
                    standByTile(isEdited: true) { standByClock }.opacity(0.35).position(Self.right)
                    MockPill(symbol: "plus", isHighlighted: true).scaleEffect(1.2).at(78, 38)
                    if stage == 0 {
                        TouchCue(kind: .tap).scaleEffect(1.2).at(106, 72)
                    } else {
                        standBySheet.transition(.move(edge: .bottom))
                    }
                }
            }
        }
    }

    private var standBySheet: some View {
        HStack(spacing: 34) {
            MockWidget(width: 176, height: 176, cornerRadius: 28)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MockSpaceEyeIcon(size: 40)
                    Text("SpaceEye").font(.system(size: 22, weight: .semibold))
                }
                Text("Live Earth").font(.system(size: 30, weight: .bold))
                Label("Add Widget", systemImage: "plus.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 210, height: 50)
                    .background(Color.accentColor, in: Capsule())
                    .overlay(alignment: .trailing) { TouchCue(kind: .tap).offset(x: 20, y: 18) }
            }
        }
        .foregroundStyle(.white)
        .frame(width: 520, height: 262)
        .background(Color(white: 0.17), in: RoundedRectangle(cornerRadius: 38, style: .continuous))
        .at(326, 155)
    }

    private var standByDone: some View {
        MockStandByPhone {
            ZStack {
                MockWidget(width: Self.tile.width, height: Self.tile.height, cornerRadius: 34)
                    .scaleEffect(0.82)
                    .jiggling(0, degrees: 0.8)
                    .position(Self.left)
                standByTile(isEdited: true) { standByClock }.opacity(0.35).position(Self.right)
                MockPill(symbol: "plus").scaleEffect(1.2).at(78, 38)
                Group {
                    if system.hasStandByFaces {
                        MockPill(symbol: "checkmark", isHighlighted: true)
                    } else {
                        MockPill(title: "Done", isHighlighted: true)
                    }
                }
                .scaleEffect(1.2)
                .at(552, 38)
                TouchCue(kind: .tap).scaleEffect(1.2).at(588, 76)
            }
        }
    }
}
