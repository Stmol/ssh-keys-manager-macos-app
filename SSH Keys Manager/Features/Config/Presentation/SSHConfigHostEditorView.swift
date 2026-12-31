import SwiftUI

private enum SSHConfigPropertyMoveDirection {
    case up
    case down
}

struct SSHConfigHostEditorView: View {
    private let modalHorizontalPadding: CGFloat = 24
    private let propertyPickerWidth: CGFloat = 190
    private let identityButtonWidth: CGFloat = 64

    let mode: SSHConfigHostEditorMode
    let configPath: String
    let identityFileOptions: [SSHConfigIdentityFileOption]
    let loadAgentOptions: () async -> [SSHConfigIdentityFileOption]
    let onSave: (SSHConfigHostSaveRequest) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var host: String
    @State private var properties: [SSHConfigHostPropertyValue]
    @State private var agentOptions: [SSHConfigIdentityFileOption] = []
    @State private var identityFileMenuSections: [AppFormMenuSection<SSHConfigIdentityFileOption>] = []
    @State private var agentSettings: SSHConfigAgentSettings
    @State private var pendingAgentChoice: PendingAgentChoice?
    @State private var pendingAgentSave: SSHConfigHostSaveRequest?
    @State private var submitController = AsyncActionController()
    @State private var moveControlSnapshot: [SSHConfigHostPropertyValue.ID: SSHConfigPropertyMoveAvailability] = [:]
    @State private var moveControlResetTask: Task<Void, Never>?

    init(
        mode: SSHConfigHostEditorMode,
        configPath: String,
        identityFileOptions: [SSHConfigIdentityFileOption],
        loadAgentOptions: @escaping () async -> [SSHConfigIdentityFileOption],
        initialHost: String,
        initialProperties: [SSHConfigHostPropertyValue],
        onSave: @escaping (SSHConfigHostSaveRequest) async throws -> Void
    ) {
        self.mode = mode
        self.configPath = configPath
        self.identityFileOptions = identityFileOptions
        self.loadAgentOptions = loadAgentOptions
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

                    FormHintText(text: validationError == .emptyHost ? L10n.text("Enter a host alias to continue.") : mode.helperText)
                }

