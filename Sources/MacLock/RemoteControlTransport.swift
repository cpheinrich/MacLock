import Darwin
import Foundation
import MacLockCore

enum RemoteControlError: LocalizedError {
    case connection(String)
    case invalidReply
    case timeout

    var errorDescription: String? {
        switch self {
        case .connection(let message): message
        case .invalidReply: "The remote Mac returned an invalid response."
        case .timeout: "The remote Mac did not answer within 30 seconds. Its lock state may have changed."
        }
    }
}

private final class PipeCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes = Data()
    private var exceededLimit = false

    func read(_ handle: FileHandle) {
        while let chunk = try? handle.read(upToCount: 4_096), !chunk.isEmpty {
            lock.lock()
            if bytes.count + chunk.count <= 16_384 {
                bytes.append(chunk)
            } else {
                exceededLimit = true
            }
            lock.unlock()
        }
    }

    func result() -> (Data, Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (bytes, exceededLimit)
    }
}

enum RemoteControlTransport {
    static func send(_ request: ControlRequest, to device: RemoteDevice) async throws
        -> ControlResponse
    {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
                    process.arguments = [
                        "-T", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
                        "-o", "ConnectTimeout=5", "-o", "ConnectionAttempts=1",
                        "-o", "ServerAliveInterval=5", "-o", "ServerAliveCountMax=2",
                        "-l", device.username, device.host,
                        "/Applications/MacLock.app/Contents/MacOS/MacLockControl apply",
                    ]
                    let input = Pipe()
                    let output = Pipe()
                    let errors = Pipe()
                    process.standardInput = input
                    process.standardOutput = output
                    process.standardError = errors
                    let finished = DispatchSemaphore(value: 0)
                    process.terminationHandler = { _ in finished.signal() }
                    try process.run()
                    defer {
                        if process.isRunning { process.terminate() }
                    }
                    let captures = DispatchGroup()
                    let replyCapture = PipeCapture()
                    let errorCapture = PipeCapture()
                    captures.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        replyCapture.read(output.fileHandleForReading)
                        captures.leave()
                    }
                    captures.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        errorCapture.read(errors.fileHandleForReading)
                        captures.leave()
                    }
                    try input.fileHandleForWriting.write(contentsOf: JSONEncoder().encode(request))
                    try input.fileHandleForWriting.close()
                    if finished.wait(timeout: .now() + 30) == .timedOut {
                        process.terminate()
                        if finished.wait(timeout: .now() + 2) == .timedOut {
                            kill(process.processIdentifier, SIGKILL)
                            _ = finished.wait(timeout: .now() + 2)
                        }
                        throw RemoteControlError.timeout
                    }
                    guard captures.wait(timeout: .now() + 2) == .success else {
                        throw RemoteControlError.connection("The SSH output could not be read.")
                    }
                    let (reply, replyExceededLimit) = replyCapture.result()
                    let (errorBytes, errorExceededLimit) = errorCapture.result()
                    guard !replyExceededLimit, !errorExceededLimit else {
                        throw RemoteControlError.connection("The remote Mac returned too much output.")
                    }
                    let errorText = String(
                        decoding: errorBytes, as: UTF8.self
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard process.terminationStatus == 0 else {
                        throw RemoteControlError.connection(
                            errorText.isEmpty ? "SSH exited with status \(process.terminationStatus)." : errorText
                        )
                    }
                    guard let response = try? JSONDecoder().decode(ControlResponse.self, from: reply),
                        response.id == request.id
                    else {
                        throw RemoteControlError.invalidReply
                    }
                    continuation.resume(returning: response)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
