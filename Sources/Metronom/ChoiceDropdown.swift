import SwiftUI
import AppKit

struct SettingsFieldLabel: View {
    @Environment(\.instrumentTheme) private var theme
    let title: String
    let value: String
    var showsChevron = false
    var highlighted = false

    var body: some View {
        let palette = theme.palette
        let shape = RoundedRectangle(cornerRadius: 9)
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 8, weight: .semibold)).tracking(1)
                .foregroundColor(palette.neutral.opacity(0.65))
            HStack(spacing: 6) {
                Text(value)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(palette.neutral.opacity(0.92))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if showsChevron {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(palette.neutral.opacity(0.65))
                }
            }
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48, alignment: .leading)
        .background(palette.recess, in: shape)
        .overlay {
            shape.strokeBorder(highlighted ? palette.action : palette.fieldBorder)
                .animation(highlighted ? nil : .easeOut(duration: 0.1), value: highlighted)
        }
        .contentShape(shape)
    }
}

struct DropdownChoice {
    let id: String
    let label: String
}

// A SwiftUI button renders the complete label. AppKit supplies only the popup
// menu, avoiding macOS Menu styles reducing a custom label to its first Text.
@MainActor
struct ChoiceDropdown: View {
    @StateObject private var presenter = ChoiceMenuPresenter()
    let title: String
    let selectedID: String
    let selectedLabel: String
    let options: [DropdownChoice]
    let onSelect: (String) -> Void
    var body: some View {
        Button {
            presenter.show(options: options, selectedID: selectedID, onSelect: onSelect)
        } label: {
            SettingsFieldLabel(title: title, value: selectedLabel, showsChevron: true)
        }
        .buttonStyle(.plain)
        .background(ChoiceMenuAnchor(presenter: presenter))
        .accessibilityLabel(title)
        .accessibilityValue(selectedLabel)
    }
}

@MainActor
final class ChoiceMenuPresenter: NSObject, ObservableObject {
    weak var anchor: NSView?
    private var selection: ((String) -> Void)?
    func show(options: [DropdownChoice], selectedID: String, onSelect: @escaping (String) -> Void) {
        guard let anchor, anchor.window != nil else { return }
        let menu = NSMenu()
        menu.minimumWidth = anchor.bounds.width
        for option in options {
            let item = NSMenuItem(title: option.label, action: #selector(choose(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = option.id
            item.state = option.id == selectedID ? .on : .off
            menu.addItem(item)
        }
        selection = onSelect
        let y = anchor.isFlipped ? anchor.bounds.maxY + 4 : anchor.bounds.minY - 4
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: y), in: anchor)
        selection = nil
    }
    @objc private func choose(_ item: NSMenuItem) {
        if let id = item.representedObject as? String { selection?(id) }
    }
}

@MainActor
struct ChoiceMenuAnchor: NSViewRepresentable {
    let presenter: ChoiceMenuPresenter
    func makeNSView(context: Context) -> ChoiceAnchorView {
        let view = ChoiceAnchorView()
        presenter.anchor = view
        return view
    }
    func updateNSView(_ nsView: ChoiceAnchorView, context: Context) { presenter.anchor = nsView }
}

@MainActor
final class ChoiceAnchorView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
