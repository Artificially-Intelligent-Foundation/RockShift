// The other tasks acting on the Mac, one glass capsule each under the command bar's status row:
// the agent, what it is doing now (with a text shimmer while it acts) and how long it has run.
import SwiftUI

struct TaskList: View {
    @ObservedObject var board: TaskBoard

    var body: some View {
        let v = board.visible
        if !v.rows.isEmpty {
            // Once a second, so a quiet agent turns "done" and the elapsed time moves.
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                VStack(spacing: TaskBoard.rowSpacing) {
                    ForEach(v.rows) { TaskRow(item: $0, now: ctx.date) }
                    if v.more > 0 {
                        Text("+\(v.more) more running")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: TaskBoard.rowHeight)
                            .darkGlass(in: Capsule())
                    }
                }
                .frame(width: 560)
            }
            .transition(.opacity)
        }
    }
}

struct TaskRow: View {
    let item: TaskBoard.Item
    let now: Date

    var body: some View {
        let active = item.isActive(at: now)
        HStack(spacing: 8) {
            Image(systemName: active ? "sparkle" : "checkmark.circle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? Color.primary : Color.secondary)
            Text(item.agent).font(.system(size: 13, weight: .bold)).lineLimit(1).fixedSize()
            Text(item.line)
                .font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.tail)
                .foregroundStyle(active ? Color.primary : Color.secondary)
                .shimmer(active)
            Spacer(minLength: 0)
            // A quiet agent reads as done (direct MCP calls send no end event).
            Text(active ? Self.elapsed(from: item.started, to: now) : "Done")
                .font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: 560, minHeight: TaskBoard.rowHeight, maxHeight: TaskBoard.rowHeight)
        .darkGlass(in: Capsule())
        .help("\(item.agent): \(item.line) · \(item.steps) step\(item.steps == 1 ? "" : "s")")
    }

    static func elapsed(from a: Date, to b: Date) -> String {
        let s = max(0, Int(b.timeIntervalSince(a)))
        return s < 60 ? "\(s)s" : "\(s / 60)m \(s % 60)s"
    }
}
