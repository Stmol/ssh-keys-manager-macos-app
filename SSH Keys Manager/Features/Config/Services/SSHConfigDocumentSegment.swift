import CryptoKit
import Foundation

enum SSHConfigDocumentSegment: Equatable {
    case text(String)
    case host(SSHConfigHostBlockSnapshot)

    nonisolated var rawText: String {
        switch self {
        case .text(let text):
            return text
        case .host(let block):
            return block.rawText
        }
    }

    nonisolated func renderedRawText(normalizingHostIndentation: Bool, propertyIndent: String) -> String {
        switch self {
        case .text(let text):
            return text
        case .host(let block):
            guard normalizingHostIndentation else {
                return block.rawText
            }

            return block.normalizedRawText(propertyIndent: propertyIndent)
        }
    }
}
