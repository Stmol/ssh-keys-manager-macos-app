import AppKit
import SwiftUI

struct SettingsView: View {
    /// Title of the settings window; the app delegate matches it to apply window sizing.
    static let windowTitle = "SSH Keys Manager Settings"

    @Bindable var model: AppModel

    var body: some View {
        Form {
            ReadOnlyModeSection(model: model)
            ClipboardSafetySection(model: model)
            MenuBarSection(model: model)
            SSHDirectorySection(model: model)
            SSHConfigFormattingSection(model: model)
            SSHConfigBackupsSection(model: model)
            ExternalToolsSection(model: model)

            Section {
                // Centered horizontally (owner decision, PR #17 remark 6):
                // no Spacer — the footer fills the form width and centers
                // its content.
                SettingsFooterAttribution()
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Self.windowTitle)
        .frame(
            minWidth: SettingsWindowMetrics.minWidth,
            idealWidth: SettingsWindowMetrics.maxWidth,
            maxWidth: SettingsWindowMetrics.maxWidth,
            minHeight: SettingsWindowMetrics.minHeight
        )
        .onAppear {
            model.refreshSSHKeygenStatus()
        }
        .task {
            await model.refreshAvailableSubfolders()
        }
    }
}

/// Size rules for the settings window: user-resizable, width capped, height
/// unlimited (edge to edge of the screen). A fresh window shows about two
/// thirds of the form content height; the window frame persists across
/// launches through NSWindow's frame autosave (set by the app delegate).
/// Startup geometry for the main window (phase 6 round 3): the Window scene
/// ignores `.defaultSize`, so the app delegate sizes the window explicitly on
/// a true first launch. 960x660 is the design's window minimum and default
/// (`02-design-system.md` section 9). Kept beside `SettingsWindowMetrics`
/// because both are managed by the same app-delegate window configuration.
enum MainWindowMetrics {
    static let defaultSize = CGSize(width: 960, height: 660)
    /// NSWindow frame autosave name persisting the window frame across
    /// launches (replaces macOS window restoration, which is disabled).
    static let frameAutosaveName = "MainWindow"
}

enum SettingsWindowMetrics {    static let minWidth: CGFloat = 480
    static let maxWidth: CGFloat = 720
    static let minHeight: CGFloat = 320
    /// Portion of the form content height used for a fresh window's height.
    static let initialHeightFraction: CGFloat = 2.0 / 3.0
    /// NSWindow frame autosave name persisting the window frame across launches.
    static let frameAutosaveName = "SettingsWindow"
}

/// Title plus secondary description shown under it — the label content of a settings row.
private struct SettingsRowLabel: View {
    let title: String
    let description: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

/// Toggle row with the label block on the leading edge and a switch vertically
/// centered on the full row height. The switch carries the full setting
/// (title plus description) as its accessibility label.
private struct SettingsToggleRow: View {
    let title: String
    let description: String
    let help: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center) {
            SettingsRowLabel(title: title, description: description)
            Spacer(minLength: 0)

            Toggle(isOn: $isOn) {
                Text(accessibilityLabel)
            }
            .toggleStyle(.switch)
            .labelsHidden()
            .accessibilityLabel(accessibilityLabel)
            .help(help)
        }
    }

    private var accessibilityLabel: String {
        "\(title). \(description)"
    }
}

private struct SettingsFooterAttribution: View {
    @State private var heartScale: CGFloat = 1
    @State private var isLinkHovered = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("Vibecoded with ")

            Image(systemName: "heart.fill")
                .foregroundStyle(.pink)
                .scaleEffect(heartScale)
                .padding(.horizontal, 2)

            Text(" by ")

            Link("Stmol", destination: URL(string: "https://github.com/Stmol")!)
                .underline()
                .foregroundStyle(.tint)
                .onHover { hovering in
                    guard hovering != isLinkHovered else {
                        return
                    }

                    isLinkHovered = hovering

                    if hovering {
                        NSCursor.pointingHand.push()
                    } else {
                        NSCursor.pop()
                    }
                }

