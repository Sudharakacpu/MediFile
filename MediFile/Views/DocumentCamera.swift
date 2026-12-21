import SwiftUI
import VisionKit
import AVFoundation

/// Keeps VisionKit's original page order and returns a single PDF to the editor.
struct DocumentCamera: UIViewControllerRepresentable {
    let completion: (Result<Data, Error>?) -> Void

    static var supported: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        VNDocumentCameraViewController.isSupported
        #endif
    }

    static func authorize() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .video)
        default: false
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(completion) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let finish: (Result<Data, Error>?) -> Void
        init(_ finish: @escaping (Result<Data, Error>?) -> Void) { self.finish = finish }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            finish(nil)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            finish(.failure(error))
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            guard scan.pageCount > 0, scan.pageCount <= 25 else {
                finish(.failure(DocumentOCR.Failure.tooManyPages))
                return
            }
            let data = UIGraphicsPDFRenderer(bounds: .zero).pdfData { context in
                for index in 0..<scan.pageCount {
                    autoreleasepool {
                        let image = scan.imageOfPage(at: index)
                        let bounds = CGRect(origin: .zero, size: image.size)
                        context.beginPage(withBounds: bounds, pageInfo: [:])
                        image.draw(in: bounds)
                    }
                }
            }
            finish(.success(data))
        }
    }

    /// Synthetic pages let Simulator users exercise the actual Vision recognition path.
    static func sample() -> Data {
        let rect = CGRect(x: 0, y: 0, width: 612, height: 792)
        return UIGraphicsPDFRenderer(bounds: rect).pdfData { context in
            for line in ["Lakeview Clinic\nConsultation notes\nDate: 2026-03-12\nPatient: Alex",
                         "Follow-up appointment\nBring previous records."] {
                context.beginPage()
                (line as NSString).draw(in: rect.insetBy(dx: 40, dy: 60), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 24), .foregroundColor: UIColor.black
                ])
            }
        }
    }
}
