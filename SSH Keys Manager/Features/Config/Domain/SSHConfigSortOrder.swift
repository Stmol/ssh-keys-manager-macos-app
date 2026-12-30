import Foundation

enum SSHConfigSortOrder: String, SortOrderOption {
    case original
    case hostAscending
    case hostDescending
    case hostNameAscending
    case hostNameDescending

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .original:
            return L10n.text("Default")
        case .hostAscending:
            return L10n.text("Host A-Z")
        case .hostDescending:
            return L10n.text("Host Z-A")
        case .hostNameAscending:
            return L10n.text("HostName A-Z")
        case .hostNameDescending:
            return L10n.text("HostName Z-A")
        }
    }
}

extension [SSHConfigEntry] {
    func sortedBy(_ order: SSHConfigSortOrder) -> [SSHConfigEntry] {
        guard order != .original else {
            return self
        }

        return sorted { lhs, rhs in
            switch order {
            case .original:
                return false
            case .hostAscending:
                return lhs.host.localizedStandardCompare(rhs.host) == .orderedAscending
            case .hostDescending:
                return lhs.host.localizedStandardCompare(rhs.host) == .orderedDescending
            case .hostNameAscending:
                return lhs.hostName.localizedStandardCompare(rhs.hostName) == .orderedAscending
            case .hostNameDescending:
                return lhs.hostName.localizedStandardCompare(rhs.hostName) == .orderedDescending
            }
        }
    }
}
