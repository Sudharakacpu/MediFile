import SwiftUI

/// Suggests changes without replacing an existing category or manually entered tags.
struct ClassificationSection: View {
    let text: String
    @Binding var category: RecordCategory
    @Binding var tags: String
    var classifier: any DocumentClassifying = DocumentClassifier.shared
    @State private var result: DocumentInsights?
    @State private var failed = false
    @State private var processing = false

    var body: some View {
        Section {
            TextField("Tags, separated by commas", text: $tags, axis: .vertical)
                .textInputAutocapitalization(.never)
                .accessibilityHint("Type a comma between tags. Tags are searchable.")
            if processing {
                ProgressView("Checking document type…")
            } else if failed {
                Text("Suggestions unavailable. Choose a category and enter tags manually.")
            } else if let result {
                if let suggestion = result.category {
                    LabeledContent("Suggested category") { Text(suggestion.title) }
                    if let score = result.score {
                        LabeledContent("Model score", value: score.formatted(.percent.precision(.fractionLength(0))))
                    }
                    if suggestion != category {
                        Button("Use suggested category", systemImage: "wand.and.stars") {
                            category = suggestion
                        }
                    } else {
                        Label("Matches selected category", systemImage: "checkmark.circle")
                    }
                } else {
                    Text("No clear match. Choose the category manually.")
                }
                ForEach(result.entities, id: \.self) { entity in
                    Label { Text(verbatim: entity) } icon: { Image(systemName: "building.2") }
                }
                ForEach(result.tags, id: \.self) { tag in
                    let selected = DocumentClassifier.normalizedTags(tags).contains { $0.lowercased() == tag }
                    if !selected {
                        Button("Add tag “\(tag)”", systemImage: "plus.circle") {
                            tags = (DocumentClassifier.normalizedTags(tags) + [tag]).joined(separator: ", ")
                        }
                    }
                }
            } else {
                Text("Enter a title or review scanned text to get suggestions.")
            }
        } header: {
            Text("Tags and suggestions")
        } footer: {
            Text("An English model trained on sample documents suggests the category. Tags and provider lines use keyword rules. Check suggestions before saving.")
        }
        .task(id: text) {
            result = nil
            failed = false
            processing = false
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            processing = true
            do {
                try await Task.sleep(for: .milliseconds(350))
                let analysis = try await classifier.analyze(text)
                try Task.checkCancellation()
                result = analysis
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
            }
            processing = false
        }
    }
}

#Preview {
    Form {
        ClassificationSection(text: "Lakeview Clinic\nConsultation notes\nFollow-up appointment",
                              category: .constant(.other), tags: .constant(""))
    }
}
