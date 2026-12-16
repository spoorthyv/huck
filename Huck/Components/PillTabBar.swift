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
    /// The space around the pills: at the strip's ends, and above and below
    /// them.
    var insets = EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16)
    /// The space between pills.
    var spacing: CGFloat = 10
    /// Whether the edit pill stands selected in place of a tab, as when the
    /// tabs' editor is the page showing.
    var isEditSelected = false
    /// Whether pills that aren't selected sit on a fill of their own, or
    /// only show their symbols, as on a glass bar that is the fill.
    var showsUnselectedFill = true
    /// Adds a last pill, a pencil in a filled circle, that runs this to edit the tabs.
    var onEdit: (() -> Void)?

    @Environment(\.pillTabSize) private var size
    @Environment(\.self) private var environment

    /// Scales the medium size's fixed measurements with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    /// Where the strip is scrolled, and how much of it shows.
    @State private var scrollPosition = ScrollPosition()
    /// Where the strip's scrolled, and how many scrolls it's been asked for.
    /// Kept out of the view's state: the first changes every frame the
    /// strip scrolls, and both are only read when scrolling it, so they
    /// needn't redraw.
    @State private var strip = StripGeometryBox()
    /// Each pill's frame along the strip, for checking a scroll to the
    /// selected one came to rest in the right place.
    @State private var frames: [Pill: CGRect] = [:]

    /// A pill in the strip: one of the tabs, or the last pill, to edit them.
    private enum Pill: Hashable {
        case tab(Tab)
        case edit
    }

    var body: some View {
        let background = ThemeStyle(role: .background).resolve(in: environment).resolve(in: environment)
        let unselectedFill = PillTabColors.unselectedFill(on: background)
        let unselectedSymbol = PillTabColors.unselectedSymbol(on: unselectedFill)
        let unselectedPillFill = showsUnselectedFill ? Color(unselectedFill) : .clear
        ScrollView(.horizontal) {
            HStack(spacing: spacing) {
                ForEach(Array(tabs.enumerated()), id: \.element) { position, tab in
                    pill(for: tab, unselectedFill: unselectedPillFill, unselectedSymbol: Color(unselectedSymbol))
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.stripSpace)) } action: {
                            frames[.tab(tab)] = $0
                        }
                        .id(position)
                }
                if let onEdit {
                    editPill(action: onEdit, fill: unselectedPillFill, symbol: Color(unselectedSymbol))
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.stripSpace)) } action: {
                            frames[.edit] = $0
                        }
                        .id(tabs.count)
                }
            }
            .scrollTargetLayout()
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
        // A scroll to the selection that comes to rest off its mark, as one
        // can in a quick run of swipes, is put right.
        .onScrollPhaseChange { old, new in
            if old == .animating, new == .idle { correctSelection() }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        // Animate the pills for selection changes that come from outside the
        // strip — a swipe of a pager below it, say — not just from taps.
        .animation(Self.motion, value: selection)
        .animation(Self.motion, value: isEditSelected)
        // Keeps the selected pill in the middle, however it was chosen.
        .onChange(of: selectedPill, initial: true) { old, new in
            revealSelection(animated: old != new)
        }
    }

    /// Scrolls the strip to keep the selected pill in its middle, as far as
    /// the strip's ends allow, so the first pills stay at the leading edge
    /// and the last at the trailing one. Asked for by the pill's place, so the
    /// scroll view finds the spot from its own layout as it scrolls, the
    /// pills' new widths and the strip's new length included.
    private func revealSelection(animated: Bool) {
        // Each scroll is numbered, and only the latest goes ahead: in a quick
        // run of swipes, one asked for earlier but run later would otherwise
        // carry the strip past the pill now selected.
        strip.revealCount += 1
        let reveal = strip.revealCount
        let position = selectedPosition
        // Asked for after this update, not during it: a scroll set while the
        // strip's laid out for the new selection lands at once, unanimated.
        Task { @MainActor in
            guard reveal == strip.revealCount, let position else { return }
            withAnimation(animated ? Self.scrollMotion : nil) {
                scrollPosition.scrollTo(id: position, anchor: .center)
            }
        }
    }

    /// Puts the selected pill back in the middle if a scroll to it came to
    /// rest elsewhere. Asked for by point, as the same pill again reads as
    /// no change.
    private func correctSelection() {
        guard let x = centeredOffset(), let geometry = strip.geometry,
              abs(geometry.visibleRect.minX - x) > 1 else { return }
        withAnimation(.smooth(duration: 0.3)) {
            scrollPosition.scrollTo(x: x)
        }
    }

    /// Where the strip scrolls to put the selected pill in its middle, held
    /// within its ends. None until the strip has been laid out at a width
    /// that holds the pill: it's laid out narrower while offscreen, say,
    /// behind a pushed page.
    private func centeredOffset() -> CGFloat? {
        guard let frame = frames[selectedPill], let geometry = strip.geometry,
              geometry.visibleRect.width >= frame.width + 2 * margin else { return nil }
        let width = geometry.visibleRect.width
        return min(max(frame.midX - width / 2, 0), max(geometry.contentWidth - width, 0))
    }

    /// Where the selected pill stands in the strip, which the pills go by
    /// for scrolling to them: the edit pill last, after the tabs.
    private var selectedPosition: Int? {
        isEditSelected ? tabs.count : tabs.firstIndex(of: selection)
    }

    /// The pill standing selected, the edit pill included.
    private var selectedPill: Pill {
        isEditSelected ? .edit : .tab(selection)
    }

    /// How the pills grow and shrink as the selection changes.
    private static var motion: Animation { .snappy(duration: 0.3) }

    /// How the strip scrolls to bring the selection to its middle: a touch
    /// longer than the pills take, and with no bounce, so it glides along
    /// behind them rather than snapping.
    private static var scrollMotion: Animation { .smooth(duration: 0.4) }

    /// The space a pill needs either side of it to be scrolled into view.
    private var margin: CGFloat { insets.leading }
    private static var stripSpace: String { "pillStrip" }

    /// A single tab pill. Unselected it shows only its symbol on a neutral fill;
    /// selected it fills with a soft take on the tab's color and expands to
    /// include the title.
    private func pill(for tab: Tab, unselectedFill: Color, unselectedSymbol: Color) -> some View {
        let selected = !isEditSelected && selection == tab
        let fill = selected ? tab.resolvedSelectedFill(in: environment) : unselectedFill
        return Button {
            withAnimation(Self.motion) { selection = tab }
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
            withAnimation(Self.motion) { action() }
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
    /// How many scrolls to the selection have been asked for, so a late one
    /// can tell it's been superseded.
    var revealCount = 0
}

#Preview {
    @Previewable @State var tab: SearchTab = .stories
    VStack {
        PillTabBar(tabs: SearchTab.allCases, selection: $tab)
        Divider()
        Spacer()
    }
}
