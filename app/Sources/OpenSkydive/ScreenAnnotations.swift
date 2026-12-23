import AppKit

@MainActor
final class ScreenAnnotations {
    private var panels: [NSPanel] = []
    func show(shape: String, x: Double, y: Double, width: Double, height: Double, text: String) {
        if shape == "clear" { clear(); return }
        guard let screen = NSScreen.screens.first else { return }
        let left = min(x, x + width), top = min(y, y + height)
        let w = max(40, abs(width)), h = max(32, abs(height))
        let rect = NSRect(x: left - 8, y: screen.frame.maxY - top - h - 8, width: w + 16, height: h + 16)
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = AnnotationView(frame: NSRect(origin: .zero, size: rect.size), shape: shape, text: text, reverse: width * height < 0)
        panel.orderFrontRegardless()
        panels.append(panel)
        if panels.count > 24 { panels.removeFirst().close() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self, weak panel] in
            guard let self, let panel else { return }
            panel.close()
            self.panels.removeAll { $0 === panel }
        }
    }
    func clear() { panels.forEach { $0.close() }; panels.removeAll() }
}

private final class AnnotationView: NSView {
    let shape: String
    let text: String
    let reverse: Bool
    init(frame: NSRect, shape: String, text: String, reverse: Bool) {
        self.shape = shape; self.text = text; self.reverse = reverse
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemBlue.withAlphaComponent(0.9).setStroke()
        let area = bounds.insetBy(dx: 8, dy: 8)
        let path: NSBezierPath
        switch shape {
        case "box": path = NSBezierPath(roundedRect: area, xRadius: 6, yRadius: 6)
        case "circle": path = NSBezierPath(ovalIn: area)
        case "line":
            path = NSBezierPath(); path.move(to: NSPoint(x: area.minX, y: reverse ? area.minY : area.maxY)); path.line(to: NSPoint(x: area.maxX, y: reverse ? area.maxY : area.minY))
        default: path = NSBezierPath()
        }
        path.lineWidth = 3; path.stroke()
        if shape == "label" { (text as NSString).draw(at: NSPoint(x: 8, y: 8), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 16), .foregroundColor: NSColor.systemBlue]) }
    }
}
