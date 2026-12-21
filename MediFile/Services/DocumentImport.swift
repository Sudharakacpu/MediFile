import Foundation
import ImageIO
import PDFKit

/// Validates file contents independently of extensions. Keep original bytes for hashing.
nonisolated enum DocumentImport {
    enum Failure: Error { case tooLarge, unsupported, locked }
    static let maximumBytes = 20 * 1024 * 1024

    static func read(_ url: URL) throws -> Data {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: maximumBytes + 1) else { throw Failure.unsupported }
        return try validate(data)
    }

    static func validate(_ data: Data) throws -> Data {
        guard data.count <= maximumBytes else { throw Failure.tooLarge }
        if data.starts(with: "%PDF-".utf8) {
            guard let pdf = PDFDocument(data: data) else { throw Failure.unsupported }
            guard !pdf.isLocked else { throw Failure.locked }
            guard pdf.pageCount > 0 else { throw Failure.unsupported }
        } else {
            guard thumbnail(data) != nil else { throw Failure.unsupported }
        }
        return data
    }

    /// Bound decoded pixel memory even for large camera images.
    static func thumbnail(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetStatus(source) == .statusComplete else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2400
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
