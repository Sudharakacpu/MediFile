import UIKit
import PDFKit
import CoreText

/// Build a self-contained report in memory. Reject mixed profiles and unreadable originals.
nonisolated enum HistoryPDF {
    static func render(scope: ProfileScope, entries: [(MedicalRecord, String)], files: [Data]) throws -> Data {
        guard !entries.isEmpty, entries.allSatisfy({ $0.0.scope == scope }) else {
            throw MediFileError.invalidInput
        }
        let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        let path = CGPath(rect: bounds.insetBy(dx: 44, dy: 58), transform: nil)
        let body = entries.map { $0.1 }.joined(separator: "\n\n")
        let content = NSAttributedString(string: body, attributes: [
            .font: UIFont.systemFont(ofSize: 13), .foregroundColor: UIColor.black
        ])
        let setter = CTFramesetterCreateWithAttributedString(content)
        var offset = 0
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            while offset < content.length {
                let frame = CTFramesetterCreateFrame(setter, CFRange(location: offset, length: 0), path, nil)
                let length = CTFrameGetVisibleStringRange(frame).length
                guard length > 0 else { break }
                context.beginPage()
                (String(localized: "MediFile  /  Medical history") as NSString).draw(
                    at: CGPoint(x: 44, y: 22),
                    withAttributes: [.font: UIFont.boldSystemFont(ofSize: 17),
                                     .foregroundColor: UIColor(red: 0, green: 0.33, blue: 0.33, alpha: 1)])
                let cg = context.cgContext
                cg.saveGState()
                cg.translateBy(x: 0, y: bounds.height)
                cg.scaleBy(x: 1, y: -1)
                cg.textMatrix = .identity
                CTFrameDraw(frame, cg)
                cg.restoreGState()
                offset += length
            }
        }
        guard offset == content.length, let pdf = PDFDocument(data: data), pdf.pageCount > 0 else {
            throw MediFileError.invalidInput
        }
        if files.isEmpty { return data }
        for file in files {
            try Task.checkCancellation()
            if let source = PDFDocument(data: file), !source.isLocked, source.allowsCopying, source.pageCount > 0 {
                for index in 0..<source.pageCount {
                    guard let page = source.page(at: index) else { throw MediFileError.invalidInput }
                    pdf.insert(page, at: pdf.pageCount)
                }
            } else if let image = UIImage(data: file), let page = PDFPage(image: image) {
                pdf.insert(page, at: pdf.pageCount)
            } else {
                throw MediFileError.invalidInput
            }
        }
        guard let result = pdf.dataRepresentation() else { throw MediFileError.invalidInput }
        return result
    }
}
