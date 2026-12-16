import SafariServices
import SwiftUI
import UIKit

extension Color {
    static let mochi = Color(red: 0xD9 / 255, green: 0x77 / 255, blue: 0x57 / 255)
    static let mochiDeep = Color(red: 0xB9 / 255, green: 0x59 / 255, blue: 0x3A / 255)
    static let mochiHot = Color(red: 0xFF / 255, green: 0xA4 / 255, blue: 0x5E / 255)
    static let bone = Color(red: 0xF3 / 255, green: 0xE9 / 255, blue: 0xDC / 255)
    static let ink = Color(red: 0x1A / 255, green: 0x1A / 255, blue: 0x1A / 255)
    /// Text in orange that keeps 4.5:1 contrast on both light and dark backgrounds.
    static let mochiText = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0xF0 / 255, green: 0x93 / 255, blue: 0x72 / 255, alpha: 1)
        : UIColor(red: 0xA8 / 255, green: 0x4A / 255, blue: 0x2C / 255, alpha: 1) })
    /// The warm room Mochi sits in.
    static let stage = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0x10 / 255, green: 0x0D / 255, blue: 0x0C / 255, alpha: 1)
        : UIColor(red: 0xF7 / 255, green: 0xF1 / 255, blue: 0xE8 / 255, alpha: 1) })
    static let stageGlow = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0x3A / 255, green: 0x1E / 255, blue: 0x14 / 255, alpha: 1)
        : UIColor(red: 0xFB / 255, green: 0xDF / 255, blue: 0xCB / 255, alpha: 1) })
    static let codeBackground = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(white: 1, alpha: 0.06) : UIColor(red: 0.96, green: 0.94, blue: 0.91, alpha: 1) })
    static let good = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.45, green: 0.80, blue: 0.55, alpha: 1) : UIColor(red: 0.13, green: 0.50, blue: 0.27, alpha: 1) })
    static let bad = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.98, green: 0.50, blue: 0.47, alpha: 1) : UIColor(red: 0.75, green: 0.18, blue: 0.16, alpha: 1) })
}

/// The warm stage gradient behind Mochi.
struct StageBackground: View {
    var body: some View {
        ZStack {
            Color.stage
            RadialGradient(colors: [Color.stageGlow.opacity(0.9), .clear], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 10, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

/// Haptics, off when the user turns them off in Settings.
@MainActor
enum Haptics {
    static var on: Bool { UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true }
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let note = UINotificationFeedbackGenerator()
    private static let select = UISelectionFeedbackGenerator()
    private static var lastSoft = Date.distantPast

    static func mochi(_ e: MochiEvent) {
        guard on else { return }
        switch e {
        case .poke: rigid.impactOccurred(intensity: 0.85)
        case .flick: light.impactOccurred(intensity: 0.9)
        case .heart:
            // gentle, and never a buzz
            if Date.now.timeIntervalSince(lastSoft) > 0.25 { soft.impactOccurred(intensity: 0.55); lastSoft = .now }
        case .pet: soft.impactOccurred(intensity: 0.8)
        case .giggle: note.notificationOccurred(.success)
        case .dizzy: heavy.impactOccurred(intensity: 0.7)
        case .celebrate: note.notificationOccurred(.success)
        case .wobble: soft.impactOccurred(intensity: 0.4)
        case .land: heavy.impactOccurred(intensity: 1)
        case .bloom: note.notificationOccurred(.success)
        case .wave: light.impactOccurred(intensity: 0.6)
        }
    }
    static func answer(_ right: Bool) {
        guard on else { return }
        right ? note.notificationOccurred(.success) : note.notificationOccurred(.warning)
    }
    static func tap() { if on { select.selectionChanged() } }
}

/// The web app, for writing full solutions.
enum Web {
    static let base = URL(string: "https://mochi.darb.co.il")!
    /// `app=ios` asks the site to hide anything about plans or keys (see docs/app-review-checklist.md).
    static let learn = URL(string: "https://mochi.darb.co.il/learn?app=ios")!
    static let privacy = URL(string: "https://mochi.darb.co.il/privacy")!
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let c = SFSafariViewController(url: url)
        c.preferredControlTintColor = UIColor(Color.mochi)
        c.dismissButtonStyle = .done
        return c
    }
    func updateUIViewController(_ c: SFSafariViewController, context: Context) {}
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

/// A big full-width button in Mochi orange.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color.mochiDeep.gradient, in: .rect(cornerRadius: 18, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
            .contentShape(.hoverEffect, .rect(cornerRadius: 18, style: .continuous))
            .hoverEffect(.highlight)
    }
}
