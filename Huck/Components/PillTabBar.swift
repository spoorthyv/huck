//
//  PillTabBar.swift
//  Huck
//
//  Created by James Asbury on 9/23/26.
//

import SwiftUI

/// A tab that can be drawn as one of the app's category pills.
protocol PillTab: Hashable {
    /// Shown only while the tab is selected.
    var title: LocalizedStringKey { get }
    /// Always visible in the pill, selected or not.
    var systemImage: String { get }
    /// The pill's fill color when selected, as `PillTabColors` adapts it.
    var color: Color { get }
    /// An exact fill for the selected pill, used as is instead; `nil` to
    /// work one out from `color`.
    var selectedFill: Color? { get }
}

extension PillTab {
    var selectedFill: Color? { nil }
}

/// The app's shared tab strip, à la the Mail app's category tabs: each tab is a
/// symbol in a capsule that expands to reveal its title when selected. Used by
/// the feed, the profile, the likes/favorites screens, and search.
///
/// The strip scrolls horizontally only when the pills don't fit — with a handful
/// of tabs it still reads as a plain, static row. Its size is chosen in
/// Settings (see `PillTabSize`), and its colors are worked out against the
/// theme's background (see `PillTabColors`).
struct PillTabBar<Tab: PillTab>: View {
    let tabs: [Tab]
    @Binding var selection: Tab

    @Environment(\.pillTabSize) private var size
    @Environment(\.self) private var environment

    /// Scales the medium size's fixed measurements with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let background = ThemeStyle(role: .background).resolve(in: environment).resolve(in: environment)
        let unselectedFill = PillTabColors.unselectedFill(on: background)
        let unselectedSymbol = PillTabColors.unselectedSymbol(on: unselectedFill)
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(tabs, id: \.self) { tab in
                    pill(for: tab, unselectedFill: Color(unselectedFill), unselectedSymbol: Color(unselectedSymbol))
                }
            }
            .padding(.horizontal)
            .padding(.top, 4)
            .padding(.bottom, 8)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        // Animate the pills for selection changes that come from outside the
        // strip — a swipe of a pager below it, say — not just from taps.
        .animation(.snappy(duration: 0.3), value: selection)
    }

    /// A single tab pill. Unselected it shows only its symbol on a neutral fill;
    /// selected it fills with a soft take on the tab's color and expands to
    /// include the title.
    private func pill(for tab: Tab, unselectedFill: Color, unselectedSymbol: Color) -> some View {
        let selected = selection == tab
        let fill = selected
            ? tab.selectedFill ?? Color(PillTabColors.selectedFill(for: tab.color.resolve(in: environment)))
            : unselectedFill
        return Button {
            withAnimation(.snappy(duration: 0.3)) { selection = tab }
        } label: {
            HStack(spacing: size.iconSpacing) {
                Image(systemName: tab.systemImage)
                if selected {
                    Text(tab.title)
                        .fontWeight(.semibold)
                        .fixedSize()
                }
            }
            .font(size.font)
            .foregroundStyle(selected ? Color.white : unselectedSymbol)
            .padding(.vertical, size.verticalPadding)
            .padding(.horizontal, size.horizontalPadding(selected: selected))
            .frame(
                minWidth: size.minWidth(selected: selected).map { $0 * scale },
                minHeight: size.minHeight.map { $0 * scale }
            )
            .background {
                Capsule(style: .continuous)
                    .fill(fill)
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        // Set apart from other buttons with the same label — a story row's
        // Comments button sits right below the Comments pill.
        .accessibilityIdentifier("pillTab")
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}

#Preview {
    @Previewable @State var tab: SearchTab = .stories
    VStack {
        PillTabBar(tabs: SearchTab.allCases, selection: $tab)
        Divider()
        Spacer()
    }
}
