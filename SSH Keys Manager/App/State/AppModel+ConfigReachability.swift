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

        showNotification("Could not fully check \(count) hosts", kind: .warning)
    }
}
