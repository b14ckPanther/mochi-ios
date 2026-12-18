import AuthenticationServices
import CloudKit
import Foundation
import Observation
import Security
import SwiftData

/// Optional Sign in with Apple. Signed out, progress lives on this device only. Signed in, it moves
/// to a store that iCloud syncs to the user's other devices (their private database: nobody else,
/// including the developer, can read it).
@MainActor
@Observable
final class Account {
    private(set) var userID: String?
    private(set) var name: String?
    private(set) var container: ModelContainer
    /// True when the synced store could not be opened (no iCloud account, or the build has no iCloud entitlement).
    private(set) var syncUnavailable = false

    static let cloudContainer = "iCloud.dev.zangeel.mochi"
    /// Mochi's server endpoint that revokes Sign in with Apple tokens (spec: docs/apple-revoke-endpoint.md).
    static let revokeURL = URL(string: "https://mochi.darb.co.il/api/apple/revoke")!

    enum DeletionResult: Equatable { case revoked, deletedButNotRevoked }
    var signedIn: Bool { userID != nil }
    /// False in Device Preview builds, which are signed without the Sign in with Apple and iCloud capabilities.
    #if DEVICE_PREVIEW
    static let capabilitiesAvailable = false
    #else
    static let capabilitiesAvailable = true
    #endif

    init() {
        let id = Self.capabilitiesAvailable ? Keychain.read("appleUserID") : nil
        userID = id
        name = UserDefaults.standard.string(forKey: "appleName")
        let (c, failed) = Self.makeContainer(synced: id != nil)
        container = c
        syncUnavailable = failed
        if let id { Task { await self.checkCredential(id) } }
    }