            Text(" and AI. Free & Open Source.")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .onAppear {
            animateHeartBeat()
        }
    }

    /// A single beat when the footer appears — the heart grows slightly and
    /// settles back — skipped entirely when the user reduced motion.
    private func animateHeartBeat() {
        guard !reduceMotion else {
            return
        }

        withAnimation(.easeInOut(duration: 0.18)) {
            heartScale = 1.18
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            withAnimation(.easeInOut(duration: 0.2)) {
                heartScale = 1
            }
        }
    }
}

private struct ReadOnlyModeSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            SettingsToggleRow(
                title: "Read-only",
                description: "Prevents editing, overwriting, renaming, or deleting existing SSH files.",
                help: "Allow viewing, copying, and creating new key files while blocking destructive file changes.",
                isOn: $model.isReadOnlyModeEnabled
            )
        } header: {
            Text("File Protection")
        }
    }
}

private struct ClipboardSafetySection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            LabeledContent("Clear delay") {
                AppFormMenuPicker(
                    selection: $model.clipboardClearSeconds,
                    items: AppPreferences.allowedClipboardClearSeconds.map {
                        AppFormMenuItem(title: clipboardClearTitle(for: $0), value: $0)
                    },
                    help: "Choose when private key clipboard copies are cleared"
                )
            }

            SettingsToggleRow(
                title: "Confirm before copying private keys",
                description: "Show a confirmation dialog before placing a private key in the clipboard.",
                help: "Show a confirmation dialog before placing a private key in the clipboard.",
                isOn: $model.confirmPrivateKeyCopy
            )
        } header: {
            Text("Clipboard Safety")
        } footer: {
            Text(
                "Private key copies are cleared from the clipboard after this delay, "
                    + "unless you've already copied something else. If you quit the app before "
                    + "the timer fires, the clipboard will not be cleared."
            )
        }
    }

    private func clipboardClearTitle(for seconds: Int) -> String {
        switch seconds {
        case 0:
            "Disabled"
        case 30:
            "30 seconds"
        case 60:
            "1 minute"
        case 120:
            "2 minutes"
        case 300:
            "5 minutes"
        default:
            "\(seconds) seconds"
        }
    }
}

private struct MenuBarSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            SettingsToggleRow(
                title: "Show in Menu Bar",
                description: "Show the app's icon in the menu bar with quick access to your recent keys.",
                help: "Show or hide the app's menu bar icon",
                isOn: $model.showsMenuBarItem
            )

            SettingsToggleRow(
                title: "Minimize to Menu Bar",
                description: "Hides the Dock icon and keeps the app available from the menu bar when the yellow window button is clicked.",
                help: "Hide the app in the menu bar instead of minimizing it to the Dock",
                isOn: $model.isMinimizeToMenuBarEnabled
            )
        } header: {
            Text("Menu Bar")
        }
    }
}

private struct SSHDirectorySection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            SSHDirectoryPathRow(model: model)

            SettingsToggleRow(
                title: "Include Subfolders",
                description: "Also list SSH keys stored in folders nested inside the SSH keys directory.",
                help: "List keys from subfolders of the SSH keys directory",
                isOn: $model.includeSubfolders
            )

            if model.includeSubfolders {
                LabeledContent("Subfolders to include") {
                    AppFormMenuPicker(
                        selection: $model.subfolderScope,
                        items: SSHSubfolderScope.allCases.map {
                            AppFormMenuItem(title: $0.title, value: $0)
                        },
                        help: "Choose whether to include all subfolders or only selected ones"
                    )
                }

                if model.subfolderScope == .selectedFolders {
                    SSHSubfolderSelectionRow(model: model)
                }
            }
        } header: {
            Text("SSH Keys Directory")
        } footer: {
            Text("The app lists and manages SSH keys from this directory.")
        }
    }
}

private struct SSHSubfolderSelectionRow: View {
    @Bindable var model: AppModel
    @State private var isSelectionSheetPresented = false

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            SettingsRowLabel(title: "Selected Folders", description: summary)
            Spacer(minLength: 0)

