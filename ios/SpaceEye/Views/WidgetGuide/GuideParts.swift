//
//  GuideParts.swift
//  SpaceEye
//
//  What the mockups in the widget guide are made of: the iPhone, its icons
//  and buttons, the widget, and the finger that shows what to tap.
//

import SwiftUI

// MARK: - What the mockups are told

/// The image the widgets in the mockups show: that of the chosen view.
struct GuideEarth {
    var image: UIImage?
    var scaling = ScalingOption.fit

    /// The image that ships with the app, for before there is another
    static let bundled: UIImage? = Bundle.main.url(forResource: "PlaceholderEarth", withExtension: "jpg")
        .flatMap { UIImage(contentsOfFile: $0.path) }
}

private struct GuideEarthKey: EnvironmentKey {
    static let defaultValue = GuideEarth()
}

private struct GuidePageShownKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var guideEarth: GuideEarth {
        get { self[GuideEarthKey.self] }
        set { self[GuideEarthKey.self] = newValue }
    }

    /// Whether the page of the guide a mockup is on is the one that is shown. Others don't move.
    var isGuidePageShown: Bool {
        get { self[GuidePageShownKey.self] }
        set { self[GuidePageShownKey.self] = newValue }
    }
}

// MARK: - The iPhone

/// The upper or lower part of an iPhone, fading out where it is cut off. What is on its screen
/// is laid out in points of a real iPhone, and scaled to the space there is.
struct MockPhone<Screen: View>: View {
    enum Part { case top, bottom }

    /// The part of the screen that is shown
    static var screenSize: CGSize { CGSize(width: 402, height: 480) }

    private let part: Part
    private let screen: Screen

    init(_ part: Part, @ViewBuilder screen: () -> Screen) {
        self.part = part
        self.screen = screen()
    }

    private let bezel: CGFloat = 12

    private func shape(radius: CGFloat) -> UnevenRoundedRectangle {
        let top = part == .top ? radius : 0
        let bottom = part == .bottom ? radius : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top,
            style: .continuous
        )
    }

    var body: some View {
        let size = Self.screenSize
        ScaledCanvas(size: CGSize(width: size.width + bezel * 2, height: size.height + bezel)) {
            screen
                .frame(width: size.width, height: size.height)
                .overlay(alignment: .top) {
                    if part == .top {
                        Capsule().fill(.black).frame(width: 118, height: 34).padding(.top, 13)
                    }
                }
                .clipShape(shape(radius: 52))
                .padding(.horizontal, bezel)
                .padding(part == .top ? .top : .bottom, bezel)
                .background(Color.black)
                .clipShape(shape(radius: 64))
                .overlay {
                    shape(radius: 64).strokeBorder(phoneEdge, lineWidth: 3)
                }
                .mask {
                    LinearGradient(
                        stops: [.init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                        startPoint: part == .top ? .top : .bottom, endPoint: part == .top ? .bottom : .top
                    )
                }
        }
    }
}

/// An iPhone set down on its side, with a charging cable in it.
struct MockStandByPhone<Screen: View>: View {
    static var screenSize: CGSize { CGSize(width: 620, height: 286) }

    @ViewBuilder var screen: Screen

    private let bezel: CGFloat = 12

    var body: some View {
        let size = Self.screenSize
        let phone = CGSize(width: size.width + bezel * 2, height: size.height + bezel * 2)
        let canvas = CGSize(width: phone.width + 96, height: phone.height + 26)
        ScaledCanvas(size: canvas) {
            ZStack(alignment: .topLeading) {
                // What the iPhone stands on
                Capsule()
                    .fill(LinearGradient(
                        colors: [.clear, Color(white: 0.34), Color(white: 0.34), .clear], startPoint: .leading, endPoint: .trailing
                    ))
                    .frame(width: canvas.width, height: 5)
                    .offset(y: phone.height + 1)

                Path { path in
                    path.move(to: CGPoint(x: phone.width, y: phone.height / 2))
                    path.addLine(to: CGPoint(x: phone.width + 34, y: phone.height / 2))
                    path.addQuadCurve(
                        to: CGPoint(x: phone.width + 66, y: phone.height / 2 + 40),
                        control: CGPoint(x: phone.width + 66, y: phone.height / 2)
                    )
                    path.addLine(to: CGPoint(x: phone.width + 66, y: phone.height))
                }
                .stroke(Color(white: 0.78), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(white: 0.9))
                    .frame(width: 34, height: 26)
                    .offset(x: phone.width - 2, y: phone.height / 2 - 13)
                Image(systemName: "bolt.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.green)
                    .offset(x: phone.width + 24, y: phone.height / 2 - 70)

                screen
                    .frame(width: size.width, height: size.height)
                    .background(Color(white: 0.04))
                    .overlay(alignment: .leading) {
                        Capsule().fill(.black).frame(width: 28, height: 94).padding(.leading, 14)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
                    .padding(bezel)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 58, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 58, style: .continuous).strokeBorder(phoneEdge, lineWidth: 3)
                    }
            }
        }
    }
}

