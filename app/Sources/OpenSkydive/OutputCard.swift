// The output card under the command bar: what the run is doing or how it ended, as wide as the bar.
// A capsule while closed, the whole transcript once opened (HUDController grows the panel downward).
import SwiftUI

struct OutputCard: View {
    @ObservedObject var model: HUDModel
    /// The SF Symbol for the run phase (HUDView.statusSymbol).
    var symbol: String

    /// The transcript, or the activity line alone when nothing was noted (a voice error never starts a run).
    private var lines: [String] { model.transcript.isEmpty ? [model.activity] : model.transcript }

    /// The run output as wide as the bar: a capsule while closed, the whole transcript once opened (the
    /// panel grows downward). A click on the text opens or closes it; once the run is over (finished,
    /// failed or queued) a circled cross on the right closes the output, like the clear button of an iOS
    /// search field. Both are Buttons, each with its own hit area and pressed state.
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: model.expanded ? 20 : 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Button { withAnimation(.easeOut(duration: 0.18)) { model.expanded.toggle() } } label: {
                    HStack(alignment: .center, spacing: 8) {
                        Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                        Text(model.expanded ? "Output" : model.activity)
                            .font(.system(size: 13, weight: .semibold)).lineLimit(2).truncationMode(.tail)
                            .multilineTextAlignment(.leading)
                            // Running: light sweeps across the text, left to right (the rainbow is for listening only).
                            .shimmer(model.phase == .running && !model.expanded)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(model.expanded ? "Collapse the output" : "Expand the output")
                if model.phase == .running {
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(model.expanded ? 180 : 0))
                } else {
                    Button { withAnimation(.easeOut(duration: 0.18)) { model.dismissOutput() } } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17, weight: .regular))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(Color.primary)
                            .frame(width: 28, height: 28)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Close the output")
                }
            }
            if model.expanded {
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
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: 560, alignment: .leading)
        .darkGlass(in: shape)
    }
}
