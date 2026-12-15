// Glass surfaces: Liquid Glass on macOS 26 and later, a translucent material before that.
import SwiftUI

extension View {
    @ViewBuilder
    func glass<S: Shape>(in shape: S, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(tint.map { Glass.regular.tint($0) } ?? .regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Color.white.opacity(0.18), lineWidth: 0.8))
        }
    }
}

/// The app icon as a SwiftUI image: the bundled design/ icon, or the drawn fallback outside a bundle.
struct BrandBadge: View {
    var size: CGFloat = 22
    private var icon: NSImage {
        Bundle.main.url(forResource: "AppIcon", withExtension: "icns") != nil ? NSApp.applicationIconImage : BrandMark.appIcon(size: size * 2)
    }
    var body: some View {
        Image(nsImage: icon)
            .resizable()
            .frame(width: size, height: size)
    }
}
