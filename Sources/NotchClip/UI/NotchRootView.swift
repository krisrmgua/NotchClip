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
            collectionRow
            ChipBar(model: model)
            cards
            if !model.selection.isEmpty {
                SelectionBar(model: model)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(model.items) { item in
                        ClipCard(item: item, model: model)
                    }
                }
                .padding(.vertical, 2)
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
