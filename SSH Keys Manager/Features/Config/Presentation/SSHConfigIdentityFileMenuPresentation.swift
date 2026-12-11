import SwiftUI

enum SSHConfigIdentityFileMenuPresentation {
    static func menuTitle(
        for option: SSHConfigIdentityFileOption,
        allOptions: [SSHConfigIdentityFileOption]
    ) -> String {
        let duplicateNames = Set(
            Dictionary(grouping: allOptions, by: { SSHConfigHostPropertyDefinition.normalizedPropertyName($0.keyName) })
                .filter { $0.value.count > 1 }
                .map(\.key)
        )

        if duplicateNames.contains(SSHConfigHostPropertyDefinition.normalizedPropertyName(option.keyName)) {
            return "\(option.keyName) • \(option.value)"
        }

        return option.keyName
    }
}
