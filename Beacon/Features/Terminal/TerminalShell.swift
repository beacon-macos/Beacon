import Darwin
import Foundation

/// The shell that the terminal page runs, and the environment it starts with.
nonisolated struct TerminalShell {
    let url: URL
    let environment: [String: String]

    /// The shell that is set for the person's account.
    static var login: TerminalShell {
        let path = getpwuid(getuid()).flatMap { $0.pointee.pw_shell }.map { String(cString: $0) }
        let url = usableURL(forShellPath: path)
        return TerminalShell(url: url, environment: environment(basedOn: ProcessInfo.processInfo.environment, shell: url))
    }

    /// zsh is a part of macOS, so it replaces a shell that was removed or only refuses to log in.
    static func usableURL(forShellPath path: String?) -> URL {
        guard let path, FileManager.default.isExecutableFile(atPath: path),
              !["false", "nologin"].contains(URL(filePath: path).lastPathComponent) else {
            return URL(filePath: "/bin/zsh")
        }
        return URL(filePath: path)
    }

    static func environment(basedOn environment: [String: String], shell: URL) -> [String: String] {
        var environment = environment
        environment["SHELL"] = shell.path
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        // Shells set themselves up for the terminal they run in, which is not the one Beacon was started from.
        environment["TERM_PROGRAM"] = "Beacon"
        environment["TERM_PROGRAM_VERSION"] = nil
        environment["TERM_SESSION_ID"] = nil
        // Applications start without a locale, and many programs then replace every letter that is not a Latin one.
        if ["LC_ALL", "LC_CTYPE", "LANG"].allSatisfy({ environment[$0] == nil }) {
            environment["LC_CTYPE"] = "UTF-8"
        }
        return environment
    }

    /// A dash before the name makes it a login shell, which reads all the settings a terminal window would.
    var arguments: [String] {
        ["-" + url.lastPathComponent]
    }
}
