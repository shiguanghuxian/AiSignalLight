import Foundation
import XCTest
@testable import AiSignalLightAppSupport

@MainActor
final class SessionFolderAccessStoreTests: XCTestCase {
    func testOpenWithoutBookmarkPromptsSavesAndOpens() throws {
        let directory = try makeTemporaryDirectory()
        let defaults = makeDefaults()
        let selector = FakeDirectorySelector(selectedURL: directory)
        let opener = FakeFolderOpener()
        let bookmarker = FakeFolderBookmarker()
        let store = SessionFolderAccessStore(
            defaults: defaults,
            selector: selector,
            opener: opener,
            bookmarker: bookmarker
        )

        try store.openFolder(at: directory.path, prompt: .testValue)

        XCTAssertEqual(selector.requestedTargetURLs, [directory.standardizedFileURL])
        XCTAssertEqual(opener.openedURLs, [directory.standardizedFileURL])
        XCTAssertNotNil(defaults.data(forKey: store.bookmarkKey(for: directory.standardizedFileURL)))
    }

    func testWrongSelectedDirectoryDoesNotOpen() throws {
        let expected = try makeTemporaryDirectory()
        let selected = try makeTemporaryDirectory()
        let selector = FakeDirectorySelector(selectedURL: selected)
        let opener = FakeFolderOpener()
        let store = SessionFolderAccessStore(
            defaults: makeDefaults(),
            selector: selector,
            opener: opener,
            bookmarker: FakeFolderBookmarker()
        )

        XCTAssertThrowsError(try store.openFolder(at: expected.path, prompt: .testValue)) { error in
            XCTAssertEqual(
                error as? SessionFolderAccessError,
                .invalidDirectory(expectedPath: expected.standardizedFileURL.path, selectedPath: selected.standardizedFileURL.path)
            )
        }
        XCTAssertTrue(opener.openedURLs.isEmpty)
    }

    func testStaleBookmarkIsRemovedAndReported() throws {
        let directory = try makeTemporaryDirectory()
        let defaults = makeDefaults()
        let bookmarker = FakeFolderBookmarker()
        let staleData = bookmarker.data(for: directory.standardizedFileURL)
        bookmarker.staleData.insert(staleData)

        let store = SessionFolderAccessStore(
            defaults: defaults,
            selector: FakeDirectorySelector(selectedURL: nil),
            opener: FakeFolderOpener(),
            bookmarker: bookmarker
        )
        let key = store.bookmarkKey(for: directory.standardizedFileURL)
        defaults.set(staleData, forKey: key)

        XCTAssertThrowsError(try store.openFolder(at: directory.path, prompt: .testValue)) { error in
            XCTAssertEqual(
                error as? SessionFolderAccessError,
                .authorizationExpired(directory.standardizedFileURL.path)
            )
        }
        XCTAssertNil(defaults.data(forKey: key))
    }

    func testStoredBookmarkOpensWithoutPrompting() throws {
        let directory = try makeTemporaryDirectory()
        let defaults = makeDefaults()
        let selector = FakeDirectorySelector(selectedURL: nil)
        let opener = FakeFolderOpener()
        let bookmarker = FakeFolderBookmarker()
        let store = SessionFolderAccessStore(
            defaults: defaults,
            selector: selector,
            opener: opener,
            bookmarker: bookmarker
        )
        defaults.set(
            bookmarker.data(for: directory.standardizedFileURL),
            forKey: store.bookmarkKey(for: directory.standardizedFileURL)
        )

        try store.openFolder(at: directory.path, prompt: .testValue)

        XCTAssertTrue(selector.requestedTargetURLs.isEmpty)
        XCTAssertEqual(opener.openedURLs, [directory.standardizedFileURL])
    }

    func testOpenFailureIsReported() throws {
        let directory = try makeTemporaryDirectory()
        let opener = FakeFolderOpener(result: false)
        let store = SessionFolderAccessStore(
            defaults: makeDefaults(),
            selector: FakeDirectorySelector(selectedURL: directory),
            opener: opener,
            bookmarker: FakeFolderBookmarker()
        )

        XCTAssertThrowsError(try store.openFolder(at: directory.path, prompt: .testValue)) { error in
            XCTAssertEqual(
                error as? SessionFolderAccessError,
                .openFailed(directory.standardizedFileURL.path)
            )
        }
    }

    private func makeDefaults() -> UserDefaults {
        let name = "AiSignalLightSessionFolderAccessTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("AiSignalLightSessionFolder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url.standardizedFileURL
    }
}

private extension SessionFolderAccessPrompt {
    static let testValue = SessionFolderAccessPrompt(title: "Title", message: "Message", prompt: "Open")
}

private final class FakeDirectorySelector: SessionFolderDirectorySelecting {
    var selectedURL: URL?
    var requestedTargetURLs: [URL] = []

    init(selectedURL: URL?) {
        self.selectedURL = selectedURL
    }

    func selectDirectory(targetURL: URL, prompt: SessionFolderAccessPrompt) -> URL? {
        requestedTargetURLs.append(targetURL)
        return selectedURL
    }
}

private final class FakeFolderOpener: SessionFolderOpening {
    var result: Bool
    var openedURLs: [URL] = []

    init(result: Bool = true) {
        self.result = result
    }

    func open(_ url: URL) -> Bool {
        openedURLs.append(url)
        return result
    }
}

private final class FakeFolderBookmarker: SessionFolderBookmarking {
    enum Failure: Error {
        case brokenBookmark
    }

    var staleData: Set<Data> = []
    var brokenData: Set<Data> = []

    func bookmarkData(for url: URL) throws -> Data {
        data(for: url)
    }

    func resolveBookmarkData(_ data: Data) throws -> SessionFolderResolvedBookmark {
        if brokenData.contains(data) {
            throw Failure.brokenBookmark
        }
        return SessionFolderResolvedBookmark(
            url: URL(fileURLWithPath: String(decoding: data, as: UTF8.self), isDirectory: true).standardizedFileURL,
            isStale: staleData.contains(data)
        )
    }

    func data(for url: URL) -> Data {
        Data(url.standardizedFileURL.path.utf8)
    }
}
