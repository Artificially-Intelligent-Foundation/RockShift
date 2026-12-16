// A row of small glass chips under a menu row: the thinking level of a planner model, or the Claude
// Code decider's model and effort. The picked chip is filled; a click picks without closing the card.
import SwiftUI

struct LevelChips: View {
    let title: LocalizedStringKey
    let options: [String]
    let picked: String
    let pick: (String) -> Void

    var body: some View {
        HStack(spacing: 5) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(minWidth: 58, alignment: .leading)
            ForEach(options, id: \.self) { o in
                Chip(label: LevelChips.label(o), on: o == picked) { pick(o) }
            }
        }
        .padding(.leading, 28)
        .padding(.trailing, 8)
        .padding(.vertical, 3)
    }

    /// Display name of a level or model id; the service sends ids, never displayed text.
    static func label(_ id: String) -> String {
        switch id {
        case "off": return String(localized: "Off")
        case "low": return String(localized: "Low")
        case "medium": return String(localized: "Medium")
        case "high": return String(localized: "High")
        case "xhigh": return String(localized: "Extra high")
        case "max": return String(localized: "Max")
        default: return id.prefix(1).uppercased() + id.dropFirst()
        }
    }
}

private struct Chip: View {
    let label: String
    let on: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11.5, weight: on ? .semibold : .medium))
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Capsule().fill(Color.white.opacity(on ? 0.26 : hover ? 0.14 : 0.07)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(on ? 0.35 : 0), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
