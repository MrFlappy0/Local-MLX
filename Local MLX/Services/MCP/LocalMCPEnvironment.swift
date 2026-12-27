import Foundation

/// Which environment variables a stdio server may be given.
nonisolated enum LocalMCPEnvironmentPolicy {
    /// Variables that change which program or code runs, where packages come from, or who is trusted.
    private static let reservedNames: Set<String> = [
        "PATH", "HOME", "SHELL", "USER", "LOGNAME", "TMPDIR", "ENV", "BASH_ENV", "IFS", "ZDOTDIR",
        "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "NETRC",
        "SSL_CERT_FILE", "SSL_CERT_DIR", "SSLKEYLOGFILE", "REQUESTS_CA_BUNDLE", "CURL_CA_BUNDLE",
        "OPENSSL_CONF", "OPENSSL_MODULES", "VIRTUAL_ENV", "__PYVENV_LAUNCHER__",
        "PERL5LIB", "PERL5OPT", "RUBYLIB", "RUBYOPT", "JAVA_TOOL_OPTIONS",
    ]
    private static let reservedPrefixes = [
        "DYLD_", "LD_", "NODE_", "NPM_", "COREPACK_", "PYTHON", "UV_", "GIT_", "XDG_",
    ]

    static func isWellFormed(_ name: String) -> Bool {
        guard let first = name.first, name.count <= 128, !(first.isASCII && first.isNumber) else { return false }
        return name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
    }

    static func isReserved(_ name: String) -> Bool {
        let upper = name.uppercased()
        return reservedNames.contains(upper) || reservedPrefixes.contains { upper.hasPrefix($0) }
    }

    static func accepts(_ name: String) -> Bool {
        isWellFormed(name) && !isReserved(name)
    }

    static func validate(_ names: [String]) throws {
        // A badly formed name is not repeated in the message: it may be a pasted secret.
        guard names.allSatisfy(isWellFormed), Set(names).count == names.count else {
            throw LocalMCPError.invalidEnvironmentNames
        }
        if let reserved = names.first(where: isReserved) {
            throw LocalMCPError.reservedEnvironmentName(reserved)
        }
    }
}

/// Where the values of a server's variables are kept, apart from its configuration.
nonisolated protocol LocalMCPSecretStoring: Sendable {
    func secret(serverID: UUID, name: String) -> String?
    /// An empty value removes the entry.
    func setSecret(_ value: String, serverID: UUID, name: String)
}

nonisolated struct LocalMCPKeychainSecretStore: LocalMCPSecretStoring {
    private static let service = "com.theonoel.LocalMLX.mcpEnvironment"

    func secret(serverID: UUID, name: String) -> String? {
        KeychainStore.load(service: Self.service, account: account(serverID, name))
    }

    func setSecret(_ value: String, serverID: UUID, name: String) {
        KeychainStore.save(value, service: Self.service, account: account(serverID, name))
    }

    private func account(_ serverID: UUID, _ name: String) -> String {
        "\(serverID.uuidString)/\(name)"
    }
}

/// Removes a server's secret values from what it prints, before that is shown or kept.
nonisolated struct LocalMCPSecretRedactor: Sendable {
    private static let marker = "<REDACTED>"
    /// Shorter values are ordinary words: hiding them everywhere would garble the text.
    private static let minimumErrorLength = 4
    private static let minimumAnswerLength = 8

    /// Longest first, so that a value containing another one is removed whole.
    private let values: [String]

    init(_ values: some Sequence<String>) {
        self.values = values.sorted { $0.count > $1.count }
    }

    /// Error text, including the end of a value whose start was cut off with the older output.
    func errorText(_ text: String) -> String {
        var result = replacing(in: text, minimumLength: Self.minimumErrorLength)
        for value in values {
            var tail = value.dropFirst()
            while tail.count >= Self.minimumErrorLength {
                if result.hasPrefix(tail) {
                    result = Self.marker + result.dropFirst(tail.count)
                    break
                }
                tail = tail.dropFirst()
            }
        }
        return result
    }

    /// One JSON-RPC answer. Only its strings are rewritten, so that it stays valid JSON.
    func answer(_ line: Data, object: [String: Any]) -> Data {
        let minimumLength = object["error"] == nil ? Self.minimumAnswerLength : Self.minimumErrorLength
        guard values.contains(where: { $0.count >= minimumLength }) else { return line }
        let cleaned = cleaning(object, minimumLength: minimumLength)
        return (try? JSONSerialization.data(withJSONObject: cleaned)) ?? Data()
    }

    private func cleaning(_ value: Any, minimumLength: Int) -> Any {
        switch value {
        case let text as String:
            replacing(in: text, minimumLength: minimumLength)
        case let list as [Any]:
            list.map { cleaning($0, minimumLength: minimumLength) }
        case let dictionary as [String: Any]:
            dictionary.mapValues { cleaning($0, minimumLength: minimumLength) }
        default:
            value
        }
    }

    private func replacing(in text: String, minimumLength: Int) -> String {
        values
            .filter { $0.count >= minimumLength }
            .reduce(text) { $0.replacingOccurrences(of: $1, with: Self.marker) }
    }
}
