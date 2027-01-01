//
//  EarthWidgetIntent.swift
//  SpaceEyeWidget
//
//  What can be chosen for a widget when it is edited: the view of the Earth
//  it shows, and whether the name of the view is shown with it.
//

import AppIntents
import WidgetKit

/// A view of the Earth, as a choice in the settings of a widget.
struct ViewEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "View"
    static var defaultQuery = ViewEntityQuery()

    /// ID of the choice that stands for whichever view is chosen in the app
    static let followAppID = -1

    /// The choice that makes a widget show whichever view is chosen in the app
    static let followApp = ViewEntity(id: followAppID, name: String(localized: "Chosen in SpaceEye"), satelliteName: nil)

    let id: Int
    let name: String
    let satelliteName: String?

    var displayRepresentation: DisplayRepresentation {
        if let satelliteName {
            return DisplayRepresentation(title: "\(name)", subtitle: "\(satelliteName)")
        }
        return DisplayRepresentation(title: "\(name)")
    }

    init(id: Int, name: String, satelliteName: String?) {
        self.id = id
        self.name = name
        self.satelliteName = satelliteName
    }

    init(_ view: EarthView) {
        self.init(id: view.id, name: view.name, satelliteName: view.satelliteName)
    }
}

struct ViewEntityQuery: EntityQuery {
    func entities(for identifiers: [Int]) async throws -> [ViewEntity] {
        let config = SatelliteConfigStore.cached()
        let customViews = CustomViewStore.all()
        return identifiers.compactMap { id in
            if id == ViewEntity.followAppID {
                return .followApp
            }
            // A view that is no longer there is dropped, which makes the widget show the view
            // chosen in the app
            return config.earthView(withID: id, customViews: customViews).map(ViewEntity.init)
        }
    }

    func suggestedEntities() async throws -> IntentItemCollection<ViewEntity> {
        let config = await SatelliteConfigStore.current()
        var sections = [IntentItemSection<ViewEntity>(items: [IntentItem(ViewEntity.followApp)])]
        let customViews = CustomViewStore.all()
        let customItems = customViews
            .compactMap { config.earthView(withID: $0.id, customViews: customViews) }
            .map { IntentItem(ViewEntity($0)) }
        if !customItems.isEmpty {
            sections.append(IntentItemSection("Your Views", items: customItems))
        }
        for (satellite, views) in config.earthViews where !views.isEmpty {
            sections.append(IntentItemSection("\(satellite.name)", items: views.map { IntentItem(ViewEntity($0)) }))
        }
        return IntentItemCollection(sections: sections)
    }

    func defaultResult() async -> ViewEntity? {
        .followApp
    }
}

struct EarthWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Earth View"
    static var description = IntentDescription("Choose the view of the Earth the widget shows.")

    @Parameter(title: "View")
    var view: ViewEntity?

    @Parameter(title: "Show Name and Time", default: false)
    var showsCaption: Bool

    /// The view the widget is set to, or nil if it shows the one chosen in the app
    var chosenViewID: Int? {
        guard let view, view.id != ViewEntity.followAppID else { return nil }
        return view.id
    }
}