                Divider()

                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center) {
                        Text("Properties")
                            .font(.headline)

                        Spacer()

                        AddSSHConfigPropertyMenu(
                            definitions: availablePropertyDefinitions
                        ) { definition in
                            properties.append(.init(name: definition.name))
                        }
                        .disabled(submitController.isPerforming || availablePropertyDefinitions.isEmpty)
                    }
                    .padding(.horizontal, modalHorizontalPadding)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(properties.enumerated(), id: \.element.id) { index, property in
                                propertyRow(property, at: index)
                            }
                        }
                        .padding(.horizontal, modalHorizontalPadding)
                        .padding(.vertical, 2)
                        .animation(propertyReorderAnimation, value: properties.map(\.id))
                    }
                    .frame(minHeight: 220, maxHeight: 320)
                }
                .padding(.horizontal, -modalHorizontalPadding)

                if agentSettings.resolved(properties) != properties {
                    FormHintText(text: L10n.text(
                        "Saving will undo only the automatic SSH settings for 1Password."
                    ))
                } else if agentSettings.leavesUnusedAgent(in: properties) {
                    FormHintText(text: L10n.text(
                        "IdentityAgent still points to 1Password. Remove that row if this host no longer uses 1Password."
                    ))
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
        .task {
            let options = await loadAgentOptions()
            guard !Task.isCancelled else { return }
            agentOptions = options
        }
        .onChange(of: [identityFileOptions, agentOptions], initial: true) {
            identityFileMenuSections = SSHConfigIdentityFileMenuPresentation.sections(
                fileOptions: identityFileOptions,
                agentOptions: agentOptions
            )
        }
        .alert(
            L10n.text("Use the 1Password agent for this host?"),
            isPresented: isPresenting($pendingAgentChoice),
            presenting: pendingAgentChoice
        ) { choice in
            Button(L10n.text("Use 1Password Agent")) {
                agentSettings.choose(choice.option, for: choice.propertyID, in: &properties)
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
        !submitController.isPerforming && validationError == nil
    }

    private var propertyReorderAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.88)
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
    private func propertyRow(_ property: SSHConfigHostPropertyValue, at index: Int) -> some View {
        let moveAvailability = moveAvailability(for: property.id, at: index)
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

                HStack(alignment: .center, spacing: 10) {
                    AppFormTextField(
                        L10n.text("Value"),
                        placeholder: L10n.text(property.definition.comment),
                        text: propertyBinding.value,
                        showsLabel: false
                    )

                    if SSHConfigHostPropertyDefinition.isIdentityFilePropertyName(property.name) {
                        AppFormIconMenuButton(
                            leadingSystemImage: "key.horizontal",
                            sections: identityFileMenuSections,
                            label: identityFileMenuLabel,
                            selectionDescription: agentKeyDescription(for: property),
                            onSelect: { option in
                                chooseIdentityFile(option, for: property.id)
                            }
                        )
                        .frame(width: identityButtonWidth)
                        .disabled(identityFileMenuSections.isEmpty)
                    }
                }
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

    private func chooseIdentityFile(
        _ option: SSHConfigIdentityFileOption,
        for propertyID: SSHConfigHostPropertyValue.ID
    ) {
        if agentSettings.needsConfirmation(
            toChoose: option,
            for: propertyID,
            in: properties,
            agentOptions: agentOptions
        ) {
            pendingAgentChoice = PendingAgentChoice(option: option, propertyID: propertyID)
        } else {
            agentSettings.choose(option, for: propertyID, in: &properties)
        }
    }

    /// The config only shows a file path, so the key's name appears here.
    private func agentKeyDescription(for property: SSHConfigHostPropertyValue) -> String? {
        if let path = property.identityFilePath, let option = agentOptions.first(where: { $0.value == path }) {
            return L10n.text("1Password key: \(option.keyName)")
        }
        return nil
    }

    private var identityFileMenuLabel: String {
        if identityFileMenuSections.isEmpty {
            return L10n.text("No loaded private keys available")
        }

        return agentOptions.isEmpty
            ? L10n.text("Select loaded private key path")
            : L10n.text("Select private key path or 1Password key")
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

    private func moveAvailability(
        for id: SSHConfigHostPropertyValue.ID,
        at index: Int
    ) -> SSHConfigPropertyMoveAvailability {
        moveControlSnapshot[id] ?? SSHConfigPropertyMoveAvailability(
            canMoveUp: index > 0,
            canMoveDown: index < properties.index(before: properties.endIndex)
        )
    }

    private func moveProperty(withID id: SSHConfigHostPropertyValue.ID, direction: SSHConfigPropertyMoveDirection) {
        guard let sourceIndex = properties.firstIndex(where: { $0.id == id }) else {
            return
        }

        let destinationIndex: Int
        switch direction {
        case .up:
            guard sourceIndex > 0 else {
                return
            }
            destinationIndex = properties.index(before: sourceIndex)
        case .down:
            guard sourceIndex < properties.index(before: properties.endIndex) else {
                return
            }
            destinationIndex = properties.index(after: sourceIndex)
        }

        moveControlSnapshot = Dictionary(
            uniqueKeysWithValues: properties.enumerated().map { index, property in
                (
                    property.id,
                    SSHConfigPropertyMoveAvailability(
                        canMoveUp: index > 0,
                        canMoveDown: index < properties.index(before: properties.endIndex)
                    )
                )
            }
        )
        moveControlResetTask?.cancel()

        withAnimation(propertyReorderAnimation) {
            properties.swapAt(sourceIndex, destinationIndex)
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
