import SwiftUI

/// The Figma's "Customize Player": drag items from the palette into the bar's left, centre
/// and right groups, around inside them, or back to the palette to remove them. Every drag
/// also has a menu command (right-click, or VoiceOver actions) so it works without a mouse.
struct CustomizeControlBarSheet: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var layout = ControlBarLayout()
    @State private var hasLoaded = false
    @State private var drag = BarDrag()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Customize Control Bar")
                .font(.inter(16, .medium))
                .foregroundStyle(Theme.textBright)
            Text("Drag items into the bar, around in it, or back down here to remove them. Right-click an item for the same commands.")
                .font(.inter(13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Text("Layout")
                    .font(.inter(13))
                    .foregroundStyle(Theme.textSecondary)
                Picker("Layout", selection: $layout.style) {
                    ForEach(ControlBarLayout.Style.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .accessibilityIdentifier("customize.layout")
            }

            BarPreview(layout: $layout)

            Palette(layout: $layout)

            HStack {
                Button("Restore Default") { layout = .standard }
                    .disabled(layout == .standard)
                    .accessibilityIdentifier("customize.restore")
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    settings.controlBarLayout = layout
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(layout == settings.controlBarLayout)
                .accessibilityIdentifier("customize.save")
            }
            .font(.inter(13))
        }
        .padding(24)
        .frame(width: 760)
        .background(Theme.bar)
        .coordinateSpace(.named(BarDrag.space))
        .overlay(alignment: .topLeading) {
            if let item = drag.item {
                ItemTile(item: item, compact: true)
                    .background(Theme.panel.opacity(0.9), in: .rect(cornerRadius: 6))
                    .position(drag.location)
                    .allowsHitTesting(false)
            }
        }
        .environment(drag)
        .onChange(of: drag.dropped) { _, dropped in
            guard let dropped else { return }
            drag.dropped = nil
            layout.drop(dropped.payload, on: dropped.target)
        }
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            layout = settings.controlBarLayout
        }
    }
}

/// What a drag carries: a palette item, or an item already in the bar.
private enum DragPayload: Equatable {
    case palette(ControlItem)
    case bar(ControlBarLayout.Slot)
}

/// Where a drag can end: on a bar item (lands before it), a group (at its end), or the palette.
private enum DropTarget: Hashable {
    case item(ControlBarLayout.Slot)
    case zone(ControlBarLayout.Zone)
    case palette
}

/// The drag in progress inside the sheet. The items drag with an ordinary drag gesture,
/// not system drag and drop: nothing leaves the sheet, and it works the same in UI tests.
@MainActor
@Observable
private final class BarDrag {
    nonisolated static let space = "customizeControlBar"

    struct Drop: Equatable {
        var payload: DragPayload
        var target: DropTarget
    }

    var payload: DragPayload?
    var item: ControlItem?
    var location: CGPoint = .zero
    /// Each target's frame in the sheet.
    var frames: [DropTarget: CGRect] = [:]
    /// Set when a drag ends on a target; the sheet applies it to the layout.
    var dropped: Drop?

    /// The innermost target under the pointer.
    var target: DropTarget? {
        guard payload != nil else { return nil }
        let hits = frames.filter { $0.value.contains(location) }.map(\.key)
        return hits.first { if case .item = $0 { true } else { false } }
            ?? hits.first { if case .zone = $0 { true } else { false } }
            ?? hits.first { $0 == .palette }
    }

    func moved(_ payload: DragPayload, item: ControlItem, to location: CGPoint) {
        self.payload = payload
        self.item = item
        self.location = location
    }

    func ended() {
        if let payload, let target { dropped = Drop(payload: payload, target: target) }
        payload = nil
        item = nil
    }
}

