import Foundation

struct ExternalToolValidator: Sendable {
    nonisolated(unsafe) private let fileManager: FileManager

    nonisolated init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    /// Full tool status including the functional subprocess probe (two
    /// ssh-keygen invocations with 5s timeouts each). Async so callers
    /// never hold the main thread — app init uses `quickStatus` and
    /// refines through this asynchronously.
    nonisolated func status(for tool: ExternalTool, path: String) async -> ExternalToolStatus {
        let quick = quickStatus(for: tool, path: path)
        guard quick.isAvailable else {
            return quick
        }

        return await validatedStatus(at: quick.path)
    }

    // Only the first synopsis describes generation. Later modes reuse -t.
    nonisolated private func generationTypes(in help: String) -> [SSHKeyGenerationType]? {
        guard let start = help.range(of: "usage: ssh-keygen") else { return nil }
        let synopsis = help[start.upperBound...].components(separatedBy: "ssh-keygen").first ?? ""
        guard let match = synopsis.firstMatch(of: #/\[-t\s+([^\]]+)\]/#) else { return nil }
        let tokens = match.1.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard tokens.allSatisfy({ $0.wholeMatch(of: #/[a-zA-Z0-9][a-zA-Z0-9._@+-]*/#) != nil }) else {
            return nil
        }
        return SSHKeyGenerationType.allCases.filter { tokens.contains($0.sshKeygenType) }
    }

    /// Cheap status without the subprocess probe: path normalization,
    /// existence, and executability only. An existing executable
    /// optimistically reports `.available` until the probed `status`
    /// corrects it (an existing executable that is not real ssh-keygen
    /// reads as Found until the async probe downgrades it).
    nonisolated func quickStatus(for tool: ExternalTool, path: String) -> ExternalToolStatus {
        let normalizedPath = ExternalToolPath.normalizeExecutablePath(path, defaultPath: tool.defaultPath)
        var isDirectory: ObjCBool = false

        guard fileManager.fileExists(atPath: normalizedPath, isDirectory: &isDirectory) else {
            return .missing(normalizedPath)
        }

        guard !isDirectory.boolValue, fileManager.isExecutableFile(atPath: normalizedPath) else {
            return .notExecutable(normalizedPath)
        }

        return .available(normalizedPath)
    }

    nonisolated private func validatedStatus(at path: String) async -> ExternalToolStatus {
        let executableURL = URL(filePath: path)

        do {
            let helpResult = try await ProcessRunner.run(
                executableURL: executableURL,
                arguments: ["-?"],
                timeout: 5
            )

            guard isValidSSHKeygenHelpOutput(helpResult.combinedOutput) else {
                return .invalidBinary(path)
            }

            var types = generationTypes(in: helpResult.combinedOutput)
            if types?.contains(.mldsa44) == true {
                // Both OpenSSH 10.5 and 10.6 advertise the same -t option.
                // Reuse the functional probe to check the stable wire format.
                guard let stable = try await supportsStableMLDSA(at: executableURL) else {
                    return .invalidBinary(path)
                }
                if !stable { types?.removeAll { $0 == .mldsa44 } }
            } else {
                let result = try await ProcessRunner.run(
                    executableURL: executableURL, arguments: ["-l", "-f", "/dev/null"], timeout: 5
                )
                guard isValidSSHKeygenPublicKeyFailure(result) else { return .invalidBinary(path) }
            }
            return .available(path, keyTypes: types)
        } catch {
            return .invalidBinary(path)
        }
    }

    nonisolated private func supportsStableMLDSA(at url: URL) async throws -> Bool? {
        // Zero-filled public records for fingerprinting only. The Ed25519
        // control distinguishes unsupported ML-DSA from a failed probe.
        func record(_ type: SSHKeyGenerationType, bytes: Int) -> Data {
            let name = Data(type.publicKeyAlgorithm.utf8)
            return Data([0, 0, 0, UInt8(name.count)]) + name
                + Data([0, 0, UInt8(bytes >> 8), UInt8(bytes & 255)]) + Data(count: bytes)
        }
        let control = record(.ed25519, bytes: 32)
        let hybrid = record(.mldsa44, bytes: 1344)
        let input = "ssh-ed25519 \(control.base64EncodedString())\nssh-mldsa44-ed25519 \(hybrid.base64EncodedString())\n"
        // The fixed input is under 2 KiB and fits in an empty macOS pipe.
        let pipe = Pipe()
        try pipe.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        try pipe.fileHandleForWriting.close()
        let result = try await ProcessRunner.run(
            executableURL: url, arguments: ["-l", "-E", "sha256", "-f", "-"],
            standardInput: pipe.fileHandleForReading, timeout: 5
        )
        let fingerprints = result.standardOutput.split(whereSeparator: \.isWhitespace).map(String.init)
        // Some builds fail the entire command after printing the valid control.
        guard fingerprints.contains(SSHKeyStore.fingerprint(forPublicKeyData: control)) else { return nil }
        return result.terminationStatus == 0
            && fingerprints.contains(SSHKeyStore.fingerprint(forPublicKeyData: hybrid))
    }

    nonisolated private func isValidSSHKeygenHelpOutput(_ output: String) -> Bool {
        let lowercasedOutput = output.lowercased()
        let requiredSignatures = [
            "usage: ssh-keygen",
            "[-f"
        ]
        let optionFlags = ["-f", "-N", "-p", "-y", "-l", "-B", "-F", "-R", "-Y"]
        let matchedOptionFlagCount = optionFlags.filter { output.contains($0) }.count

        return requiredSignatures.allSatisfy { lowercasedOutput.contains($0) }
            && matchedOptionFlagCount >= 3
    }

    nonisolated private func isValidSSHKeygenPublicKeyFailure(_ result: ProcessRunner.Result) -> Bool {
        let output = result.combinedOutput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        return result.terminationStatus != 0
            && output.contains("/dev/null")
            && output.contains("not a public key file")
    }
}

private extension ProcessRunner.Result {
    nonisolated var combinedOutput: String {
        [standardOutput, standardError]
                .joined(separator: "\n")
    }
}
