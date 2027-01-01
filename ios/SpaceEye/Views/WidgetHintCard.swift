//
//  WidgetHintCard.swift
//  SpaceEye
//
//  The card at the top of the gallery that helps with the widget.
//

import SwiftUI

struct WidgetHintCard: View {
    let hint: WidgetHint
    let showGuide: () -> Void
    let close: () -> Void

    var body: some View {
        content
            .overlay(alignment: .topTrailing) {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
    }

    @ViewBuilder
    private var content: some View {
        switch hint {
        case .add:
            Button(action: showGuide) {
                card(
                    symbol: "square.grid.2x2.fill", color: .accentColor, title: "Add the SpaceEye widget",
                    text: "See the Earth on your Home Screen and Lock Screen, always up to date.",
                    link: "How to Add the Widget"
                )
            }
            .buttonStyle(.plain)
        case .added:
            card(
                symbol: "checkmark.circle.fill", color: .green, title: "Widget added",
                text: "The widget shows the view you choose in SpaceEye. To give a widget a view of its own, touch and hold it and tap Edit Widget."
            )
            .accessibilityElement(children: .combine)
        }
    }

    private func card(
        symbol: String, color: Color, title: LocalizedStringKey, text: LocalizedStringKey, link: LocalizedStringKey? = nil
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    // Clear of the button that closes the card
                    .padding(.trailing, 24)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let link {
                    Text(link)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.top, 8)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

#Preview {
    VStack {
        WidgetHintCard(hint: .add, showGuide: {}, close: {})
        WidgetHintCard(hint: .added, showGuide: {}, close: {})
    }
    .padding()
    .preferredColorScheme(.dark)
}
