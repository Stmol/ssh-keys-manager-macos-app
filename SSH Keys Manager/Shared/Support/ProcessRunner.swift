import Darwin
import Foundation

/// Runs external processes without blocking a cooperative thread:
/// termination is observed through `Process.terminationHandler` and a
/// checked continuation, and the timeout drives the same
/// terminate → interrupt → SIGKILL escalation ladder the previous
/// DispatchSemaphore implementation used — but structured, so no thread
/// waits synchronously (the pattern of `SSHHostReachabilityChecker`).
nonisolated enum ProcessRunner {
    struct Result {
        let terminationStatus: Int32
        let standardOutput: String
        let standardError: String
    }

    nonisolated static func run(
        executableURL: URL,
        arguments: [String],
        standardInput: FileHandle? = nil,
        timeout: TimeInterval = 60
    ) async throws -> Result {
        let process = Process()
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        let outputBuffer = LockedPipeBuffer()
        let errorBuffer = LockedPipeBuffer()

        process.executableURL = executableURL
        process.arguments = arguments
        if let standardInput { process.standardInput = standardInput }
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        outputPipe.fileHandleForReading.readabilityHandler = { handle in
            outputBuffer.append(handle.availableData)
        }
        errorPipe.fileHandleForReading.readabilityHandler = { handle in
            errorBuffer.append(handle.availableData)
        }

        defer {
            outputPipe.fileHandleForReading.readabilityHandler = nil
            errorPipe.fileHandleForReading.readabilityHandler = nil
            try? outputPipe.fileHandleForReading.close()
            try? errorPipe.fileHandleForReading.close()
            process.terminationHandler = nil
        }

        try process.run()

        let didTimeOut = await terminationOutcome(of: process, timeout: timeout)
        guard !didTimeOut else {
            throw ProcessRunnerError.timedOut(executableURL.path, timeout)
        }

        outputPipe.fileHandleForReading.readabilityHandler = nil
        errorPipe.fileHandleForReading.readabilityHandler = nil
        if let remaining = try outputPipe.fileHandleForReading.readToEnd() {
            outputBuffer.append(remaining)
        }
        if let remaining = try errorPipe.fileHandleForReading.readToEnd() {
            errorBuffer.append(remaining)
        }

        return Result(
            terminationStatus: process.terminationStatus,
            standardOutput: outputBuffer.stringValue,
            standardError: errorBuffer.stringValue
        )
    }

    /// Runs the process with its stdio attached to a pseudo-terminal and
    /// writes the given responses (e.g. passphrases) up the master side
    /// right after launch. Used for ssh-keygen prompts.
    nonisolated static func runWithPseudoTerminal(
        executableURL: URL,
        arguments: [String],
        responses: [String],
        separateStandardOutput: Bool = false,
        timeout: TimeInterval = 60
    ) async throws -> Result {
        var masterFileDescriptor: Int32 = -1
        var slaveFileDescriptor: Int32 = -1
        guard openpty(&masterFileDescriptor, &slaveFileDescriptor, nil, nil, nil) == 0 else {
            throw ProcessRunnerError.pseudoTerminalUnavailable(errno)
        }

        let outputBuffer = LockedPipeBuffer()
        let process = Process()

        let masterHandle = FileHandle(fileDescriptor: masterFileDescriptor, closeOnDealloc: true)
        let inputHandle = FileHandle(fileDescriptor: slaveFileDescriptor, closeOnDealloc: true)
        let outputHandle = FileHandle(fileDescriptor: dup(slaveFileDescriptor), closeOnDealloc: true)
        let errorHandle = FileHandle(fileDescriptor: dup(slaveFileDescriptor), closeOnDealloc: true)

        process.executableURL = executableURL
        process.arguments = arguments
        process.standardInput = inputHandle
        // Keep machine-readable output separate from prompts and terminal echo.
        let stdout = separateStandardOutput ? Pipe() : nil
        let stdoutBuffer = LockedPipeBuffer()
        if let stdout {
            process.standardOutput = stdout
            stdout.fileHandleForReading.readabilityHandler = { handle in
                stdoutBuffer.append(handle.availableData)
            }
        } else {
            process.standardOutput = outputHandle
        }
        process.standardError = errorHandle

        masterHandle.readabilityHandler = { handle in
            outputBuffer.append(handle.availableData)
        }

        defer {
            stdout?.fileHandleForReading.readabilityHandler = nil
            masterHandle.readabilityHandler = nil
            try? masterHandle.close()
            process.terminationHandler = nil
        }

        try process.run()
        try? inputHandle.close()
        try? outputHandle.close()
        try? errorHandle.close()
        try writePseudoTerminalResponses(responses, to: masterHandle)

        let didTimeOut = await terminationOutcome(of: process, timeout: timeout)
        guard !didTimeOut else {
            throw ProcessRunnerError.timedOut(executableURL.path, timeout)
        }

        masterHandle.readabilityHandler = nil
        if let remaining = try masterHandle.readToEnd() {
            outputBuffer.append(remaining)
        }

        if let stdout {
            stdout.fileHandleForReading.readabilityHandler = nil
            if let remaining = try stdout.fileHandleForReading.readToEnd() {
                stdoutBuffer.append(remaining)
            }
        }
        return Result(
            terminationStatus: process.terminationStatus,
            standardOutput: separateStandardOutput ? stdoutBuffer.stringValue : outputBuffer.stringValue,
            standardError: ""
        )
    }

    /// Suspends until the process terminates — or, on timeout, until the
    /// escalation ladder has killed it. Returns true when the timeout path
    /// ran. Exactly one of the termination handler and the ladder resumes
    /// the continuation (see `ProcessTerminationState`); a late
    /// termination during the ladder is picked up by its `isRunning`
    /// checks, so the caller always unwinds with the process dead.
    nonisolated private static func terminationOutcome(
        of process: Process,
        timeout: TimeInterval
    ) async -> Bool {
        let state = ProcessTerminationState()

        return await withCheckedContinuation { continuation in
            process.terminationHandler = { _ in
                state.finishFromTermination(continuation)
            }

            Task {
                try? await Task.sleep(for: .seconds(timeout))
                guard process.isRunning, state.claimTimeout() else {
                    return
                }

                process.terminate()
                try? await Task.sleep(for: .seconds(2))
                guard process.isRunning else {
                    state.finishFromTimeout(continuation)
                    return
                }

                process.interrupt()
                try? await Task.sleep(for: .seconds(2))
                guard process.isRunning else {
                    state.finishFromTimeout(continuation)
                    return
                }

                kill(process.processIdentifier, SIGKILL)
                try? await Task.sleep(for: .seconds(2))
                state.finishFromTimeout(continuation)
            }
        }
    }

    nonisolated private static func writePseudoTerminalResponses(
        _ responses: [String],
        to masterHandle: FileHandle
    ) throws {
        let responsePayload = responses.map { "\($0)\n" }.joined()
        guard !responsePayload.isEmpty else {
            return
        }

        try masterHandle.write(contentsOf: Data(responsePayload.utf8))
    }
}

