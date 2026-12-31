import Observation
import SwiftUI

@Observable
@MainActor
final class AsyncActionController {
    private var failure: (any Error)?
    var errorMessage: String? { failure?.localizedDescription }
    var isPerforming = false

    @ObservationIgnored private var task: Task<Void, Never>?

    func run(
        operation: @escaping @MainActor () async throws -> Void,
        onSuccess: @escaping @MainActor () -> Void = {},
        onFailure: @escaping @MainActor (Error) -> Void = { _ in }
    ) {
        isPerforming = true
        failure = nil
        task?.cancel()
        task = Task { @MainActor in
            do {
                try await operation()
                guard !Task.isCancelled else {
                    return
                }

                onSuccess()
            } catch is CancellationError {
                return
            } catch {
                failure = error
                isPerforming = false
                onFailure(error)
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }

    func clearError() {
        failure = nil
    }
}
