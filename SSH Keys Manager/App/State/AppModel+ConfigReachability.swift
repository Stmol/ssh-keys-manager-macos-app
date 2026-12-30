import Foundation

@MainActor
extension AppModel {
    func invalidateConfigHostReachability() {
        configHostReachabilityTask?.cancel()
        configHostReachabilityTask = nil
        configHostCheckGeneration += 1
        isCheckingConfigHosts = false
        configHostStatuses = [:]
    }

    func showConfigReachabilityErrorSummary(count: Int) {
        guard count > 0 else {
            return
        }

        let message = L10n.text("Could not fully check \(count) hosts")
        showNotification(message, kind: .warning)
    }
}
