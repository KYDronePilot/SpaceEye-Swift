//
//  Components.swift
//  SpaceEyePlus
//
//  Pieces the pages of the window are built from.
//

import SwiftUI

// MARK: Buttons

/// Round button showing an icon.
struct IconButton<Icon: View>: View {
    /// What the button does, in words (read by VoiceOver, and shown as a tooltip)
    var label: String
    /// Width and height of the button
    var size: CGFloat = 28
    /// Whether the button is on a picture, which it must stand out from
    var isOnPicture = false
    var action: () -> Void
    @ViewBuilder var icon: () -> Icon

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            icon()
                .frame(width: size, height: size)
                .background(Circle().fill(background))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundColor(isOnPicture ? .white : .primary)
        .onHover { isHovered = $0 }
        .help(label)
        .accessibilityLabel(label)
    }

    private var background: Color {
        if isOnPicture {
            return Color.black.opacity(isHovered ? 0.8 : 0.58)
        }
        return Color.primary.opacity(isHovered ? 0.12 : 0)
    }
}

extension IconButton where Icon == AnyView {
    /// Make a button showing a symbol.
    init(
        systemName: String,
        label: String,
        size: CGFloat = 28,
        isOnPicture: Bool = false,
        action: @escaping () -> Void
    ) {
        self.init(label: label, size: size, isOnPicture: isOnPicture, action: action) {
            AnyView(
                Image(systemName: systemName)
                    .font(.system(size: size < 28 ? 11 : 13, weight: .semibold))
            )
        }
    }
}

/// Symbol that turns while something is under way.
struct SpinningSymbol: View {
    var systemName: String
    var isSpinning: Bool

    /// How long one turn takes (in seconds)
    private static let period = 0.9

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if isSpinning && !reduceMotion {
            TimelineView(.animation) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                let turn = time.truncatingRemainder(dividingBy: Self.period) / Self.period
                symbol.rotationEffect(.degrees(turn * 360))
            }
        } else {
            symbol
        }
    }

    private var symbol: some View {
        Image(systemName: systemName).font(.system(size: 13, weight: .semibold))
    }
}

// MARK: Pages

/// Top of a page other than the gallery: a button for going back, and the name of the page.
struct PageHeader: View {
    var title: String
    /// What the button for going back does, in words
    var backLabel = L("Back")
    var onBack: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            IconButton(systemName: "chevron.left", label: backLabel, action: onBack)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 12, leading: 10, bottom: 10, trailing: 12))
    }
}

/// Name of a group of settings, shown above it.
struct SectionLabel: View {
    var text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 16, leading: 28, bottom: 6, trailing: 28))
            .accessibilityAddTraits(.isHeader)
    }
}

/// Settings that belong together, as rows of one rounded box.
struct SettingsGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0, content: content)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.07))
            )
            .padding(.horizontal, 16)
    }
}

/// One setting in a group.
struct SettingsRow<Content: View>: View {
    /// Height of the row, unless what is in it needs more
    var minHeight: CGFloat = 40
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 10, content: content)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
    }
}

/// Line between two rows of a group.
struct RowDivider: View {
    var body: some View {
        Divider().padding(.leading, 12)
    }
}

/// Row of a group that is clicked as a whole, to go somewhere.
struct LinkRow: View {
    var title: String
    var action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            SettingsRow {
                Text(title)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(nsColor: .tertiaryLabelColor))
            }
            .background(Color.primary.opacity(isHovered ? 0.05 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

/// Name of a setting, with a line of small print under it.
struct RowText: View {
    var title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
            if let detail = detail {
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Small print under a group of settings, explaining it.
struct Footnote: View {
    var text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 6, leading: 28, bottom: 0, trailing: 28))
    }
}

// MARK: Choices side by side

/// A few choices side by side, of which one is picked.
///
/// As wide as the space it is given, with the choices sharing it equally. (SwiftUI's own
/// segmented picker is only ever as wide as its words.)
struct Segments<Value: Hashable>: View {
    /// What is being chosen, for those who can't see the control
    var label: String
    var options: [(value: Value, title: String)]
    @Binding var selection: Value

    var body: some View {
        SegmentedControl(
            label: label,
            titles: options.map(\.title),
            selectedIndex: Binding(
                get: { options.firstIndex { $0.value == selection } ?? -1 },
                set: { index in
                    if options.indices.contains(index) {
                        selection = options[index].value
                    }
                }
            )
        )
    }
}

/// The segmented control of macOS, made to fill the width it is given.
private struct SegmentedControl: NSViewRepresentable {
    var label: String
    var titles: [String]
    @Binding var selectedIndex: Int

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: titles,
            trackingMode: .selectOne,
            target: context.coordinator,
            action: #selector(Coordinator.selectionChanged(_:))
        )
        control.segmentDistribution = .fillEqually
        // Takes the width it is given, rather than the width its words need
        control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        control.setAccessibilityLabel(label)
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.parent = self
        if control.segmentCount != titles.count {
            control.segmentCount = titles.count
        }
        for (index, title) in titles.enumerated() where control.label(forSegment: index) != title {
            control.setLabel(title, forSegment: index)
        }
        if control.selectedSegment != selectedIndex {
            control.selectedSegment = selectedIndex
        }
    }

    final class Coordinator: NSObject {
        var parent: SegmentedControl

        init(_ parent: SegmentedControl) {
            self.parent = parent
        }

        @objc func selectionChanged(_ sender: NSSegmentedControl) {
            parent.selectedIndex = sender.selectedSegment
        }
    }
}

