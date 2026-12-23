import Foundation

let help = """
    usage: syntax [file | folder | file:line[:column]] ...

    Opens files and folders in Syntax. With nothing named, opens the app.

      syntax notes.md          open a file, creating it empty if it does not exist
      syntax .                 open this folder
      syntax main.swift:12:5   open a file at line 12, column 5

      -h, --help               show this help
      -v, --version            show the version
      --                       treat everything after this as a name
    """

func complain(_ message: String) {
    FileHandle.standardError.write(Data("syntax: \(message)\n".utf8))
}

var names: [String] = []
var readsOptions = true
for argument in CommandLine.arguments.dropFirst() {
    switch argument {
    case "--" where readsOptions:
        readsOptions = false
    case "-h" where readsOptions, "--help" where readsOptions:
        print(help)
        exit(0)
    case "-v" where readsOptions, "--version" where readsOptions:
        do {
            print(try AppService().version)
            exit(0)
        } catch {
            complain(error.message)
            exit(1)
        }
    case _ where readsOptions && argument.hasPrefix("-"):
        complain("there is no option \(argument). See syntax --help.")
        exit(64)
    default:
        names.append(argument)
    }
}

var hasFailed = false
do {
    let app = try AppService()
    var targets: [OpenTarget] = []
    for name in names {
        do throws(CommandFailure) {
            let resolution = try PathService.resolve(name)
            if resolution.isNew {
                switch resolution.target {
                case .item(let url), .position(let url, _, _): print("Created \(url.path(percentEncoded: false))")
                }
            }
            targets.append(resolution.target)
        } catch {
            complain(error.message)
            hasFailed = true
        }
    }
    if names.isEmpty || !targets.isEmpty {
        try await app.open(targets)
    }
} catch let failure as CommandFailure {
    complain(failure.message)
    hasFailed = true
} catch {
    complain(error.localizedDescription)
    hasFailed = true
}
exit(hasFailed ? 1 : 0)
