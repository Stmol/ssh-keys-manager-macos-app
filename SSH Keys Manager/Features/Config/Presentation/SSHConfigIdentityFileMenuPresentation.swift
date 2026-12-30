import Foundation

enum SSHConfigIdentityFileMenuPresentation {
    static func sections(
        fileOptions: [SSHConfigIdentityFileOption],
        agentOptions: [SSHConfigIdentityFileOption]
    ) -> [AppFormMenuSection<SSHConfigIdentityFileOption>] {
        [
            AppFormMenuSection(title: nil, items: items(for: fileOptions)),
            AppFormMenuSection(title: "1Password", items: items(for: agentOptions))
        ]
        .filter { !$0.items.isEmpty }
    }

    static func items(for options: [SSHConfigIdentityFileOption]) -> [AppFormMenuItem<SSHConfigIdentityFileOption>] {
        let names = options.map { SSHConfigHostPropertyDefinition.normalizedPropertyName($0.keyName) }
        var counts: [String: Int] = [:]
        for name in names {
            counts[name, default: 0] += 1
        }

        return zip(options, names).map { option, name in
            let duplicate = counts[name, default: 0] > 1
            let detail = option.agentKey?.fingerprint ?? option.value
            let title = duplicate ? "\(option.keyName) • \(detail)" : option.keyName
            return AppFormMenuItem(title: title, value: option)
        }
    }
}
