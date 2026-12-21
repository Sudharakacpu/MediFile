import SwiftUI

/// Recognition is a suggestion. Only the edited text explicitly accepted here reaches the record.
struct OCRReview: View {
    let data: Data
    let service: any TextRecognizing
    let apply: (String, Date?, String?) -> Void
    let rescan: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var pages: [OCRPage] = []
    @State private var edits: [String] = []
    @State private var dates: [Date] = []
    @State private var selectedDate: Date?
    @State private var useHeading = false
    @State private var failure: LocalizedStringResource?

    private var heading: String? {
        edits.first?.split(separator: "\n").first.map { String($0.prefix(100)) }
    }

    var body: some View {
        List {
            NavigationLink {
                DocumentPreview(data: data)
            } label: {
                Label("Compare with original", systemImage: "doc.text.magnifyingglass")
            }
            if let failure {
                Text(failure)
            } else if pages.isEmpty {
                ProgressView("Recognizing text on this device…")
            } else {
                if pages.contains(where: \.needsReview) {
                    Label("Some pages have little or uncertain text. Check them against the original or rescan.", systemImage: "exclamationmark.triangle")
                }
                Section("Suggested details") {
                    if let heading {
                        Toggle("Use “\(heading)” as the title", isOn: $useHeading)
                    }
                    if dates.isEmpty {
                        Text("No clear date found. Set the date in the record editor.")
                    } else {
                        Picker("Document date", selection: $selectedDate) {
                            Text("Keep current date").tag(nil as Date?)
                            ForEach(dates, id: \.self) { date in
                                Text(date, style: .date).tag(Optional(date))
                            }
                        }
                    }
                }
                ForEach(pages.indices, id: \.self) { index in
                    Section {
                        if let confidence = pages[index].confidence {
                            LabeledContent("Mean line confidence", value: confidence.formatted(.percent.precision(.fractionLength(0))))
                        } else {
                            Text("No readable text found.")
                        }
                        TextField("Correct text for page \(index + 1)", text: $edits[index], axis: .vertical)
                            .lineLimit(3...14)
                            .autocorrectionDisabled()
                            .accessibilityHint("Check all names, dates and numbers against the original.")
                    } header: {
                        Text("Page \(index + 1)")
                    }
                }
                Section {
                    Button("Use reviewed text", systemImage: "checkmark.circle") {
                        apply(edits.filter { !$0.isEmpty }.joined(separator: "\n\n"), selectedDate, useHeading ? heading : nil)
                        dismiss()
                    }
                    .disabled(edits.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                } footer: {
                    Text("Check every page. Confidence describes text recognition only. Save in the editor to keep your changes.")
                }
            }
            if DocumentCamera.supported {
                Button("Rescan document", systemImage: "doc.viewfinder") {
                    rescan()
                    dismiss()
                }
            }
        }
        .privacySensitive()
        .opacity(phase == .active ? 1 : 0)
        .navigationTitle("Verify text")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard pages.isEmpty else { return }
            do {
                let result = try await service.recognize(data)
                try Task.checkCancellation()
                edits = result.map(\.text)
                dates = DocumentMetadata.dates(in: edits.joined(separator: "\n"))
                pages = result
            } catch DocumentOCR.Failure.tooManyPages {
                failure = "Text recognition supports up to 25 pages. Split the document and try again."
            } catch {
                failure = "Unable to recognize text. Try a clearer scan or enter the text manually."
            }
        }
    }
}