/// The metal edge of an iPhone
private let phoneEdge = LinearGradient(
    colors: [Color(white: 0.62), Color(white: 0.36)], startPoint: .topLeading, endPoint: .bottomTrailing
)

/// Content laid out at a fixed size, scaled to fit the space there is.
private struct ScaledCanvas<Content: View>: View {
    let size: CGSize
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / size.width, geometry.size.height / size.height)
            content
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale)
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        // The mockups are pictures: their text keeps its size
        .dynamicTypeSize(.large)
    }
}

// MARK: - Movement

/// Goes through the stages of a mockup over and over, while its page is shown.
struct StageLoop<Content: View>: View {
    /// How long each stage is shown, in seconds
    let seconds: [Double]
    @ViewBuilder let content: (Int) -> Content

    @Environment(\.isGuidePageShown) private var isShown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = 0

    var body: some View {
        // The last stage has everything there is to see
        content(reduceMotion ? seconds.count - 1 : stage)
            .task(id: isShown && !reduceMotion) {
                stage = 0
                guard isShown, !reduceMotion else { return }
                while !Task.isCancelled {
                    for (index, duration) in seconds.enumerated() {
                        withAnimation(.snappy(duration: 0.45)) { stage = index }
                        try? await Task.sleep(for: .seconds(duration))
                        if Task.isCancelled { return }
                    }
                }
            }
    }
}

/// Where to tap, or to touch and hold.
struct TouchCue: View {
    enum Kind { case tap, hold }

    let kind: Kind

    @Environment(\.isGuidePageShown) private var isShown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if isShown, !reduceMotion {
            switch kind {
            case .tap:
                finger.phaseAnimator([0, 1, 2]) { finger, phase in
                    finger
                        .scaleEffect(phase == 1 ? 0.8 : 1)
                        .background {
                            Circle()
                                .stroke(.white, lineWidth: 3)
                                .scaleEffect(phase == 2 ? 1.9 : 0.8)
                                .opacity(phase == 1 ? 0.9 : 0)
                        }
                } animation: { phase in
                    switch phase {
                    case 1: return .easeIn(duration: 0.3).delay(0.4)
                    case 2: return .easeOut(duration: 0.5)
                    default: return .linear(duration: 0.1)
                    }
                }
            case .hold:
                finger.phaseAnimator([0, 1, 2]) { finger, phase in
                    finger
                        .scaleEffect(phase == 0 ? 1 : 0.86)
                        .overlay { ring(filled: phase == 0 ? 0 : 1).opacity(phase == 2 ? 0 : 1) }
                } animation: { phase in
                    switch phase {
                    case 1: return .linear(duration: 1.4).delay(0.3)
                    case 2: return .easeOut(duration: 0.5)
                    default: return .linear(duration: 0.1)
                    }
                }
            }
        } else {
            finger.overlay {
                if kind == .hold { ring(filled: 0.7) }
            }
        }
    }

    private var finger: some View {
        Circle()
            .fill(.white.opacity(0.55))
            .overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }
            .frame(width: 48, height: 48)
            .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
    }

    private func ring(filled: CGFloat) -> some View {
        Circle()
            .trim(from: 0, to: filled)
            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .frame(width: 72, height: 72)
    }
}

private struct Jiggle: ViewModifier {
    /// Tells the icons apart, so they don't all move as one
    let seed: Int
    /// How far to turn, in degrees
    let degrees: Double

    @Environment(\.isGuidePageShown) private var isShown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let angle = seed.isMultiple(of: 2) ? degrees : -degrees
        if isShown, !reduceMotion {
            content.phaseAnimator([angle, -angle]) { content, angle in
                content.rotationEffect(.degrees(angle))
            } animation: { _ in
                .easeInOut(duration: 0.13 + Double(seed % 4) * 0.012)
            }
        } else {
            content.rotationEffect(.degrees(angle))
        }
    }
}

extension View {
    /// Move the way icons and widgets do while the Home Screen is edited.
    func jiggling(_ seed: Int, degrees: Double = 1.6) -> some View {
        modifier(Jiggle(seed: seed, degrees: degrees))
    }

    func at(_ x: CGFloat, _ y: CGFloat) -> some View {
        position(x: x, y: y)
    }
}

// MARK: - Things on the screen

