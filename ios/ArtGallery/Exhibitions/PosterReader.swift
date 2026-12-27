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

    static func read(_ previews: [Data], on date: Date?, at museum: Museum?, read: @escaping Read = { try VisionAnalyzer.readLines(in: $0) }) async -> [PosterReading] {
        await Task.detached(priority: .userInitiated) {
            PosterText.merge(previews.map { preview in
                autoreleasepool {
                    guard let image = UIImage(data: preview)?.cgImage, let lines = try? read(image) else { return [] }
                    return PosterText.read(lines, on: date, at: museum)
                }
            })
        }.value
    }
}

/// "어디서 보았나요?" 칸에 들어가는 단추와 후보. 고른 사진은 읽기만 하고 저장하지 않습니다.
struct PosterRows: View {
    @Binding var choice: LocationChoice
    let date: Date?
    @State private var picked: [PhotosPickerItem] = []
    @State private var isReading = false
    @State private var message: String?

    var body: some View {
        if !choice.posters.isEmpty {
            Text("사진에서 읽은 전시회 이름이에요. 맞는 것을 누르면 채워 드려요.").font(.footnote).foregroundStyle(.secondary)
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
        var previews: [Data] = []
        for item in items { if let draft = await PhotoImport.draft(from: item) { previews.append(draft.preview) } }
        let found = await PosterReader.read(previews, on: date, at: museum)
        guard choice.museum == museum else { return } // 읽는 사이 장소를 바꿨으면 버립니다.
        choice.posters = found
        message = found.isEmpty ? "전시회 이름을 찾지 못했어요. 이름과 기간이 함께 보이는 사진이면 더 잘 읽어요. 직접 적어도 됩니다." : nil
    }
}
