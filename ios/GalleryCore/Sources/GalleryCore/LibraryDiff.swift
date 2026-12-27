import Foundation

/// 사진 보관함에 지금 있는 사진의 최소 정보
public struct AssetStamp: Hashable, Sendable {
    public var id: String
    public var modifiedAt: Date?
    public init(id: String, modifiedAt: Date?) {
        self.id = id
        self.modifiedAt = modifiedAt
    }
}

/// 지난 분석 기록과 비교해 새로 분석할 사진만 골라냅니다.
public struct LibraryDiff: Equatable, Sendable {
    public var toAnalyze: [String] = []
    public var gone: [String] = []

    /// - Parameters:
    ///   - known: 사진 id → (분석 당시 수정 시각, 분석 버전)
    ///   - version: 분석 방법의 버전. 규칙을 크게 바꿔 다시 분석하고 싶을 때만 올립니다.
    public init(current: [AssetStamp], known: [String: (modifiedAt: Date?, version: Int)], version: Int) {
        for stamp in current {
            if let old = known[stamp.id], old.version == version, old.modifiedAt == stamp.modifiedAt { continue }
            toAnalyze.append(stamp.id)
        }
        let present = Set(current.map(\.id))
        gone = known.keys.filter { !present.contains($0) }.sorted()
    }
}

/// 사진 id가 바뀌어도(기기 교체 등) 같은 사진인지 알아보는 지문
public struct PhotoFingerprint: Hashable, Sendable {
    public var second: Int
    public var width: Int
    public var height: Int
    public init?(takenAt: Date?, width: Int, height: Int) {
        guard let takenAt, width > 0, height > 0 else { return nil }
        second = Int(takenAt.timeIntervalSince1970.rounded(.down))
        self.width = width
        self.height = height
    }
}

/// 지문이 정확히 한 장과 맞을 때만 연결합니다. 연속 촬영처럼 헷갈리면 연결하지 않습니다.
public func relink(missing: [String: PhotoFingerprint], candidates: [String: PhotoFingerprint]) -> [String: String] {
    let candidateIDs = Dictionary(grouping: candidates.keys) { candidates[$0]! }
    let missingCount = Dictionary(grouping: missing.values) { $0 }.mapValues(\.count)
    return missing.compactMapValues { fingerprint in
        guard missingCount[fingerprint] == 1, let ids = candidateIDs[fingerprint], ids.count == 1 else { return nil }
        return ids[0]
    }
}