struct MockWallpaper: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.16, green: 0.26, blue: 0.52), Color(red: 0.07, green: 0.1, blue: 0.24)],
            startPoint: .top, endPoint: .bottom
        )
        // On top rather than beside it, so the circles don't make the screen any larger
        .overlay {
            Circle()
                .fill(Color(red: 0.2, green: 0.55, blue: 0.62).opacity(0.55))
                .frame(width: 420, height: 420)
                .blur(radius: 70)
                .offset(x: -170, y: 190)
        }
        .overlay {
            Circle()
                .fill(Color(red: 0.45, green: 0.4, blue: 0.85).opacity(0.45))
                .frame(width: 300, height: 300)
                .blur(radius: 70)
                .offset(x: 170, y: -150)
        }
        .clipped()
    }
}

/// The clock and the battery at the top of the screen.
struct MockStatusBar: View {
    var body: some View {
        HStack {
            Text(verbatim: "9:41").font(.system(size: 17, weight: .semibold))
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "wifi")
                Image(systemName: "battery.100")
            }
            .font(.system(size: 16, weight: .medium))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 44)
        .frame(width: 402)
    }
}

/// Any app: which one doesn't matter.
struct MockAppIcon: View {
    let index: Int
    var isEdited = false

    private static let colors: [Color] = [
        Color(red: 0.98, green: 0.62, blue: 0.4), Color(red: 0.45, green: 0.8, blue: 0.62),
        Color(red: 0.96, green: 0.8, blue: 0.42), Color(red: 0.62, green: 0.66, blue: 0.96),
        Color(red: 0.5, green: 0.76, blue: 0.95), Color(red: 0.93, green: 0.56, blue: 0.68),
        Color(red: 0.72, green: 0.76, blue: 0.84), Color(red: 0.66, green: 0.85, blue: 0.5),
    ]

    var body: some View {
        RoundedRectangle(cornerRadius: 15, style: .continuous)
            .fill(Self.colors[index % Self.colors.count].opacity(0.8).gradient)
            .frame(width: 64, height: 64)
            .overlay(alignment: .topLeading) {
                if isEdited { MockRemoveBadge().offset(x: -9, y: -9) }
            }
    }
}

struct MockRemoveBadge: View {
    var body: some View {
        Image(systemName: "minus")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: 24, height: 24)
            .background(Color(white: 0.8), in: Circle())
    }
}

/// The icon of SpaceEye.
struct MockSpaceEyeIcon: View {
    let size: CGFloat

    private static let icon: UIImage? = {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        let files = primary?["CFBundleIconFiles"] as? [String]
        return files?.last.flatMap { UIImage(named: $0) }
    }()

    var body: some View {
        Group {
            if let icon = Self.icon {
                Image(uiImage: icon).resizable()
            } else {
                Image("AppLogo").resizable()
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.235, style: .continuous))
    }
}

/// The SpaceEye widget, with the view that is chosen in the app.
struct MockWidget: View {
    let width: CGFloat
    let height: CGFloat
    var cornerRadius: CGFloat = 26

    @Environment(\.guideEarth) private var earth

    var body: some View {
        // The image that ships with the app is a full disk
        let fits = earth.image == nil || earth.scaling == .fit
        Color.black
            .overlay {
                if let image = earth.image ?? GuideEarth.bundled {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: fits ? .fit : .fill)
                        .padding(fits ? 6 : 0)
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
            }
    }
}

/// A SpaceEye widget of the Lock Screen, in a single color.
struct MockLockScreenWidget: View {
    var isWide = false

    @Environment(\.guideEarth) private var earth

    var body: some View {
        HStack(spacing: 8) {
            Color.clear
                .overlay {
                    if let image = earth.image ?? GuideEarth.bundled {
                        Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
                    }
                }
                .frame(width: 58, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: isWide ? 8 : 29, style: .continuous))
                .grayscale(1)
                .brightness(0.12)
            if isWide {
                VStack(alignment: .leading, spacing: 6) {
                    Capsule().frame(width: 72, height: 9)
                    Capsule().frame(width: 58, height: 7).opacity(0.6)
                    Capsule().frame(width: 44, height: 7).opacity(0.6)
                }
                .foregroundStyle(.white.opacity(0.9))
            }
        }
        .frame(width: isWide ? 158 : 72, height: 72)
    }
}

/// A button at the top of the screen, such as Edit or Done.
struct MockPill: View {
    var title: LocalizedStringKey?
    var symbol: String?
    var isHighlighted = false

    var body: some View {
        Group {
            if let title {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .padding(.horizontal, 18)
                    .frame(height: 36)
                    .background(background, in: Capsule())
            } else if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 42, height: 42)
                    .background(background, in: Circle())
            }
        }
        .foregroundStyle(.white)
    }

    private var background: Color {
        isHighlighted ? Color.accentColor : Color.white.opacity(0.22)
    }
}
