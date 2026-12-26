import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// A draft remains local to the editor until the user explicitly saves it.
struct RecordEditor: View {
    @Environment(DashboardModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    enum Start { case editor, camera, sample }
    private struct Review: Identifiable {
        let id = UUID()
        let data: Data
    }

    let start: Start
    @State private var started = false
    @State private var camera = false
    @State private var review: Review?
    @State private var wantsRescan = false
    @State private var wantsReview = false
    @State private var reviewed = ""
    @State private var replaceNotes = false
    let original: MedicalRecord?
    let onSave: () -> Void
    @State private var tags: String
    @State private var title: String
    @State private var category: RecordCategory
    @State private var date: Date
    @State private var notes: String
    @State private var photo: PhotosPickerItem?
    @State private var pickingFile = false
    @State private var attachment: Data?
    @State private var busy = false
    @State private var error: LocalizedStringResource?

    init(start: Start = .editor, record: MedicalRecord? = nil, category: RecordCategory = .other, onSave: @escaping () -> Void = {}) {
        self.start = start
        _tags = State(initialValue: record?.tags ?? "")
        original = record
        self.onSave = onSave
        _title = State(initialValue: record?.title ?? "")
        _category = State(initialValue: record?.category ?? category)
        _date = State(initialValue: record?.date ?? .now)
        _notes = State(initialValue: record?.verifiedText ?? "")
    }

    var body: some View {
        Form {
            if model.member.scope.accountID == "demo" {
                Label("Demo records are accessible without signing in. Use fictional documents only.", systemImage: "info.circle")
            }
            Section("Record details") {
                TextField("Record title", text: $title)
                Picker("Category", selection: $category) {
                    ForEach(RecordCategory.allCases, id: \.self) { item in
                        Text(item.title).tag(item)
                    }
                }
                DatePicker("Document date", selection: $date, displayedComponents: .date)
            }
            Section {
                if let attachment {
                    NavigationLink {
                        DocumentPreview(data: attachment)
                    } label: {
                        Label("Preview selected document", systemImage: "doc.text.magnifyingglass")
                    }
                    Button("Discard selection", role: .destructive) { self.attachment = nil; reviewed = "" }
                } else if original?.fileDigest != nil {
                    Label("Current attachment retained", systemImage: "paperclip")
                }
                if attachment != nil || original?.fileDigest != nil {
                    Button("Recognize text", systemImage: "text.viewfinder") {
                        Task { await openReview() }
                    }
                }
                if DocumentCamera.supported {
                    Button("Scan with camera", systemImage: "doc.viewfinder") {
                        Task { await openCamera() }
                    }
                }
                Button("Choose from Files", systemImage: "folder") { pickingFile = true }
                PhotosPicker(selection: $photo, matching: .images, preferredItemEncoding: .current) {
                    Label("Choose from Photos", systemImage: "photo")
                }
            } header: {
                Text("Attachment")
            } footer: {
                Text("One image or PDF up to 20 MB. Saving a new file replaces the previous attachment.")
            }
            Section("Notes and verified text") {
                TextField("Add searchable text", text: $notes, axis: .vertical)
                    .lineLimit(4...12)
            }
            if !reviewed.isEmpty {
                Section("Reviewed document text") {
                    if !notes.isEmpty {
                        Toggle("Replace existing notes and text on save", isOn: $replaceNotes)
                    }
                    TextField("Verified text", text: $reviewed, axis: .vertical)
                        .lineLimit(4...12)
                        .autocorrectionDisabled()
                }
            }
            ClassificationSection(text: title + "\n" + verifiedText, category: $category, tags: $tags)
            if busy { ProgressView("Processing…") }
        }
        .mediBackdrop(.blue)
        .navigationTitle(original == nil ? "Add record" : "Edit record")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }
                    .disabled(busy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .disabled(busy)
        .navigationBarBackButtonHidden(busy)
        .task {
            guard !started else { return }
            started = true
            switch start {
            case .editor: break
            case .camera: await openCamera()
            case .sample:
                let data = DocumentCamera.sample()
                attachment = data
                title = String(localized: "Sample consultation")
                review = Review(data: data)
            }
        }
        .fullScreenCover(isPresented: $camera, onDismiss: {
            if wantsReview, let attachment {
                wantsReview = false
                review = Review(data: attachment)
            }
        }) {
            DocumentCamera { result in
                if let result {
                    do {
                        attachment = try DocumentImport.validate(result.get())
                        reviewed = ""
                        wantsReview = true
                    } catch DocumentOCR.Failure.tooManyPages {
                        error = "Scan between 1 and 25 pages."
                    } catch {
                        self.error = "Unable to import this scan. Try fewer pages and keep the PDF under 20 MB."
                    }
                }
                camera = false
            }
            .ignoresSafeArea()
        }
        .sheet(item: $review, onDismiss: {
            if wantsRescan {
                wantsRescan = false
                Task { await openCamera() }
            }
        }) { item in
            NavigationStack {
                OCRReview(data: item.data, service: DocumentOCR()) { text, suggestedDate, heading in
                    replaceNotes = false
                    reviewed = text
                    if let suggestedDate { date = suggestedDate }
                    if let heading { title = heading }
                } rescan: {
                    wantsRescan = true
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { review = nil }
                    }
                }
            }
        }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.pdf, .image]) { result in
            Task {
                await select {
                    let url = try result.get()
                    return try await Task.detached { try DocumentImport.read(url) }.value
                }
            }
        }
        .onChange(of: photo) {
            guard let photo else { return }
            Task {
                await select {
                    guard let data = try await photo.loadTransferable(type: Data.self) else {
                        throw DocumentImport.Failure.unsupported
                    }
                    return try await Task.detached { try DocumentImport.validate(data) }.value
                }
                self.photo = nil
            }
        }
        .alert("Record not saved", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            if let error { Text(error) }
        }
    }

    private func openCamera() async {
        guard DocumentCamera.supported, await DocumentCamera.authorize() else {
            error = "Camera access is unavailable. Allow access in Settings or choose a document from Files."
            return
        }
        camera = true
    }

    private func openReview() async {
        if let attachment {
            review = Review(data: attachment)
        } else if let original {
            busy = true
            defer { busy = false }
            do {
                review = Review(data: try await model.attachment(original.id))
            } catch {
                self.error = "Unable to open the saved attachment."
            }
        }
    }

    private func select(_ load: () async throws -> Data) async {
        busy = true
        defer { busy = false }
        do {
            attachment = try await load()
            reviewed = ""
        } catch DocumentImport.Failure.tooLarge {
            error = "Choose a file no larger than 20 MB."
        } catch DocumentImport.Failure.locked {
            error = "Choose a PDF without password protection."
        } catch {
            self.error = "Unable to read this document. Choose a valid image or PDF."
        }
    }

    private var verifiedText: String {
        if reviewed.isEmpty || notes.hasSuffix(reviewed) && !replaceNotes { return notes }
        if replaceNotes || notes.isEmpty { return reviewed }
        return notes + "\n\n" + reviewed
    }

    private func save() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let record = MedicalRecord(id: original?.id ?? UUID(), scope: model.member.scope,
                                   title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                   category: category, date: date, verifiedText: verifiedText,
                                   fileDigest: original?.fileDigest,
                                   tags: DocumentClassifier.normalizedTags(tags).joined(separator: ", "))
        do {
            try await model.save(record, attachment: attachment)
            onSave()
            dismiss()
        } catch MediFileError.duplicateFile {
            error = "This file already belongs to another record in this profile."
        } catch {
            self.error = "Unable to save this record. Please try again."
        }
    }
}

#Preview {
    NavigationStack { RecordEditor() }
        .environment(DashboardModel.demo())
        .tint(MediStyle.accent)
}