extension View {
    /// Makes this view draggable within the sheet, carrying `payload`.
    fileprivate func barDraggable(_ payload: DragPayload, item: ControlItem, drag: BarDrag) -> some View {
        gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named(BarDrag.space))
                .onChanged { drag.moved(payload, item: item, to: $0.location) }
                .onEnded { _ in drag.ended() }
        )
    }

    /// Records this view's frame as a drop target.
    fileprivate func dropTarget(_ target: DropTarget, drag: BarDrag) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BarDrag.space)) } action: { drag.frames[target] = $0 }
            .onDisappear { drag.frames[target] = nil }
    }
}

extension ControlBarLayout {
    /// Applies a drop of `payload` on `target`.
    fileprivate mutating func drop(_ payload: DragPayload, on target: DropTarget) {
        switch (payload, target) {
        case (.palette(let item), .item(let slot)): add(item, at: slot)
        case (.palette(let item), .zone(let zone)): add(item, at: Slot(zone: zone, index: self[zone].count))
        case (.bar(let source), .item(let slot)): move(from: source, to: slot)
        case (.bar(let source), .zone(let zone)): // to the end
            move(from: source, to: Slot(zone: zone, index: self[zone].count))
        case (.bar(let source), .palette): remove(at: source)
        case (.palette, .palette): break
        }
    }
}

/// The bar's groups as drop targets, top to bottom in the order they sit left to right,
/// with the seek bar where it will be: on top for two rows, before the right group for one.
private struct BarPreview: View {
    @Binding var layout: ControlBarLayout

    var body: some View {
        VStack(spacing: 6) {
            if layout.style == .twoRows { SeekBarToken() }
            ZoneBox(zone: .leading, layout: $layout)
            ZoneBox(zone: .center, layout: $layout)
            if layout.style == .oneRow { SeekBarToken() }
            ZoneBox(zone: .trailing, layout: $layout)
        }
        .padding(10)
        .background(Theme.panel, in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).stroke(Theme.barStroke) }
    }
}

private struct SeekBarToken: View {
    var body: some View {
        HStack(spacing: 6) {
            Text("0:00").monospacedDigit()
            Capsule().fill(Theme.well).frame(height: 6)
            Text("0:00").monospacedDigit()
        }
        .font(.inter(10))
        .foregroundStyle(Theme.textMuted)
        .padding(.leading, 58)
        .padding(.trailing, 6)
        .frame(maxWidth: .infinity)
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel("Seek bar")
    }
}

/// One group of the bar. Dropping on an item puts the new one before it; dropping on the
/// group's empty space puts it at the end.
private struct ZoneBox: View {
    let zone: ControlBarLayout.Zone
    @Binding var layout: ControlBarLayout
    @Environment(BarDrag.self) private var drag

    private var isTargeted: Bool {
        switch drag.target {
        case .zone(let target): target == zone
        case .item(let slot): slot.zone == zone
        default: false
        }
    }

    var body: some View {
        let items = layout[zone]
        HStack(alignment: .center, spacing: 8) {
            Text(zone.name)
                .font(.inter(11))
                .foregroundStyle(Theme.textMuted)
                .frame(width: 44, alignment: .leading)
            FlowLayout(spacing: 2) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    BarToken(item: item, slot: .init(zone: zone, index: index), layout: $layout)
                }
                if items.isEmpty {
                    Text("Drop items here")
                        .font(.inter(11))
                        .foregroundStyle(Theme.textMuted)
                        .padding(.horizontal, 6)
                        .frame(height: 56)
                }
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isTargeted ? Theme.accentWell : Theme.well, in: .rect(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isTargeted ? Theme.accent : Theme.barStroke, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .dropTarget(.zone(zone), drag: drag)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(zone.name) group")
        .accessibilityIdentifier("customize.zone.\(zone.rawValue)")
    }
}

/// An item in the bar preview.
private struct BarToken: View {
    let item: ControlItem
    let slot: ControlBarLayout.Slot
    @Binding var layout: ControlBarLayout
    @Environment(BarDrag.self) private var drag

