import AuthenticationServices
import SwiftUI

struct SettingsView: View {
    @Environment(Account.self) private var account
    @Environment(Coach.self) private var coach
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @AppStorage("haptics") private var haptics = true
    @State private var confirmDelete = false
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
                    Toggle("Haptics", isOn: $haptics)
                }

                Section {
                    Button("Reset progress", role: .destructive) { confirmReset = true }
                } footer: {
                    Text("Clears your streak, answers and level.")
                }

                Section("About") {
                    Button("Mochi on the web") { web = Web.base }
                    Button("Privacy policy") { web = Web.privacy }
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
            }
            .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete account and progress", role: .destructive) {
                    account.deleteAccount()
                    coach.refresh()
                }
            } message: {
                Text("This removes your progress from this device and from iCloud, and signs you out. To also stop using Sign in with Apple for Mochi, go to Settings › your name › Sign in with Apple.")
            }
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
