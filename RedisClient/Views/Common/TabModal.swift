import SwiftUI
import AppKit

// MARK: - Connection-tab scope

/// Every open connection tab renders its own view subtree (see `DetailPane`).
/// These values tell a feature view which tab it belongs to and whether that
/// tab is the one on screen — feature views must resolve their view model /
/// client from `connectionTabId`, never from `AppState.activeTabId`, or a
/// hidden tab would read the visible tab's state.
private struct ConnectionTabIdKey: EnvironmentKey {
    static let defaultValue: UUID? = nil
}

private struct IsActiveConnectionTabKey: EnvironmentKey {
    static let defaultValue = true
}

private struct TabModalDismissKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var connectionTabId: UUID? {
        get { self[ConnectionTabIdKey.self] }
        set { self[ConnectionTabIdKey.self] = newValue }
    }

    var isActiveConnectionTab: Bool {
        get { self[IsActiveConnectionTabKey.self] }
        set { self[IsActiveConnectionTabKey.self] = newValue }
    }

    /// Closes the tab modal this view is shown in (the overlay counterpart of
    /// `\.dismiss`, which does nothing outside a real sheet).
    var tabModalDismiss: () -> Void {
        get { self[TabModalDismissKey.self] }
        set { self[TabModalDismissKey.self] = newValue }
    }
}

// MARK: - Tab-scoped modals

/// SwiftUI `.alert` / `.sheet` are window-modal on macOS: one open in tab A
/// blocks the whole window, tab strip included. Tab modals are instead drawn
/// as an overlay over the owning tab's content only, so other tabs stay fully
/// usable and the modal is still there when you come back.
///
/// The presenting view publishes its modal up the tree as a preference; the
/// tab's `TabModalHost` draws it. Preferences are recomputed on every render
/// of the presenter, so the modal's content never goes stale.
struct TabModalItem {
    let id: UUID
    let content: AnyView
    let dismiss: () -> Void
}

struct TabModalPreferenceKey: PreferenceKey {
    static let defaultValue: TabModalItem? = nil
    static func reduce(value: inout TabModalItem?, nextValue: () -> TabModalItem?) {
        if let next = nextValue() { value = next }
    }
}

/// Bool twin of `TabModalPreferenceKey` (which can't be Equatable) so the host
/// can disable the content underneath while a modal is up.
private struct TabModalActiveKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

private struct TabModalPresenter<ModalContent: View>: ViewModifier {
    @Binding var isPresented: Bool
    let modal: () -> ModalContent
    @State private var id = UUID()

    func body(content: Content) -> some View {
        // transformPreference (not .preference) so a modal presented by a
        // descendant survives when this one is not presented.
        content
            .transformPreference(TabModalPreferenceKey.self) { value in
                guard isPresented else { return }
                let binding = $isPresented
                value = TabModalItem(id: id, content: AnyView(modal()), dismiss: { binding.wrappedValue = false })
            }
            .transformPreference(TabModalActiveKey.self) { value in
                if isPresented { value = true }
            }
    }
}

/// Draws the modal published by any descendant over this view. Apply once per
/// connection tab, around that tab's content.
struct TabModalHost: ViewModifier {
    @State private var hasModal = false

    func body(content: Content) -> some View {
        content
            .disabled(hasModal)
            .onPreferenceChange(TabModalActiveKey.self) { hasModal = $0 }
            .overlayPreferenceValue(TabModalPreferenceKey.self) { item in
                if let item = item {
                    TabModalBackdrop(item: item)
                }
            }
    }
}

private struct TabModalBackdrop: View {
    let item: TabModalItem

    var body: some View {
        ZStack {
            Color.black.opacity(0.28)
                .contentShape(Rectangle())
                // Swallow clicks so the content underneath can't be used.
                .onTapGesture {}

            item.content
                .environment(\.tabModalDismiss, item.dismiss)
                .background(Theme.colors.surface)
                .cornerRadius(Theme.sizes.cardCornerRadius)
                .softShadow()
                .padding(Theme.spacing.xxl)
        }
        .id(item.id)
        .transition(.opacity)
        .onAppear {
            // Pull keyboard focus out of the content underneath (e.g. the
            // Console editor) so typing doesn't land behind the modal.
            NSApp.keyWindow?.makeFirstResponder(nil)
        }
    }
}

