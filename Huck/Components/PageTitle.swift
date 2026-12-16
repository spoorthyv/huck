import SwiftUI

extension View {
    /// The font of a feed page's large title: a little smaller and lighter
    /// than the system's large title, 32 points semibold at the default
    /// text size, scaling with Dynamic Type as the large title does.
    func pageTitleFont() -> some View {
        modifier(PageTitleFont())
    }
}

private struct PageTitleFont: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 32

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: .semibold))
    }
}
