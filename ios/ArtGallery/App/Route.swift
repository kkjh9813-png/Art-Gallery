// 화면 이동 주소. 어디서든 NavigationLink(value: Route.place(...))처럼 쓰면 같은 화면이 열립니다.
import SwiftUI

enum Route: Hashable {
    case artwork(Artwork), place(Place), exhibition(Exhibition), visit(Visit), artist(String)

    private var key: String {
        switch self {
        case .artwork(let item): "artwork|\(item.uuid)"
        case .place(let item): "place|\(item.uuid)"
        case .exhibition(let item): "exhibition|\(item.uuid)"
        case .visit(let item): "visit|\(item.id)"
        case .artist(let name): "artist|\(name)"
        }
    }
    static func == (a: Route, b: Route) -> Bool { a.key == b.key }
    func hash(into hasher: inout Hasher) { hasher.combine(key) }
}

extension View {
    func galleryDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .artwork(let item): ArtworkDetailView(artwork: item)
            case .place(let item): PlaceDetailView(place: item)
            case .exhibition(let item): ExhibitionDetailView(exhibition: item)
            case .visit(let item): VisitDetailView(visit: item)
            case .artist(let name): ArtistDetailView(name: name)
            }
        }
    }
}