    var body: some View {
        ItemTile(item: item, compact: true)
            .opacity(drag.payload == .bar(slot) ? 0.35 : 1)
            .overlay(alignment: .leading) {
                if drag.target == .item(slot) { Theme.accent.frame(width: 2) }
            }
            .barDraggable(.bar(slot), item: item, drag: drag)
            .dropTarget(.item(slot), drag: drag)
            .contextMenu {
                Button("Move Left") { move(by: -1) }
                    .disabled(slot.index == 0)
                Button("Move Right") { move(by: 1) }
                    .disabled(slot.index == layout[slot.zone].count - 1)
                Menu("Move To") {
                    ForEach(ControlBarLayout.Zone.allCases.filter { $0 != slot.zone }, id: \.self) { zone in
                        Button(zone.name) { layout.move(from: slot, to: .init(zone: zone, index: layout[zone].count)) }
                    }
                }
                Divider()
                Button("Remove") { layout.remove(at: slot) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.name)
            .accessibilityHint("In the \(slot.zone.name.lowercased()) group")
            .accessibilityAction(named: "Remove") { layout.remove(at: slot) }
            .accessibilityAction(named: "Move Left") { move(by: -1) }
            .accessibilityAction(named: "Move Right") { move(by: 1) }
            .accessibilityIdentifier("customize.bar.\(slot.zone.rawValue).\(slot.index)")
    }

    private func move(by offset: Int) {
        let target = slot.index + offset
        guard layout[slot.zone].indices.contains(target) else { return }
        layout.move(from: slot, to: .init(zone: slot.zone, index: offset > 0 ? target + 1 : target))
    }
}

/// What isn't in the bar yet. Dropping a bar item here removes it.
private struct Palette: View {
    @Binding var layout: ControlBarLayout
    @Environment(BarDrag.self) private var drag

    private var isTargeted: Bool {
        if case .bar = drag.payload, drag.target == .palette { true } else { false }
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 4)], spacing: 8) {
                ForEach(layout.available) { item in
                    ItemTile(item: item, compact: false)
                        .barDraggable(.palette(item), item: item, drag: drag)
                        .contextMenu {
                            ForEach(ControlBarLayout.Zone.allCases, id: \.self) { zone in
                                Button("Add to \(zone.name)") { add(item, to: zone) }
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(item.name)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("Not in the bar")
                        .accessibilityAction(named: "Add to Left") { add(item, to: .leading) }
                        .accessibilityAction(named: "Add to Centre") { add(item, to: .center) }
                        .accessibilityAction(named: "Add to Right") { add(item, to: .trailing) }
                        .accessibilityIdentifier("customize.palette.\(item.rawValue)")
                }
            }
            .padding(10)
        }
        .frame(height: 200)
        .background(isTargeted ? Theme.accentWell : Theme.well, in: .rect(cornerRadius: 6))
        .dropTarget(.palette, drag: drag)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Items not in the bar")
        .accessibilityIdentifier("customize.palette")
    }

    private func add(_ item: ControlItem, to zone: ControlBarLayout.Zone) {
        layout.add(item, at: .init(zone: zone, index: layout[zone].count))
    }
}

/// An item's icon in a dashed square, with its name below in the palette.
private struct ItemTile: View {
    let item: ControlItem
    let compact: Bool

    var body: some View {
        VStack(spacing: 6) {
            icon
                .font(.system(size: compact ? 13 : 15))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: compact ? 30 : 36, height: compact ? 30 : 36)
                .overlay {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Theme.textMuted, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                }
            Text(item.name)
                .font(.inter(compact ? 10 : 12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: compact ? 64 : 80, height: compact ? 26 : 32, alignment: .top)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }

    @ViewBuilder private var icon: some View {
        switch item {
        case .divider: Theme.textPrimary.frame(width: 1, height: 16)
        case .spacer: Color.clear
        default: Image(systemName: item.symbol)
        }
    }
}

/// Lays its children out in rows, wrapping when the width runs out.
private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}