// MARK: - Dialog (alert replacement)

struct TabDialogButton {
    enum Role { case normal, destructive, cancel }

    let title: String
    let role: Role
    let action: () -> Void

    static func normal(_ title: String, action: @escaping () -> Void) -> TabDialogButton {
        TabDialogButton(title: title, role: .normal, action: action)
    }

    static func destructive(_ title: String, action: @escaping () -> Void) -> TabDialogButton {
        TabDialogButton(title: title, role: .destructive, action: action)
    }

    static func cancel(_ title: String = "Cancel", action: @escaping () -> Void = {}) -> TabDialogButton {
        TabDialogButton(title: title, role: .cancel, action: action)
    }
}

/// Alert-style card: title, optional message, optional input fields, buttons.
/// Esc runs the cancel button, Return the last non-cancel one; every button
/// closes the dialog after its action (like a native alert).
struct TabDialog<Fields: View>: View {
    let title: String
    let message: String?
    let buttons: [TabDialogButton]
    let fields: Fields
    @Environment(\.tabModalDismiss) private var dismiss

    private var defaultIndex: Int? { buttons.lastIndex(where: { $0.role != .cancel }) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.spacing.lg) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.colors.text)
                .fixedSize(horizontal: false, vertical: true)

            if let message = message {
                Text(message)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundColor(Theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Modifiers on a multi-field builder apply to each field.
            if Fields.self != EmptyView.self {
                fields.inputField()
            }

            HStack(spacing: Theme.spacing.md) {
                Spacer()
                ForEach(Array(buttons.enumerated()), id: \.offset) { index, button in
                    dialogButton(button, isDefault: index == defaultIndex)
                }
            }
            .padding(.top, Theme.spacing.sm)
        }
        .padding(Theme.spacing.xxl)
        .frame(width: 360)
    }

    @ViewBuilder
    private func dialogButton(_ button: TabDialogButton, isDefault: Bool) -> some View {
        let tap = {
            button.action()
            dismiss()
        }
        switch button.role {
        case .cancel:
            Button(button.title, action: tap)
                .buttonStyle(GhostButtonStyle())
                .keyboardShortcut(.cancelAction)
        case .destructive:
            Button(button.title, action: tap)
                .buttonStyle(DestructiveButtonStyle())
                .if(isDefault) { $0.keyboardShortcut(.defaultAction) }
        case .normal:
            Button(button.title, action: tap)
                .buttonStyle(PrimaryButtonStyle())
                .if(isDefault) { $0.keyboardShortcut(.defaultAction) }
        }
    }
}

extension View {
    /// Tab-scoped replacement for `.sheet(isPresented:)`. The content can close
    /// itself via `@Environment(\.tabModalDismiss)`. Environment objects from
    /// the presenter are NOT inherited (the modal renders at the tab root) —
    /// inject what the content needs explicitly.
    func tabModal<C: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> C) -> some View {
        modifier(TabModalPresenter(isPresented: isPresented, modal: content))
    }

    /// Tab-scoped replacement for `.alert(_:isPresented:)`.
    func tabAlert<F: View>(
        _ title: String,
        isPresented: Binding<Bool>,
        message: String? = nil,
        buttons: [TabDialogButton],
        @ViewBuilder fields: @escaping () -> F
    ) -> some View {
        tabModal(isPresented: isPresented) {
            TabDialog(title: title, message: message, buttons: buttons, fields: fields())
        }
    }

    func tabAlert(
        _ title: String,
        isPresented: Binding<Bool>,
        message: String? = nil,
        buttons: [TabDialogButton]
    ) -> some View {
        tabAlert(title, isPresented: isPresented, message: message, buttons: buttons) { EmptyView() }
    }
}
