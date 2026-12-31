import SwiftUI
import UniformTypeIdentifiers

private enum SSHConfigPropertyMoveDirection {
    case up
    case down
}

struct SSHConfigHostEditorView: View {
    private let modalHorizontalPadding: CGFloat = 24
    private let propertyPickerWidth: CGFloat = 190

    let mode: SSHConfigHostEditorMode
    let configPath: String
    let localKeys: SSHLocalKeySource
    let loadAgentOptions: ([String]) async -> [SSHAgentSource]
    let previewIdentitiesOnly: (SSHConfigHostSaveRequest) async -> UUID?
    let onSave: (SSHConfigHostSaveRequest) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var host: String
    @State private var properties: [SSHConfigHostPropertyValue]
    @State private var sources: [SSHAgentSource] = []
    @State private var reloadID = UUID()
    // The row that opened manual mode. Moving or deleting it must not exit that mode.
    @State private var manualEntryID: UUID?
    @FocusState private var focusedPropertyID: UUID?
    @State private var activePicker: UUID?
    @State private var fileTarget: UUID?
    @State private var choosingFile = false
    @State private var keySelectionIssue: LocalizedStringResource?
    @State private var agentSettings: SSHConfigAgentSettings
    @State private var pendingAgentChoice: PendingAgentChoice?
    @State private var pendingAgentSave: SSHConfigHostSaveRequest?
    @State private var submitController = AsyncActionController()
    @State private var moveControlSnapshot: [SSHConfigHostPropertyValue.ID: SSHConfigPropertyMoveAvailability] = [:]
    @State private var moveControlResetTask: Task<Void, Never>?

    init(
        mode: SSHConfigHostEditorMode,
        configPath: String,
        localKeys: SSHLocalKeySource,
        loadAgentOptions: @escaping ([String]) async -> [SSHAgentSource],
        previewIdentitiesOnly: @escaping (SSHConfigHostSaveRequest) async -> UUID?,
        initialHost: String,
        initialProperties: [SSHConfigHostPropertyValue],
        onSave: @escaping (SSHConfigHostSaveRequest) async throws -> Void
    ) {
        self.mode = mode
        self.configPath = configPath
        self.localKeys = localKeys
        self.loadAgentOptions = loadAgentOptions
        self.previewIdentitiesOnly = previewIdentitiesOnly
        self.onSave = onSave
        _host = State(initialValue: initialHost)
        _properties = State(initialValue: initialProperties)
        _agentSettings = State(initialValue: SSHConfigAgentSettings(properties: initialProperties))
    }

    var body: some View {
        AppSheetScaffold(
            title: mode.title,
            subtitle: configPath,
            systemImage: "server.rack",
            width: 660,
            confirmTitle: mode.saveTitle,
            canConfirm: canSave,
            controller: submitController,
            onConfirm: save
        ) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    AppFormCapsule {
                        GridRow {
                            AppFormFieldLabel(title: L10n.text("Host alias"))
                            AppFormTextField(L10n.text("Host alias"), text: $host, showsLabel: false)
                        }
                    }

                    FormHintText(
                        text: validationError == .emptyHost ? L10n.text("Enter a host alias to continue.") : mode.helperText,
                        color: SSHKeyStyle.detail
                    )
                }

                Divider()

                keyAndPropertyEditor
                    .frame(minHeight: 280, idealHeight: 380, maxHeight: 400)
                    .padding(.horizontal, -modalHorizontalPadding)

                if agentSettings.resolved(properties) != properties {
                    FormHintText(text: L10n.text(
                        "Saving will undo only the automatic SSH settings for 1Password."
                    ), color: SSHKeyStyle.detail)
                } else if agentSettings.leavesUnusedAgent(in: properties) {
                    FormHintText(text: L10n.text(
                        "IdentityAgent still points to 1Password. If this host no longer uses 1Password, remove IdentityAgent in the manual editor."
                    ), color: SSHKeyStyle.detail)
                }

