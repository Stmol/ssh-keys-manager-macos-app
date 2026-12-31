import SwiftUI

struct SSHLocalKeySource {
    let options: [SSHConfigIdentityFileOption]
    let isLoading: Bool
    let refresh: () -> Void
}

struct SSHKeyPickerPopover: View {
    let localKeys: SSHLocalKeySource
    let sources: [SSHAgentSource]
    let selectedPath: String?
    let usedPaths: Set<String>
    let onSelect: (SSHConfigIdentityFileOption) -> Void
    let onChooseFile: () -> Void
    let onRefreshAgents: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var scope = Scope.all
    @State private var highlightedPath: String?
    @State private var movedHighlight = false

    var body: some View {
        let groups = Self.filteredGroups(files: localKeys.options, sources: sources, scope: scope, search: search)
        let options = groups.flatMap(\.options).filter { !usedPaths.contains($0.value) }
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                SSHKeyPickerSearchField(
                    text: $search,
                    placeholder: L10n.text("Search SSH keys"),
                    onMove: { moveHighlight(by: $0, in: options) },
                    onSubmit: { chooseHighlighted(in: options) },
                    onCancel: { dismiss() }
                )
                .fixedSize(horizontal: false, vertical: true)

                sourceControls
            }
            .padding(12)

            results(groups: groups, options: options)
                // Reserve the same space across searches, source changes and agent reloads.
                .frame(height: 252)

