// 저장하는 자료의 구조(SwiftData).
// 나중에 CloudKit 동기화를 켤 수 있도록 모든 값에 기본값을 두고, 관계는 비어 있을 수 있게 하고, unique 제약을 쓰지 않습니다.
import Foundation
import GalleryCore
import SwiftData

/// 미술관·갤러리·전시장
@Model
final class Place {
    var uuid: UUID = UUID()
    var name: String = ""
    var country: String = ""
    var city: String = ""
    var latitude: Double?
    var longitude: Double?
    var timeZoneID: String?
    var isFavorite: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \Exhibition.place) var exhibitions: [Exhibition]? = []
    @Relationship(deleteRule: .nullify, inverse: \Artwork.place) var artworks: [Artwork]? = []

    init(_ museum: Museum) { apply(museum) }

    func apply(_ museum: Museum) {
        name = museum.name
        country = museum.country
        city = museum.city
        latitude = museum.coordinate?.latitude
        longitude = museum.coordinate?.longitude
        timeZoneID = museum.timeZoneID
    }

    var coordinate: Coordinate? {
        guard let latitude, let longitude else { return nil }
        return Coordinate(latitude: latitude, longitude: longitude)
    }
    var museum: Museum { Museum(name: name, country: country, city: city, coordinate: coordinate, timeZoneID: timeZoneID) }
    var cityLine: String { [city, country].filter { !$0.isEmpty }.joined(separator: ", ") }
}

/// 기간이 정해진 전시회. 날짜는 UTC 자정으로 저장합니다.
@Model
final class Exhibition {
    var uuid: UUID = UUID()
    var title: String = ""
    var startDate: Date?
    var endDate: Date?
    var isFavorite: Bool = false
    var place: Place?
    @Relationship(deleteRule: .nullify, inverse: \Artwork.exhibition) var artworks: [Artwork]? = []

    init(title: String, startDate: Date?, endDate: Date?, place: Place?) {
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.place = place
    }
    var period: String { DateText.period(startDate, endDate) }
}

@Model
final class Artwork {
    var uuid: UUID = UUID()
    var takenAt: Date?
    var title: String = ""
    var artist: String = ""
    var year: String = ""
    var medium: String = ""
    var period: String = ""
    var about: String = ""
    var background: String = ""
    var backgroundSource: String = ""   // 위키백과 문서 주소. 출처 표시에 씁니다.
    var features: [String] = []
    var lookFor: [String] = []
    var parts: [String] = []           // 부분별 의미. 한 줄에 "부분: 뜻"
    var partsSource: String = ""       // 근거로 쓴 위키백과 문서 주소
    var labelText: String = ""
    var note: String = ""
    var isFavorite: Bool = false
    var isAIWritten: Bool = false     // 지금 설명이 자동으로 쓴 글인지(안내 문구용)
    // 자동으로 넣은 글의 사본. 지금 글이 이것과 같을 때만 다시 써도 됩니다. 조금이라도 다르면 직접 쓴 글입니다.
    var autoAbout: String = ""
    var autoFeatures: [String] = []
    var autoLookFor: [String] = []
    var autoParts: [String] = []
    var catalogID: String = ""         // 도감에서 찾은 작품이면 위키데이터 번호
    var isPart: Bool = false           // 그림의 일부만 찍은 사진으로 찾았는지
    @Attribute(.externalStorage) var wholePicture: Data?   // 그때 보여 줄 전체 그림(위키미디어 공용의 작은 그림)
    var place: Place?
    var exhibition: Exhibition?
    @Relationship(deleteRule: .cascade, inverse: \ArtPhoto.artwork) var photos: [ArtPhoto]? = []

    init(takenAt: Date?, place: Place?, exhibition: Exhibition?) {
        self.takenAt = takenAt
        self.place = place
        self.exhibition = exhibition
    }

    var displayTitle: String { title.isEmpty ? "제목 없는 작품" : title }
    var sortedPhotos: [ArtPhoto] { (photos ?? []).sorted { ($0.takenAt ?? .distantPast, $0.order) < ($1.takenAt ?? .distantPast, $1.order) } }
    var cover: ArtPhoto? { sortedPhotos.first { $0.kind == .art } ?? sortedPhotos.first }
    var day: String? { takenAt.map { dayKey($0, timeZoneID: place?.timeZoneID) } }

    var facts: ArtworkFacts {
        ArtworkFacts(country: place?.country ?? "", city: place?.city ?? "", placeID: place?.uuid, exhibitionID: exhibition?.uuid,
                     day: day, isFavorite: isFavorite,
                     searchText: [title, artist, year, medium, period, labelText, note, place?.name ?? "", place?.city ?? "", exhibition?.title ?? ""]
                        .joined(separator: " "))
    }

    /// 비어 있는 항목만 채웁니다. 직접 쓴 내용은 자동 기능이 덮어쓰지 않습니다.
    func fillEmpty(from label: ParsedLabel) {
        if title.isEmpty { title = label.title }
        if artist.isEmpty { artist = label.artist }
        if year.isEmpty { year = label.year }
        if medium.isEmpty { medium = label.medium }
    }