    private static func makeContainer(synced: Bool) -> (ModelContainer, Bool) {
        let schema = Schema([Attempt.self])
        if UserDefaults.standard.bool(forKey: "shotDemo") {
            // App Store screenshots: a believable two weeks of practice, never written to disk
            let c = try! ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
            seedDemo(c)
            return (c, false)
        }
        // SwiftData puts the stores in the app group's Application Support folder, which a fresh install doesn't have yet
        if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Coach.appGroup) {
            try? FileManager.default.createDirectory(at: group.appending(path: "Library/Application Support"), withIntermediateDirectories: true)
        }
        if synced {
            let cfg = ModelConfiguration("Synced", schema: schema, cloudKitDatabase: .private(cloudContainer))
            if let c = try? ModelContainer(for: schema, configurations: cfg) { return (c, false) }
            // fall back to a synced-named local store so data still survives
            let local = ModelConfiguration("Synced", schema: schema, cloudKitDatabase: .none)
            if let c = try? ModelContainer(for: schema, configurations: local) { return (c, true) }
        }
        let cfg = ModelConfiguration("Local", schema: schema, cloudKitDatabase: .none)
        if let c = try? ModelContainer(for: schema, configurations: cfg) { return (c, false) }
        // last resort: keep the app usable
        let mem = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return (try! ModelContainer(for: schema, configurations: mem), false)
    }

    /// The user may have stopped using Sign in with Apple for this app in Settings.
    private func checkCredential(_ id: String) async {
        let state = try? await ASAuthorizationAppleIDProvider().credentialState(forUserID: id)
        if state == .revoked || state == .notFound { signOut(keepCopy: true) }
    }

    func handle(_ result: Result<ASAuthorization, any Error>) {
        guard case .success(let auth) = result, let cred = auth.credential as? ASAuthorizationAppleIDCredential else { return }
        Keychain.write("appleUserID", cred.user)
        // The code at sign-in expires in minutes, so deletion asks Apple for a fresh one instead of storing it.
        if let n = cred.fullName?.givenName, !n.isEmpty {
            UserDefaults.standard.set(n, forKey: "appleName")
            name = n
        }
        let old = container
        let (c, failed) = Self.makeContainer(synced: true)
        Self.copy(from: old, to: c)
        container = c
        syncUnavailable = failed
        userID = cred.user
    }

    /// Signing out keeps a copy of the progress on this device.
    func signOut(keepCopy: Bool) {
        let old = container
        let (c, _) = Self.makeContainer(synced: false)
        if keepCopy { Self.copy(from: old, to: c) }
        Keychain.delete("appleUserID")
        UserDefaults.standard.removeObject(forKey: "appleName")
        userID = nil
        name = nil
        syncUnavailable = false
        container = c
    }

    /// Deletes the account. Revokes the Sign in with Apple tokens through Mochi's server using a fresh
    /// authorization code, then erases everything whatever the server says: progress here and in iCloud,
    /// the keychain item and every setting. The app returns to its first-run state.
    func deleteAccount(authorizationCode: String?) async -> DeletionResult {
        var revoked = false
        if let code = authorizationCode {
            revoked = await Self.revoke(code: code)
        }
        Self.wipe(container)
        let (local, _) = Self.makeContainer(synced: false)
        Self.wipe(local)
        await Self.deleteCloudZone()
        Keychain.delete("appleUserID")
        Self.clearDefaults()
        userID = nil
        name = nil
        syncUnavailable = false
        container = local
        return revoked ? .revoked : .deletedButNotRevoked
    }

    /// For people who never signed in: erase everything on this device.
    func eraseLocalData() {
        Self.wipe(container)
        Self.clearDefaults()
    }

    private static func revoke(code: String) async -> Bool {
        var req = URLRequest(url: revokeURL, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONEncoder().encode(["authorizationCode": code])
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return false }
        // 200 {ok:true}. 400 bad code, 502 Apple failed, 503 server keys not set: all mean "deleted here, not revoked yet".
        return (try? JSONDecoder().decode([String: Bool].self, from: data))?["ok"] == true
    }

    /// SwiftData keeps synced records in this zone of the user's private database. Removing it removes
    /// the copy in iCloud even if the device never syncs again.
    private static func deleteCloudZone() async {
        guard FileManager.default.ubiquityIdentityToken != nil else { return }
        let db = CKContainer(identifier: cloudContainer).privateCloudDatabase
        _ = try? await db.deleteRecordZone(withID: CKRecordZone.ID(zoneName: "com.apple.coredata.cloudkit.zone", ownerName: CKCurrentUserDefaultName))
    }

    private static func clearDefaults() {
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        UserDefaults(suiteName: Coach.appGroup)?.removePersistentDomain(forName: Coach.appGroup)
        Coach.resetLocalState()
    }

    /// Clears progress but keeps the account.
    func resetProgress() {
        Self.wipe(container)
        Coach.resetLocalState()
    }

    private static func seedDemo(_ c: ModelContainer) {
        let ctx = ModelContext(c)
        let lessons = Library.shared.lessons
        var rng = SeededRandom(seed: 42)
        for back in 1 ... 12 {
            let day = Calendar.current.date(byAdding: .day, value: -back, to: .now)!
            let lesson = lessons[back % lessons.count]
            for (i, card) in Practice.cards(for: lesson, seed: back).enumerated() {
                ctx.insert(Attempt(card: card, correct: rng.next() % 10 < 8, date: day.addingTimeInterval(Double(i) * 40)))
            }
        }
        try? ctx.save()
    }

    private static func wipe(_ c: ModelContainer) {
        let ctx = ModelContext(c)
        try? ctx.delete(model: Attempt.self)
        try? ctx.save()
    }

    private static func copy(from a: ModelContainer, to b: ModelContainer) {
        let src = ModelContext(a), dst = ModelContext(b)
        guard let all = try? src.fetch(FetchDescriptor<Attempt>()), !all.isEmpty else { return }
        let have = Set(((try? dst.fetch(FetchDescriptor<Attempt>())) ?? []).map { "\($0.cardID)|\($0.date.timeIntervalSince1970)" })
        for x in all where !have.contains("\(x.cardID)|\(x.date.timeIntervalSince1970)") {
            let y = Attempt(card: PracticeCard(lessonID: x.lessonID, kind: PracticeCard.Kind(rawValue: x.kind) ?? .check, prompt: "", options: [], answer: 0, why: ""),
                            correct: x.correct, date: x.date)
            y.cardID = x.cardID
            dst.insert(y)
        }
        try? dst.save()
    }
}

/// Small wrapper over the keychain for the Apple user id.
enum Keychain {
    private static let service = "dev.zangeel.mochi"
    static func write(_ key: String, _ value: String) {
        delete(key)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key,
                                kSecValueData as String: Data(value.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        SecItemAdd(q as CFDictionary, nil)
    }
    static func read(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func delete(_ key: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
    }
}