            AppButton("Choose...", systemImage: "checklist") {
                isSelectionSheetPresented = true
            }
            .disabled(model.availableSubfolders.isEmpty)
            .help("Choose which subfolders to include")
        }
        .sheet(isPresented: $isSelectionSheetPresented) {
            SSHSubfolderSelectionSheet(
                availableFolders: model.availableSubfolders,
                selectedFolders: model.selectedSubfolders,
                onApply: model.setSelectedSubfolders
            )
        }
    }

    private var summary: String {
        let availableCount = model.availableSubfolders.count

        guard availableCount > 0 else {
            return "No subfolders found in the SSH keys directory."
        }

        let selectedCount = model.availableSubfolders.filter(model.selectedSubfolders.contains).count
        let noun = selectedCount == 1 ? "folder" : "folders"
        return "\(selectedCount) of \(availableCount) \(noun) selected."
    }
}

private struct SSHSubfolderSelectionSheet: View {
    let availableFolders: [String]
    let onApply: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<String>
    @State private var searchText = ""
    /// Selected folders that no longer exist on disk; kept so they come back if the folder reappears.
    private let missingSelectedFolders: [String]

    init(availableFolders: [String], selectedFolders: [String], onApply: @escaping ([String]) -> Void) {
        self.availableFolders = availableFolders
        self.onApply = onApply
        _selection = State(initialValue: Set(selectedFolders))
        missingSelectedFolders = selectedFolders.filter { !availableFolders.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            DetailTitle(
                title: "Selected Folders",
                subtitle: selectionSummary,
                systemImage: "folder.badge.gearshape"
            )

            HStack(spacing: 8) {
                AppFormCapsule {
                    GridRow {
                        AppFormFieldLabel(title: "Search folders")
                        TextField("Search folders", text: $searchText)
                    }
                }

                AppButton("Select All", action: selectAllFiltered)
                    .disabled(filteredFolders.allSatisfy(selection.contains))
                    .help("Select all folders shown in the list")

                AppButton("Select None", action: deselectAllFiltered)
                    .disabled(!filteredFolders.contains(where: selection.contains))
                    .help("Deselect all folders shown in the list")
            }

            SSHSubfolderSelectionList(
                folders: filteredFolders,
                selection: $selection
            )

            HStack {
                Spacer()

                AppButton("Cancel", action: dismiss.callAsFunction)
                    .keyboardShortcut(.cancelAction)

                AppButton("Apply", tone: .primary, action: apply)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
    }

    private var filteredFolders: [String] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !query.isEmpty else {
            return availableFolders
        }

        return availableFolders.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    private var selectionSummary: String {
        let selectedCount = availableFolders.filter(selection.contains).count
        return "\(selectedCount) of \(availableFolders.count) selected"
    }

    private func selectAllFiltered() {
        selection.formUnion(filteredFolders)
    }

    private func deselectAllFiltered() {
        selection.subtract(filteredFolders)
    }

    private func apply() {
        let folders = availableFolders.filter(selection.contains) + missingSelectedFolders
        onApply(folders)
        dismiss()
    }
}

private struct SSHSubfolderSelectionList: View {
    let folders: [String]
    @Binding var selection: Set<String>

    var body: some View {
        Group {
            if folders.isEmpty {
                Text("No folders match your search.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(folders, id: \.self) { folder in
                            SSHSubfolderToggleRow(
                                folder: folder,
                                isOn: Binding(
                                    get: { selection.contains(folder) },
                                    set: { isOn in
                                        if isOn {
                                            selection.insert(folder)
                                        } else {
                                            selection.remove(folder)
                                        }
                                    }
                                )
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
            }
        }
        .frame(height: 280)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
        }
    }
}

private struct SSHSubfolderToggleRow: View {
    let folder: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 8) {
                Image(systemName: "folder")
                    .foregroundStyle(.secondary)
                Text(folder)
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .toggleStyle(.checkbox)
    }
}

private struct SSHDirectoryPathRow: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SSHDirectoryPathLabel(path: SSHWorkspacePath.displayPath(for: model.sshDirectoryPath))
            Spacer(minLength: 0)

            if model.isChangingSSHDirectory {
                ProgressView()
                    .controlSize(.small)
            }

            ChooseFolderButton(isDisabled: model.isChangingSSHDirectory) {
                chooseFolder()
            }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose SSH Directory"
        panel.message = "Select the directory that contains SSH keys and the SSH config file."
        panel.prompt = "Use Directory"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: model.sshDirectoryPath, isDirectory: true)

        guard panel.runModal() == .OK, let selectedURL = panel.urls.first else {
            return
        }

