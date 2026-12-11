import SwiftUI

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
        AppSheetScaffold(
            title: "Generate New Key",
            subtitle: sshDirectoryPath,
            systemImage: "plus.circle.fill",
            width: 460,
            confirmTitle: "Generate",
            // ⌘↩ submits (round 14): the Comment field is multi-line,
            // so a bare Return inserts a newline there — the same
            // resolution as Edit Comment's Save (round 9).
            confirmUsesCommandReturn: true,
            canConfirm: canGenerate,
            controller: submitController,
            onConfirm: generate
        ) {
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
                // longest label across all capsules. Re-reports on Dynamic
                // Type changes, so the column re-measures instead of
                // clipping.
                Text("Confirm passphrase")
                    .font(.body)
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.width
                    } action: { width in
                        labelColumnWidth = width
                    }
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
                        // Command-Return (see the scaffold's confirm button).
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
        }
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
