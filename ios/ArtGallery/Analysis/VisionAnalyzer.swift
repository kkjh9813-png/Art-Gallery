// 기기 안에서만 도는 이미지 분석(Apple Vision). 사진이 밖으로 나가지 않습니다.
import CoreGraphics
import GalleryCore
import Vision

enum VisionAnalyzer {
    /// Vision이 붙이는 이름표 중 작품·미술관으로 볼 것들
    static let artLabels: Set<String> = [
        "art", "painting", "artwork", "sculpture", "statue", "museum", "gallery", "drawing", "illustrations", "mural", "frame", "picture_frame",
        "portrait", "tapestry", "pottery", "ceramics", "decorative_art",
    ]

    static func signals(of image: CGImage) throws -> PhotoSignals {
        let text = VNDetectTextRectanglesRequest()
        let classify = VNClassifyImageRequest()
        prepare(classify)
        try VNImageRequestHandler(cgImage: image).perform([text, classify])
        let boxes = (text.results ?? []).map(\.boundingBox)
        let score = (classify.results ?? []).filter { artLabels.contains($0.identifier) }.map { Double($0.confidence) }.max() ?? 0
        return PhotoSignals(textCoverage: boxes.reduce(0) { $0 + Double($1.width * $1.height) }, textRegions: boxes.count, artScore: score)
    }

    /// 명판의 글을 읽습니다. 사용자가 저장하기로 한 사진에만 씁니다.
    static func readText(in image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["ko-KR", "en-US", "fr-FR", "de-DE", "it-IT", "es-ES", "ja-JP"]
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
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
