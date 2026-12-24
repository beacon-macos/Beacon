import Foundation
import Testing
@testable import Beacon

struct TerminalCommandReaderTests {
    private var screen = TerminalScreen(size: TerminalSize(columns: 30, rows: 4))
    private var reader = TerminalCommandReader()

    /// The shell writes something.
    private mutating func show(_ output: String) {
        screen.append(Data(output.utf8))
        reader.screenDidChange(to: screen)
    }

    /// The person types something, and the shell writes something in return.
    private mutating func type(_ input: String, showing output: String? = nil) {
        reader.willSend(input, on: screen)
        show(output ?? input)
    }

    private var command: String {
        reader.command(on: screen)
    }

    @Test mutating func commandsAreReadFromTheScreen() {
        show("~ $ ")
        #expect(command == "")
        type("g")
        type("\u{1B}[A", showing: "it status")
        #expect(command == "git status")
        type("\r", showing: "\r\nclean\r\n~ $ ")
        #expect(command == "git status")

        // An empty line keeps the last command, and so does one that was given up.
        type("\r", showing: "\r\n~ $ ")
        type("rm")
        type("\u{3}", showing: "^C\r\n~ $ ")
        #expect(command == "git status")
        type("ls")
        #expect(command == "ls")
    }

    @Test mutating func longCommandsAndPromptsAtTheRightEdgeAreTakenApart() {
        show("$ ")
        type("echo 12345678901234567890 12345")
        #expect(command == "echo 12345678901234567890 12345")
        type("\r", showing: "\r\n$ \u{1B}[25G12:30\u{1B}[3G")
        type("ls", showing: "ls")
        #expect(command == "ls")
    }

    @Test mutating func redrawnCommandsAreReadAgain() {
        // A suggestion that was not accepted disappears.
        show("$ ")
        type("git", showing: "git push\u{1B}[5D")
        type("\r", showing: "\u{1B}[K\r\n$ ")
        #expect(command == "git")

        // A prompt that becomes shorter moves the command.
        show("\r\n~/projects $ ")
        type("make all")
        type("\r", showing: "\r> make all\u{1B}[K\r\n")
        #expect(command == "make all")

        // Vim and `clear` take its place.
        show("$ ")
        type("vim notes")
        type("\r", showing: "\u{1B}[?1049h\u{1B}[Hother text\r\n")
        #expect(command == "vim notes")
        show("\u{1B}[?1049l\r\n$ ")
        type("clear")
        type("\r", showing: "\u{1B}[H\u{1B}[2J$ ")
        type("\r", showing: "\r\n$ ")
        #expect(command == "clear")
    }

    @Test mutating func commandsTypedBeforeThePromptAreRemembered() {
        type("make x")
        type("\u{7F}", showing: "")
        type("test")
        #expect(command == "make test")
        type("\r", showing: "\r\n$ make test\r\nok\r\n$ ")
        #expect(command == "make test")
    }

    @Test mutating func nothingIsSuggestedWhenTheCommandIsNotKnown() {
        type("ma\t", showing: "ma")
        #expect(command == "")
        type("\r", showing: "\r\n$ make\r\n$ ")
        #expect(command == "")

        // It is not a command when nothing asks for one, such as a password.
        show("\r\n")
        type("secret", showing: "")
        type("\r", showing: "\r\n$ ")
        #expect(command == "")

        type("ls")
        type("\u{C}", showing: "\u{1B}[H\u{1B}[2J$ ls")
        #expect(command == "")
    }
}
