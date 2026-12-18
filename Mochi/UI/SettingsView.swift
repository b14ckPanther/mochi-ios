import AuthenticationServices
import SwiftUI

struct SettingsView: View {
    @Environment(Account.self) private var account
    @Environment(Coach.self) private var coach
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @AppStorage("haptics") private var haptics = true
    @AppStorage("sounds") private var sounds = true
    @State private var confirmDelete = false
    @State private var confirmErase = false
    @State private var deleteNote: String?
    @AppStorage("onboarded") private var onboarded = true
    @State private var confirmReset = false
    @State private var web: URL?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if account.signedIn {
                        LabeledContent("Signed in", value: account.name ?? "With Apple")
                        if account.syncUnavailable {
                            Text("iCloud isn't available right now, so progress stays on this device until it is.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Button("Sign out") { account.signOut(keepCopy: true); coach.refresh() }
                        Button("Delete account", role: .destructive) { confirmDelete = true }
                            .accessibilityHint("Erases your progress everywhere and signs you out")
                    } else if !Account.capabilitiesAvailable {
                        Text("Syncing between devices isn't available in this preview build. Your progress is saved on this device.")
                            .foregroundStyle(.secondary)
                    } else {
                        SignInWithAppleButton(.signIn) { req in
                            req.requestedScopes = [.fullName]
                        } onCompletion: { result in
                            account.handle(result)
                            coach.refresh()
                        }
                        .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
                        .frame(height: 50)
                        .listRowInsets(EdgeInsets())
                    }
                } header: {
                    Text("Account")
                } footer: {
                    Text(account.signedIn
                         ? "Your progress syncs through your own iCloud to your other devices. Nobody else can see it."
                         : "Optional. Signing in keeps your progress in step across your iPhone and iPad through your own iCloud. Everything works without it.")
                }

                Section("Feel") {
                    Toggle("Sounds", isOn: $sounds)
                    Toggle("Haptics", isOn: $haptics)
                }

                Section {
                    Button("Reset progress", role: .destructive) { confirmReset = true }
                    if !account.signedIn {
                        Button("Erase all data on this device", role: .destructive) { confirmErase = true }
                    }
                } footer: {
                    Text("Reset clears your streak, answers and level. Erase also clears your settings and starts Mochi fresh.")
                }

                Section("About") {
                    Button("Mochi on the web") { web = Web.base }
                    NavigationLink("Privacy policy") { PrivacyView() }
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
            }
            .sheet(isPresented: $confirmDelete) {
                DeleteAccountSheet { code in
                    let r = await account.deleteAccount(authorizationCode: code)
                    coach.refresh()
                    deleteNote = r == .revoked
                        ? "Your account and progress are deleted."
                        : "Your progress is deleted and you're signed out. We couldn't reach Apple to end the sign-in link, so to finish, open Settings › your name › Sign in with Apple › Mochi and choose Stop Using."
                }
            }
            .alert("Account deleted", isPresented: Binding(get: { deleteNote != nil }, set: { if !$0 { deleteNote = nil } })) {
                Button("OK") { deleteNote = nil; dismiss(); onboarded = false }
            } message: { Text(deleteNote ?? "") }
            .confirmationDialog("Erase everything on this device?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase all data", role: .destructive) {
                    account.eraseLocalData()
                    coach.refresh()
                    dismiss()
                    onboarded = false
                }
            } message: { Text("Your progress, streak and settings will be gone. This can't be undone.") }
            .confirmationDialog("Reset all progress?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset progress", role: .destructive) {
                    account.resetProgress()
                    coach.refresh()
                }
            }
            .sheet(item: $web) { SafariView(url: $0).ignoresSafeArea() }
        }
    }
}


/// Says exactly what is erased, then asks Apple to confirm, which also gives the fresh code
/// the server needs to revoke the Sign in with Apple tokens.
struct DeleteAccountSheet: View {
    let delete: (String?) async -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var working = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("Delete your account?").font(.title.weight(.bold))
                VStack(alignment: .leading, spacing: 10) {
                    Label("Every answer, your streak and your level", systemImage: "trash")
                    Label("The synced copy in your iCloud", systemImage: "icloud.slash")
                    Label("Your sign-in and settings on this device", systemImage: "person.crop.circle.badge.xmark")
                }
                .font(.body)
                Text("This can't be undone. Confirm with Apple to finish.").foregroundStyle(.secondary)
                Spacer()
                if working {
                    ProgressView("Deleting…").frame(maxWidth: .infinity)
                } else {
                    SignInWithAppleButton(.continue) { req in
                        req.requestedScopes = []
                    } onCompletion: { result in
                        var code: String?
                        if case .success(let auth) = result, let c = auth.credential as? ASAuthorizationAppleIDCredential,
                           let d = c.authorizationCode { code = String(data: d, encoding: .utf8) }
                        if case .failure(let e) = result, (e as? ASAuthorizationError)?.code == .canceled { return }
                        run(code)
                    }
                    .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
                    .frame(height: 52)
                    Button("Delete without confirming with Apple", role: .destructive) { run(nil) }
                        .frame(maxWidth: .infinity)
                        .font(.subheadline)
                }
            }
            .padding(24)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(working)
    }

    private func run(_ code: String?) {
        working = true
        Task {
            await delete(code)
            dismiss()
        }
    }
}