/// One-shot resume bookkeeping shared between the termination handler and
/// the timeout escalation task: exactly one of them resumes the
/// continuation. A timeout claim permanently diverts later termination
/// events to the ladder's own `isRunning` checks, so a process that dies
/// mid-escalation still resolves through the timeout path.
nonisolated final class ProcessTerminationState: @unchecked Sendable {
    private let lock = NSLock()
    private var didResume = false
    private var timeoutClaimed = false

    init() {}

    func finishFromTermination(_ continuation: CheckedContinuation<Bool, Never>) {
        lock.lock()
        defer { lock.unlock() }

        guard !didResume, !timeoutClaimed else {
            return
        }

        didResume = true
        continuation.resume(returning: false)
    }

    func claimTimeout() -> Bool {
        lock.lock()
        defer { lock.unlock() }

        guard !didResume, !timeoutClaimed else {
            return false
        }

        timeoutClaimed = true
        return true
    }

    func finishFromTimeout(_ continuation: CheckedContinuation<Bool, Never>) {
        lock.lock()
        defer { lock.unlock() }

        guard !didResume else {
            return
        }

        didResume = true
        continuation.resume(returning: true)
    }
}

/// Accumulates pipe output from `readabilityHandler` callbacks, which run
/// on arbitrary dispatch threads.
nonisolated final class LockedPipeBuffer: @unchecked Sendable {
    private let lock = NSLock()
    nonisolated(unsafe) private var data = Data()

    init() {}

    func append(_ chunk: Data) {
        guard !chunk.isEmpty else {
            return
        }

        lock.lock()
        data.append(chunk)
        lock.unlock()
    }

    var stringValue: String {
        lock.lock()
        let snapshot = data
        lock.unlock()

        return (String(data: snapshot, encoding: .utf8) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

nonisolated enum ProcessRunnerError: LocalizedError {
    case timedOut(String, TimeInterval)
    case pseudoTerminalUnavailable(Int32)

    var errorDescription: String? {
        message(using: .shared)
    }

    func message(using localization: L10n) -> String {
        switch self {
        case .timedOut(let path, let timeout):
            return localization.resolve("\(path) did not finish within \(Int(timeout)) seconds.")
        case .pseudoTerminalUnavailable(let code):
            let message = String(cString: strerror(code))
            return localization.resolve("Unable to allocate a pseudo-terminal: \(message)")
        }
    }
}
