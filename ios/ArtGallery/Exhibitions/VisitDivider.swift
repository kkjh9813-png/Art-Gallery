// 찾은 작품과 명판·안내판을 보고 한 묶음을 상설 전시와 특별전으로 나눕니다. 규칙은 GalleryCore의 VisitSplit에 있습니다.
import Foundation
import GalleryCore
import SwiftData
import SwiftUI

/// 작품과 명판에서 상설·특별전을 가를 단서를 모읍니다.
struct ShowClues {
    var museum: Museum?
    /// 이 미술관 소장품과 그 작가들
    var owned: Set<String> = []
    var artists: [CatalogArtist] = []
    /// 작품 번호 → 출품된 전시회 번호
    var shown: [String: Set<String>] = [:]

    @MainActor static func load(for museum: Museum?, from catalog: ArtworkCatalog = .shared) async -> ShowClues {
        await ShowClues(museum: museum, owned: catalog.owned(near: museum?.coordinate), artists: catalog.artists(near: museum?.coordinate))
    }

    /// 전시회 이름에 들어 있는 작가들의 번호
    func artistIDs(in titles: [String]) -> [String] {
        let solo = titles.filter(VisitSplit.isSolo)
        return artists.filter { artist in artist.names.contains { name in solo.contains { VisitSplit.isNamed(name, in: $0) } } }.map(\.id)
    }

    /// - Parameter showIDs: 전시회 번호(shows와 같은 순서). 모르면 빈칸
    func photo(takenAt: Date?, work: CatalogWork?, artist: String = "", year: String = "", label: String = "", showIDs: [String] = []) -> SplitPhoto {
        var photo = SplitPhoto(takenAt: takenAt)
        photo.artists = (work?.artistNames ?? []) + (artist.isEmpty ? [] : [artist])
        // 전시회 이름이 외국어여도 알아보도록 같은 작가의 다른 표기를 더합니다.
        if let same = artists.first(where: { $0.names.contains { photo.artists.contains($0) } }) { photo.artists += same.names }
        photo.year = work?.yearNumber ?? year.split { !$0.isNumber }.compactMap { $0.count == 4 ? Int($0) : nil }.first
        photo.label = label
        if let work {
            let isHere = owned.contains(work.id) || museum.map { !work.collection.isEmpty && ExhibitionListing.sameName(work.collection, $0.name) } == true
            photo.isOwned = isHere ? true : owned.isEmpty || work.collection.isEmpty ? nil : false
            let shows = shown[work.id] ?? []
            photo.shownAt = Set(showIDs.indices.filter { !showIDs[$0].isEmpty && shows.contains(showIDs[$0]) })
        }
        return photo
    }
}

/// 그날 볼 수 있었던 전시회 하나
struct ShowOption {
    var show: LocationChoice.Show
    var reading: PosterReading
    var id = ""
    /// 포스터를 찍어 다녀온 것이 분명한지
    var isVisited = false

    @MainActor static func all(in location: LocationChoice, registered: [Exhibition], on date: Date?) -> [ShowOption] {
        var options: [ShowOption] = []
        func add(_ option: ShowOption) { if !options.contains(where: { $0.reading.isSame(as: option.reading) }) { options.append(option) } }
        let fromPoster = location.posters.filter(\.isSure)
        if location.show == .new, !location.title.isEmpty {
            add(ShowOption(show: .new, reading: fromPoster.first { $0.title == location.title } ?? PosterReading(title: location.title), isVisited: true))
        }
        let day = date.map { dayKey($0, timeZoneID: location.museum?.timeZoneID) }
        for show in registered {
            let isOpen = day.map { day in (show.startDate.map { dayKey($0, timeZoneID: "UTC") <= day } ?? true) && (show.endDate.map { day <= dayKey($0, timeZoneID: "UTC") } ?? true) } ?? false
            if isOpen { add(ShowOption(show: .existing(show.uuid), reading: PosterReading(title: show.title, start: show.startDate, end: show.endDate))) }
        }
        for show in location.found { add(ShowOption(show: .found(show), reading: PosterReading(title: show.title, start: show.start, end: show.end), id: show.id)) }
        for index in options.indices where fromPoster.contains(where: { $0.isSame(as: options[index].reading) }) { options[index].isVisited = true }
        return options
    }
}