        Task {
            await model.changeSSHDirectory(to: selectedURL.path)
        }
    }
}

private struct SSHDirectoryPathLabel: View {
    let path: String

    var body: some View {
        Text(path)
            .font(.system(.body, design: .monospaced))
            .textSelection(.enabled)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            .lineLimit(1)
            .truncationMode(.head)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ChooseFolderButton: View {
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        AppButton("Choose Folder...", systemImage: "folder", action: action)
            .disabled(isDisabled)
            .help("Choose the SSH workspace directory")
    }
}

private struct SSHConfigFormattingSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            LabeledContent("Indentation") {
                AppFormMenuPicker(
                    selection: $model.hostPropertyIndentation,
                    items: SSHConfigHostPropertyIndentation.allCases.map {
                        AppFormMenuItem(title: $0.title, value: $0)
                    },
                    help: "Choose whether Host properties are written with 2 or 4 leading spaces"
                )
            }
        } header: {
            Text("SSH Config Formatting")
        } footer: {
            Text("Choose the indentation used for properties inside Host blocks.")
        }
    }
}

private struct SSHConfigBackupsSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            LabeledContent("Backups kept") {
                AppFormMenuPicker(
                    selection: $model.configBackupLimit,
                    items: (SSHConfigBackupLimit.minimum...SSHConfigBackupLimit.maximum).map {
                        AppFormMenuItem(title: backupLimitTitle(for: $0), value: $0)
                    },
                    help: "Choose how many config backups to keep"
                )
            }
        } header: {
            Text("SSH Config Backups")
        } footer: {
            Text("Keep incremental copies next to the config file before each overwrite.")
        }
    }

    private func backupLimitTitle(for limit: Int) -> String {
        limit == 0 ? "Off" : "\(limit)"
    }
}

private struct ExternalToolsSection: View {
    @Bindable var model: AppModel

    var body: some View {
        Section {
            LabeledContent("SSH Keygen Binary") {
                ExternalToolStatusBadge(status: model.sshKeygenStatus)
            }

            ExternalToolRow(
                tool: .sshKeygen,
                path: model.sshKeygenPath,
                onChoose: chooseSSHKeygen,
                onReset: {
                    Task {
                        await model.resetSSHKeygenPath()
                    }
                }
            )

            if let warningMessage = model.sshKeygenStatus.warningMessage {
                ExternalToolWarning(message: warningMessage)
            }
        } header: {
            Text("External Tools")
        } footer: {
            Text("Choose the binaries used for SSH operations when they are not available at the default system path.")
        }
    }

    private func chooseSSHKeygen() {
        let panel = NSOpenPanel()
        panel.title = "Choose ssh-keygen Binary"
        panel.message = "Select the ssh-keygen executable used to generate keys and change passphrases."
        panel.prompt = "Use Binary"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: model.sshKeygenPath).deletingLastPathComponent()

        guard panel.runModal() == .OK, let selectedURL = panel.urls.first else {
            return
        }

        Task {
            await model.setSSHKeygenPath(selectedURL.path)
        }
    }
}

private struct ExternalToolRow: View {
    let tool: ExternalTool
    let path: String
    let onChoose: () -> Void
    let onReset: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SSHDirectoryPathLabel(path: ExternalToolPath.displayPath(for: path))
            AppButton("Choose...", systemImage: "folder", action: onChoose)
                .help("Choose the ssh-keygen binary")
            AppButton("Reset", systemImage: "arrow.counterclockwise", action: onReset)
                .disabled(path == tool.defaultPath)
                .help("Reset to the default system path")
        }
    }
}

private struct ExternalToolStatusBadge: View {
    let status: ExternalToolStatus

    var body: some View {
        Label(status.title, systemImage: systemImage)
            .font(.callout.weight(.semibold))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(backgroundColor, in: Capsule())
            .accessibilityLabel("ssh-keygen status: \(status.title)")
    }

    private var systemImage: String {
        status.isAvailable ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    private var foregroundColor: Color {
        status.isAvailable ? .green : .orange
    }

    private var backgroundColor: Color {
        foregroundColor.opacity(0.14)
    }
}

private struct ExternalToolWarning: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(.orange)
                .frame(width: 18)

            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.22), lineWidth: 1)
        }
    }
}
