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

    /// The fill the pill takes when selected: its exact fill if it has one,
    /// or one worked out from its color.
    func resolvedSelectedFill(in environment: EnvironmentValues) -> Color {
        selectedFill ?? Color(PillTabColors.selectedFill(for: color.resolve(in: environment)))
    }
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
    /// The space around the pills: at the strip's ends, and kept beside a
    /// pill scrolled into view, and above and below them.
    var insets = EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16)
    /// The space between pills.
    var spacing: CGFloat = 10
    /// Whether the strip scrolls to keep the selected pill in its middle,
    /// as far as its ends allow, rather than only as far as shows it whole.
    var centersSelection = false
    /// Whether the edit pill stands selected in place of a tab, as when the
    /// tabs' editor is the page showing.
    var isEditSelected = false
    /// Adds a last pill, a pencil in a filled circle, that runs this to edit the tabs.
    var onEdit: (() -> Void)?

    @Environment(\.pillTabSize) private var size
    @Environment(\.self) private var environment

    /// Scales the medium size's fixed measurements with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    /// Where the strip is scrolled, and how much of it shows.
    @State private var scrollPosition = ScrollPosition()
    /// Kept out of the view's state: it changes every frame the strip
    /// scrolls, and is only read when scrolling it, so it needn't redraw.
    @State private var strip = StripGeometryBox()
    /// Each pill's frame along the strip, for scrolling the selected one
    /// into view.
    @State private var pillFrames: [Tab: CGRect] = [:]
    @State private var editPillFrame: CGRect?

    var body: some View {
        let background = ThemeStyle(role: .background).resolve(in: environment).resolve(in: environment)
        let unselectedFill = PillTabColors.unselectedFill(on: background)
        let unselectedSymbol = PillTabColors.unselectedSymbol(on: unselectedFill)
        ScrollView(.horizontal) {
            HStack(spacing: spacing) {
                ForEach(tabs, id: \.self) { tab in
                    pill(for: tab, unselectedFill: Color(unselectedFill), unselectedSymbol: Color(unselectedSymbol))
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.stripSpace)) } action: {
                            pillFrames[tab] = $0
                        }
                }
                if let onEdit {
                    editPill(action: onEdit, fill: Color(unselectedFill), symbol: Color(unselectedSymbol))
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.stripSpace)) } action: {
                            editPillFrame = $0
                        }
                }
            }
            .padding(insets)
            .coordinateSpace(.named(Self.stripSpace))
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: StripGeometry.self) { geometry in
            StripGeometry(visibleRect: geometry.visibleRect, contentWidth: geometry.contentSize.width)
        } action: { old, geometry in
            strip.geometry = geometry
            // Laid out anew at another width — first shown, or the screen
            // resized — the selected pill is found a place again.
            if old.visibleRect.width != geometry.visibleRect.width {
                revealSelection(animated: false)
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        // Animate the pills for selection changes that come from outside the
        // strip — a swipe of a pager below it, say — not just from taps.
        .animation(.snappy(duration: 0.3), value: selection)
        .animation(.snappy(duration: 0.3), value: isEditSelected)
        // Keeps the selected pill on screen, however it was chosen. Read from
        // its frame rather than the selection, so it goes by the pill's
        // width once selected, title and all.
        .onChange(of: selectedFrame, initial: true) { old, _ in
            revealSelection(animated: old != nil)
        }
    }

    /// Scrolls the strip only as far as it takes to show the selected pill
    /// whole, with the strip's margin beside it. A pill already in full
    /// view leaves the strip where it is. Or, when `centersSelection` is
    /// set, scrolls it to the strip's middle, stopping at the strip's ends,
    /// so the first pills stay at the leading edge.
    private func revealSelection(animated: Bool) {
        // Nothing to go by until the strip has been laid out at a width that
        // holds the pill. It's laid out narrower while offscreen, say, behind
        // a pushed page, and a scroll asked for then lands later, once it's
        // full width.
        guard let frame = selectedFrame, let strip = strip.geometry,
              strip.visibleRect.width >= frame.width + 2 * margin else { return }
        let visible = strip.visibleRect
        let target: CGFloat
        if centersSelection {
            target = frame.midX - visible.width / 2
        } else if frame.minX - margin < visible.minX {
            target = frame.minX - margin
        } else if frame.maxX + margin > visible.maxX {
            target = frame.maxX + margin - visible.width
        } else {
            return
        }
        let x = min(max(target, 0), max(strip.contentWidth - visible.width, 0))
        withAnimation(animated ? .snappy(duration: 0.3) : nil) {
            scrollPosition.scrollTo(x: x)
        } completion: {
            finishReveal(at: x)
        }
    }

    /// Finishes a scroll to the strip's end that was asked for while a pill
    /// grew: the scroll view stops it where the strip ended then, and takes
    /// its full length only a moment after the pill's done growing. Asked
    /// for by its edge, since the same point again reads as no change.
    private func finishReveal(at x: CGFloat) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            guard let strip = strip.geometry, abs(strip.visibleRect.minX - x) > 0.5,
                  x >= strip.contentWidth - strip.visibleRect.width - 0.5 else { return }
            withAnimation(.snappy(duration: 0.2)) {
                scrollPosition.scrollTo(edge: .trailing)
            }
        }
    }

    /// The frame of the pill standing selected, the edit pill's included.
    private var selectedFrame: CGRect? {
        isEditSelected ? editPillFrame : pillFrames[selection]
    }

    /// The space kept beside a pill scrolled into view.
    private var margin: CGFloat { insets.leading }
    private static var stripSpace: String { "pillStrip" }

    /// A single tab pill. Unselected it shows only its symbol on a neutral fill;
    /// selected it fills with a soft take on the tab's color and expands to
    /// include the title.
    private func pill(for tab: Tab, unselectedFill: Color, unselectedSymbol: Color) -> some View {
        let selected = !isEditSelected && selection == tab
        let fill = selected ? tab.resolvedSelectedFill(in: environment) : unselectedFill
        return Button {
            withAnimation(.snappy(duration: 0.3)) { selection = tab }
        } label: {
            capsule(selected: selected, fill: fill) {
                HStack(spacing: size.iconSpacing) {
                    Image(systemName: tab.systemImage)
                    if selected {
                        Text(tab.title)
                            .fontWeight(.semibold)
                            .fixedSize()
                    }
                }
                .foregroundStyle(selected ? Color.white : unselectedSymbol)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        // Set apart from other buttons with the same label — a story row's
        // Comments button sits right below the Comments pill.
        .accessibilityIdentifier("pillTab")
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    /// The last pill, a pencil in a filled circle as solid as the tabs'
    /// symbols, which opens the tabs' editor. Selected, when the editor is a
    /// page showing, it fills grey and spells out its title as a tab does.
    private func editPill(action: @escaping () -> Void, fill: Color, symbol: Color) -> some View {
        let selected = isEditSelected
        return Button {
            withAnimation(.snappy(duration: 0.3)) { action() }
        } label: {
            capsule(selected: selected, fill: selected ? Color(.systemGray) : fill) {
                HStack(spacing: size.iconSpacing) {
                    Image(systemName: "pencil.circle.fill")
                    if selected {
                        Text("Edit Tabs")
                            .fontWeight(.semibold)
                            .fixedSize()
                    }
                }
                .foregroundStyle(selected ? Color.white : symbol)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Edit Tabs")
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    /// A pill's content in its capsule, at the chosen size.
    private func capsule(selected: Bool, fill: Color, @ViewBuilder content: () -> some View) -> some View {
        content()
            .font(size.font)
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
}

/// How much of the strip shows, and how long it is.
private struct StripGeometry: Equatable {
    var visibleRect: CGRect
    var contentWidth: CGFloat
}

/// The strip's latest geometry, in a plain reference that SwiftUI doesn't
/// observe, so writing it redraws nothing.
private final class StripGeometryBox {
    var geometry: StripGeometry?
}

#Preview {
    @Previewable @State var tab: SearchTab = .stories
    VStack {
        PillTabBar(tabs: SearchTab.allCases, selection: $tab)
        Divider()
        Spacer()
    }
}
