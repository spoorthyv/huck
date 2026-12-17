//
//  BottomBarPlacement.swift
//  Huck
//

import SwiftUI

extension View {
    /// Sets a floating bar along the bottom of the screen down into the space
    /// kept clear for the home indicator, as the system's floating bars sit.
    /// Shared by the feed's bars, so whichever is along the bottom sits at
    /// the same height.
    func lowersIntoHomeIndicator() -> some View {
        modifier(HomeIndicatorLowering())
    }
}

/// Lowers a bottom bar by 13pt, so it's lower on the screen while staying 8pt
/// above the home indicator, which runs about 13pt up from the screen's edge.
/// Less where the space kept clear is shallower, and none without one, on an
/// iPhone with a Home button.
private struct HomeIndicatorLowering: ViewModifier {
    /// The space kept clear below the bar, read outside the lowering, which
    /// moves only the bar within it.
    @State private var bottomSafeArea: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.bottom, -min(13, max(bottomSafeArea - 21, 0)))
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: {
                bottomSafeArea = $0
            }
    }
}
