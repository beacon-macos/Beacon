import Darwin
import Foundation

/// The shell that runs commands, and the environment it starts with.
nonisolated struct TerminalShell {
    let url: URL
    let environment: [String: String]

    /// The login shell of the person, or zsh when commands for it are not written like in zsh and bash.
    static var login: TerminalShell {
        let path = getpwuid(getuid()).flatMap { $0.pointee.pw_shell }.map { String(cString: $0) }
        return TerminalShell(
            url: supportedURL(forShellPath: path),
            environment: environment(basedOn: ProcessInfo.processInfo.environment)
        )
    }

    static func supportedURL(forShellPath path: String?) -> URL {
        guard let path, ["zsh", "bash"].contains(URL(filePath: path).lastPathComponent),
              FileManager.default.isExecutableFile(atPath: path) else { return URL(filePath: "/bin/zsh") }
        return URL(filePath: path)
    }

    /// Applications start without a locale, and many programs then replace every letter that is not a Latin one.
    static func environment(basedOn environment: [String: String]) -> [String: String] {
        var environment = environment
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        if ["LC_ALL", "LC_CTYPE", "LANG"].allSatisfy({ environment[$0] == nil }) {
            environment["LC_CTYPE"] = "UTF-8"
        }
        return environment
    }
}