extension DraftGroups {
    /// - Parameters:
    ///   - texts: 사진에서 읽은 글(명판, 안내판, 포스터)
    ///   - posters: 전시 안내로 읽힌 사진
    static func divide(_ group: DraftGroup, options: [ShowOption], clues: ShowClues, texts: [UUID: String] = [:], posters: [UUID: [PosterReading]] = [:]) -> [DraftGroup] {
        guard !options.isEmpty else { return [group] }
        func isDoor(_ draft: DraftPhoto) -> Bool { posters[draft.id]?.contains(where: \.isSure) == true || VisitSplit.isPermanentSign(texts[draft.id] ?? "") }
        // 명판이 작품과 떨어지지 않게 작품 하나를 한 단위로 봅니다. 포스터와 안내판은 따로 둡니다.
        var units: [[DraftPhoto]] = []
        for draft in group.drafts {
            if draft.kind == .art || isDoor(draft) || units.last?.last.map(isDoor) ?? true || units.last?.contains(where: { $0.kind == .art }) == false { units.append([draft]) } else { units[units.count - 1].append(draft) }
        }
        let photos = units.map { unit -> SplitPhoto in
            let door = unit.first(where: isDoor)
            let label = unit.first { $0.kind == .label }.flatMap { texts[$0.id] } ?? ""
            let parsed = door == nil ? LabelParser.parse(label) : ParsedLabel()
            let art = unit.first { $0.kind == .art }
            // 어느 작품인지는 몰라도 후보가 모두 같은 작가면 작가는 믿습니다.
            let close = art?.candidates.prefix(4).filter { !$0.isDistant } ?? []
            let guess = close.count > 1 && Set(close.map(\.artist)).count == 1 ? close[0].artist : ""
            var photo = clues.photo(takenAt: unit[0].takenAt, work: art?.chosen, artist: parsed.artist.isEmpty ? guess : parsed.artist, year: parsed.year, label: label, showIDs: options.map(\.id))
            if let door {
                let readings = posters[door.id]?.filter(\.isSure) ?? []
                photo.poster = options.firstIndex { option in readings.contains { $0.isSame(as: option.reading) } }
                photo.isPermanentSign = readings.isEmpty
            }
            return photo
        }
        let visited = Set(options.indices.filter { options[$0].isVisited })
        let guesses = VisitSplit.split(photos, shows: options.map(\.reading.title), visited: visited, artists: clues.artists.map(\.names))

        guard guesses.contains(where: { $0.place != nil }) else {
            // 특별전에 갔다는 단서가 없고 소장품이 보이면, 그날 열린 전시회라는 이유만으로 특별전으로 묶지 않습니다.
            guard photos.contains(where: { $0.isOwned == true || $0.isPermanentSign }) else { return [group] }
            var made = group
            made.location.makePermanent()
            return [made]
        }
        var order: [SplitPlace] = [], parts: [SplitPlace: [DraftPhoto]] = [:]
        for (unit, guess) in zip(units, guesses) {
            let place = guess.place ?? .permanent
            if parts[place] == nil { order.append(place) }
            parts[place, default: []] += unit.map { draft in
                var draft = draft
                draft.reason = guess.reason
                draft.needsCheck = guess.needsCheck && !isDoor(draft)
                if isDoor(draft), units.count > 1 { draft.isIncluded = false } // 안내판과 포스터는 작품이 아닙니다.
                return draft
            }
        }
        return order.map { place in
            var made = order.count == 1 ? group : DraftGroup(location: group.location, drafts: [])
            made.drafts = parts[place] ?? []
            if order.count == 1 { for index in made.drafts.indices { made.drafts[index].needsCheck = false; made.drafts[index].reason = "" } }
            switch place {
            case .permanent: made.location.makePermanent()
            case .show(let index): if options[index].show != made.location.show { made.location.show = options[index].show }
            }
            return made
        }
    }

    /// 포스터 때문에 나뉘어 있던 같은 날 같은 곳의 상설 묶음을 하나로 합칩니다.
    static func joinPermanent(_ groups: [DraftGroup]) -> [DraftGroup] {
        var result: [DraftGroup] = []
        for group in groups {
            if group.location.show == .none, group.location.museum != nil, let date = day(group),
               let same = result.firstIndex(where: { $0.location.show == .none && $0.location.museum == group.location.museum && day($0) == date }) {
                result[same].drafts += group.drafts
                result[same].drafts.sort { ($0.takenAt ?? .distantFuture) < ($1.takenAt ?? .distantFuture) }
            } else { result.append(group) }
        }
        return result
    }

    private static func day(_ group: DraftGroup) -> String? { group.drafts.compactMap(\.takenAt).first.map { dayKey($0, timeZoneID: group.location.museum?.timeZoneID) } }
}