/// Control for choosing whether the app is light, dark, or as the system is. The choice is
/// saved, and the app changes, as soon as it is made.
struct ThemePicker: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Segments(
            label: L("Theme"),
            options: [
                (ThemeChoice.system, L("System")),
                (ThemeChoice.light, L("Light")),
                (ThemeChoice.dark, L("Dark"))
            ],
            selection: Binding(get: { model.theme }, set: model.setTheme)
        )
        .frame(width: 186)
    }
}

// MARK: Dialogs

/// Shows a dialog over a page, which is dimmed and can't be used while the dialog is open.
private struct DialogModifier<Dialog: View>: ViewModifier {
    var isPresented: Bool
    var onDismiss: () -> Void
    @ViewBuilder var dialog: () -> Dialog

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(!isPresented)
            .accessibilityHidden(isPresented)
            .overlay {
                if isPresented {
                    ZStack {
                        Color.black.opacity(0.4)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: onDismiss)
                        dialog()
                            .frame(width: 300)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color(nsColor: .windowBackgroundColor))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.12))
                            )
                            .shadow(color: .black.opacity(0.35), radius: 24, y: 8)
                            .accessibilityAddTraits(.isModal)
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.12), value: isPresented)
    }
}

extension View {
    /// Show a dialog over the view.
    ///
    /// - Parameters:
    ///   - isPresented: Whether the dialog is open
    ///   - onDismiss: Called when the user clicks outside of the dialog
    ///   - dialog: What is in the dialog
    func dialog<Dialog: View>(
        isPresented: Bool,
        onDismiss: @escaping () -> Void,
        @ViewBuilder dialog: @escaping () -> Dialog
    ) -> some View {
        modifier(DialogModifier(isPresented: isPresented, onDismiss: onDismiss, dialog: dialog))
    }
}

// MARK: Pictures

/// Picture of a view, filling whatever space it is given.
///
/// The picture of a full disk view is shown whole, with the Earth clear of the edge. Other
/// pictures fill the space.
struct ViewPicture: View {
    var image: NSImage
    /// Whether to show the whole picture, rather than filling the space with it
    var showWhole: Bool
    /// Space to leave above and below a picture that is shown whole
    var inset: CGFloat = 5

    var body: some View {
        GeometryReader { geometry in
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: showWhole ? .fit : .fill)
                .padding(.vertical, showWhole ? inset : 0)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
        .accessibilityHidden(true)
    }
}

/// Names of a satellite and one of its views, written over the bottom of a picture.
struct PictureLabel: View {
    var satelliteName: String
    var viewName: String
    /// Whether the label is on a large picture
    var isLarge = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(satelliteName)
                .font(.system(size: isLarge ? 12 : 10.5, weight: isLarge ? .medium : .semibold))
                .opacity(0.78)
            Text(viewName)
                .font(.system(size: isLarge ? 15 : 13, weight: .semibold))
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .foregroundColor(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(
            isLarge
                ? EdgeInsets(top: 30, leading: 14, bottom: 12, trailing: 14)
                : EdgeInsets(top: 24, leading: 10, bottom: 8, trailing: 10)
        )
        .background(
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.74)], startPoint: .top, endPoint: .bottom)
        )
        .allowsHitTesting(false)
    }
}

// MARK: Cursors

private struct CursorModifier: ViewModifier {
    var cursor: NSCursor

    @State private var isInside = false

    func body(content: Content) -> some View {
        content
            .onHover { inside in
                guard inside != isInside else {
                    return
                }
                isInside = inside
                if inside {
                    cursor.push()
                } else {
                    NSCursor.pop()
                }
            }
            .onDisappear {
                if isInside {
                    isInside = false
                    NSCursor.pop()
                }
            }
    }
}

extension View {
    /// Show a cursor while the pointer is over the view.
    func cursor(_ cursor: NSCursor) -> some View {
        modifier(CursorModifier(cursor: cursor))
    }
}
