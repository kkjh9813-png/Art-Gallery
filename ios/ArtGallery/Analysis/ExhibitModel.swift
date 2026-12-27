// 사진이 그림·전시물인지 가리는 기준. 맥에서 공개 사진 수천 장으로 배운 숫자(ExhibitModel.json)를 씁니다.
// 다시 배우는 방법은 tools/artfilter/README.md에 있습니다.
import Foundation

struct ExhibitModel: Decodable {
    /// 그림 특징(ArtworkMatcher.vector)의 자리마다 곱할 값
    let weights: [Float]
    let bias: Float
    /// 점수가 이보다 높아야 전시물로 봅니다. 위치가 미술관이면 조금 너그럽게 봅니다.
    let limit: Float
    let museumLimit: Float

    static let shared: ExhibitModel? = Bundle.main.url(forResource: "ExhibitModel", withExtension: "json")
        .flatMap { try? JSONDecoder().decode(ExhibitModel.self, from: Data(contentsOf: $0)) }

    func score(_ vector: ArtworkMatcher.Vector) -> Float {
        guard vector.count == weights.count else { return -.greatestFiniteMagnitude }
        return zip(vector, weights).reduce(bias) { $0 + $1.0 * $1.1 }
    }

    func isExhibit(_ vector: ArtworkMatcher.Vector, isInMuseum: Bool) -> Bool { score(vector) >= (isInMuseum ? museumLimit : limit) }
}