    /// 사용자가 확인하고 고른 작품으로 바꿉니다. 자동으로 넣은 글은 비워 새로 쓰게 하고, 직접 쓴 설명과 메모는 그대로 둡니다.
    func replace(with work: CatalogWork) {
        let hadWork = !catalogID.isEmpty && catalogID != work.id
        clearAutomaticText()
        title = work.fullTitle
        // 새 작품에 없는 항목은, 전에 고른 작품의 것이면 비우고 명판에서 읽은 것이면 남깁니다.
        func pick(_ new: String, _ old: String) -> String { new.isEmpty && !hadWork ? old : new }
        artist = pick(work.artist, artist)
        year = pick(work.year, year)
        medium = pick(work.medium, medium)
        period = pick(work.movement, period)
        fillEmpty(from: work)
    }

    /// 잘못 찾은 작품일 때: 도감에서 온 정보만 비웁니다.
    func forgetWork() {
        clearAutomaticText()
        title = ""
        artist = ""
        year = ""
        medium = ""
        period = ""
        catalogID = ""
        isPart = false
        wholePicture = nil
        fillEmpty(from: LabelParser.parse(labelText.components(separatedBy: "\n\n")[0])) // 명판에서 읽은 것은 다시 채웁니다.
    }

    private func clearAutomaticText() {
        if about == autoAbout { about = ""; autoAbout = ""; isAIWritten = false }
        if features == autoFeatures { features = []; autoFeatures = [] }
        if lookFor == autoLookFor { lookFor = []; autoLookFor = [] }
        if parts == autoParts { parts = []; autoParts = []; partsSource = "" }
        if !backgroundSource.isEmpty { background = ""; backgroundSource = "" }
    }

    func fillEmpty(from work: CatalogWork) {
        if title.isEmpty { title = work.fullTitle }
        if artist.isEmpty { artist = work.artist }
        if year.isEmpty { year = work.year }
        if medium.isEmpty { medium = work.medium }
        if period.isEmpty { period = work.movement }
        if about.isEmpty {
            about = work.factSentences
            autoAbout = about
            isAIWritten = !about.isEmpty
        }
        if catalogID != work.id { wholePicture = nil }
        catalogID = work.id
        isPart = work.isPart
    }
}

/// 사진 한 장에 대한 기록. 원본은 사진 보관함에 그대로 두고, 여기에는 찾아갈 주소와 작은 미리보기만 둡니다.
@Model
final class ArtPhoto {
    var uuid: UUID = UUID()
    var kindRaw: String = PhotoKind.art.rawValue
    var takenAt: Date?
    var order: Int = 0
    var localID: String?        // 이 아이폰에서의 사진 주소
    var cloudID: String?        // iCloud 사진을 쓰면 기기를 바꿔도 같은 주소
    var width: Int = 0
    var height: Int = 0
    @Attribute(.externalStorage) var preview: Data?
    var artwork: Artwork?

    init(draft: DraftPhoto, order: Int) {
        kindRaw = draft.kind.rawValue
        takenAt = draft.takenAt
        self.order = order
        localID = draft.assetID
        width = draft.width
        height = draft.height
        preview = draft.preview
    }

    var kind: PhotoKind {
        get { PhotoKind(rawValue: kindRaw) ?? .art }
        set { kindRaw = newValue.rawValue }
    }
    var fingerprint: PhotoFingerprint? { PhotoFingerprint(takenAt: takenAt, width: width, height: height) }
}

/// 사진 보관함에 적힌, 언제 어디서 찍었는지
struct PhotoShot: Sendable {
    var takenAt: Date
    var coordinate: Coordinate?
    var width: Int
    var height: Int
}

/// 사진 보관함을 이미 분석했다는 기록. 같은 사진을 다시 분석하지 않는 데 씁니다.
/// 시각과 위치는 그림·전시물과 그 명판에만 적습니다. 다른 사진은 주소와 "봤음"만 남습니다.
/// 기기마다 다른 정보라 나중에 동기화를 켜도 이것은 동기화하지 않습니다.
@Model
final class ScanRecord {
    var assetID: String = ""
    var modifiedAt: Date?
    var version: Int = 0
    var takenAt: Date?
    var latitude: Double?
    var longitude: Double?
    var width: Int = 0
    var height: Int = 0
    var kindRaw: String = PhotoKind.art.rawValue
    var looksLikeArt: Bool = false
    var isDismissed: Bool = false

    init(assetID: String) { self.assetID = assetID }

    /// 전시물이 아닌 사진: 다시 분석하지 않게 "봤음"만 남기고 언제 어디서 찍었는지는 지웁니다.
    func forget() {
        takenAt = nil
        latitude = nil
        longitude = nil
        width = 0
        height = 0
        kindRaw = PhotoKind.art.rawValue
        looksLikeArt = false
    }

    /// 기록을 지운 사진: 다시 제안하지 않으려고 주소와 종류만 남긴 것
    var isErased: Bool { isDismissed && takenAt == nil && (looksLikeArt || kindRaw == PhotoKind.label.rawValue) }

    func fill(_ shot: PhotoShot) {
        takenAt = shot.takenAt
        latitude = shot.coordinate?.latitude
        longitude = shot.coordinate?.longitude
        width = shot.width
        height = shot.height
    }

    var scanned: ScannedPhoto? {
        guard let takenAt else { return nil }
        let point = latitude.flatMap { lat in longitude.map { Coordinate(latitude: lat, longitude: $0) } }
        return ScannedPhoto(id: assetID, takenAt: takenAt, coordinate: point, kind: PhotoKind(rawValue: kindRaw) ?? .art, looksLikeArt: looksLikeArt)
    }
}
