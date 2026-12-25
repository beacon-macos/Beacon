import Foundation

/// `scripts/validate.mjs` in the extension repository applies the same rules to every pull request.
nonisolated struct ExtensionPermissions: Codable, Hashable, Sendable {
    var read: [String] = []
    var applications: [String] = []
    var hosts: [String] = []
    /// Whether the script may send data to the addresses in the extension's settings.
    var send = false

    init(read: [String] = [], applications: [String] = [], hosts: [String] = [], send: Bool = false) {
        self.read = read
        self.applications = applications
        self.hosts = hosts
        self.send = send
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        read = try container.decodeIfPresent([String].self, forKey: .read) ?? []
        applications = try container.decodeIfPresent([String].self, forKey: .applications) ?? []
        hosts = try container.decodeIfPresent([String].self, forKey: .hosts) ?? []
        send = try container.decodeIfPresent(Bool.self, forKey: .send) ?? false
    }

    func added(to other: ExtensionPermissions) -> Set<String> {
        Set(read).subtracting(other.read)
            .union(Set(applications).subtracting(other.applications))
            .union(Set(hosts).subtracting(other.hosts))
            .union(send && !other.send ? [Self.sendName] : [])
    }

    static let sendName = "Data"

    func validate() throws {
        guard read.count <= 10, applications.count <= 10, hosts.count <= 10 else {
            throw ExtensionError.invalidManifest("The extension asks for too many permissions.")
        }
        for path in read where !Self.isReadablePath(path) {
            throw ExtensionError.invalidManifest("Extensions may not ask to read “\(path)”.")
        }
        for application in applications where !Self.isAllowedApplication(application) {
            throw ExtensionError.invalidManifest("Extensions may not ask to open items in “\(application)”.")
        }
        for host in hosts where !Self.isValidHost(host) {
            throw ExtensionError.invalidManifest("“\(host)” is not a valid host.")
        }
    }

    // MARK: - Rules

    private static let readableRoot = "~/Library/Application Support/"

    /// Only data inside an application's own support folder can be asked for, never the whole folder.
    static func isReadablePath(_ path: String) -> Bool {
        guard path.hasPrefix(readableRoot),
              path.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { return false }
        let components = path.dropFirst(readableRoot.count).split(separator: "/", omittingEmptySubsequences: false)
        return components.count >= 2
            && components.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
            && !containsPrivateData(path)
    }

    static func containsPrivateData(_ path: String) -> Bool {
        let components = path.lowercased().split(separator: "/").map(String.init)
        if components.contains(where: privateNames.contains) { return true }
        guard let supportIndex = components.firstIndex(of: "application support"),
              components.indices.contains(supportIndex + 1) else { return false }
        return privateSupportFolders.contains(components[supportIndex + 1])
    }

    static func isAllowedApplication(_ bundleIdentifier: String) -> Bool {
        bundleIdentifier.contains(".")
            && bundleIdentifier.unicodeScalars.allSatisfy { scalar in
                scalar.isASCII && (scalar.properties.isAlphabetic || ("0"..."9").contains(scalar) || "-._".unicodeScalars.contains(scalar))
            }
            && !applicationsThatRunFiles.contains(bundleIdentifier.lowercased())
    }

    private static func isValidHost(_ host: String) -> Bool {
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        // The last label of an IP address is a number; names that resolve only on the local network have one label.
        return labels.count >= 2
            && labels.last?.contains(where: { ("a"..."z").contains($0) }) == true
            && labels.allSatisfy { ExtensionManifest.isValidIdentifier(String($0)) && !$0.hasSuffix("-") }
    }

    private static let privateNames: Set<String> = [
        "cookies", "cookies-journal", "cookies.sqlite", "indexeddb", "key4.db", "keychains", "local storage",
        "login data", "login data for account", "logins.json", "session storage", "web data"
    ]

    private static let privateSupportFolders: Set<String> = [
        // Browsers
        "arc", "bravesoftware", "chromium", "com.operasoftware.opera", "dia", "firefox", "google", "librewolf",
        "microsoft edge", "orion", "torbrowser-data", "vivaldi", "waterfox", "zen",
        // Passwords and wallets
        "1password", "atomic", "bitcoin", "bitwarden", "dashlane", "electrum", "enpass", "ethereum", "exodus",
        "keepassxc", "lastpass", "ledger live", "ledger wallet", "nordpass", "proton pass",
        // Messages, calls, and contacts
        "addressbook", "callhistorydb", "discord", "signal", "slack", "telegram desktop", "whatsapp",
        // The system and Beacon itself
        "beacon", "com.apple.tcc", "mobilesync"
    ]

    /// Applications that run, install, or mount what they open, which would turn opening a file into running code.
    private static let applicationsThatRunFiles: Set<String> = [
        "co.zeit.hyper", "com.apple.archiveutility", "com.apple.automator", "com.apple.diskimagemounter",
        "com.apple.finder", "com.apple.installer", "com.apple.scripteditor2", "com.apple.shortcuts",
        "com.apple.systempreferences", "com.apple.terminal", "com.github.wez.wezterm", "com.googlecode.iterm2",
        "com.mitchellh.ghostty", "dev.warp.warp-stable", "net.kovidgoyal.kitty", "org.alacritty"
    ]
}
