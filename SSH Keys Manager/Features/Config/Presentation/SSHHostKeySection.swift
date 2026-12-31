import SwiftUI

/// A display-only projection of an IdentityFile. A matching path must never
/// count as an explicit choice or cause the public key to be recreated.
struct SSHHostKeySummary {
    let title: String
    let subtitle: String
    let statusMessage: String?
    let unavailable: Bool

    init(
        path: String, files: [SSHConfigIdentityFileOption],
        sources: [SSHAgentSource], selection: SSHConfigIdentityFileOption?
    ) {
        let listed = sources.lazy.flatMap(\.options).first { $0.value == path }
        let file = files.first { $0.value == path }
        let option = listed ?? file ?? selection
        guard let provider = option?.provider ?? SSHAgentProvider.savedProvider(for: path) else {
            let name = (path as NSString).lastPathComponent
            title = option?.displayName ?? (name.isEmpty ? path : name)
            let origin = option == nil ? L10n.text("Custom path") : L10n.text("Local")
            let detail = option?.detail ?? path
            subtitle = detail == title ? origin : [origin, detail].joined(separator: " · ")
            statusMessage = nil
            unavailable = false
            return
        }

        let source = sources.first { $0.provider == provider }
        let saved = source?.savedOptions.first { $0.value == path }
        // A path typed after loading the host hasn't been checked against the file on disk.
        let unchecked = selection == nil && listed != nil && saved == nil
        let issue = source?.savedFileIssues[path] ?? (unchecked ? .unverifiable : nil)
        // An explicit choice can recreate a missing file on save, never replace a conflict.
        if let issue, issue != .missing || selection == nil {
            title = (path as NSString).lastPathComponent
            subtitle = provider.displayName
            unavailable = true
            statusMessage = switch issue {
            case .missing: L10n.text("Public key file missing. Select the key again to restore it.")
            case .unverifiable: L10n.text("Unable to verify the public key file.")
            case .mismatch: L10n.text("The public key file does not match the agent key.")
            }
            return
        }
        var details: [String] = []
        if let option, !option.keyName.isEmpty {
            title = option.keyName
            details.append(provider.displayName)
        } else {
            title = L10n.text("SSH key from \(provider.displayName)")
        }
        if let metadata = option ?? saved, metadata.fingerprint?.isEmpty == false {
            details.append(metadata.detail)
        }
        subtitle = details.joined(separator: " · ")
        let status = source?.status ?? .unavailable
        unavailable = listed == nil && status != .loading
        statusMessage = switch status {
        case .loading: L10n.text("Loading SSH keys…")
        case .unavailable: L10n.text("SSH agent unavailable")
        case .failed: L10n.text("Unable to load SSH keys")
        case .ready: listed == nil ? L10n.text("Key not found") : nil
        }
    }
}

struct SSHHostKeySection: View {
    let properties: [SSHConfigHostPropertyValue]
    let settings: SSHConfigAgentSettings
    let request: SSHConfigHostSaveRequest
    let previewIdentitiesOnly: (SSHConfigHostSaveRequest) async -> UUID?
    let localKeys: SSHLocalKeySource
    let sources: [SSHAgentSource]
    let manual: Bool
    let onToggleManual: () -> Void
    @Binding var activePicker: UUID?
    let onChoose: (SSHConfigIdentityFileOption, UUID) -> Void
    let onChooseFile: (UUID) -> Void
    let onRefreshAgents: () -> Void
    let onRemove: (UUID) -> Void

    @State private var showsConfiguration = false
    @State private var includedAutomaticID: UUID?
    @State private var newRowID = UUID()

    var body: some View {
        let keys = properties.filter { $0.identityFilePath != nil }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SSH Key").font(.headline)
                Spacer()
                if manual {
                    AppInlineButton(title: L10n.text("Show Key Picker"), action: onToggleManual)
                } else if keys.isEmpty {
                    editManuallyButton
                } else {
                    pickerButton(nil, adding: true)
                }
            }

            if !manual {
                if keys.isEmpty {
                    pickerButton(nil)
                    let providers = SSHAgentProvider.allCases.map(\.displayName)
                        .formatted(.list(type: .or).locale(L10n.locale))
                    Text("Choose a local key or use \(providers).")
                        .font(.callout)
                        .foregroundStyle(SSHKeyStyle.detail)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(keys) { row in
                        keyRow(row)
                    }
                    DisclosureGroup(isExpanded: $showsConfiguration) {
                        VStack(alignment: .leading, spacing: 10) {
                            configuration
                            editManuallyButton
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } label: {
                        Button {
                            showsConfiguration.toggle()
                        } label: {
                            Text("SSH Parameters")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                        .accessibilityRepresentation { Text("SSH Parameters") }
                    }
                }
            }
        }
        .onChange(of: keys.isEmpty) {
            if keys.isEmpty { showsConfiguration = false }
        }
    }

