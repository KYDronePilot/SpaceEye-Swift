//
//  WidgetHints.swift
//  SpaceEye
//
//  What the gallery says about the widget: how to add it while there is none,
//  and that it worked once there is one.
//

import Foundation

enum WidgetHint: Equatable {
    /// There is no widget yet
    case add
    /// The first widget was just added
    case added
}

struct WidgetHints: Codable, Equatable {
    /// Whether the hint to add the widget was closed. The guide is still in Settings.
    private(set) var isAddClosed = false
    /// Whether there was no widget when the app last looked. Someone who had one all along isn't
    /// told that it was added.
    private(set) var awaitsWidget = false
    /// The hint to show. Not kept: it is found again when the app is opened.
    private(set) var shown: WidgetHint?

    private enum CodingKeys: CodingKey {
        case isAddClosed, awaitsWidget
    }

    /// The app looked how many widgets there are.
    mutating func update(widgetCount: Int) {
        if widgetCount == 0 {
            awaitsWidget = true
            shown = isAddClosed ? nil : .add
        } else if awaitsWidget {
            awaitsWidget = false
            shown = .added
        }
    }

    /// The person closed the hint.
    mutating func close() {
        if shown == .add { isAddClosed = true }
        shown = nil
    }

    /// The person left the app with the hint in sight. Being told once that it worked is enough.
    mutating func wasSeen() {
        if shown == .added { shown = nil }
    }

    // MARK: - Keeping it

    private static let key = "widgetHints"

    static func load(from defaults: UserDefaults = .standard) -> WidgetHints {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetHints.self, from: $0) } ?? WidgetHints()
    }

    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
