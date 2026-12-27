import Foundation

/// 사진의 종류
public enum PhotoKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case art, label, detail
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .art: "작품"
        case .label: "명판"
        case .detail: "추가 컷"
        }
    }
}

/// 기기 안의 Vision이 사진에서 읽어 낸 값
public struct PhotoSignals: Equatable, Sendable {
    /// 글자 영역이 사진에서 차지하는 비율(0~1)
    public var textCoverage: Double
    /// 글자 영역의 개수
    public var textRegions: Int
    /// 그림·조각·미술관으로 보이는 정도(0~1)
    public var artScore: Double
    public init(textCoverage: Double, textRegions: Int, artScore: Double) {
        self.textCoverage = textCoverage
        self.textRegions = textRegions
        self.artScore = artScore
    }
}

/// 작품·명판·추가 컷을 가르는 기준. 잘못 나누는 일이 잦으면 이 숫자들을 조정합니다.
public enum PhotoClassifier {
    public static let labelCoverage = 0.05
    public static let labelRegions = 4
    public static let artThreshold = 0.25
    /// 이 거리보다 가까우면 같은 작품으로 봅니다(0이면 같은 사진).
    public static let sameArtworkDistance = 0.45
    public static let sameArtworkSeconds: TimeInterval = 120

    /// 작품 옆에 명판이 작게 함께 찍힌 사진은 글자 비율이 낮아 작품으로 남습니다.
    public static func kind(for signals: PhotoSignals) -> PhotoKind {
        signals.textRegions >= labelRegions && signals.textCoverage >= labelCoverage ? .label : .art
    }

    public static func looksLikeArt(_ signals: PhotoSignals) -> Bool { signals.artScore >= artThreshold }

    /// 바로 앞 작품과 거의 같은 장면을 금방 다시 찍었으면 추가 컷입니다.
    public static func isDetail(distance: Double, seconds: TimeInterval) -> Bool {
        abs(seconds) <= sameArtworkSeconds && distance <= sameArtworkDistance
    }
}

/// 찍은 순서대로 "작품 + 그 작품의 명판·추가 컷"을 한 묶음으로 만듭니다.
public func bundlePhotos<Photo>(_ photos: [Photo], kind: (Photo) -> PhotoKind) -> [[Photo]] {
    var bundles: [[Photo]] = []
    var waiting: [Photo] = [] // 첫 작품보다 먼저 찍은 명판은 그 작품에 붙입니다.
    for photo in photos {
        if kind(photo) == .art {
            bundles.append(waiting + [photo])
            waiting = []
        } else if bundles.isEmpty {
            waiting.append(photo)
        } else {
            bundles[bundles.count - 1].append(photo)
        }
    }
    if !waiting.isEmpty { bundles.append(waiting) }
    return bundles
}
