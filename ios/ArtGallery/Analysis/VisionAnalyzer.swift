// 기기 안에서만 도는 이미지 분석(Apple Vision). 사진이 밖으로 나가지 않습니다.
import CoreGraphics
import GalleryCore
import Vision

enum VisionAnalyzer {
    /// 글자가 얼마나 있는지. 명판을 가리는 데 씁니다.
    static func signals(of image: CGImage) throws -> PhotoSignals {
        let text = VNDetectTextRectanglesRequest()
        try VNImageRequestHandler(cgImage: image).perform([text])
        let boxes = (text.results ?? []).map(\.boundingBox)
        return PhotoSignals(textCoverage: boxes.reduce(0) { $0 + Double($1.width * $1.height) }, textRegions: boxes.count)
    }

    /// 자동으로 찾을 때: 명판인지, 아니면 그림·전시물인지
    static func look(at image: CGImage, isInMuseum: Bool) throws -> (kind: PhotoKind, isArt: Bool) {
        if PhotoClassifier.kind(for: try signals(of: image)) == .label { return (.label, false) }
        guard let model = ExhibitModel.shared, let vector = try ArtworkMatcher.vector(of: image) else { return (.art, false) }
        return (.art, model.isExhibit(vector, isInMuseum: isInMuseum))
    }

    /// 명판의 글을 읽습니다. 사용자가 고른 사진에만 씁니다.
    static func readText(in image: CGImage) throws -> String { try readLines(in: image).map(\.text).joined(separator: "\n") }

    /// 글자의 크기와 위치까지 읽습니다. 포스터에서 큰 글자를 찾는 데 씁니다.
    static func readLines(in image: CGImage) throws -> [TextLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["ko-KR", "en-US", "fr-FR", "de-DE", "it-IT", "es-ES", "ja-JP"]
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { line in
            line.topCandidates(1).first.map { TextLine($0.string, height: line.boundingBox.height, top: 1 - line.boundingBox.maxY) }
        }
    }

    /// 두 사진이 얼마나 다른지(0이면 같은 장면)
    static func distance(_ a: CGImage, _ b: CGImage) throws -> Double? {
        guard let first = try featurePrint(a), let second = try featurePrint(b) else { return nil }
        var distance: Float = 0
        try first.computeDistance(&distance, to: second)
        return Double(distance)
    }

    private static func featurePrint(_ image: CGImage) throws -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        prepare(request)
        try VNImageRequestHandler(cgImage: image).perform([request])
        return request.results?.first
    }

    private static func prepare(_ request: VNRequest) {
        #if targetEnvironment(simulator)
        // 시뮬레이터에는 신경망 가속기가 없어 CPU로 돌립니다.
        if let cpu = try? request.supportedComputeStageDevices[.main]?.first(where: { if case .cpu = $0 { true } else { false } }) {
            request.setComputeDevice(cpu, for: .main)
        }
        #endif
    }
}
