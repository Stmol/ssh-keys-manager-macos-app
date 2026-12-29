import Foundation

enum SSHConfigIdentityFileMenuPresentation {
    static func items(for options: [SSHConfigIdentityFileOption]) -> [AppFormMenuItem<SSHConfigIdentityFileOption>] {
        let names = options.map { SSHConfigHostPropertyDefinition.normalizedPropertyName($0.keyName) }
        var counts: [String: Int] = [:]
        for name in names {
            counts[name, default: 0] += 1
        }

        return zip(options, names).map { option, name in
            let duplicate = counts[name, default: 0] > 1
            let title = duplicate ? "\(option.keyName) • \(option.value)" : option.keyName
            return AppFormMenuItem(title: title, value: option)
        }
    }
}
