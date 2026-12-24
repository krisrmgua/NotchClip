import AppKit
import NotchCore
import SwiftUI

/// The black panel that grows out of the notch: search and pin, filter chips, collections, and the card row.
struct NotchRootView: View {
    @ObservedObject var model: AppModel
    var topInset: CGFloat
    /// Width of the notch, so the corner controls sit either side of it.
    var notchWidth: CGFloat = 200

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            cornerRow
            // The selection bar takes the place of the collections row, so the panel never has to resize.
            if model.selection.isEmpty {
                collectionRow
            } else {
                SelectionBar(model: model)
            }
            ChipBar(model: model)
            cards
        }
        .padding(.horizontal, 14 + FlaredPanelShape.flare)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(FlaredPanelShape().fill(Color.black))
        .onExitCommand { model.onClose?() }
    }

    /// Icon buttons in the top-left and top-right corners, either side of the notch.
    private var cornerRow: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                CornerButton(symbol: "square.grid.2x2", help: "Show everything") {
                    model.kind = nil
                    model.collection = nil
                }
                CornerButton(symbol: "magnifyingglass", help: "Search") {
                    model.searchFocusRequest += 1
                }
                CornerButton(symbol: "clock", active: model.oldestFirst,
                             help: model.oldestFirst ? "Show newest first" : "Show oldest first") {
                    model.oldestFirst.toggle()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear.frame(width: notchWidth)

            HStack(spacing: 8) {
                CornerButton(symbol: model.pinned ? "pin.fill" : "pin", active: model.pinned,
                             help: model.pinned ? "Unpin the panel" : "Keep the panel open") {
                    model.pinned.toggle()
                }
                CornerButton(symbol: "gearshape", help: "Settings") {
                    model.onOpenSettings?()
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: max(topInset, 30))
    }

    private var collectionRow: some View {
        HStack(spacing: 8) {
            CollectionBar(model: model)
            SearchField(text: $model.query, focusRequest: model.searchFocusRequest)
        }
    }

    @ViewBuilder
    private var cards: some View {
        if model.items.isEmpty {
            VStack {
                Spacer()
                Text(model.query.isEmpty ? "Nothing copied yet" : "No matches")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, minHeight: 170)
        } else {
            ClipCarousel(model: model)
        }
    }
}

/// Horizontal card strip with open-to-latest scrolling, chevrons, and mouse-wheel support.
private struct ClipCarousel: View {
    @ObservedObject var model: AppModel
    @State private var focusedID: Int64?
    @StateObject private var wheelTarget = CarouselScrollTarget()

    var body: some View {
        ScrollViewReader { proxy in
            HStack(spacing: 6) {
                if wheelTarget.canScrollLeft {
                    carouselButton(symbol: "chevron.left", help: "Scroll left") {
                        scroll(by: -1, proxy: proxy)
                    }
                    .transition(.opacity)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(model.items) { item in
                            ClipCard(item: item, model: model)
                                .id(item.id)
                        }
                    }
                    .padding(.vertical, 2)
                    .background(ScrollViewBinder(target: wheelTarget))
                }

                if wheelTarget.canScrollRight {
                    carouselButton(symbol: "chevron.right", help: "Scroll right") {
                        scroll(by: 1, proxy: proxy)
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: wheelTarget.canScrollLeft)
            .animation(.easeOut(duration: 0.15), value: wheelTarget.canScrollRight)
            .onAppear {
                wheelTarget.install()
                scrollToLatest(proxy: proxy, animated: false)
            }
            .onDisappear { wheelTarget.remove() }
            .onChange(of: model.openGeneration) { _, _ in
                scrollToLatest(proxy: proxy, animated: true)
            }
            .onChange(of: model.oldestFirst) { _, _ in
                scrollToLatest(proxy: proxy, animated: true)
            }
            .onChange(of: model.items.map(\.id)) { _, _ in
                DispatchQueue.main.async { wheelTarget.refreshEdges() }
            }
        }
    }

    private func carouselButton(symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 28, height: 168)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.1))
                )
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .help(help)
    }

    private func scrollToLatest(proxy: ScrollViewProxy, animated: Bool) {
        guard let id = model.latestScrollTargetID else { return }
        focusedID = id
        let jump = {
            proxy.scrollTo(id, anchor: UnitPoint.leading)
            DispatchQueue.main.async { wheelTarget.refreshEdges() }
        }
        if animated {
            withAnimation(.easeOut(duration: 0.2), jump)
        } else {
            // Next turn so layout has measured the row before we jump.
            DispatchQueue.main.async(execute: jump)
        }
    }

    private func scroll(by delta: Int, proxy: ScrollViewProxy) {
        let ids = model.items.map(\.id)
        guard !ids.isEmpty else { return }
        let current = focusedID.flatMap { ids.firstIndex(of: $0) } ?? (model.oldestFirst ? ids.count - 1 : 0)
        let next = min(max(current + delta, 0), ids.count - 1)
        focusedID = ids[next]
        withAnimation(.easeInOut(duration: 0.2)) {
            proxy.scrollTo(ids[next], anchor: .leading)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            wheelTarget.refreshEdges()
        }
    }
}

