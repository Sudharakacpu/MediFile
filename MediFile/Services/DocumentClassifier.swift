import Foundation
import NaturalLanguage
import CoreML

nonisolated struct DocumentInsights: Sendable {
    let category: RecordCategory?
    let score: Double?
    let tags: [String]
    let entities: [String]
}

nonisolated protocol DocumentClassifying: Sendable {
    func analyze(_ text: String) async throws -> DocumentInsights
}

/// Core ML supplies category scores. Rules independently extract labels and document tags.
actor DocumentClassifier: DocumentClassifying {
    static let shared = DocumentClassifier()
    private var model: NLModel?

    func analyze(_ text: String) async throws -> DocumentInsights {
        try Task.checkCancellation()
        let sample = String(text.prefix(12000))
        if model == nil, let url = Bundle.main.url(forResource: "DocumentType", withExtension: "mlmodelc") {
            model = try NLModel(mlModel: MLModel(contentsOf: url))
        }
        guard let model else { throw MediFileError.itemUnavailable }
        let scores = model.predictedLabelHypotheses(for: sample.lowercased(), maximumCount: 2)
            .sorted { $0.value > $1.value }
        let best = scores.first
        let runnerUp = scores.dropFirst().first?.value ?? 0
        // Conservative abstention thresholds for this synthetic English model.
        let category = best.flatMap { pair -> RecordCategory? in
            guard pair.value >= 0.55, pair.value - runnerUp >= 0.20 else { return nil }
            return RecordCategory(rawValue: pair.key)
        }
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = sample
        var words = Set<String>()
        tokenizer.enumerateTokens(in: sample.startIndex..<sample.endIndex) { range, _ in
            words.insert(sample[range].lowercased())
            return true
        }
        let keywords = ["laboratory", "blood", "pathology", "prescription", "pharmacy", "refill",
                        "consultation", "outpatient", "certificate", "insurance", "invoice", "appointment",
                        "billing", "receipt", "medication"]
        var tags = keywords.filter(words.contains)
        for (alias, tag) in [("lab", "laboratory"), ("rx", "prescription")] {
            if words.contains(alias), !tags.contains(tag) { tags.append(tag) }
        }
        if sample.range(of: #"\bfollow[ -]up\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            tags.append("follow-up")
        }
        // Only suggest explicit provider or facility lines. Never infer a diagnosis or medication.
        var entities: [String] = []
        for line in sample.components(separatedBy: .newlines) {
            let value = line.trimmingCharacters(in: .whitespaces)
            guard (3...80).contains(value.count), !entities.contains(value) else { continue }
            let lower = value.lowercased()
            if ["doctor:", "provider:", "hospital:", "clinic:", "dr. "].contains(where: lower.hasPrefix)
                || [" clinic", " hospital", " medical center"].contains(where: lower.hasSuffix) {
                entities.append(value)
            }
            if entities.count == 4 { break }
        }
        return DocumentInsights(category: category, score: best?.value, tags: tags, entities: entities)
    }

    nonisolated static func normalizedTags(_ text: String) -> [String] {
        var seen = Set<String>()
        return text.split(separator: ",").compactMap {
            let tag = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            return !tag.isEmpty && seen.insert(tag.lowercased()).inserted ? tag : nil
        }
    }
}
