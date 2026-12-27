// 여러 묶음을 차례로 저장합니다. 중간에 실패해도 저장된 묶음은 빼 두어 다시 눌러도 두 번 들어가지 않습니다.
import Foundation

@MainActor
enum DraftSaving {
    struct Result {
        var artworks: [Artwork] = []
        /// 사용자가 뺀 사진. 다시 제안하지 않습니다.
        var excluded: [String] = []
        var isComplete = false
    }

    /// 끝나면 groups에는 아직 저장하지 못한 묶음만 남습니다.
    static func save(_ groups: inout [DraftGroup], progress: (Int, Int) -> Void, saveGroup: (DraftGroup) async throws -> [Artwork]) async -> Result {
        var result = Result()
        let total = groups.count
        while let group = groups.first {
            progress(total - groups.count, total)
            if group.included > 0 {
                guard let saved = try? await saveGroup(group) else { return result }
                result.artworks += saved
            }
            result.excluded += group.drafts.filter { !$0.isIncluded }.compactMap(\.assetID)
            groups.removeFirst()
        }
        result.isComplete = true
        return result
    }
}
