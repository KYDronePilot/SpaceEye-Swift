//
//  CropFrame.swift
//  SpaceEye
//
//  An image with a rectangle on it that is dragged to choose part of the
//  image, and the part of an image that a widget would show.
//

import SwiftUI

/// An image with an adjustable rectangle on it. Fills the space it is given, which should have the
/// shape of the image.
struct CropFrame: View {
    let image: UIImage
    @Binding var crop: CropRegion

    /// The region as it was when the drag that is under way started
    @State private var dragStart: CropRegion?

    /// A handle of the rectangle, and where on the rectangle it is as fractions of its size
    private struct HandlePosition: Identifiable {
        let handle: CropRegion.Handle
        let x: CGFloat
        let y: CGFloat

        var id: Int { handle.rawValue }

        /// Whether it is on a corner, where the two edges are dragged together
        var isCorner: Bool { x != 0.5 && y != 0.5 }
    }

    // The corners come last, which puts them on top where the rectangle is small
    private static let handles = [
        HandlePosition(handle: .top, x: 0.5, y: 0), HandlePosition(handle: .bottom, x: 0.5, y: 1),
        HandlePosition(handle: .left, x: 0, y: 0.5), HandlePosition(handle: .right, x: 1, y: 0.5),
        HandlePosition(handle: [.top, .left], x: 0, y: 0), HandlePosition(handle: [.top, .right], x: 1, y: 0),
        HandlePosition(handle: [.bottom, .left], x: 0, y: 1), HandlePosition(handle: [.bottom, .right], x: 1, y: 1),
    ]

    /// Width and height of the area a handle is grabbed by
    private static let touchSize: CGFloat = 44

    /// How far outside of the rectangle the middle of that area is, which leaves room to grab the
    /// rectangle itself when it is small
    private static let touchOffset: CGFloat = 13

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let rectangle = crop.rect(in: size)
            ZStack(alignment: .topLeading) {
                Image(uiImage: image)
                    .resizable()
                    .frame(width: size.width, height: size.height)
                    .overlay {
                        // Everything outside of the rectangle is darkened
                        Path { path in
                            path.addRect(CGRect(origin: .zero, size: size))
                            path.addRect(rectangle)
                        }
                        .fill(.black.opacity(0.6), style: FillStyle(eoFill: true))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)

                Rectangle()
                    .strokeBorder(.white.opacity(0.9), lineWidth: 1)
                    .background { Thirds().stroke(.white.opacity(0.25), lineWidth: 1) }
                    .contentShape(Rectangle())
                    .frame(width: rectangle.width, height: rectangle.height)
                    .offset(x: rectangle.minX, y: rectangle.minY)
                    .gesture(drag(.move, in: size))
                    .modifier(CropAccessibility(crop: $crop))

                ForEach(Self.handles) { position in
                    Circle()
                        .fill(.white)
                        .frame(width: position.isCorner ? 14 : 10, height: position.isCorner ? 14 : 10)
                        .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
                        // The dot stays on the rectangle, the area around it is moved outward
                        .offset(x: (0.5 - position.x) * 2 * Self.touchOffset, y: (0.5 - position.y) * 2 * Self.touchOffset)
                        .frame(width: Self.touchSize, height: Self.touchSize)
                        .contentShape(Rectangle())
                        .offset(
                            x: rectangle.minX + position.x * rectangle.width - Self.touchSize / 2
                                - (0.5 - position.x) * 2 * Self.touchOffset,
                            y: rectangle.minY + position.y * rectangle.height - Self.touchSize / 2
                                - (0.5 - position.y) * 2 * Self.touchOffset
                        )
                        .gesture(drag(position.handle, in: size))
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func drag(_ handle: CropRegion.Handle, in size: CGSize) -> some Gesture {
        // Measured against the screen, as the rectangle moves along with the finger
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                guard size.width > 0, size.height > 0 else { return }
                let start = dragStart ?? crop
                dragStart = start
                crop = start.dragged(
                    handle, dx: value.translation.width / size.width, dy: value.translation.height / size.height
                )
            }
            .onEnded { _ in dragStart = nil }
    }
}

/// Lets the rectangle be moved and resized with VoiceOver, where nothing can be dragged.
private struct CropAccessibility: ViewModifier {
    @Binding var crop: CropRegion

    /// How far an action moves the region, as a fraction of the image
    private static let step = 0.05

    func body(content: Content) -> some View {
        content
            .accessibilityElement()
            .accessibilityLabel("Region to Show")
            .accessibilityAction(named: "Move Up") { crop = crop.dragged(.move, dx: 0, dy: -Self.step) }
            .accessibilityAction(named: "Move Down") { crop = crop.dragged(.move, dx: 0, dy: Self.step) }
            .accessibilityAction(named: "Move Left") { crop = crop.dragged(.move, dx: -Self.step, dy: 0) }
            .accessibilityAction(named: "Move Right") { crop = crop.dragged(.move, dx: Self.step, dy: 0) }
            .accessibilityAction(named: "Make Larger") { crop = crop.scaled(by: 1.2) }
            .accessibilityAction(named: "Make Smaller") { crop = crop.scaled(by: 1 / 1.2) }
    }
}

/// Lines that divide a rectangle into thirds, across and down.
private struct Thirds: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for third in 1...2 {
            let x = rect.minX + rect.width * CGFloat(third) / 3
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            let y = rect.minY + rect.height * CGFloat(third) / 3
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}

/// What a widget of a size shows of a region of an image.
struct CroppedWidget: View {
    let image: UIImage
    let crop: CropRegion
    let size: CGSize

    var body: some View {
        let imageRatio = image.size.height > 0 ? image.size.width / image.size.height : 1
        let region = crop.grown(toAspectRatio: size.width / size.height, imageAspectRatio: imageRatio)
        let whole = CGSize(width: size.width / region.width, height: size.height / region.height)
        Image(uiImage: image)
            .resizable()
            .frame(width: whole.width, height: whole.height)
            .offset(x: -region.x * whole.width, y: -region.y * whole.height)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: size.height * 0.15, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: size.height * 0.15, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
            }
            // Clipping only hides the rest of the image, which would still take touches meant for
            // whatever it reaches over. For a small region it reaches over the whole page.
            .allowsHitTesting(false)
    }
}
