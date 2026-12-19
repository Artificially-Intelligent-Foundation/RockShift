// The three plans with checkout in the browser. The free trial comes first (report openskydive-paid-user-20261218:
// the first buyers paid without knowing it existed): signed out, the main button starts it; during the trial the
// sheet shows the credits left and the end date, the main button keeps using it, and each plan says how many
// credits it adds to what is left.
import SwiftUI

/// Prices in yuan for a Mac set to mainland China, else in US dollars.
enum PlanCurrency {
    static var code: String {
        if let override = ProcessInfo.processInfo.environment["OPENSKYDIVE_CURRENCY"]?.uppercased(),
           override == "CNY" || override == "USD" { return override }
        return Locale.current.region?.identifier == "CN" ? "CNY" : "USD"
    }

    static func price(_ p: AccountPlan) -> String {
        if code == "CNY", let cny = p.cny { return "¥" + trim(cny) }
        return "$" + trim(p.usd)
    }

    private static func trim(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v) }
}

/// A credit amount as the user reads it: whole, grouped (2,000), rounded down so "left" never overstates.
func creditCount(_ v: Double) -> String { Int(v.rounded(.down)).formatted(.number.locale(AppLanguage.locale)) }

struct AccountPlansSheet: View {
    @ObservedObject var model: AccountModel
    /// Optional plan id to open the payment-method sheet for once live plans load (scripted captures: `--show plans --pick-plan pro`).
    var initialPickPlan: String? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var plans: [AccountPlan] = []
    @State private var livePlans = false
    @State private var cnyMethods: [String] = []
    @State private var pickingPlan: AccountPlan?
    @State private var busy: String?

    /// Before sign-in, or while the trial still has credits: the trial is the main choice.
    private var trialFirst: Bool { !model.status.signedIn || model.status.trialCreditsLeft != nil }

    /// Ask WeChat Pay / Alipay only when buying in CNY and the live server advertises wechat_pay.
    private var askCnyMethod: Bool { PlanCurrency.code == "CNY" && livePlans && cnyMethods.contains("wechat_pay") }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Choose a plan").font(.title2.bold())
            trial
            Text("Each plan adds credits for the hosted models, plus log upload and long-term memory; higher plans include more credits. A plan runs 30 days and does not renew.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 12) {
                ForEach(plans) { p in card(p) }
            }
            if let e = model.error { Text(e).foregroundStyle(.orange).font(.caption) }
            HStack { Spacer(); Button("Close") { dismiss() }.keyboardShortcut(.cancelAction) }
        }
        .padding(24)
        .frame(width: 560)
        .task {
            if let r = try? await model.client.plans() {
                plans = r.plans
                livePlans = r.live ?? false
                cnyMethods = r.cnyMethods ?? []
                if let pick = initialPickPlan, askCnyMethod, let match = plans.first(where: { $0.id == pick }) {
                    pickingPlan = match
                }
            }
        }
        .sheet(item: $pickingPlan) { p in paymentMethodSheet(p) }
    }

    private func paymentMethodSheet(_ p: AccountPlan) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose a payment method").font(.headline)
            Text(verbatim: "\(p.name) · \(PlanCurrency.price(p)) \(String(ui: "/ month"))")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button("WeChat Pay") { pickingPlan = nil; checkout(p, method: "wechat_pay") }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                Button("Alipay") { pickingPlan = nil; checkout(p, method: "alipay") }
                    .buttonStyle(.bordered).controlSize(.large)
            }
            HStack {
                Spacer()
                Button("Cancel") { pickingPlan = nil }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(minWidth: 300)
    }

    /// The trial box: how to start it, or what is left of it. Nothing once it is used up or a plan was bought.
    @ViewBuilder private var trial: some View {
        if !model.status.signedIn {
            trialBox(title: String(ui: "Try it free first"),
                     detail: String(ui: "New accounts get 2,000 free credits for the hosted models, for 30 days. No payment needed: sign in and start."),
                     button: model.waiting ? String(ui: "Waiting for the browser…") : String(ui: "Start free trial")) {
                Task { await model.signIn() }
            }
        } else if let left = model.status.trialCreditsLeft {
            let end = model.status.planEndsAt.map { String($0.prefix(10)) } ?? "—"
            trialBox(title: String(ui: "Free trial: \(creditCount(left)) credits left"),
                     detail: String(ui: "Your trial ends \(end). Buying a plan now adds its credits to what you have left; the plan then runs 30 days from today."),
                     button: String(ui: "Keep using the free trial")) {
                if !model.status.useHosted { Task { await model.run { try await model.client.useHosted(true) } } }
                dismiss()
            }
        }
    }

    private func trialBox(title: String, detail: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "gift").font(.title2).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title).font(.headline)
                Text(verbatim: detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(button, action: action).buttonStyle(.borderedProminent).controlSize(.large).disabled(model.waiting)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.accentColor.opacity(0.12)))
    }

    private func card(_ p: AccountPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(p.name).font(.headline)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(PlanCurrency.price(p)).font(.system(size: 26, weight: .bold)).monospacedDigit()
                Text("/ month").foregroundStyle(.secondary)
            }
            if let credits = p.credits, credits > 0 {
                Text(verbatim: String(ui: "\(creditCount(credits)) credits")).font(.callout.weight(.semibold))
                if let left = model.status.trialCreditsLeft {
                    // The smallest plan adds less than the trial already gave: say so plainly.
                    let smallest = credits <= (plans.compactMap(\.credits).min() ?? credits)
                    Text(verbatim: smallest ? String(ui: "Adds only \(creditCount(credits)) credits to the \(creditCount(left)) you have.")
                                            : String(ui: "Adds \(creditCount(credits)) credits to the \(creditCount(left)) you have."))
                        .font(.caption).foregroundStyle(smallest ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(p.features ?? [], id: \.self) { Text(verbatim: "· \($0)").font(.caption).foregroundStyle(.secondary) }
            Spacer(minLength: 8)
            buyButton(p)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.quaternary.opacity(0.5)))
    }

    @ViewBuilder private func buyButton(_ p: AccountPlan) -> some View {
        let current = model.status.plan == p.id
        let button = Button(current ? String(ui: "Current plan") : String(ui: "Buy")) { buy(p) }.disabled(current || busy != nil)
        // While the trial is the main choice, buying is the second one.
        if trialFirst { button.buttonStyle(.bordered) } else { button.buttonStyle(.borderedProminent) }
    }

    private func buy(_ p: AccountPlan) {
        guard model.status.signedIn else { Task { await model.signIn() }; return }
        if askCnyMethod { pickingPlan = p; return }
        checkout(p, method: nil)
    }

    private func checkout(_ p: AccountPlan, method: String?) {
        busy = p.id
        Task {
            defer { busy = nil }
            do {
                NSWorkspace.shared.open(try await model.client.checkoutURL(plan: p.id, currency: PlanCurrency.code, method: method))
                model.error = nil
                Task { await model.watchPayment() }
            } catch { model.error = error.localizedDescription }
        }
    }
}