/// Holds the AppKit scroll view so a local wheel monitor can pan it horizontally.
@MainActor
private final class CarouselScrollTarget: ObservableObject {
    weak var scrollView: NSScrollView? {
        didSet { attachBoundsObserver() }
    }
    @Published private(set) var canScrollLeft = false
    @Published private(set) var canScrollRight = false

    private var monitor: Any?
    private var boundsObserver: NSObjectProtocol?

    func install() {
        removeMonitor()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handleWheel(event) ?? event
        }
        refreshEdges()
    }

    func remove() {
        removeMonitor()
        detachBoundsObserver()
    }

    func refreshEdges() {
        guard let scrollView else {
            canScrollLeft = false
            canScrollRight = false
            return
        }
        let clip = scrollView.contentView
        let x = clip.bounds.origin.x
        let maxX: CGFloat
        if let doc = scrollView.documentView {
            maxX = max(0, doc.bounds.width - clip.bounds.width)
        } else {
            maxX = 0
        }
        let slop: CGFloat = 1
        canScrollLeft = x > slop
        canScrollRight = x < maxX - slop
    }

    private func removeMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    private func detachBoundsObserver() {
        if let boundsObserver {
            NotificationCenter.default.removeObserver(boundsObserver)
        }
        boundsObserver = nil
    }

    private func attachBoundsObserver() {
        detachBoundsObserver()
        guard let scrollView else { return }
        scrollView.contentView.postsBoundsChangedNotifications = true
        boundsObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: scrollView.contentView,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshEdges() }
        }
        refreshEdges()
    }

    private func handleWheel(_ event: NSEvent) -> NSEvent? {
        guard let scrollView, let window = scrollView.window, event.window == window else {
            return event
        }
        let frameInWindow = scrollView.convert(scrollView.bounds, to: nil)
        guard frameInWindow.contains(event.locationInWindow) else { return event }

        // Prefer native horizontal deltas; map vertical wheel / swipe onto the strip.
        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        let primary = abs(dx) >= abs(dy) ? dx : dy
        guard primary != 0 else { return event }

        // Trackpads report points; mouse wheels report coarse "line" ticks (~1).
        // Scale line ticks to roughly one card (176 + 10 gap) per notch.
        let distance: CGFloat
        if event.hasPreciseScrollingDeltas {
            distance = primary
        } else {
            distance = primary * 186
        }

        let clip = scrollView.contentView
        var origin = clip.bounds.origin
        origin.x -= distance
        if let doc = scrollView.documentView {
            let maxX = max(0, doc.bounds.width - clip.bounds.width)
            origin.x = min(max(0, origin.x), maxX)
        }
        clip.scroll(to: origin)
        scrollView.reflectScrolledClipView(clip)
        refreshEdges()
        return nil
    }
}

/// Finds the enclosing `NSScrollView` for the card strip (SwiftUI hosts one under the hood).
private struct ScrollViewBinder: NSViewRepresentable {
    let target: CarouselScrollTarget

    func makeNSView(context: Context) -> BinderView {
        let view = BinderView()
        view.target = target
        return view
    }

    func updateNSView(_ nsView: BinderView, context: Context) {
        nsView.target = target
        nsView.bindIfNeeded()
    }

    final class BinderView: NSView {
        weak var target: CarouselScrollTarget?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            bindIfNeeded()
        }

        override func layout() {
            super.layout()
            bindIfNeeded()
        }

        func bindIfNeeded() {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                var node: NSView? = self
                while let cur = node {
                    if let scroll = cur as? NSScrollView {
                        self.target?.scrollView = scroll
                        return
                    }
                    node = cur.superview
                }
            }
        }
    }
}

/// One colour per kind, used by the filter chips and the card badges.
extension ClipKind {
    var tint: Color {
        switch self {
        case .screenshot: return Color(red: 0.55, green: 0.36, blue: 0.98)
        case .text: return Color(red: 0.56, green: 0.56, blue: 0.58)
        case .link: return Color(red: 0.24, green: 0.82, blue: 0.36)
        case .file, .folder: return Color(red: 0.18, green: 0.45, blue: 1.0)
        case .email: return Color(red: 0.62, green: 0.34, blue: 0.98)
        case .color: return Color(red: 0.96, green: 0.31, blue: 0.31)
        }
    }
}

/// Filter chips: All, Screenshots, Text, Links, Files, Email, Colors.
struct ChipBar: View {
    @ObservedObject var model: AppModel

