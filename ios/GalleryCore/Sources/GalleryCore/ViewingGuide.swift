import Foundation

/// 재료와 사조에 맞는 감상 방법. AI를 쓸 수 없는 기기에서도 항상 볼 수 있습니다.
/// 특정 작품에 대한 사실이 아니라 "이런 종류의 작품을 보는 법"입니다.
public enum ViewingGuide {
    private static let rules: [(words: [String], tips: [String])] = [
        (["유채", "oil", "huile", "öl", "olio", "óleo", "아크릴", "acrylic"],
         ["옆으로 비스듬히 서서 물감이 두껍게 쌓인 곳을 찾아보세요.", "세 걸음 물러났다가 다시 다가가며 붓자국이 형태로 바뀌는 거리를 찾아보세요."]),
        (["수채", "watercolo", "gouache"], ["칠하지 않고 남긴 종이의 흰색이 어디에 쓰였는지 살펴보세요."]),
        (["수묵", "비단", "ink on", "먹"], ["먹이 번진 곳과 마른 붓이 지나간 곳을 비교해 보세요.", "비어 있는 여백이 무엇처럼 보이는지 생각해 보세요."]),
        (["청동", "대리석", "bronze", "marble", "조각", "sculpture"], ["한 바퀴 돌면서 가장 다르게 보이는 각도를 찾아보세요.", "빛을 받는 면과 그림자를 살펴보세요."]),
        (["판화", "석판", "목판", "동판", "woodcut", "lithograph", "etching", "engraving", "screenprint"], ["선의 굵기가 달라지는 곳과 종이에 눌린 자국을 찾아보세요."]),
        (["사진", "gelatin", "photograph"], ["무엇을 화면 밖으로 잘라 냈을지 상상해 보세요."]),
        (["백자", "청자", "도자", "porcelain", "ceramic"], ["입구에서 바닥까지 이어지는 선과 유약의 색 변화를 따라가 보세요."]),
        (["인상주의", "impressionis"], ["그림자에 검은색 대신 어떤 색이 쓰였는지 찾아보세요."]),
        (["입체", "cubis"], ["하나의 대상을 몇 방향에서 본 것인지 세어 보세요."]),
        (["추상", "abstract"], ["무엇을 그렸는지보다 눈이 처음 멈춘 곳과 그다음 움직인 방향을 느껴 보세요."]),
    ]
    private static let general = ["가장 밝은 곳과 가장 어두운 곳을 찾아보세요. 작가가 시선을 이끄는 길일 때가 많습니다.",
                                  "30초 동안 가만히 본 뒤, 처음에는 못 본 것을 하나 찾아보세요."]

    public static func tips(medium: String, period: String) -> [String] {
        let text = "\(medium) \(period)".lowercased()
        let matched = rules.filter { rule in rule.words.contains { text.contains($0) } }.flatMap(\.tips)
        return Array((matched + general).prefix(4))
    }
}
