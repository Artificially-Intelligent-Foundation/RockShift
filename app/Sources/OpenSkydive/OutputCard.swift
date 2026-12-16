// The output card under the command bar: what the run is doing or how it ended, as wide as the bar.
// A capsule while closed, the whole transcript once opened (HUDController grows the panel downward).
// Once the run is over a glass close disc splits off the card's end and the two melt back together on
// close: Mars CRM's search capsule and its close disc (`MarsExpandingSearchField`), at the bar's width.
import AppKit
import SwiftUI

struct OutputCard: View {
    @ObservedObject var model: HUDModel
    /// The SF Symbol for the run phase (HUDView.statusSymbol).
    var symbol: String

    @Namespace private var glass
    /// How far the card's end has pulled off the close disc: 0 over it, 1 apart by the gap.
    @State private var apart: CGFloat = 0
    /// True from the close press until the output goes: the disc is being swallowed.
    @State private var closing = false

    /// The close disc: the Settings gear's Pill disc, `gap` apart from the card, which is a Pill capsule
    /// while closed. Card and disc together keep the bar's width.
    static let disc = Pill.height
    static let gap = Pill.gap
    static let width = Pill.width
    /// `MarsExpandingSearchField`: the end pulls off the disc on the island spring and swallows it on a
    /// critically damped one; the output goes `fuse` after the press, once the two are one body.
    static let split = Animation.spring(duration: 0.5, bounce: 0.28)
    static let join = Animation.spring(duration: 0.32, bounce: 0).delay(0.02)
    static let fuse: Double = 0.3
    /// Without a glass container (before macOS 26) the disc under the card would stack a second material.
    static var morphs: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }

    /// A finished, failed or queued run has an output to close; a running one does not.
    private var closable: Bool { model.phase != .running && model.phase != .idle }
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The transcript, or the activity line alone when nothing was noted (a voice error never starts a run).
    private var lines: [String] { model.transcript.isEmpty ? [model.activity] : model.transcript }

    /// The disc stays mounted under the card's trailing end; the card pulls away from it on `apart`, so
    /// the container draws the liquid neck sideways between them (liquid-morph: never `if closable`).
    var body: some View {
        GlassMorph(spacing: Self.gap) {
            ZStack(alignment: .topTrailing) {
                closeDisc
                card.padding(.trailing, (Self.disc + Self.gap) * apart)
            }
        }
        // The container draws its glass in its own colour scheme: without this it follows a light system
        // appearance, so the card came out lighter than the bar and its text turned black.
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: Self.width)
        .onAppear { if closable { split() } }
        .onChange(of: closable) { _, now in
            if now { split() } else if !closing { withAnimation(reduceMotion ? nil : Self.join) { apart = 0 } }
        }
    }

    /// A click on the text opens or closes the transcript. It is a Button: the panel moves by its
    /// background, which swallows plain tap gestures.
    private var card: some View {
        // Closed it is a Pill capsule: one line in the pill type, the pill's height and inset; open, the
        // transcript hangs under that same header row.
        let shape = RoundedRectangle(cornerRadius: Pill.height / 2, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: Pill.spacing) {
                Button { withAnimation(.easeOut(duration: 0.18)) { model.expanded.toggle() } } label: {
                    HStack(alignment: .center, spacing: Pill.spacing) {
                        Image(systemName: symbol)
                        Text(model.expanded ? String(localized: "Output") : model.activity)
                            .lineLimit(1).truncationMode(.tail)
                            // Running: light sweeps across the text, left to right (the rainbow is for listening only).
                            .shimmer(model.phase == .running && !model.expanded)
                        Spacer(minLength: 0)
                    }
                    .frame(height: Pill.height)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(model.expanded ? "Collapse the output" : "Expand the output")
                if model.phase == .running {
                    PillChevron(open: model.expanded).foregroundStyle(.secondary)
                }
            }
            if model.expanded { transcript.padding(.bottom, Pill.inset) }
        }
        .font(Pill.font)
        .padding(.horizontal, Pill.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .darkGlass(in: shape)
        .glassID("card", in: glass)
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        Text(line).font(.system(size: 12)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).id(i)
                    }
                }
            }
            .frame(maxHeight: HUDController.expandedExtra - 70)
            .onChange(of: model.transcript.count) { proxy.scrollTo(model.transcript.count - 1, anchor: .bottom) }
            .onChange(of: model.transcript.last) { proxy.scrollTo(model.transcript.count - 1, anchor: .bottom) }
        }
    }

    /// The cross, 0–1: it grows in as the disc leaves the card and goes at once on the close press.
    private var glyph: CGFloat { closing || !closable ? 0 : min(1, max(0, (apart - 0.3) / 0.5)) }

    private var closeDisc: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .scaleEffect(0.5 + 0.5 * glyph)
                .opacity(glyph)
                .animation(closing ? .easeOut(duration: 0.12) : nil, value: closing)
                .pillDisc()
                .glassID("close", in: glass)
        }
        .buttonStyle(.plain)
        .opacity(Self.morphs ? 1 : apart)
        .allowsHitTesting(closable && !closing)
        .accessibilityHidden(!closable)
        .help("Close the output")
    }

    private func split() {
        withAnimation(reduceMotion ? nil : Self.split) { apart = 1 }
    }

    /// The disc melts back into the card; once they are one body the output goes and the bar is idle.
    private func close() {
        guard closable, !closing else { return }
        closing = true
        withAnimation(reduceMotion ? nil : Self.join) { apart = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : Self.fuse)) {
            withAnimation(.easeOut(duration: 0.18)) { model.dismissOutput() }
            closing = false
        }
    }
}
