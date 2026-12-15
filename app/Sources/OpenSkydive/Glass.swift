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

/// The small brand mark as a SwiftUI image.
struct BrandBadge: View {
    var size: CGFloat = 22
    var body: some View {
        Image(nsImage: BrandMark.appIcon(size: size * 2))
            .resizable()
            .frame(width: size, height: size)
    }
}