                if let keySelectionIssue {
                    FormErrorText(message: L10n.text(keySelectionIssue))
                }
                if let validationError, validationError != .emptyHost {
                    FormErrorText(message: validationError.localizedDescription)
                } else if let errorMessage = submitController.errorMessage {
                    FormErrorText(message: errorMessage)
                }
            }
            .padding(.horizontal, modalHorizontalPadding)
            .padding(.vertical, 16)
        }
        .task(id: reloadID) {
            sources = SSHAgentProvider.allCases.map { provider in
                let previous = sources.first { $0.provider == provider }
                return SSHAgentSource(
                    provider: provider, status: .loading, options: [],
                    savedOptions: previous?.savedOptions ?? [],
                    savedFileIssues: previous?.savedFileIssues ?? [:]
                )
            }
            let loaded = await loadAgentOptions(properties.compactMap(\.identityFilePath))
            guard !Task.isCancelled else { return }
            sources = loaded
        }
        .onChange(of: properties) { keySelectionIssue = nil }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.data]) { result in
            guard let target = fileTarget else { return }
            fileTarget = nil
            switch result {
            case .success(let url):
                let path = SSHWorkspacePath.identityPath(url.path(percentEncoded: false))
                let option = localKeys.options.first { $0.value == path }
                    ?? SSHConfigIdentityFileOption(keyName: url.lastPathComponent, value: path)
                chooseIdentityFile(option, for: target)
            case .failure(let error):
                keySelectionIssue = "Unable to select the SSH key file. \(error.localizedDescription)"
            }
        }
        .alert(
            L10n.text("Use the 1Password agent for this host?"),
            isPresented: isPresenting($pendingAgentChoice),
            presenting: pendingAgentChoice
        ) { choice in
            Button(L10n.text("Use 1Password Agent")) {
                agentSettings.applyChoice(choice.option, to: choice.propertyID, in: &properties)
            }
            Button(L10n.text("Cancel"), role: .cancel) {}
        } message: { _ in
            Text(L10n.text(
                "SSH uses one agent per host. This replaces the current agent setting, and keys on this host that come from another agent will stop working."
            ))
        }
        .alert(
            L10n.text("Save these SSH agent settings?"),
            isPresented: isPresenting($pendingAgentSave),
            presenting: pendingAgentSave
        ) { request in
            Button(L10n.text("Save Anyway"), role: .destructive) {
                submit(request)
            }
            Button(L10n.text("Cancel"), role: .cancel) {}
        } message: { request in
            if let warnings = request.confirmedAgentWarnings {
                Text(warnings.message)
            }
        }
        .onDisappear {
            moveControlResetTask?.cancel()
            moveControlResetTask = nil
        }
    }

    private var saveRequest: SSHConfigHostSaveRequest {
        let properties = agentSettings.resolved(properties)
        return SSHConfigHostSaveRequest(
            host: host,
            properties: properties,
            agentKeys: agentSettings.selectedKeys(in: properties),
            automaticIdentitiesOnlyID: agentSettings.automaticIdentitiesOnlyID(in: properties)
        )
    }

    private var validationError: SSHConfigWriterError? {
        SSHConfigWriter.validationError(for: saveRequest)
    }

    private var canSave: Bool {
        !submitController.isPerforming && activePicker == nil && !choosingFile && validationError == nil
    }

    private var propertyReorderAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.88)
    }

    private var keyAndPropertyEditor: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SSHHostKeySection(
                        properties: properties, settings: agentSettings,
                        request: saveRequest, previewIdentitiesOnly: previewIdentitiesOnly,
                        localKeys: localKeys, sources: sources,
                        manual: manualEntryID != nil, onToggleManual: toggleManual, activePicker: $activePicker,
                        onChoose: chooseIdentityFile,
                        onChooseFile: { id in
                            fileTarget = id
                            choosingFile = true
                        },
                        onRefreshAgents: { reloadID = UUID() },
                        onRemove: removeProperty
                    )
                    .id("key-section")

                    Divider()
                    propertyList
                }
                .padding(.horizontal, modalHorizontalPadding)
                .padding(.vertical, 2)
            }
            .onChange(of: manualEntryID) {
                if let manualEntryID {
                    reader.scrollTo(manualEntryID, anchor: .center)
                } else {
                    reader.scrollTo("key-section", anchor: .top)
                }
                focusedPropertyID = manualEntryID
            }
        }
    }

    private var visibleProperties: [SSHConfigHostPropertyValue] {
        guard manualEntryID == nil else { return properties }
        return properties.filter { !agentSettings.isKeyDetail($0, in: properties) }
    }

    private func toggleManual() {
        guard manualEntryID == nil else {
            manualEntryID = nil
            return
        }

        if let row = properties.first(where: { SSHConfigHostPropertyDefinition.isIdentityFilePropertyName($0.name) }) {
            manualEntryID = row.id
        } else {
            addProperty(named: "IdentityFile")
        }
    }

    private func addProperty(named name: String) {
        let row = SSHConfigHostPropertyValue(name: name)
        properties.append(row)
        revealKeyProperty(row)
    }

    private func revealKeyProperty(_ row: SSHConfigHostPropertyValue) {
        if SSHConfigHostPropertyDefinition.isIdentityFilePropertyName(row.name)
            || agentSettings.isKeyDetail(row, in: properties) {
            manualEntryID = row.id
        }
    }

    private var propertyList: some View {
        let visible = visibleProperties
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Properties").font(.headline)
                Spacer()
                AddSSHConfigPropertyMenu(definitions: availablePropertyDefinitions) { definition in
                    addProperty(named: definition.name)
                }
                .disabled(submitController.isPerforming || availablePropertyDefinitions.isEmpty)
            }

            ForEach(visible.enumerated(), id: \.element.id) { index, property in
                propertyRow(property, at: index, count: visible.count)
                    .id(property.id)
            }
        }
    }

    private var availablePropertyDefinitions: [SSHConfigHostPropertyDefinition] {
        let selectedNames = selectedPropertyNames()
        return SSHConfigHostPropertyDefinition.all.filter { definition in
            !selectedNames.contains(normalizedPropertyName(definition.name))
        }
    }

    private func propertyDefinitions(for property: SSHConfigHostPropertyValue) -> [SSHConfigHostPropertyDefinition] {
        let currentName = normalizedPropertyName(property.name)
        let unavailableNames = selectedPropertyNames(excluding: property.id)

        return SSHConfigHostPropertyDefinition.all.filter { definition in
            let definitionName = normalizedPropertyName(definition.name)
            return definitionName == currentName || !unavailableNames.contains(definitionName)
        }
    }

    private func selectedPropertyNames(excluding excludedID: SSHConfigHostPropertyValue.ID? = nil) -> Set<String> {
        Set(
            properties
                .filter { $0.id != excludedID && !SSHConfigHostPropertyDefinition.allowsMultipleValues($0.name) }
                .map { normalizedPropertyName($0.name) }
        )
    }

    private func normalizedPropertyName(_ name: String) -> String {
        SSHConfigHostPropertyDefinition.normalizedPropertyName(name)
    }

    private func binding(for property: SSHConfigHostPropertyValue) -> Binding<SSHConfigHostPropertyValue> {
        Binding(
            get: {
                properties.first { $0.id == property.id } ?? property
            },
            set: { updatedProperty in
                guard let index = properties.firstIndex(where: { $0.id == property.id }) else {
                    return
                }

                properties[index] = updatedProperty
                if manualEntryID == nil {
                    revealKeyProperty(updatedProperty)
                }
            }
        )
    }

    /// One property row (round 9): the move controls, picker, value field,
    /// and remove button sit inside ONE standalone rounded capsule. The
    /// property hint renders as the value field's PLACEHOLDER (round 10
    /// owner decision — it is visible only before the user types).
    /// Columns stay aligned ACROSS the separate capsules because every
    /// capsule's leading columns have fixed widths (24pt move column,
    /// 190pt picker) and the value column fills the remainder.
    private func propertyRow(_ property: SSHConfigHostPropertyValue, at index: Int, count: Int) -> some View {
        let moveAvailability = moveControlSnapshot[property.id] ?? SSHConfigPropertyMoveAvailability(
            canMoveUp: index > 0, canMoveDown: index + 1 < count
        )
        let propertyBinding = binding(for: property)

        return AppFormCapsule {
            GridRow {
                SSHConfigPropertyMoveControls(
                    canMoveUp: moveAvailability.canMoveUp,
                    canMoveDown: moveAvailability.canMoveDown,
                    onMoveUp: {
                        moveProperty(withID: property.id, direction: .up)
                    },
                    onMoveDown: {
                        moveProperty(withID: property.id, direction: .down)
                    }
                )
                .frame(height: AppFormControlMetrics.height, alignment: .center)

                AppFormMenuPicker(
                    selection: propertyBinding.name,
                    items: propertyMenuItems(for: property),
                    help: L10n.text("Select SSH config property")
                )
                .frame(width: propertyPickerWidth, alignment: .leading)
                .frame(height: AppFormControlMetrics.height, alignment: .center)

                AppFormTextField(
                    property.name,
                    placeholder: L10n.text(property.definition.comment),
                    text: propertyBinding.value,
                    showsLabel: false
                )
                .focused($focusedPropertyID, equals: property.id)
                .frame(height: AppFormControlMetrics.height, alignment: .center)
                .frame(maxWidth: .infinity, alignment: .leading)

                AppFormPlainIconButton(
                    systemImage: "minus.circle",
                    help: L10n.text("Remove property"),
                    action: {
                        removeProperty(withID: property.id)
                    }
                )
                .frame(height: AppFormControlMetrics.height, alignment: .center)
                .accessibilityLabel("Remove \(property.name)")
            }
        }
    }

    private func propertyMenuItems(for property: SSHConfigHostPropertyValue) -> [AppFormMenuItem<String>] {
        propertyDefinitions(for: property).map {
            let isCurrent = normalizedPropertyName($0.name) == normalizedPropertyName(property.name)
            return AppFormMenuItem(title: $0.name, value: isCurrent ? property.name : $0.name)
        }
    }

    private func isPresenting<Value>(_ pending: Binding<Value?>) -> Binding<Bool> {
        Binding(
            get: { pending.wrappedValue != nil },
            set: { isPresented in
                if !isPresented {
                    pending.wrappedValue = nil
                }
            }
        )
    }

    static func keySelectionError(
        for option: SSHConfigIdentityFileOption,
        usedPaths: Set<String>,
        sources: [SSHAgentSource]
    ) -> LocalizedStringResource? {
        if option.value.contains("${") || option.value.contains(where: \.isNewline) {
            return "This path contains a line break or an SSH variable. Choose another file."
        }
        if usedPaths.contains(option.value) {
            return "This key is already assigned to this host."
        }
        // A filename alone cannot authorize an agent change or a public key write.
        if option.agentKey == nil,
           let provider = sources.first(where: { source in
               source.options.contains { $0.value == option.value }
           })?.provider ?? SSHAgentProvider.savedProvider(for: option.value) {
            return "Choose this key from \(provider.displayName) in the SSH key picker."
        }
        return nil
    }

    private func chooseIdentityFile(
        _ option: SSHConfigIdentityFileOption,
        for propertyID: SSHConfigHostPropertyValue.ID
    ) {
        keySelectionIssue = Self.keySelectionError(
            for: option, usedPaths: properties.identityFilePaths(excluding: propertyID), sources: sources
        )
        guard keySelectionIssue == nil else { return }
        if agentSettings.needsConfirmation(
            toChoose: option,
            for: propertyID,
            in: properties,
            sources: sources
        ) {
            pendingAgentChoice = PendingAgentChoice(option: option, propertyID: propertyID)
        } else {
            agentSettings.applyChoice(option, to: propertyID, in: &properties)
        }
    }

    private func removeProperty(withID id: SSHConfigHostPropertyValue.ID) {
        let removesIdentityFile = properties.contains {
            $0.id == id && SSHConfigHostPropertyDefinition.isIdentityFilePropertyName($0.name)
        }
        properties.removeAll { $0.id == id }
        if removesIdentityFile {
            agentSettings.undoUnusedEdits(in: &properties)
        }
    }

    private func moveProperty(withID id: SSHConfigHostPropertyValue.ID, direction: SSHConfigPropertyMoveDirection) {
        let visible = visibleProperties
        guard let position = visible.firstIndex(where: { $0.id == id }) else { return }
        let neighbor = position + (direction == .up ? -1 : 1)
        guard visible.indices.contains(neighbor),
              let sourceIndex = properties.firstIndex(where: { $0.id == id }),
              let destinationIndex = properties.firstIndex(where: { $0.id == visible[neighbor].id }) else { return }

        moveControlSnapshot = Dictionary(
            uniqueKeysWithValues: visible.enumerated().map { index, property in
                (
                    property.id,
                    SSHConfigPropertyMoveAvailability(
                        canMoveUp: index > 0,
                        canMoveDown: index + 1 < visible.count
                    )
                )
            }
        )
        moveControlResetTask?.cancel()

        withAnimation(propertyReorderAnimation) {
            properties.moveProperty(from: sourceIndex, to: destinationIndex)
        }

        moveControlResetTask = Task {
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else {
                return
            }

            moveControlSnapshot = [:]
            moveControlResetTask = nil
        }
    }

    private func save() {
        guard canSave else {
            return
        }

        submit(saveRequest)
    }

    private func submit(_ request: SSHConfigHostSaveRequest) {
        keySelectionIssue = nil
        submitController.run(
            operation: {
                try await onSave(request)
            },
            onSuccess: dismiss.callAsFunction,
            onFailure: { error in
                guard let warnings = error as? SSHConfigAgentWarnings else { return }
                submitController.clearError()
                var confirmed = request
                confirmed.confirmedAgentWarnings = warnings
                pendingAgentSave = confirmed
            }
        )
    }
}

