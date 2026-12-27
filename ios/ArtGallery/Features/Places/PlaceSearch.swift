// Apple 지도(MapKit)로 미술관 찾기
import CoreLocation
import GalleryCore
import MapKit

enum PlaceSearch {
    static func byName(_ text: String) async throws -> [Museum] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = .pointOfInterest
        return try await MKLocalSearch(request: request).start().mapItems.compactMap(museum)
    }

    /// 어떤 위치 둘레의 미술관·박물관
    static func museums(around point: Coordinate, radius: CLLocationDistance) async throws -> [Museum] {
        let center = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
        let request = MKLocalPointsOfInterestRequest(center: center, radius: min(max(radius, 100), MKLocalPointsOfInterestRequest.maxRadius))
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.museum])
        do {
            return try await MKLocalSearch(request: request).start().mapItems.compactMap(museum)
                .sorted { point.meters(to: $0.coordinate!) < point.meters(to: $1.coordinate!) }
        } catch let error as MKError where error.code == .placemarkNotFound {
            return [] // 결과가 없을 때도 오류로 옵니다.
        }
    }

    private static func museum(_ item: MKMapItem) -> Museum? {
        guard let name = item.name else { return nil }
        let place = item.placemark
        return Museum(name: name, country: place.country ?? "", city: place.locality ?? place.administrativeArea ?? "",
                      coordinate: Coordinate(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude),
                      timeZoneID: item.timeZone?.identifier)
    }
}
