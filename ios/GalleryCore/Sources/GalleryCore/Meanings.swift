import Foundation

/// 위키백과 문서에서 "그림의 어떤 부분이 무엇을 뜻하는지"를 다룬 곳을 고르고, 정리한 글이 원문에 근거가 있는지 확인합니다.
public enum Meanings {
    /// 부분 하나의 뜻. 화면과 저장에는 "부분: 뜻" 한 줄로 씁니다.
    public struct Part: Equatable, Sendable {
        public var name: String
        public var meaning: String
        /// 원문에서 그대로 옮긴 근거 문장
        public var quote: String
        public init(name: String, meaning: String, quote: String) { self.name = name; self.meaning = meaning; self.quote = quote }
        public var line: String { "\(name): \(meaning)" }
    }

    // 앞에 있을수록 먼저 봅니다.
    private static let wanted = ["symbol", "iconograph", "상징", "도상", "interpret", "meaning", "해석", "의미", "analysis", "분석", "descri", "묘사", "설명", "subject", "주제", "compos", "구성", "구도", "detail", "특징", "style", "painting", "작품", "내용"]
    private static let unwanted = ["reference", "각주", "참고", "note", "see also", "같이 보기", "external", "외부", "bibliograph", "sources", "further", "출처", "provenance", "exhibition", "전시", "소장", "theft", "도난", "legacy", "popular culture", "대중", "conservation", "복원"]

    /// 문서 전체(제목이 "== 제목 =="인 글)에서 뜻을 다룬 부분만 length 글자까지 모읍니다. 그런 부분이 없으면 첫머리를 씁니다.
    public static func excerpt(_ article: String, length: Int) -> String {
        var intro = "", sections: [(rank: Int, text: String)] = [], title = "", body: [Substring] = [], isSkipping = false
        func close() {
            let text = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            body = []
            if title.isEmpty { intro = text; return }
            guard !isSkipping, !text.isEmpty, let rank = wanted.firstIndex(where: title.contains) else { return }
            sections.append((rank, text))
        }
        for line in article.split(whereSeparator: \.isNewline) {
            guard line.hasPrefix("=="), line.hasSuffix("==") else { body.append(line); continue }
            close()
            let level = line.prefix { $0 == "=" }.count
            title = line.trimmingCharacters(in: CharacterSet(charactersIn: "= ")).lowercased()
            if level == 2 { isSkipping = unwanted.contains(where: title.contains) } // 작은 제목은 큰 제목을 따라 뺍니다.
        }
        close()
        let picked = sections.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map(\.element.text)
        var result = ""
        for text in picked.isEmpty ? [intro] : picked where result.count < length {
            result += (result.isEmpty ? "" : "\n") + text.prefix(length - result.count)
        }
        return result
    }

    /// 근거 문장이 정말 원문에 있는 것만 남깁니다. AI가 지어낸 뜻을 막습니다.
    public static func grounded(_ parts: [Part], in source: String) -> [Part] {
        let text = key(source)
        var seen = Set<String>()
        return parts.filter { part in
            let quote = key(part.quote)
            return !part.name.isEmpty && part.meaning.count > 3 && quote.count >= 12 && text.contains(quote) && seen.insert(key(part.name)).inserted
        }
    }

    private static func key(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }

    // AI가 없는 아이폰에서는 뜻을 말하는 문장을 원문 그대로 보여 줍니다.
    private static let markers = ["상징", "의미", "뜻한", "뜻하", "나타낸", "나타내", "암시", "비유", "symboli", "represent", "allu", "signif", "allegor", "refer to", "metaphor", "emblem"]

    public static func sentences(in excerpt: String, limit: Int = 4) -> [String] {
        let found = split(excerpt).filter { sentence in
            let lower = sentence.lowercased()
            return (16..<400).contains(sentence.count) && markers.contains(where: lower.contains)
        }
        return Array(found.prefix(limit))
    }

    /// 마침표 뒤가 비어 있으면 문장 끝으로 봅니다. "c. 1500", "J. 반 에이크"처럼 짧은 줄임말은 끊지 않습니다.
    private static func split(_ text: String) -> [String] {
        var sentences: [String] = [], current = "", word = 0
        for (character, next) in zip(text, text.dropFirst().map(Optional.some) + [nil]) {
            current.append(character)
            let isEnd = character.isNewline || (".!?".contains(character) && word > 2 && next?.isWhitespace != false)
            word = character.isLetter || character.isNumber ? word + 1 : 0
            if isEnd || next == nil {
                sentences.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                current = ""
            }
        }
        return sentences
    }

    // MARK: 널리 쓰이는 상징

    /// 그려진 것의 이름(위키데이터, 한국어·영어) → 서양 미술에서 흔히 쓰인 뜻. 이 작품에서의 뜻이라고 단정하지 않습니다.
    private static let symbols: [(names: [String], title: String, meaning: String)] = [
        (["해골", "두개골", "사람 머리뼈", "skull", "human skull"], "해골", "죽음을 잊지 말라는 뜻으로 자주 쓰였습니다."),
        (["모래시계", "hourglass"], "모래시계", "흘러가는 시간과 짧은 삶을 나타낼 때가 많습니다."),
        (["촛불", "양초", "초", "candle"], "초", "짧은 삶이나, 종교화에서는 신의 존재를 나타낼 때가 많습니다."),
        (["백합", "lily", "lilium"], "백합", "순결을 나타내며 수태고지 그림에 자주 나옵니다."),
        (["개", "dog"], "개", "충실함을 나타낼 때가 많습니다."),
        (["비둘기", "dove", "columbidae"], "비둘기", "평화나, 기독교 그림에서는 성령을 나타냅니다."),
        (["양", "어린양", "lamb", "agnus dei"], "어린양", "기독교 그림에서 예수의 희생을 나타냅니다."),
        (["월계관", "laurel wreath"], "월계관", "승리와 명예를 나타냅니다."),
        (["후광", "halo", "aureola"], "후광", "그 인물이 성인이거나 신성하다는 표시입니다."),
        (["열쇠", "key"], "열쇠", "성인과 함께 있으면 천국의 열쇠를 든 베드로를 알아보는 표시입니다."),
        (["석류", "pomegranate"], "석류", "풍요나, 기독교 그림에서는 부활을 나타낼 때가 많습니다."),
        (["공작", "인도공작", "peacock", "peafowl"], "공작", "영원한 생명이나 허영을 나타낼 때가 많습니다."),
        (["거울", "mirror"], "거울", "진실이나 허영을 나타낼 때가 많습니다."),
        (["저울", "scale", "weighing scale", "balance"], "저울", "정의와 심판을 나타낼 때가 많습니다."),
    ]

    public static func commonSymbols(for depicted: [String]) -> [String] {
        let names = Set(depicted.map { $0.lowercased() })
        return symbols.filter { !names.isDisjoint(with: $0.names) }.map { "\($0.title): 서양 미술에서 \($0.meaning)" }
    }
}
