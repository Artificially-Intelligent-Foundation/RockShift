// Onboarding page 3 for the Geek edition: says plainly that this edition runs on a model the user deploys and connects
// (a local model or a relay), what that needs, where to set it up (Settings › Model, opened over onboarding) and the
// guide (docs/models.md). Back (top left) returns to the edition choice. Same copy as Windows (app-win Onboarding/OnboardingGeekPage.cs).
import SwiftUI

struct GeekPage: View {
    var next: () -> Void
    var openModelSettings: () -> Void
    static let guide = URL(string: "https://github.com/Artificially-Intelligent-Foundation/RockShift/blob/main/docs/models.md")!

    var body: some View {
        HStack(alignment: .center, spacing: 48) {
            needs.frame(width: 440, height: 440)
            VStack(alignment: .leading, spacing: 0) {
                OnbColumnHeader(title: String(ui: "Connect your own model"),
                                subtitle: String(ui: "Connect a model using your own API or local server."))
                OnbCard {
                    VStack(alignment: .leading, spacing: 14) {
                        GeekStep(number: 1, title: String(ui: "Run a model"),
                                 detail: String(ui: "Use a compatible API or run a local vision model."))
                        GeekStep(number: 2, title: String(ui: "Add it in Settings › Model"),
                                 detail: String(ui: "Enter its base URL, model ID, and API key in Settings."))
                        GeekStep(number: 3, title: String(ui: "Check your connection"),
                                 detail: String(ui: "Save the settings and check that your provider works."))
                        HStack(spacing: 10) {
                            ActionPill(title: String(ui: "Open Model settings"), action: openModelSettings)
                            ActionPill(title: String(ui: "Read the guide"), accent: false) { NSWorkspace.shared.open(Self.guide) }
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.top, 20)
                Spacer(minLength: 14)
                OnbPrimaryButton(title: String(ui: "Continue"), wide: true, action: next)
            }
            .frame(width: 450)
        }
        .padding(.top, 64)
        .padding(.horizontal, 48)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var needs: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                Text("What you need").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                }
            BenefitRow(symbol: "eye", title: String(ui: "A model that can see the screen"),
                       detail: String(ui: "The model needs to understand screenshots."))
            BenefitRow(symbol: "key", title: String(ui: "Your own server or key"),
                       detail: String(ui: "Your provider may charge for API usage."))
            BenefitRow(symbol: "wrench.and.screwdriver", title: String(ui: "Your own deployment"),
                       detail: String(ui: "You control the model and its provider."))
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(0.1)))
    }
}

/// A numbered step in the Geek setup card.
struct GeekStep: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(verbatim: "\(number)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                .frame(width: 22, height: 22).background(Circle().fill(Onb.accent))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 12)).foregroundStyle(Onb.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
