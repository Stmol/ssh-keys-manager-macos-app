import SwiftUI

struct DeleteSSHKeyConfirmationView: View {
    let key: SSHKeyItem
    let onDelete: () async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var deleteController = AsyncActionController()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(
                title: deleteTitle,
                subtitle: key.name,
                systemImage: "trash"
            )

            Divider()

            VStack(alignment: .leading, spacing: 16) {
                Text(deleteDescription)
                    .appSheetSupportingText()
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(pathsToDelete, id: \.self) { path in
                        Text(path)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                Color(nsColor: .controlBackgroundColor),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                    }
                }

                if let errorMessage = deleteController.errorMessage {
                    FormErrorText(message: errorMessage)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)

            Divider()

            HStack {
                if deleteController.isPerforming {
                    ProgressView()
                        .controlSize(.small)
                }

                Spacer()

                AppButton("Cancel", action: dismiss.callAsFunction)
                    .keyboardShortcut(.cancelAction)
                    .disabled(deleteController.isPerforming)

                AppButton(deleteActionTitle, tone: .destructive, deliberate: true, action: delete)
                    .keyboardShortcut(.defaultAction)
                    .disabled(deleteController.isPerforming)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 460)
        .disabled(deleteController.isPerforming)
        .onDisappear {
            deleteController.cancel()
        }
    }

    private var deleteTitle: String {
        switch key.kind {
        case .completePair:
            return "Delete Keys"
        case .privateKey, .publicKey:
            return "Delete Key"
        }
    }

    private var deleteActionTitle: String {
        switch key.kind {
        case .completePair:
            return "Delete Both"
        case .privateKey, .publicKey:
            return "Delete"
        }
    }

    private var deleteDescription: String {
        switch key.kind {
        case .completePair:
            return "This action permanently removes both key files from disk."
        case .privateKey:
            return "This action permanently removes the private key file from disk."
        case .publicKey:
            return "This action permanently removes the public key file from disk."
        }
    }

    private var pathsToDelete: [String] {
        switch key.kind {
        case .completePair:
            return [key.privateKeyPath, key.publicKeyPath].compactMap { $0 }
        case .privateKey, .publicKey:
            return [key.filePath]
        }
    }

    private func delete() {
        guard !deleteController.isPerforming else {
            return
        }

        deleteController.run(
            operation: {
                try await onDelete()
            },
            onSuccess: dismiss.callAsFunction
        )
    }
}

struct GenerateSSHKeyView: View {
    let sshDirectoryPath: String
    let availableKeyName: (String) async -> String?
    let onGenerate: (SSHKeyGenerationRequest) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var keyType: SSHKeyGenerationType = .ed25519
    @State private var fileName = SSHKeyGenerationType.ed25519.defaultFileName
    @State private var hasEditedFileName = false
    @State private var comment = ""
    @State private var passphrase = ""
    @State private var confirmPassphrase = ""
    @State private var suggestedFileName: String?
    @State private var isCheckingFileNames = true
    @State private var submitController = AsyncActionController()
    @State private var suggestionTask: Task<Void, Never>?
    /// Round 14: the label column width shared by all three capsules —
    /// measured from the longest label ("Confirm passphrase") so every
    /// input shares one leading x and one trailing edge across the
    /// blocks (owner decision; overrides round 13's per-capsule columns).
    @State private var labelColumnWidth: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(
                title: "Generate New Key",
                subtitle: sshDirectoryPath,
                systemImage: "plus.circle.fill"
            )

            Divider()

            // Round 13 (owner decision): the five field rows split into
            // THREE capsules with gaps between them (the per-row-capsule
            // language of the host editor, round 9). Round 14 (owner
            // review): one SHARED label column across all three capsules
            // (every input identical leading x and trailing edge; the
            // column is measured from the longest label, "Confirm
            // passphrase"), the section order swaps to key type + file
            // name, passphrase pair, comment, and Comment becomes the
            // round-9 multi-line textarea. Field errors render below
            // THEIR capsule.
            VStack(alignment: .leading, spacing: 12) {
                // Hidden measurer: sizes the shared label column to the
                // longest label across all capsules. GeometryReader
                // re-reports on Dynamic Type changes, so the column
                // re-measures instead of clipping.
                Text("Confirm passphrase")
                    .font(.body)
                    .hidden()
                    .background(
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { labelColumnWidth = geo.size.width }
                                .onChange(of: geo.size.width) { _, width in
                                    labelColumnWidth = width
                                }
                        }
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 12) {
                    AppFormCapsule {
                        GridRow {
                            AppFormFieldLabel(title: "Key type")
                                .frame(minWidth: labelColumnWidth, alignment: .leading)
                            // Round 11 (owner decision): the picker renders as
                            // the native bordered menu control — the same boxed
                            // style as the Settings dropdowns — replacing the
                            // rounds-5/7 borderless treatment. Round 12 (owner
                            // correction): the bezel must span the row's
                            // remaining width to line up with the text fields'
                            // trailing edge. The SwiftUI menu picker sizes its
                            // bezel to the widest menu item and ignores the
                            // proposed width (measured 117.5pt regardless of
                            // frame), so this is a direct NSPopUpButton — the
                            // same native control — which accepts the full row
                            // width; vertical fixedSize keeps its native
                            // 24pt bezel height.
                            KeyTypePopUpButton(selection: $keyType)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        AppFormCapsuleDivider()

                        GridRow {
                            AppFormFieldLabel(title: "Key file name")
                                .frame(minWidth: labelColumnWidth, alignment: .leading)
                            AppFormTextField("Key file name", text: fileNameBinding, showsLabel: false)
                        }
                    }

                    if let suggestedFileName, !submitController.isPerforming {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)

                            FormHintText(text: "A key with this name already exists.")

                            AppInlineButton(title: "Use \(suggestedFileName)") {
                                useSuggestedFileName()
                            }
                        }
                    }

