// Small pieces the sign-in and first-task pages share with the others: the free-trial pill, a compact action
// pill, a quiet text link under the main action, and the translucent card the right-hand columns sit in.
// They mirror the Windows onboarding (app-win Onboarding/OnboardingWindow.Parts.cs) so both look alike.
import SwiftUI

/// "30-day free trial · …": a warm capsule with a gift mark.
struct TrialPill: View {
    let title: String
    var symbol = "gift.fill"

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
            Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(Onb.peach)
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(Capsule().fill(Onb.ember.opacity(0.18)))
        .overlay(Capsule().strokeBorder(Onb.peach.opacity(0.35)))
        .fixedSize()
    }
}

/// A compact action inside a card: Try, Retry, Open Settings.
struct ActionPill: View {
    let title: String
    var accent = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(accent ? Onb.peach : .white)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Capsule().fill(accent ? Onb.ember.opacity(0.22) : Color.white.opacity(0.1)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}

/// The quiet way out under a page's main action: Skip for now, Set up later.
struct SecondaryLink: View {
    let title: String
    var fill = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(Onb.secondary)
                .frame(maxWidth: fill ? .infinity : nil, alignment: fill ? .center : .leading)
                .frame(height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The translucent rounded card of the two-column pages.
struct OnbCard<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(0.1)))
    }
}

/// A two-line headline block for the two-column pages (sign-in, approvals).
struct OnbColumnHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 36, weight: .bold)).tracking(-1.2)
                .foregroundStyle(Onb.headline).lineLimit(2).minimumScaleFactor(0.8)
            Text(subtitle).font(.system(size: 14)).foregroundStyle(Onb.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

enum OnbStatus {
    static let green = Color(hex: 0x5fd88a)
    static let amber = Color(hex: 0xf5b14c)
}