    private struct Chip: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let color: Color
        let kind: ClipKind?
    }

    private let chips: [Chip] = [
        Chip(id: "all", title: "All", symbol: "square.grid.2x2", color: .white, kind: nil),
        Chip(id: "shot", title: "Screenshots", symbol: "photo", color: ClipKind.screenshot.tint, kind: .screenshot),
        Chip(id: "text", title: "Text", symbol: "text.alignleft", color: ClipKind.text.tint, kind: .text),
        Chip(id: "link", title: "Links", symbol: "link", color: ClipKind.link.tint, kind: .link),
        Chip(id: "file", title: "Files", symbol: "folder.fill", color: ClipKind.file.tint, kind: .file),
        Chip(id: "mail", title: "Email", symbol: "envelope", color: ClipKind.email.tint, kind: .email),
        Chip(id: "color", title: "Colors", symbol: "paintpalette", color: ClipKind.color.tint, kind: .color),
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chips) { chip in
                    let selected = model.kind == chip.kind
                    Button {
                        model.kind = chip.kind
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: chip.symbol)
                            Text(chip.title)
                        }
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .foregroundStyle(chip.kind == nil && selected ? Color.black : .white)
                        .background(
                            Capsule().fill(chip.kind == nil ? (selected ? Color.white : Color.white.opacity(0.2)) : chip.color)
                        )
                        .overlay(Capsule().stroke(Color.white, lineWidth: selected && chip.kind != nil ? 2 : 0))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Custom collections such as Personal and Work, plus a "+" to add one.
struct CollectionBar: View {
    @ObservedObject var model: AppModel
    @State private var adding = false
    @State private var newName = ""

    var body: some View {
        HStack(spacing: 6) {
            pill(title: "All", selected: model.collection == nil) { model.collection = nil }
            ForEach(model.collections, id: \.self) { name in
                pill(title: name, selected: model.collection == name) { model.collection = name }
            }
            Button {
                adding = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .popover(isPresented: $adding) {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Collection name", text: $newName)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(addName)
                    Button("Add", action: addName)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(12)
                .frame(width: 220)
                .onAppear { model.isEditing = true }
                .onDisappear { model.isEditing = false }
            }
        }
    }

    private func addName() {
        model.addCollection(newName)
        newName = ""
        adding = false
    }

    private func pill(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundStyle(selected ? Color.black : .white)
                .background(Capsule().fill(selected ? Color.white : Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }
}

/// The panel's outline. The top corners flare outward into the menu bar (concave fillets, as the notch
/// itself does), and the bottom corners are rounded. The shape is `flare` points wider than the panel
/// on each side, so the window must be that much wider than the panel body.
struct FlaredPanelShape: Shape {
    static let flare: CGFloat = 22
    var bottomRadius: CGFloat = 22

    func path(in rect: CGRect) -> Path {
        let f = Self.flare
        let r = bottomRadius
        let left = rect.minX + f
        let right = rect.maxX - f
        let top = rect.minY
        let bottom = rect.maxY
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: top))
        p.addLine(to: CGPoint(x: rect.maxX, y: top))
        // Right flare: fills the corner between the top edge and the panel's right side.
        p.addQuadCurve(to: CGPoint(x: right, y: top + f), control: CGPoint(x: right, y: top))
        p.addLine(to: CGPoint(x: right, y: bottom - r))
        p.addQuadCurve(to: CGPoint(x: right - r, y: bottom), control: CGPoint(x: right, y: bottom))
        p.addLine(to: CGPoint(x: left + r, y: bottom))
        p.addQuadCurve(to: CGPoint(x: left, y: bottom - r), control: CGPoint(x: left, y: bottom))
        p.addLine(to: CGPoint(x: left, y: top + f))
        // Left flare.
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: top), control: CGPoint(x: left, y: top))
        p.closeSubpath()
        return p
    }
}

/// A round icon button for the top corners of the panel.
struct CornerButton: View {
    let symbol: String
    var active: Bool = false
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.white.opacity(active ? 0.22 : 0.1)))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .help(help)
    }
}

struct SearchField: View {
    @Binding var text: String
    /// Increase this to move the cursor into the field, for example from the magnifier button.
    var focusRequest: Int = 0
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search…", text: $text)
                .textFieldStyle(.plain)
                .foregroundStyle(.white)
                .focused($focused)
        }
        .onChange(of: focusRequest) { _, _ in focused = true }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
        .frame(maxWidth: .infinity)
    }
}

/// Appears when cards are selected: count, clear, and delete.
struct SelectionBar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Text("\(model.selection.count) selected")
                .foregroundStyle(.white)
            Button("Clear selection") { model.clearSelection() }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
            Spacer()
            Button(role: .destructive) {
                model.deleteSelected()
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.red)
        }
        .font(.system(size: 12))
    }
}