extension Array where Element == SSHConfigHostPropertyValue {
    /// Two adjacent visible rows can have hidden IdentityFile rows between them.
    mutating func moveProperty(from source: Int, to destination: Int) {
        let property = remove(at: source)
        insert(property, at: destination)
    }
}

private extension SSHConfigAgentWarnings {
    var message: String {
        var messages: [String] = []
        if shadowsAgent {
            messages.append(L10n.text(
                "An earlier IdentityAgent setting takes precedence. Change the first matching rule to use 1Password."
            ))
        }
        if forwardsAgent {
            messages.append(L10n.text(
                "ForwardAgent is enabled. While connected, the remote host can request authentication through your 1Password agent. To prevent this, disable agent forwarding in the first matching rule."
            ))
        }
        return messages.joined(separator: "\n\n")
    }
}

private struct PendingAgentChoice {
    let option: SSHConfigIdentityFileOption
    let propertyID: SSHConfigHostPropertyValue.ID
}

private struct SSHConfigPropertyMoveAvailability {
    let canMoveUp: Bool
    let canMoveDown: Bool
}

private struct AddSSHConfigPropertyMenu: View {
    let definitions: [SSHConfigHostPropertyDefinition]
    let onSelect: (SSHConfigHostPropertyDefinition) -> Void

    var body: some View {
        AppFormMenuButton(
            title: L10n.text("Add Property"),
            systemImage: "plus.circle",
            items: menuItems,
            help: L10n.text("Add SSH config property"),
            onSelect: onSelect
        )
    }

    private var menuItems: [AppFormMenuItem<SSHConfigHostPropertyDefinition>] {
        definitions.map {
            AppFormMenuItem(title: $0.name, value: $0)
        }
    }
}

private struct SSHConfigPropertyMoveControls: View {
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void

    var body: some View {
        VStack(spacing: 2) {
            moveButton(
                systemName: "chevron.up",
                help: L10n.text("Move property up"),
                isVisible: canMoveUp,
                action: onMoveUp
            )

            moveButton(
                systemName: "chevron.down",
                help: L10n.text("Move property down"),
                isVisible: canMoveDown,
                action: onMoveDown
            )
        }
        .frame(minWidth: 24)
    }

    @ViewBuilder
    private func moveButton(
        systemName: String,
        help: String,
        isVisible: Bool,
        action: @escaping () -> Void
    ) -> some View {
        AppFormPlainIconButton(systemImage: systemName, help: help, action: action)
            .disabled(!isVisible)
    }
}
