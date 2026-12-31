import Foundation

struct AppModelDependencies {
    let keyStorage: any SSHKeyStorageManaging
    let configStorage: any SSHConfigStorageManaging
    let agentKeyProvider: any SSHAgentKeyProviding
    let hostReachabilityChecker: any SSHHostReachabilityChecking
    let keyActions: any SSHKeyActionHandling
    let preferences: any AppPreferencesManaging
    let workspaceValidator: any SSHWorkspaceValidating
    let externalToolValidator: ExternalToolValidator

    let privateKeyCopyConfirmer: any PrivateKeyCopyConfirming

    init(
        keyStorage: any SSHKeyStorageManaging,
        configStorage: any SSHConfigStorageManaging,
        agentKeyProvider: any SSHAgentKeyProviding = OnePasswordAgent(),
        hostReachabilityChecker: any SSHHostReachabilityChecking = SSHHostReachabilityChecker(),
        keyActions: any SSHKeyActionHandling,
        preferences: any AppPreferencesManaging = AppPreferences(),
        workspaceValidator: any SSHWorkspaceValidating = SSHWorkspaceValidator(),
        externalToolValidator: ExternalToolValidator = ExternalToolValidator(),
        privateKeyCopyConfirmer: any PrivateKeyCopyConfirming = NSAlertPrivateKeyCopyConfirmer()
    ) {
        self.keyStorage = keyStorage
        self.configStorage = configStorage
        self.agentKeyProvider = agentKeyProvider
        self.hostReachabilityChecker = hostReachabilityChecker
        self.keyActions = keyActions
        self.preferences = preferences
        self.workspaceValidator = workspaceValidator
        self.externalToolValidator = externalToolValidator
        self.privateKeyCopyConfirmer = privateKeyCopyConfirmer
    }

    init(
        keyStorage: any SSHKeyStorageManaging,
        configStorage: any SSHConfigStorageManaging,
        keyActions: any SSHKeyActionHandling,
        preferences: any AppPreferencesManaging = AppPreferences(),
        workspaceValidator: any SSHWorkspaceValidating = SSHWorkspaceValidator(),
        privateKeyCopyConfirmer: any PrivateKeyCopyConfirming = NSAlertPrivateKeyCopyConfirmer()
    ) {
        self.init(
            keyStorage: keyStorage,
            configStorage: configStorage,
            hostReachabilityChecker: SSHHostReachabilityChecker(),
            keyActions: keyActions,
            preferences: preferences,
            workspaceValidator: workspaceValidator,
            externalToolValidator: ExternalToolValidator(),
            privateKeyCopyConfirmer: privateKeyCopyConfirmer
        )
    }

    static func live() -> Self {
        let preferences = AppPreferences()
        return live(
            keyStore: SSHKeyStore(
                sshKeygenURL: URL(filePath: preferences.sshKeygenPath)
            ),
            preferences: preferences
        )
    }

    static func live(
        keyStore: SSHKeyStore,
        preferences: AppPreferences = AppPreferences()
    ) -> Self {
        Self(
            keyStorage: SSHKeyStorage(keyStore: keyStore),
            configStorage: SSHConfigStorage(),
            hostReachabilityChecker: SSHHostReachabilityChecker(),
            keyActions: SSHKeyFileActions(),
            preferences: preferences,
            workspaceValidator: SSHWorkspaceValidator(),
            externalToolValidator: ExternalToolValidator(),
            privateKeyCopyConfirmer: NSAlertPrivateKeyCopyConfirmer()
        )
    }
}