                    if !isFileNameValid {
                        FormErrorText(message: "Use a file name without path separators or .pub extension.")
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    AppFormCapsule {
                        GridRow {
                            AppFormFieldLabel(title: "Passphrase")
                                .frame(minWidth: labelColumnWidth, alignment: .leading)
                            AppFormTextField("Passphrase", text: $passphrase, inputMode: .secure, showsLabel: false)
                        }

                        AppFormCapsuleDivider()

                        GridRow {
                            AppFormFieldLabel(title: "Confirm passphrase")
                                .frame(minWidth: labelColumnWidth, alignment: .leading)
                            AppFormTextField("Confirm passphrase", text: $confirmPassphrase, inputMode: .secure, showsLabel: false)
                        }
                    }

                    if !passphrasesMatch {
                        FormErrorText(message: "Passphrases do not match.")
                    }
                }

                // Round 15 (owner decision): the Comment label is REMOVED
                // and the textarea spans the capsule's full content width —
                // wider than the other inputs (which stay at the shared
                // label-column x); the leading-x difference is intended.
                // The native placeholder "Comment" shows when empty.
                AppFormCapsule {
                    GridRow {
                        // Round 14 (owner decision): the Comment field gets
                        // the round-9 multi-line treatment — grows from three
                        // lines to an eight-line cap, then scrolls; Return
                        // inserts a newline (the system commit+reselect trap
                        // disarmed by the same onKeyPress mechanism as Edit
                        // Comment), so the sheet's Generate shortcut is
                        // Command-Return (see the Generate button).
                        TextField("Comment", text: $comment, axis: .vertical)
                            .lineLimit(3...8)
                            .font(.body)
                            .onKeyPress(phases: .down) { press in
                                guard press.key == .return, press.modifiers.isEmpty else {
                                    return .ignored
                                }
                                comment.append("\n")
                                return .handled
                            }
                            .accessibilityLabel("Comment")
                    }
                }

                if let errorMessage = submitController.errorMessage {
                    FormErrorText(message: errorMessage)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)

            Divider()

