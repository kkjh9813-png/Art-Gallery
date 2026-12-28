// 포스터·입장권·벽 안내문 사진에서 전시회 이름을 읽습니다. 모두 이 아이폰 안에서 처리합니다.
import Foundation
import GalleryCore
import PhotosUI
import SwiftUI

enum PosterReader {
    typealias Read = @Sendable (CGImage) throws -> [TextLine]

    /// 함께 고른 사진 가운데 안내문일 만한 것만 봅니다: 글자가 많은 사진과, 들어갈 때·나올 때 찍은 앞뒤 두 장씩
    static func worthReading(_ drafts: [DraftPhoto]) -> [DraftPhoto] {
        let edge = Set((drafts.prefix(2) + drafts.suffix(2)).map(\.id))
        return Array(drafts.filter { edge.contains($0.id) }.prefix(4)) + Array(drafts.filter { $0.kind == .label && !edge.contains($0.id) }.prefix(16))
    }

    /// 사진마다 읽은 전시회. 전시 안내가 아닌 사진은 결과에 없습니다.
    static func read(_ drafts: [DraftPhoto], on date: Date?, at museum: Museum?, read: @escaping Read = { try VisionAnalyzer.readLines(in: $0) }) async -> [UUID: [PosterReading]] {
        readings(from: await lines(in: drafts, read: read), on: date, at: museum)
    }

    /// 사진마다 읽은 글. 명판과 상설 전시 안내판을 알아보는 데도 씁니다.
    static func lines(in drafts: [DraftPhoto], read: @escaping Read = { try VisionAnalyzer.readLines(in: $0) }) async -> [UUID: [TextLine]] {
        var found: [UUID: [TextLine]] = [:]
        for draft in drafts where !Task.isCancelled {
            guard let image = UIImage(data: draft.preview)?.cgImage, let lines = try? await VisionQueue.run({ try read(image) }) else { continue }
            found[draft.id] = lines
        }
        return found
    }

    static func readings(from lines: [UUID: [TextLine]], on date: Date?, at museum: Museum?) -> [UUID: [PosterReading]] {
        lines.mapValues { PosterText.read($0, on: date, at: museum) }.filter { !$0.value.isEmpty }
    }
}

/// "어디서 보았나요?" 칸에 들어가는 단추와 후보. 고른 사진은 읽기만 하고 저장하지 않습니다.
struct PosterRows: View {
    @Binding var choice: LocationChoice
    let date: Date?
    @State private var picked: [PhotosPickerItem] = []
    @State private var isReading = false
    @State private var message: String?

    private var isFilled: Bool { choice.show != .none && choice.posters.contains { $0.title == choice.title } }

    var body: some View {
        if !choice.posters.isEmpty {
            Text(isFilled ? "사진에서 읽은 이름으로 채웠어요. 틀린 글자가 있으면 위에서 고쳐 주세요." : "사진에서 읽은 전시회 이름이에요. 맞는 것을 누르면 채워 드려요.").font(.footnote).foregroundStyle(.secondary)
            ForEach(choice.posters, id: \.self) { poster in
                Button { choice.use(poster) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(poster.title).multilineTextAlignment(.leading)
                        if !poster.period.isEmpty { Text(poster.period).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }
        PhotosPicker(selection: $picked, maxSelectionCount: 5, matching: .images) {
            HStack { Text("포스터·입장권 사진에서 읽기"); if isReading { Spacer(); ProgressView() } }
        }
        .disabled(isReading)
        .onChange(of: picked) { _, items in if !items.isEmpty { Task { await read(items) } } }
        if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
    }

    private func read(_ items: [PhotosPickerItem]) async {
        isReading = true
        defer { isReading = false; picked = [] }
        let museum = choice.museum
        var drafts: [DraftPhoto] = []
        for item in items { if let draft = await PhotoImport.draft(from: item) { drafts.append(draft) } }
        let readings = await PosterReader.read(drafts, on: date, at: museum)
        let found = PosterText.merge(drafts.compactMap { readings[$0.id] })
        guard choice.museum == museum else { return } // 읽는 사이 장소를 바꿨으면 버립니다.
        choice.posters = found
        let sure = found.filter(\.isSure)
        if sure.count == 1 { choice.use(sure[0]) } // 기간까지 맞는 것이 하나뿐이면 바로 채웁니다.
        message = found.isEmpty ? "전시회 이름을 찾지 못했어요. 이름과 기간이 함께 보이는 사진이면 더 잘 읽어요. 직접 적어도 됩니다." : nil
    }
}
