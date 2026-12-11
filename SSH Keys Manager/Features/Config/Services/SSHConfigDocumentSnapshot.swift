import Foundation

/// Host-block mutations on a parsed config snapshot: append, replace, and
/// remove entries, plus the fingerprint/line-number matching that locates
/// the affected block. Lives beside the document types it serves.
extension SSHConfigDocumentSnapshot {
    nonisolated func applying(
        _ mutation: SSHConfigMutation,
        configPath: String,
        lineEnding: String,
        propertyIndentation: SSHConfigHostPropertyIndentation
    ) throws -> SSHConfigDocumentSnapshot {
        switch mutation {
        case .add(let request):
            let renderedEntry = try SSHConfigWriter.renderedEntry(
                for: request,
                lineEnding: lineEnding,
                propertyIndentation: propertyIndentation
            )
            return try appendingHost(with: renderedEntry, configPath: configPath, lineEnding: lineEnding)
        case .update(let entry, let request):
            let renderedEntry = try SSHConfigWriter.renderedEntry(
                for: request,
                lineEnding: lineEnding,
                propertyIndentation: propertyIndentation
            )
            return try replacingHost(matching: entry, with: renderedEntry, configPath: configPath)
        case .delete(let entry):
            return try removingHost(matching: entry)
        }
    }

    nonisolated func appendingHost(
        with renderedEntry: String,
        configPath: String,
        lineEnding: String
    ) throws -> SSHConfigDocumentSnapshot {
        let appendedBlock = try hostBlock(from: renderedEntry, configPath: configPath)
        var updatedSegments = segments
        let separator = SSHConfigWriter.appendSeparator(for: renderedContents(), lineEnding: lineEnding)

        if !separator.isEmpty {
            updatedSegments.append(.text(separator))
        }

        updatedSegments.append(.host(appendedBlock))
        return SSHConfigDocumentSnapshot(segments: updatedSegments)
    }

    nonisolated func replacingHost(
        matching entry: SSHConfigEntry,
        with renderedEntry: String,
        configPath: String
    ) throws -> SSHConfigDocumentSnapshot {
        let replacementBlock = try hostBlock(from: renderedEntry, configPath: configPath)
        let replacementIndex = try matchingHostIndex(for: entry)
        var updatedSegments = segments
        updatedSegments[replacementIndex] = .host(replacementBlock)
        return SSHConfigDocumentSnapshot(segments: updatedSegments)
    }

    nonisolated func removingHost(matching entry: SSHConfigEntry) throws -> SSHConfigDocumentSnapshot {
        let removalIndex = try matchingHostIndex(for: entry)
        var updatedSegments = segments
        updatedSegments.remove(at: removalIndex)
        updatedSegments = mergeAdjacentTextSegments(updatedSegments)
        updatedSegments = normalizeWhitespaceOnlyTextSegments(updatedSegments)
        return SSHConfigDocumentSnapshot(segments: updatedSegments)
    }

    nonisolated private func mergeAdjacentTextSegments(_ segments: [SSHConfigDocumentSegment]) -> [SSHConfigDocumentSegment] {
        var mergedSegments: [SSHConfigDocumentSegment] = []

        for segment in segments {
            switch (mergedSegments.last, segment) {
            case (.some(.text(let previousText)), .text(let nextText)):
                mergedSegments.removeLast()
                mergedSegments.append(.text(previousText + nextText))
            default:
                mergedSegments.append(segment)
            }
        }

        return mergedSegments
    }

    nonisolated private func normalizeWhitespaceOnlyTextSegments(_ segments: [SSHConfigDocumentSegment]) -> [SSHConfigDocumentSegment] {
        segments.enumerated().map { index, segment in
            guard case .text(let text) = segment else {
                return segment
            }

            let lines = SSHConfigLineRecord.split(text)
            let previousIsHost = if index > 0 {
                if case .host = segments[index - 1] {
                    true
                } else {
                    false
                }
            } else {
                false
            }
            let nextIsHost = if index < segments.index(before: segments.endIndex) {
                if case .host = segments[index + 1] {
                    true
                } else {
                    false
                }
            } else {
                false
            }

            if lines.contains(where: { !$0.isBlank }) {
                guard nextIsHost else {
                    return segment
                }

                let trailingBlankCount = lines.reversed().prefix(while: { $0.isBlank }).count
                guard trailingBlankCount > 1 else {
                    return segment
                }

                let keptBlankLine = lines[lines.count - trailingBlankCount]
                let normalizedText = lines.dropLast(trailingBlankCount).map(\.rawText).joined() + keptBlankLine.rawText
                return .text(normalizedText)
            }

            if previousIsHost && nextIsHost {
                if let separatorLine = lines.first(where: \.isBlank) {
                    return .text(separatorLine.rawText)
                }

                return .text("")
            }

            if previousIsHost || nextIsHost {
                return .text("")
            }

            return segment
        }
    }

    nonisolated private func matchingHostIndex(for entry: SSHConfigEntry) throws -> Int {
        let fingerprintMatchedIndexes = segments.indices.filter { index in
            guard case .host(let block) = segments[index] else {
                return false
            }

            return block.entry.host == entry.host
                && block.entry.sourceFingerprint == entry.sourceFingerprint
        }

        switch fingerprintMatchedIndexes.count {
        case 1:
            return fingerprintMatchedIndexes[0]
        case 0:
            throw SSHConfigWriterError.hostBlockNotFound
        default:
            let lineMatchedIndexes = fingerprintMatchedIndexes.filter { index in
                guard case .host(let block) = segments[index] else {
                    return false
                }

                return block.entry.lineNumber == entry.lineNumber
            }

            guard lineMatchedIndexes.count == 1 else {
                throw SSHConfigWriterError.hostBlockNotFound
            }

            return lineMatchedIndexes[0]
        }
    }

    nonisolated private func hostBlock(
        from renderedEntry: String,
        configPath: String
    ) throws -> SSHConfigHostBlockSnapshot {
        let replacementSnapshot = SSHConfigParser.parseDocument(renderedEntry, configPath: configPath)
        guard replacementSnapshot.segments.count == 1,
              case .host(let replacementBlock) = replacementSnapshot.segments[0] else {
            throw SSHConfigWriterError.hostBlockNotFound
        }

        return replacementBlock
    }
}


struct SSHConfigDocumentSnapshot: Equatable {
    var segments: [SSHConfigDocumentSegment]

    nonisolated var entries: [SSHConfigEntry] {
        segments.compactMap {
            guard case .host(let block) = $0 else {
                return nil
            }

            return block.entry
        }
    }

    nonisolated func renderedContents(
        normalizingHostIndentation: Bool = false,
        propertyIndent: String = SSHConfigWriter.propertyIndent
    ) -> String {
        segments.map {
            $0.renderedRawText(
                normalizingHostIndentation: normalizingHostIndentation,
                propertyIndent: propertyIndent
            )
        }.joined()
    }
}
