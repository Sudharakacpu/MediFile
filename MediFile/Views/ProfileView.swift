import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

struct ProfileView: View {
    let member: FamilyMember
    @Environment(AccessModel.self) private var access
    @State private var showingWelcome = false

    @State private var editing = false

    var body: some View {
        List {
            Section("Active profile") {
                VStack(spacing: 12) {
                    ProfilePortrait(data: member.photo, diameter: 94)
                    Text(verbatim: member.name).font(.title2.bold())
                    Button("Edit profile", systemImage: "pencil") { editing = true }
                        .buttonStyle(.bordered)
                        .accessibilityHint("Change your display name or profile picture.")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            FamilySection()
            if let sync = access.sync {
                SyncSection(sync: sync)
            } else {
                Section("Cloud sync") {
                    Label(access.isDemo ? "Demo records stay on this device." : "Cloud sync is available only for the primary profile.", systemImage: "icloud.slash")
                }
            }
            Section("Security") {
                Button("Lock MediFile", systemImage: "lock") { access.lock() }
                Button(role: .destructive) {
                    access.signOut()
                } label: {
                    Text(access.isDemo ? "Exit demo" : "Sign out")
                }
            }
            Section("About MediFile") {
                Label("Records are stored locally. Signing out keeps offline records on this device.", systemImage: "lock")
                Button("Show introduction") { showingWelcome = true }
            }
        }
        .mediBackdrop(.teal)
        .navigationTitle("Profile")
        .sheet(isPresented: $editing) {
            ProfileEditor(member: member)
        }
        .sheet(isPresented: $showingWelcome) {
            WelcomeView { showingWelcome = false }
        }
    }
}


struct ProfilePortrait: View {
    let data: Data?
    let diameter: CGFloat

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill").resizable().scaledToFit()
                    .foregroundStyle(.teal)
            }
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

private struct ProfileEditor: View {
    let member: FamilyMember
    @Environment(AccessModel.self) private var access
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var photo: Data?
    @State private var selection: PhotosPickerItem?
    @State private var saving = false
    @State private var error: LocalizedStringResource?

    init(member: FamilyMember) {
        self.member = member
        _name = State(initialValue: member.name)
        _photo = State(initialValue: member.photo)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        ProfilePortrait(data: photo, diameter: 120)
                        if selection != nil {
                            ProgressView("Preparing photo…")
                        } else {
                            PhotosPicker(selection: $selection, matching: .images) {
                                Label(photo == nil ? "Choose photo" : "Change photo", systemImage: "photo")
                            }
                            .buttonStyle(.bordered)
                            if photo != nil {
                                Button("Remove photo", role: .destructive) { photo = nil }
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                } footer: {
                    Text(access.isDemo ? "Anyone using the demo can see this photo. Use a sample image." : "Your profile photo stays on this device.")
                }
                Section("Display name") {
                    TextField("Name", text: $name).textContentType(.name)
                        .textInputAutocapitalization(.words)
                }
                if let error { Label { Text(error) } icon: { Image(systemName: "exclamationmark.triangle") } }
            }
            .disabled(saving)
            .mediBackdrop(.teal)
            .navigationTitle("Edit profile")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(saving)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saving = true
                        Task {
                            defer { saving = false }
                            do {
                                try await access.updateProfile(member, name: name, photo: photo)
                                dismiss()
                            } catch {
                                self.error = "Could not save your profile. Please try again."
                            }
                        }
                    }
                    .disabled(saving || selection != nil || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .task(id: selection) {
                guard let selection else { return }
                defer { self.selection = nil }
                do {
                    guard let data = try await selection.loadTransferable(type: Data.self) else {
                        throw MediFileError.invalidInput
                    }
                    photo = try await Task.detached(priority: .userInitiated) {
                        try Self.thumbnail(data)
                    }.value
                    error = nil
                } catch {
                    self.error = "Could not open this photo. Try another image."
                }
            }
        }
    }

    /// Downsample before decoding and encode only the pixels, excluding source location metadata.
    nonisolated private static func thumbnail(_ data: Data) throws -> Data {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 640
        ]
        let result = NSMutableData()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let output = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw MediFileError.invalidInput }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output) else { throw MediFileError.invalidInput }
        return result as Data
    }
}
