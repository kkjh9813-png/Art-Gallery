import Foundation

public struct Coordinate: Codable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public func meters(to other: Coordinate) -> Double {
        let radians = Double.pi / 180
        var deltaLongitude = other.longitude - longitude
        if deltaLongitude > 180 { deltaLongitude -= 360 }
        if deltaLongitude < -180 { deltaLongitude += 360 }
        let x = deltaLongitude * radians * cos((latitude + other.latitude) / 2 * radians)
        let y = (other.latitude - latitude) * radians
        return (x * x + y * y).squareRoot() * 6_371_000
    }
}

/// 지도에서 가까이 있는 핀을 하나로 합칩니다. radius는 화면에 보이는 범위에 맞춘 각도입니다.
public func clusterPins<Pin>(_ pins: [Pin], radius: Double, at coordinate: (Pin) -> Coordinate) -> [[Pin]] {
    var clusters: [(center: Coordinate, pins: [Pin])] = []
    for pin in pins {
        let point = coordinate(pin)
        // 위도가 높을수록 화면에서 경도 1도의 폭이 상대적으로 넓어 보이므로 보정합니다.
        let scale = max(cos(point.latitude * .pi / 180), 0.1)
        if let index = clusters.firstIndex(where: {
            abs($0.center.latitude - point.latitude) <= radius * scale && abs($0.center.longitude - point.longitude) <= radius
        }) {
            clusters[index].pins.append(pin)
        } else {
            clusters.append((point, [pin]))
        }
    }
    return clusters.map(\.pins)
}