            Divider()
            Button(L10n.text("Choose Key File…"), systemImage: "folder", action: onChooseFile)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
        }
        .frame(width: 384)
        .onAppear {
            if let selectedPath, let provider = SSHAgentProvider.savedProvider(for: selectedPath),
               sources.contains(where: { $0.provider == provider }) {
                scope = .agent(provider)
            }
        }
        .onChange(of: sources.map(\.provider)) {
            if case let .agent(provider) = scope, !sources.contains(where: { $0.provider == provider }) {
                scope = .all
            }
        }
        .onKeyPress(.upArrow) {
            moveHighlight(by: -1, in: options)
            return .handled
        }
        .onKeyPress(.downArrow) {
            moveHighlight(by: 1, in: options)
            return .handled
        }
        .onExitCommand { dismiss() }
    }

    private var sourceControls: some View {
        HStack(spacing: 12) {
            Button(L10n.text("Refresh"), systemImage: "arrow.clockwise") {
                if scope.includesLocal { localKeys.refresh() }
                if scope != .local { onRefreshAgents() }
            }
            .disabled(isRefreshing)

            Spacer(minLength: 0)

            if !sources.isEmpty {
                Picker(L10n.text("Key Source"), selection: $scope) {
                    Text(L10n.text("All Sources")).tag(Scope.all)
                    Text(L10n.text("Local Keys")).tag(Scope.local)
                    Divider()
                    ForEach(sources, id: \.provider) { source in
                        Text(verbatim: source.provider.displayName).tag(Scope.agent(source.provider))
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .lineLimit(1)
            }
        }
    }

    private var isRefreshing: Bool {
        (scope.includesLocal && localKeys.isLoading) ||
            (scope != .local && sources.contains { $0.status == .loading })
    }

    private func results(groups: [KeyGroup], options: [SSHConfigIdentityFileOption]) -> some View {
        let results = PickerResults(paths: options.map(\.value), search: search, scope: scope, isRefreshing: isRefreshing)
        return VStack(alignment: .leading, spacing: 0) {
            if let group = groups.first, group.options.isEmpty, let source = group.source {
                SSHKeyPickerStatus(source: source)
                    .padding(.horizontal, 8)
            }
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(groups.filter { !$0.options.isEmpty }) { group in
                            if scope == .all {
                                groupHeader(group)
                            }
                            ForEach(group.options) { option in
                                let alreadyUsed = usedPaths.contains(option.value)
                                SSHKeyPickerRow(
                                    option: option,
                                    selected: alreadyUsed || selectedPath == option.value,
                                    highlighted: highlightedPath == option.value,
                                    onSelect: onSelect
                                )
                                .disabled(alreadyUsed)
                                .id(option.value)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
                .overlay {
                    if groups.isEmpty && isRefreshing {
                        ProgressView(L10n.text("Loading SSH keys…"))
                    } else if groups.isEmpty {
                        ContentUnavailableView {
                            if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Label(L10n.text("No SSH keys available"), systemImage: "key.horizontal")
                            } else {
                                Label(L10n.text("No Matching Keys"), systemImage: "magnifyingglass")
                            }
                        }
                    }
                }
                .onChange(of: results, initial: true) { previous, current in
                    if movedHighlight, let highlightedPath, current.keepsHighlight(highlightedPath, after: previous) {
                        if current.paths.contains(highlightedPath) { reader.scrollTo(highlightedPath) }
                        return
                    }
                    movedHighlight = false
                    let preferred = search.isEmpty ? selectedPath : highlightedPath
                    highlightedPath = current.paths.first { $0 == preferred } ?? current.paths.first
                }
                .onChange(of: highlightedPath) {
                    if let highlightedPath { reader.scrollTo(highlightedPath) }
                }
            }
        }
    }

    private func groupHeader(_ group: KeyGroup) -> some View {
        HStack {
            Text(group.title)
            Spacer()
            Text(group.options.count, format: .number)
                .monospacedDigit()
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(SSHKeyStyle.detail)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    enum Scope: Hashable {
        case all, local, agent(SSHAgentProvider)

        var includesLocal: Bool { self == .all || self == .local }
    }

    struct PickerResults: Equatable {
        let paths: [String]
        let search: String
        let scope: Scope
        let isRefreshing: Bool

        func keepsHighlight(_ path: String, after previous: Self) -> Bool {
            // Return can only select a visible match. Never redirect it while a source reloads.
            paths.contains(path) || (isRefreshing && search == previous.search && scope == previous.scope)
        }
    }

    struct KeyGroup: Identifiable {
        let source: SSHAgentSource?
        let options: [SSHConfigIdentityFileOption]
        var id: Scope { source.map { .agent($0.provider) } ?? .local }
        var title: String { source?.provider.displayName ?? L10n.text("Local Keys") }
    }

    static func filteredGroups(
        files: [SSHConfigIdentityFileOption], sources: [SSHAgentSource], scope: Scope, search: String
    ) -> [KeyGroup] {
        let groups = [KeyGroup(source: nil, options: files)] +
            sources.map { KeyGroup(source: $0, options: $0.options) }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return groups.compactMap { group in
            guard scope == .all || scope == group.id else { return nil }
            if let source = group.source, source.status != .ready || group.options.isEmpty {
                // Provider-specific status belongs only in that provider's filter.
                return scope == .all ? nil : KeyGroup(source: source, options: [])
            }
            if query.isEmpty || group.title.localizedStandardContains(query) {
                return group.options.isEmpty && group.source == nil ? nil : group
            }
            let matches = group.options.filter { option in
                option.displayName.localizedStandardContains(query) ||
                    option.value.localizedStandardContains(query) ||
                    option.detail.localizedStandardContains(query) ||
                    option.fingerprint?.localizedStandardContains(query) == true
            }
            return matches.isEmpty ? nil : KeyGroup(source: group.source, options: matches)
        }
    }

    private func moveHighlight(by offset: Int, in options: [SSHConfigIdentityFileOption]) {
        guard !options.isEmpty else { return }
        let next = options.firstIndex { $0.value == highlightedPath }.map { $0 + offset } ?? 0
        movedHighlight = true
        highlightedPath = options[min(max(next, 0), options.count - 1)].value
    }

    private func chooseHighlighted(in options: [SSHConfigIdentityFileOption]) {
        if let option = options.first(where: { $0.value == highlightedPath }) {
            onSelect(option)
        }
    }
}

private struct SSHKeyPickerSearchField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let onMove: (Int) -> Void
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.controlSize = .large
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.search = self
        field.placeholderString = placeholder
        field.setAccessibilityLabel(placeholder)
        if field.stringValue != text {
            field.stringValue = text
        }
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var search: SSHKeyPickerSearchField

        init(_ search: SSHKeyPickerSearchField) {
            self.search = search
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            search.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            switch command {
            case #selector(NSResponder.moveUp(_:)): search.onMove(-1)
            case #selector(NSResponder.moveDown(_:)): search.onMove(1)
            case #selector(NSResponder.insertNewline(_:)): search.onSubmit()
            case #selector(NSResponder.cancelOperation(_:)): search.onCancel()
            default: return false
            }
            return true
        }
    }
}

private struct SSHKeyPickerRow: View {
    let option: SSHConfigIdentityFileOption
    let selected: Bool
    let highlighted: Bool
    let onSelect: (SSHConfigIdentityFileOption) -> Void

    @State private var hovered = false

    var body: some View {
        Button {
            onSelect(option)
        } label: {
            HStack(spacing: AppControlMetrics.rowIconTitleSpacing) {
                Image(systemName: "key.horizontal")
                    .foregroundStyle(SSHKeyStyle.detail)
                    .frame(width: AppControlMetrics.rowIconCellSize)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: option.displayName)
                        .font(.body.weight(.medium))
                    if option.displayName != option.detail {
                        Text(verbatim: option.detail)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(SSHKeyStyle.detail)
                    }
                }
                .lineLimit(1)
                .truncationMode(.middle)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background {
            if highlighted || hovered {
                RoundedRectangle(cornerRadius: 8)
                    .fill(highlighted ? .quaternary : .quinary)
            }
        }
        .onHover { hovered = $0 }
        .help([option.displayName, option.fingerprint, option.value].compactMap { $0 }.joined(separator: "\n"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct SSHKeyPickerStatus: View {
    let source: SSHAgentSource

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(verbatim: source.provider.displayName)
                    .fontWeight(.semibold)
                    .foregroundStyle(SSHKeyStyle.detail)
                    .fixedSize()
                switch source.status {
                case .loading:
                    ProgressView().controlSize(.small)
                    Text(L10n.text("Loading SSH keys…"))
                case .ready:
                    Text(L10n.text("No SSH keys available"))
                case .unavailable:
                    Text(L10n.text("SSH agent unavailable"))
                case .failed:
                    Text(L10n.text("Unable to load SSH keys"))
                }
            }
            if source.status == .unavailable {
                Text(L10n.text(source.provider.setupHint))
                    .font(.subheadline)
                    .foregroundStyle(SSHKeyStyle.detail)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}
