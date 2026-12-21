// From the repository root on macOS with Xcode installed, run
// DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift Training/Train.swift
import Foundation
import CreateML
import TabularData

// Fictional administrative phrases only. Never train on patient records.
let examples = [
    "laboratory": ["laboratory report", "lab results", "blood test", "pathology report", "laboratory results", "blood panel", "lab report", "specimen analysis"],
    "prescription": ["prescription", "rx medication", "prescription refill", "pharmacy prescription", "medication order", "repeat prescription", "prescribed medicines", "rx prescription"],
    "consultation": ["consultation notes", "clinic visit", "consultation summary", "outpatient consultation", "visit summary", "consultation record", "progress notes", "clinical encounter"],
    "certificate": ["medical certificate", "fitness certificate", "sick leave certificate", "certificate of fitness", "medical leave", "sickness certificate", "certificate of attendance", "doctor certificate"],
    "other": ["billing receipt", "appointment reminder", "hospital invoice", "insurance claim", "contact information", "registration form", "payment receipt", "parking ticket"]
]
let details = [
    "laboratory": ["specimen collected", "test result units reference range", "sample accession number"],
    "prescription": ["dispense quantity refills", "dosage instructions tablets", "prescriber signature pharmacy"],
    "consultation": ["visit notes follow up", "reason for visit clinician", "appointment review history"],
    "certificate": ["this is to certify", "authorized leave from work", "fit to return to school"],
    "other": ["total amount paid", "policy number", "office address"]
]
var texts: [String] = []
var labels: [String] = []
for label in examples.keys.sorted() {
    for heading in examples[label] ?? [] {
        for detail in [""] + (details[label] ?? []) {
            texts.append(heading + " " + detail)
            labels.append(label)
        }
    }
}
var table = DataFrame()
table.append(column: Column(name: "text", contents: texts))
table.append(column: Column(name: "category", contents: labels))
let parameters = MLTextClassifier.ModelParameters(validation: .none, algorithm: .maxEnt(revision: nil), language: .english)
let model = try MLTextClassifier(trainingData: table, textColumn: "text", labelColumn: "category", parameters: parameters)
try model.write(to: URL(fileURLWithPath: "MediFile/DocumentType.mlmodel"))
