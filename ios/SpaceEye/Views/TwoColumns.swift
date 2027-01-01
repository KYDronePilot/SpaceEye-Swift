//
//  TwoColumns.swift
//  SpaceEye
//
//  A grid of two columns, which the views in it share equally.
//
//  Unlike a LazyVGrid it always has all of its views. A lazy grid guesses the
//  height of what is out of sight, and guesses again when a refresh ends. That
//  change of height stops a list that was pulled down on its way back up, and
//  leaves it hanging there.
//

import SwiftUI

struct TwoColumns: Layout {
    var spacing: CGFloat = 12

    private func columnWidth(in width: CGFloat) -> CGFloat {
        max(0, (width - spacing) / 2)
    }

    /// Height of each row: that of the taller of its two views
    private func rowHeights(_ subviews: Subviews, columnWidth: CGFloat) -> [CGFloat] {
        stride(from: 0, to: subviews.count, by: 2).map { first in
            subviews[first..<min(first + 2, subviews.count)]
                .map { $0.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height }
                .max() ?? 0
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let heights = rowHeights(subviews, columnWidth: columnWidth(in: width))
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columnWidth = columnWidth(in: bounds.width)
        var y = bounds.minY
        for (row, height) in rowHeights(subviews, columnWidth: columnWidth).enumerated() {
            for (column, subview) in subviews.dropFirst(row * 2).prefix(2).enumerated() {
                // `place` takes care of languages written from right to left
                subview.place(
                    at: CGPoint(x: bounds.minX + CGFloat(column) * (columnWidth + spacing), y: y),
                    proposal: ProposedViewSize(width: columnWidth, height: height)
                )
            }
            y += height + spacing
        }
    }
}
