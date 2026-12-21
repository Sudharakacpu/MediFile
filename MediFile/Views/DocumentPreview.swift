import SwiftUI
import PDFKit

struct DocumentPreview: View {
    let data: Data
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        Group {
            if data.starts(with: "%PDF-".utf8) {
                PDFReader(data: data)
            } else if let image {
                ScrollView {
                    Image(image, scale: 1, label: Text("Attached document"))
                        .resizable().scaledToFit()
                }
            } else if failed {
                ContentUnavailableView("Preview unavailable", systemImage: "doc")
            } else {
                ProgressView("Opening image…")
            }
        }
        .navigationTitle("Document")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !data.starts(with: "%PDF-".utf8) else { return }
            let bytes = data
            image = await Task.detached { DocumentImport.thumbnail(bytes) }.value
            failed = image == nil
        }
    }
}

private struct PDFReader: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}
