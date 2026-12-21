import Foundation
import Vision
import CoreGraphics

nonisolated struct OCRPage: Sendable {
    let text: String
    let confidence: Double?
    var needsReview: Bool { text.isEmpty || (confidence ?? 0) < 0.75 }
}

nonisolated protocol TextRecognizing: Sendable {
    func recognize(_ data: Data) async throws -> [OCRPage]
}

/// Processes one bounded raster at a time. No text or document leaves the device.
nonisolated struct DocumentOCR: TextRecognizing {
    enum Failure: Error { case unreadable, tooManyPages }

    @concurrent func recognize(_ data: Data) async throws -> [OCRPage] {
        if data.starts(with: "%PDF-".utf8) {
            guard let provider = CGDataProvider(data: data as CFData),
                  let pdf = CGPDFDocument(provider), pdf.numberOfPages > 0 else { throw Failure.unreadable }
            guard pdf.numberOfPages <= 25 else { throw Failure.tooManyPages }
            return try (1...pdf.numberOfPages).map { index in
                try Task.checkCancellation()
                return try autoreleasepool {
                    guard let page = pdf.page(at: index) else { throw Failure.unreadable }
                    return try read(raster(page))
                }
            }
        }
        guard let image = DocumentImport.thumbnail(data) else { throw Failure.unreadable }
        return [try read(image)]
    }

    private func raster(_ page: CGPDFPage) throws -> CGImage {
        let size = page.getBoxRect(.cropBox).size
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else {
            throw Failure.unreadable
        }
        let scale = 2200 / max(size.width, size.height)
        let rotated = page.rotationAngle % 180 != 0
        let width = Int((rotated ? size.height : size.width) * scale)
        let height = Int((rotated ? size.width : size.height) * scale)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw Failure.unreadable }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(bounds)
        context.concatenate(page.getDrawingTransform(.cropBox, rect: bounds, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        guard let image = context.makeImage() else { throw Failure.unreadable }
        return image
    }

    private func read(_ image: CGImage) throws -> OCRPage {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first }
        let mean = lines.isEmpty ? nil : lines.reduce(0.0) { $0 + Double($1.confidence) } / Double(lines.count)
        return OCRPage(text: lines.map(\.string).joined(separator: "\n"), confidence: mean)
    }
}

/// Suggest explicit calendar dates only. Ambiguous numeric dates require manual entry.
nonisolated enum DocumentMetadata {
    static func dates(in text: String) -> [Date] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.isLenient = false
        var dates: [Date] = []
        for match in text.matches(of: /\b(?:\d{4}[-\/]\d{1,2}[-\/]\d{1,2}|\d{1,2} [A-Za-z]{3,9} \d{4}|[A-Za-z]{3,9} \d{1,2}, \d{4})\b/) {
            for format in ["yyyy-MM-dd", "yyyy/MM/dd", "d MMM yyyy", "MMM d, yyyy"] {
                formatter.dateFormat = format
                if let date = formatter.date(from: String(match.output)) {
                    if !dates.contains(date) { dates.append(date) }
                    break
                }
            }
            if dates.count == 8 { break }
        }
        return dates
    }
}
