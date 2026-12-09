import Foundation
import MacLockCore

@main
enum MacLockControl {
    static func main() {
        var pending: (ControlInbox, ControlRequest)?
        do {
            guard CommandLine.arguments.dropFirst().first == "apply" else {
                throw ControlCommandError.usage
            }
            let input = FileHandle.standardInput.readDataToEndOfFile()
            guard input.count <= 16_384 else { throw ControlCommandError.invalidInput }
            let request = try JSONDecoder().decode(ControlRequest.self, from: input)
            let inbox = ControlInbox()
            try inbox.submit(request)
            pending = (inbox, request)

            let executable = URL(fileURLWithPath: CommandLine.arguments[0])
                .standardizedFileURL.resolvingSymlinksInPath()
            let appURL = executable.deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
            let launch = Process()
            launch.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            launch.arguments = ["-g", "-a", appURL.path]
            launch.standardOutput = FileHandle.nullDevice
            launch.standardError = FileHandle.nullDevice
            try launch.run()
            launch.waitUntilExit()
            guard launch.terminationStatus == 0 else { throw ControlCommandError.cannotLaunch }

            let limit = Date().addingTimeInterval(15)
            while Date() < limit {
                if let response = try inbox.response(for: request.id) {
                    try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(response))
                    FileHandle.standardOutput.write(Data([10]))
                    inbox.removeRequest(request)
                    return
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
            throw ControlCommandError.timeout
        } catch {
            if let pending { pending.0.removeRequest(pending.1) }
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }
}

private enum ControlCommandError: LocalizedError {
    case usage
    case invalidInput
    case cannotLaunch
    case timeout

    var errorDescription: String? {
        switch self {
        case .usage: "Usage: MacLockControl apply < request.json"
        case .invalidInput: "The request is too large."
        case .cannotLaunch: "MacLock could not open in this user session."
        case .timeout: "MacLock did not answer within 15 seconds."
        }
    }
}
