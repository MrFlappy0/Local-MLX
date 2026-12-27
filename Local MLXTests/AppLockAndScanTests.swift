import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
@testable import Local_MLX

/// Answers without ever showing a system prompt.
@MainActor
private final class FakeAuthenticator: DeviceAuthenticating {
    var available = true
    var succeeds = true
    var promptCount = 0
    var duringPrompt: (() -> Void)?

    func isAvailable() -> Bool { available }

    func authenticate(reason: String) async -> Bool {
        promptCount += 1
        duringPrompt?()
        return succeeds
    }
}

@MainActor
@Suite("App lock")
struct AppLockTests {
    @Test("is off until turned on, and never locks while off")
    func staysUnlockedWhenOff() {
        let lock = AppLock(authenticator: FakeAuthenticator(), isEnabled: false)

        lock.lock()
        lock.screenDidLock()

        #expect(!lock.isLocked)
    }

    @Test("starts locked, and a cancelled prompt leaves it locked without asking again")
    func cancelledPrompt() async {
        let authenticator = FakeAuthenticator()
        authenticator.succeeds = false
        let lock = AppLock(authenticator: authenticator, isEnabled: true)

        await lock.unlockAutomatically(reason: "test")
        await lock.unlockAutomatically(reason: "test")

        #expect(lock.isLocked)
        #expect(authenticator.promptCount == 1)

        authenticator.succeeds = true
        await lock.unlock(reason: "test")

        #expect(!lock.isLocked)
    }

    @Test("asks again after the app was left")
    func promptsAgainAfterLocking() async {
        let authenticator = FakeAuthenticator()
        let lock = AppLock(authenticator: authenticator, isEnabled: true)
        await lock.unlockAutomatically(reason: "test")

        lock.lock()
        await lock.unlockAutomatically(reason: "test")

        #expect(!lock.isLocked)
        #expect(authenticator.promptCount == 2)
    }

    @Test("waits for the screen to be unlocked before asking")
    func waitsForScreen() async {
        let authenticator = FakeAuthenticator()
        let lock = AppLock(authenticator: authenticator, isEnabled: true)
        lock.screenDidLock()

        await lock.unlockAutomatically(reason: "test")
        #expect(authenticator.promptCount == 0)

        lock.screenDidUnlock()
        await lock.unlockAutomatically(reason: "test")
        #expect(!lock.isLocked)
    }

    @Test("ignores a success that arrives after locking again")
    func staleSuccess() async {
        let authenticator = FakeAuthenticator()
        let lock = AppLock(authenticator: authenticator, isEnabled: true)
        authenticator.duringPrompt = { lock.lock() }

        await lock.unlock(reason: "test")

        #expect(lock.isLocked)
    }

    @Test("turning it on or off requires authenticating")
    func changingRequiresAuthentication() async {
        let authenticator = FakeAuthenticator()
        authenticator.succeeds = false
        var saved = [Bool]()
        let lock = AppLock(authenticator: authenticator, isEnabled: false) { saved.append($0) }

        #expect(await lock.setEnabled(true, reason: "test") == .cancelled)
        #expect(!lock.isEnabled)

        authenticator.succeeds = true
        #expect(await lock.setEnabled(true, reason: "test") == .changed)
        #expect(lock.isEnabled)
        #expect(!lock.isLocked)

        authenticator.succeeds = false
        #expect(await lock.setEnabled(false, reason: "test") == .cancelled)
        #expect(lock.isEnabled)
        #expect(saved == [true])
    }

    @Test("is not turned on without a passcode or password")
    func unavailable() async {
        let authenticator = FakeAuthenticator()
        authenticator.available = false
        let lock = AppLock(authenticator: authenticator, isEnabled: false)

        #expect(await lock.setEnabled(true, reason: "test") == .unavailable)
        #expect(!lock.isEnabled)
        #expect(authenticator.promptCount == 0)
    }

    @Test("keeps chats out of Spotlight while on")
    func spotlight() {
        #expect(SpotlightIndexer.shouldIndex(enabled: true, isAppLockEnabled: false))
        #expect(!SpotlightIndexer.shouldIndex(enabled: true, isAppLockEnabled: true))
        #expect(!SpotlightIndexer.shouldIndex(enabled: false, isAppLockEnabled: false))
    }
}

@Suite("Scanned documents")
struct ScannedDocumentImporterTests {
    @Test("writes one PDF page per scanned page, up to one past the limit")
    func pageCount() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let limits = LocalDocumentExtractionLimits(
            maximumFileSizeBytes: 1_000_000,
            maximumPDFPageCount: 1,
            maximumTextCharacters: 100
        )
        let importer = ScannedDocumentImporter(extractor: LocalDocumentExtractor(limits: limits), directory: directory)
        let url = directory.appendingPathComponent("pages.pdf")
        let page = try blankJPEG()

        try importer.writePDF(fromJPEGPages: [page, page, page], to: url)

        #expect(PDFDocument(url: url)?.pageCount == 2)
    }

    @Test("reports a scan without text and removes its temporary file")
    func blankScan() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let importer = ScannedDocumentImporter(directory: directory)
        let page = try blankJPEG()

        await #expect(throws: ScannedDocumentError.noText) {
            try await importer.attachment(fromJPEGPages: [page])
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScanTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func blankJPEG() throws -> Data {
        let context = try #require(CGContext(
            data: nil,
            width: 200,
            height: 280,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 200, height: 280))
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return output as Data
    }
}