            HStack {
                if submitController.isPerforming {
                    ProgressView()
                        .controlSize(.small)
                }

                Spacer()

                AppButton("Cancel", action: dismiss.callAsFunction)
                    .keyboardShortcut(.cancelAction)
                    .disabled(submitController.isPerforming)

                AppButton("Generate", tone: .primary, action: generate)
                    // ⌘↩ submits (round 14): the Comment field is multi-line,
                    // so a bare Return inserts a newline there — the same
                    // resolution as Edit Comment's Save (round 9).
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!canGenerate)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 460)
        .disabled(submitController.isPerforming)
        .task(id: sshDirectoryPath) {
            queueSuggestedFileNameRefresh()
        }
        .onChange(of: keyType) { _, newType in
            if !hasEditedFileName {
                fileName = newType.defaultFileName
            }

            queueSuggestedFileNameRefresh()
        }
        .onDisappear {
            suggestionTask?.cancel()
            suggestionTask = nil
            submitController.cancel()
        }
    }

    private var fileNameBinding: Binding<String> {
        Binding(
            get: {
                fileName
            },
            set: { newValue in
                // SwiftUI's TextField writes the current text back through
                // the binding when the field settles — observed twice at
                // sheet open with no user input. A no-op write must not
                // mark the file name as user-edited, or the default stops
                // following the selected key type.
                guard newValue != fileName else { return }
                fileName = newValue
                hasEditedFileName = true
                queueSuggestedFileNameRefresh()
            }
        )
    }

    private var trimmedFileName: String {
        fileName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isFileNameValid: Bool {
        !trimmedFileName.isEmpty
            && trimmedFileName.rangeOfCharacter(from: CharacterSet(charactersIn: "/:")) == nil
            && trimmedFileName != "."
            && trimmedFileName != ".."
            && !trimmedFileName.hasSuffix(".pub")
    }

    private var passphrasesMatch: Bool {
        passphrase == confirmPassphrase
    }

    private var canGenerate: Bool {
        isFileNameValid
            && passphrasesMatch
            && suggestedFileName == nil
            && !isCheckingFileNames
            && !submitController.isPerforming
    }

    private func queueSuggestedFileNameRefresh() {
        suggestionTask?.cancel()
        suggestionTask = Task {
            await refreshSuggestedFileName()
        }
    }

    private func refreshSuggestedFileName() async {
        guard !submitController.isPerforming else {
            suggestedFileName = nil
            isCheckingFileNames = false
            return
        }

        isCheckingFileNames = true
        defer {
            if !Task.isCancelled {
                isCheckingFileNames = false
            }
        }

        guard isFileNameValid else {
            suggestedFileName = nil
            return
        }

        let candidateName = trimmedFileName
        let availableName = await availableKeyName(candidateName)
        guard !Task.isCancelled else {
            return
        }

        guard candidateName == trimmedFileName else {
            return
        }

        suggestedFileName = availableName == candidateName ? nil : availableName
    }

    private func useSuggestedFileName() {
        guard let suggestedFileName else {
            return
        }

        fileName = suggestedFileName
        hasEditedFileName = true
        queueSuggestedFileNameRefresh()
    }

    private func generate() {
        guard canGenerate else {
            return
        }

        suggestionTask?.cancel()
        suggestionTask = nil
        suggestedFileName = nil

        let request = SSHKeyGenerationRequest(
            fileName: trimmedFileName,
            keyType: keyType,
            comment: comment,
            passphrase: passphrase.isEmpty ? nil : passphrase
        )

        submitController.run(
            operation: {
                try await onGenerate(request)
            },
            onSuccess: dismiss.callAsFunction,
            onFailure: { _ in
                queueSuggestedFileNameRefresh()
            }
        )
    }
}

/// Native full-width pop-up for the Generate sheet's Key type row (round 12,
/// owner correction): the SwiftUI menu picker sizes its bezel to the widest
/// menu item and ignores the proposed width (measured 117.5pt regardless of
/// the frame), so its trailing edge cannot reach the row's end like the text
/// fields below. `NSPopUpButton` is the same native control SwiftUI wraps,
/// accepts any proposed frame, and keeps the native bezel, menu behavior,
/// keyboard focus, and accessibility (AXPopUpButton) — the view fills the
/// row's remaining width while `fixedSize` on the caller's side keeps the
/// native bezel height.
private struct KeyTypePopUpButton: NSViewRepresentable {
    @Binding var selection: SSHKeyGenerationType

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    func makeNSView(context: Context) -> NSPopUpButton {
        let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
        popUp.addItems(withTitles: SSHKeyGenerationType.allCases.map(\.title))
        popUp.target = context.coordinator
        popUp.action = #selector(Coordinator.selectionDidChange(_:))
        context.coordinator.syncSelection(of: popUp)
        return popUp
    }

    func updateNSView(_ popUp: NSPopUpButton, context: Context) {
        // Sync from the struct's current `selection`, and keep the
        // coordinator's binding current. The Binding captured once in
        // `makeCoordinator` goes stale: during the render pass that follows
        // a selection it still returned the pre-update value, so syncing
        // the popup through it wrote the old type back and visually
        // reverted the user's choice. Reading `selection` here sees the
        // committed state, and refreshing the coordinator's reference
        // keeps the target-action write on the live binding.
        context.coordinator.selection = $selection

        let titles = SSHKeyGenerationType.allCases.map(\.title)
        if let index = titles.firstIndex(of: selection.title),
           index != popUp.indexOfSelectedItem {
            popUp.selectItem(at: index)
        }
    }

    final class Coordinator: NSObject {
        var selection: Binding<SSHKeyGenerationType>

        init(selection: Binding<SSHKeyGenerationType>) {
            self.selection = selection
        }

        @objc func selectionDidChange(_ sender: NSPopUpButton) {
            let index = sender.indexOfSelectedItem
            guard index >= 0, index < SSHKeyGenerationType.allCases.count else {
                return
            }
            selection.wrappedValue = SSHKeyGenerationType.allCases[index]
        }

        func syncSelection(of popUp: NSPopUpButton) {
            let titles = SSHKeyGenerationType.allCases.map(\.title)
            if let index = titles.firstIndex(of: selection.wrappedValue.title),
               index != popUp.indexOfSelectedItem {
                popUp.selectItem(at: index)
            }
        }
    }
}
