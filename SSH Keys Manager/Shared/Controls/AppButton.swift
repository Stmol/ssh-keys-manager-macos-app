import SwiftUI

enum AppButtonTone {
    case secondary
    case primary
    case destructive
}

struct AppButton: View {
    private let title: String
    private let systemImage: String?
    private let tone: AppButtonTone
    private let expands: Bool
    private let action: () -> Void

    init(
        _ title: String,
        systemImage: String? = nil,
        tone: AppButtonTone = .secondary,
        expands: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
        self.expands = expands
        self.action = action
    }

    var body: some View {
        switch tone {
        case .primary:
            Button(action: action) { label }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .frame(maxWidth: expands ? .infinity : nil)
        case .secondary:
            Button(action: action) { label }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .frame(maxWidth: expands ? .infinity : nil)
        case .destructive:
            Button(role: .destructive, action: action) { label }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .frame(maxWidth: expands ? .infinity : nil)
        }
    }

    @ViewBuilder private var label: some View {
        if let systemImage {
            Label(title, systemImage: systemImage)
        } else {
            Text(title)
        }
    }
}

enum AppControlMetrics {
    static let buttonCornerRadius: CGFloat = 7
    static let iconButtonSize: CGFloat = 28
    static let minHitSize: CGFloat = 20
    static let stateAnimation = Animation.easeOut(duration: 0.12)
}

struct AppPopoverOptionButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .frame(width: 12)
                    .opacity(isSelected ? 1 : 0)

                Text(title)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .foregroundStyle(foregroundStyle)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .background(backgroundColor, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
        .onHover { hovering in
            isHovered = isEnabled && hovering
        }
        .animation(AppControlMetrics.stateAnimation, value: isHovered)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var foregroundStyle: Color {
        guard isEnabled else {
            return .secondary
        }

        return isSelected ? Color(nsColor: .controlAccentColor) : .primary
    }

    private var backgroundColor: Color {
        guard isEnabled else {
            return .clear
        }

        if isHovered {
            return Color(nsColor: .controlAccentColor).opacity(colorScheme == .dark ? 0.22 : 0.14)
        }

        if isSelected {
            return Color(nsColor: .controlAccentColor).opacity(colorScheme == .dark ? 0.14 : 0.08)
        }

        return .clear
    }
}

struct AppInlineButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .lineLimit(1)
        }
        .buttonStyle(.link)
    }
}

struct AppPopupPickerItem<SelectionValue: Hashable>: Identifiable {
    let title: String
    let value: SelectionValue

    var id: SelectionValue {
        value
    }
}

struct AppPopupPicker<SelectionValue: Hashable, Content: View>: View {
    private let title: String
    private let selection: Binding<SelectionValue>
    private let width: CGFloat?
    private let hidesLabel: Bool
    private let expands: Bool
    private let menuItems: [AppPopupPickerItem<SelectionValue>]
    @ViewBuilder private let content: Content

    init(
        _ title: String,
        selection: Binding<SelectionValue>,
        width: CGFloat? = nil,
        hidesLabel: Bool = false,
        expands: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.selection = selection
        self.width = width
        self.hidesLabel = hidesLabel
        self.expands = expands
        self.menuItems = []
        self.content = content()
    }

    var body: some View {
        picker
            .pickerStyle(.menu)
            .frame(maxWidth: width != nil || expands ? .infinity : nil)
            .frame(width: width, alignment: .leading)
            .frame(maxWidth: expands ? .infinity : nil, alignment: .leading)
    }

    @ViewBuilder private var picker: some View {
        if hidesLabel {
            pickerContent.labelsHidden()
        } else {
            pickerContent
        }
    }

    private var pickerContent: some View {
        Picker(title, selection: selection) {
            if menuItems.isEmpty {
                content
            } else {
                ForEach(menuItems) { item in
                    Text(item.title)
                        .tag(item.value)
                }
            }
        }
    }
}

extension AppPopupPicker where Content == EmptyView {
    init(
        _ title: String,
        selection: Binding<SelectionValue>,
        width: CGFloat? = nil,
        hidesLabel: Bool = false,
        expands: Bool = false,
        menuItems: [AppPopupPickerItem<SelectionValue>]
    ) {
        self.title = title
        self.selection = selection
        self.width = width
        self.hidesLabel = hidesLabel
        self.expands = expands
        self.menuItems = menuItems
        self.content = EmptyView()
    }
}
