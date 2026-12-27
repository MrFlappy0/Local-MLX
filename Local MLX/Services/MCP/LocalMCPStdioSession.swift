import Foundation
import os

#if os(macOS)
actor PersistentStdioMCPSession {
    private static let maxLineBufferBytes = 2_097_152
    private static let maxStderrBytes = 16_384
    private static let shownStderrLines = 6

    private let command: String
    private let arguments: [String]
    private let folderBookmark: Data?
    /// The server's own variables. Their values are secrets.
    private let variables: [String: String]
    private let redactor: LocalMCPSecretRedactor
    private var accessedFolder: URL?
    let signature: String

    private var process: Process?
    private var stdinHandle: FileHandle?
    private var stdoutHandle: FileHandle?
    private var stderrHandle: FileHandle?
    private var stdoutContinuation: AsyncStream<Data>.Continuation?
    private var stdoutReaderTask: Task<Void, Never>?
    private var initializeTask: Task<Void, Error>?
    private var lineBuffer = Data()
    private var stderrBuffer = Data()
    private var nextID = 1
    private var isInitialized = false
    private var pending: [Int: CheckedContinuation<Data, Error>] = [:]

    init(
        command: String,
        arguments: [String],
        folderBookmark: Data? = nil,
        environment: [String: String] = [:],
        signature: String
    ) {
        self.command = command
        self.arguments = arguments
        self.folderBookmark = folderBookmark
        self.variables = environment
        self.redactor = LocalMCPSecretRedactor(environment.values)
        self.signature = signature
    }

    func invalidate(with error: Error? = nil) {
        initializeTask?.cancel()
        initializeTask = nil
        stdoutReaderTask?.cancel()
        stdoutReaderTask = nil
        stdoutContinuation?.finish()
        stdoutContinuation = nil
        stdoutHandle?.readabilityHandler = nil
        stderrHandle?.readabilityHandler = nil
        try? stdinHandle?.close()
        try? stdoutHandle?.close()
        try? stderrHandle?.close()
        if let proc = process, proc.isRunning {
            let pid = proc.processIdentifier
            proc.terminate()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.3) {
                if proc.isRunning {
                    kill(pid, SIGKILL)
                }
            }
        }
        process = nil
        accessedFolder?.stopAccessingSecurityScopedResource()
        accessedFolder = nil
        stdinHandle = nil
        stdoutHandle = nil
        stderrHandle = nil
        isInitialized = false
        let finalError = error ?? failure(localizedString("The server connection was closed."))
        let waiters = pending
        pending.removeAll()
        for (_, cont) in waiters {
            cont.resume(throwing: finalError)
        }
    }

    func send(method: String, paramsData: Data) async throws -> Data {
        try await ensureInitialized()
        let requestID = nextID
        nextID += 1
        let paramsObj = (try? JSONSerialization.jsonObject(with: paramsData) as? [String: Any]) ?? [:]
        let payload = try LocalMCPJSONRPCCodec.makeRequestData(id: requestID, method: method, params: paramsObj)
        // A tool may work for a while; killing its server mid-way could leave its job half done.
        let timeout: Duration = method == "tools/call" ? .seconds(120) : .seconds(30)
        do {
            return try await writeAndWait(id: requestID, payload: payload, timeout: timeout)
        } catch let error where !(error is CancellationError) && !(error is LocalMCPError) {
            throw await failureAfterExit(error)
        }
    }

    private func ensureInitialized() async throws {
        if process == nil || !(process?.isRunning ?? false) {
            try startProcess()
        }
        if isInitialized { return }
        if let existingInit = initializeTask {
            return try await existingInit.value
        }

        let task = Task<Void, Error> {
            let initID = nextID
            nextID += 1
            let initReq = try LocalMCPJSONRPCCodec.makeRequestData(
                id: initID,
                method: "initialize",
                params: [
                    "protocolVersion": "2025-03-26",
                    "capabilities": [:],
                    "clientInfo": ["name": "Local MLX", "version": "1.0"]
                ]
            )
            do {
                _ = try await writeAndWait(id: initID, payload: initReq, timeout: .seconds(90))
            } catch let error where !(error is CancellationError) && !(error is LocalMCPError) {
                // Writing to a server that already stopped only says "broken pipe".
                throw await failureAfterExit(error)
            }
            let initializedNote = try JSONSerialization.data(
                withJSONObject: ["jsonrpc": "2.0", "method": "notifications/initialized"],
                options: []
            )
            try writeLine(initializedNote)
            isInitialized = true
        }
        initializeTask = task
        defer { initializeTask = nil }
        try await task.value
    }

    private func startProcess() throws {
        var environment = ProcessInfo.processInfo.environment
        let searchPath = LocalMCPCommandPolicy.searchPath(inherited: environment["PATH"])
        guard let executableURL = LocalMCPCommandPolicy.resolve(command: command, searchPath: searchPath) else {
            throw LocalMCPError.executableNotFound(command)
        }
        // `npx` starts `node` through `env`, so the server needs the same folders.
        environment["PATH"] = "\(executableURL.deletingLastPathComponent().path):\(searchPath)"
        if environment["GIT_PYTHON_GIT_EXECUTABLE"] == nil {
            environment["GIT_PYTHON_GIT_EXECUTABLE"] = LocalMCPCommandPolicy.gitExecutable()
        }
        environment.merge(variables.filter { LocalMCPEnvironmentPolicy.accepts($0.key) }) { _, given in given }
        let folderArguments = try argumentsWithFolderAccess()
        let nodeArguments = LocalMCPNodeLauncher.arguments(command: command, arguments: folderArguments)
        if nodeArguments != nil {
            environment[LocalMCPNodeLauncher.finderVariable] = LocalMCPNodeLauncher.finderScript
        }
        let proc = Process()
        proc.executableURL = executableURL
        proc.arguments = nodeArguments ?? folderArguments
        proc.environment = environment

        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        let procID = ObjectIdentifier(proc)
        proc.terminationHandler = { [weak self] finished in
            let status = finished.terminationStatus
            Task {
                // What the server printed last may still be on its way.
                try? await Task.sleep(for: .milliseconds(200))
                await self?.handleTermination(processID: procID, status: status)
            }
        }
        try proc.run()

        _ = fcntl(inPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)

        let (stdoutStream, continuation) = AsyncStream<Data>.makeStream()
        stdoutContinuation = continuation
        stdoutReaderTask = Task { [weak self] in
            for await chunk in stdoutStream {
                await self?.consumeStdoutChunk(chunk)
            }
        }

        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                continuation.finish()
                return
            }
            continuation.yield(chunk)
        }
        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            Task { await self?.consumeStderrChunk(chunk) }
        }

        process = proc
        stdinHandle = inPipe.fileHandleForWriting
        stdoutHandle = outPipe.fileHandleForReading
        stderrHandle = errPipe.fileHandleForReading
        isInitialized = false
        lineBuffer.removeAll(keepingCapacity: true)
        stderrBuffer.removeAll(keepingCapacity: true)
    }

    /// Opens the chosen folder for the server, which keeps the access the app has when it starts.
    private func argumentsWithFolderAccess() throws -> [String] {
        guard let folderBookmark,
              let index = LocalMCPServerConfiguration.folderIndex(in: arguments)
        else { return arguments }
        var isStale = false
        #if os(macOS)
        let folder = try? URL(
            resolvingBookmarkData: folderBookmark,
            options: .withSecurityScope,
            bookmarkDataIsStale: &isStale
        )
        #else
        let folder = try? URL(resolvingBookmarkData: folderBookmark, bookmarkDataIsStale: &isStale)
        #endif
        guard let folder else {
            throw LocalMCPError.serverError(
                localizedString("The folder chosen for this server is no longer available. Choose it again.")
            )
        }
        accessedFolder?.stopAccessingSecurityScopedResource()
        accessedFolder = folder.startAccessingSecurityScopedResource() ? folder : nil
        var updated = arguments
        // A folder that was renamed or moved is followed.
        updated[index] = folder.path
        return updated
    }

    private func writeLine(_ data: Data) throws {
        guard let stdinHandle else { throw LocalMCPError.serverError("MCP stdin unavailable") }
        var line = data
        line.append(0x0A)
        try stdinHandle.write(contentsOf: line)
    }

    private func writeAndWait(id: Int, payload: Data, timeout: Duration) async throws -> Data {
        try Task.checkCancellation()
        try writeLine(payload)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                pending[id] = continuation
                Task { [weak self] in
                    try? await Task.sleep(for: timeout)
                    await self?.timeoutRequest(id: id)
                }
            }
        } onCancel: {
            Task { await self.cancelRequest(id: id) }
        }
    }

    private func consumeStdoutChunk(_ chunk: Data) {
        lineBuffer.append(chunk)
        if lineBuffer.count > Self.maxLineBufferBytes {
            lineBuffer.removeAll(keepingCapacity: false)
            invalidate(with: LocalMCPError.responseTooLarge)
            return
        }
        while let newlineIndex = lineBuffer.firstIndex(of: 0x0A) {
            let line = Data(lineBuffer[..<newlineIndex])
            lineBuffer.removeSubrange(...newlineIndex)
            guard !line.isEmpty,
                  let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let id = obj["id"] as? Int,
                  let cont = pending.removeValue(forKey: id)
            else { continue }
            cont.resume(returning: redactor.answer(line, object: obj))
        }
    }

    private func consumeStderrChunk(_ chunk: Data) {
        stderrBuffer.append(chunk)
        if stderrBuffer.count > Self.maxStderrBytes {
            stderrBuffer.removeFirst(stderrBuffer.count - Self.maxStderrBytes)
        }
    }

    private func cancelRequest(id: Int) {
        guard let cont = pending.removeValue(forKey: id) else { return }
        cont.resume(throwing: CancellationError())
    }

    private func timeoutRequest(id: Int) {
        guard pending[id] != nil else { return }
        invalidate(with: failure(localizedString("The server did not answer in time.")))
    }

    private func failureAfterExit(_ error: Error) async -> LocalMCPError {
        try? await Task.sleep(for: .milliseconds(400))
        return failure(error.localizedDescription)
    }

    /// The reason, followed by the last lines the server printed: they usually say what is wrong.
    private func failure(_ reason: String) -> LocalMCPError {
        let lines = redactor.errorText(String(decoding: stderrBuffer, as: UTF8.self))
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .suffix(Self.shownStderrLines)
        var message = [redactor.errorText(reason)]
        // uv's Python packages hold native code, which macOS does not let a sandboxed app load.
        if URL(filePath: command).lastPathComponent == "uvx",
           lines.contains(where: { $0.contains("Operation not permitted") || $0.contains("disallowed by system policy") }) {
            message.append(localizedString("macOS blocks Python servers inside this app's sandbox. Servers started with npx work."))
        }
        return .serverError((message + lines).joined(separator: "\n"))
    }

    private func handleTermination(processID: ObjectIdentifier, status: Int32) {
        guard let process, ObjectIdentifier(process) == processID else { return }
        invalidate(with: failure(localizedString("The server stopped (exit code \(Int(status))).")))
    }
}
#endif
