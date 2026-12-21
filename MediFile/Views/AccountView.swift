import SwiftUI

struct AccountView: View {
    let access: AccessModel
    @State private var registering = false
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""
    @Environment(\.scenePhase) private var phase

    private var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                FileBanner {
                    Text("MediFile").font(.largeTitle.bold())
                    Text(registering ? "Create your private medical library." : "Your records, together in one place.")
                        .font(.subheadline)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                Section {
                    Picker("Account action", selection: $registering) {
                        Text("Sign in").tag(false)
                        Text("Register").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .disabled(access.busy)
                    if !access.configured {
                        Label("Firebase is not configured. Explore MediFile with fictional records below.", systemImage: "info.circle")
                    } else if !access.canUnlock {
                        Label("Set a device passcode to enable account access.", systemImage: "lock")
                    }
                }
                if !access.configured {
                    PrimaryAction(title: "Explore the demo", symbol: "folder") { access.demo() }
                        .accessibilityHint("Opens fictional records without an account.")
                        .listRowBackground(Color.clear)
                }
                Section {
                    TextField("Email address", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password)
                        .textContentType(registering ? .newPassword : .password)
                    if registering {
                        SecureField("Confirm password", text: $confirmation)
                            .textContentType(.newPassword)
                        Label("At least six characters", systemImage: password.count >= 6 ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(password.count >= 6 ? MediStyle.accent : Color.secondary)
                            .font(.subheadline)
                        if !confirmation.isEmpty {
                            Label(confirmation == password ? "Passwords match" : "Passwords must match.",
                                  systemImage: confirmation == password ? "checkmark.circle.fill" : "exclamationmark.circle")
                                .font(.subheadline)
                        }
                    }
                } header: {
                    Text(registering ? "Create an account" : "Account details")
                } footer: {
                    if registering { Text("Your device will confirm your identity before opening your records.") }
                }
                .disabled(!access.configured || !access.canUnlock || access.busy)
                if let message = access.message { Text(message) }
                if access.busy {
                    ProgressView("Contacting Firebase…")
                } else if access.configured {
                    PrimaryAction(title: registering ? "Create account" : "Sign in", symbol: "lock.open") {
                        let secret = password
                        password = ""
                        confirmation = ""
                        Task { await access.authenticate(email: address, password: secret, registering: registering) }
                    }
                    .disabled(!access.configured || !access.canUnlock || !address.contains("@") ||
                              password.isEmpty || (registering && (password.count < 6 || password != confirmation)))
                    .listRowBackground(Color.clear)
                    if access.configured {
                        Button("Explore the demo", systemImage: "folder") { access.demo() }
                            .accessibilityHint("Opens fictional records without an account.")
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .sensoryFeedback(.selection, trigger: registering)
            .onChange(of: registering) {
                password = ""
                confirmation = ""
                access.message = nil
            }
            .onChange(of: phase) {
                if phase == .background {
                    password = ""
                    confirmation = ""
                }
            }
        }
    }
}

struct UnlockView: View {
    let access: AccessModel

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                FeatureIcon(symbol: "lock.fill")
                Text("MediFile is locked").font(.title.bold())
                if access.canUnlock {
                    Text("Use Face ID, Touch ID or your device passcode to continue.")
                    PrimaryAction(title: "Unlock MediFile", symbol: "lock.open") {
                        Task { await access.unlock() }
                    }
                } else {
                    Text("Device authentication is unavailable. Set a device passcode or sign out.")
                }
                if access.busy { ProgressView("Verifying…") }
                if let message = access.message { Text(message) }
                Button(role: .destructive) { access.signOut() } label: {
                    Text(access.isDemo ? "Exit demo" : "Sign out")
                }
            }
            .disabled(access.busy)
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

#Preview {
    AccountView(access: AccessModel())
        .tint(MediStyle.accent)
}