    private var editManuallyButton: some View {
        AppInlineButton(title: L10n.text("Edit Manually…"), action: onToggleManual)
    }

    private func keyRow(_ row: SSHConfigHostPropertyValue) -> some View {
        let path = row.identityFilePath ?? ""
        let summary = SSHHostKeySummary(
            path: path, files: localKeys.options, sources: sources, selection: settings.selection(for: row)
        )
        return AppFormCapsule {
            GridRow {
                Image(systemName: summary.unavailable ? "exclamationmark.triangle" : "key.horizontal")
                    .font(.title3)
                    .foregroundStyle(SSHKeyStyle.detail)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: summary.title).fontWeight(.medium)
                        if !summary.subtitle.isEmpty {
                            Text(verbatim: summary.subtitle).font(.callout).foregroundStyle(SSHKeyStyle.detail)
                        }
                    }
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityElement(children: .combine)
                    .help([summary.title, path].joined(separator: "\n"))
                    if let message = summary.statusMessage {
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: message)
                                .foregroundStyle(SSHKeyStyle.detail)
                                .fixedSize(horizontal: false, vertical: true)
                            if summary.unavailable {
                                AppInlineButton(title: L10n.text("Retry"), action: onRefreshAgents)
                                    .accessibilityValue(summary.title)
                            }
                        }
                        .font(.callout)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                pickerButton(row)
                    .accessibilityValue(summary.title)
                AppFormPlainIconButton(systemImage: "minus.circle", help: L10n.text("Remove SSH key")) {
                    onRemove(row.id)
                }
                .accessibilityValue(summary.title)
            }
        }
    }

    private var configuration: some View {
        let resolved = request.writableProperties
        let details = resolved.filter {
            settings.isKeyDetail($0, in: resolved) &&
                ($0.id != request.automaticIdentitiesOnlyID || $0.id == includedAutomaticID)
        }
        return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
            ForEach(details) { row in
                GridRow(alignment: .firstTextBaseline) {
                    Text(verbatim: row.name).foregroundStyle(SSHKeyStyle.detail)
                    Text(verbatim: row.value)
                        .fontDesign(.monospaced)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.callout)
        .padding(.top, 6)
        .task(id: request) {
            guard request.automaticIdentitiesOnlyID != nil else { return }
            let id = await previewIdentitiesOnly(request)
            guard !Task.isCancelled else { return }
            includedAutomaticID = id
        }
    }

    private func pickerButton(_ row: SSHConfigHostPropertyValue?, adding: Bool = false) -> some View {
        let blank = properties.first {
            SSHConfigHostPropertyDefinition.isIdentityFilePropertyName($0.name)
                && $0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let target = row?.id ?? blank?.id ?? newRowID
        return Button {
            activePicker = target
        } label: {
            if row != nil {
                Text("Replace…")
            } else if adding {
                Label("Add Another…", systemImage: "plus")
                    .accessibilityLabel("Add Another Key…")
            } else {
                HStack {
                    Label("Select SSH Key…", systemImage: "key.horizontal")
                    Spacer()
                    Image(systemName: "chevron.down").foregroundStyle(SSHKeyStyle.detail)
                }
                .frame(minHeight: AppControlMetrics.controlMinHit)
                .contentShape(.rect)
            }
        }
        .popover(isPresented: Binding(
            get: { activePicker == target },
            set: { if !$0 && activePicker == target { activePicker = nil } }
        )) {
            SSHKeyPickerPopover(
                localKeys: localKeys, sources: sources, selectedPath: row?.identityFilePath,
                usedPaths: properties.identityFilePaths(excluding: target),
                onSelect: { option in
                    activePicker = nil
                    if row == nil { newRowID = UUID() }
                    onChoose(option, target)
                },
                onChooseFile: {
                    activePicker = nil
                    if row == nil { newRowID = UUID() }
                    onChooseFile(target)
                },
                onRefreshAgents: onRefreshAgents
            )
        }
    }
}

enum SSHKeyStyle {
    static let detail = Color.primary.opacity(0.78)
}
