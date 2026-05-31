import AppKit
import Foundation

public struct SessionFolderAccessPrompt: Equatable {
    public let title: String
    public let message: String
    public let prompt: String

    public init(title: String, message: String, prompt: String) {
        self.title = title
        self.message = message
        self.prompt = prompt
    }
}

public enum SessionFolderAccessError: Error, Equatable {
    case selectionCancelled
    case invalidDirectory(expectedPath: String, selectedPath: String)
    case authorizationExpired(String)
    case notFound(String)
    case openFailed(String)
}

struct SessionFolderResolvedBookmark: Equatable {
    var url: URL
    var isStale: Bool
}

protocol SessionFolderBookmarking {
    func bookmarkData(for url: URL) throws -> Data
    func resolveBookmarkData(_ data: Data) throws -> SessionFolderResolvedBookmark
}

protocol SessionFolderDirectorySelecting {
    @MainActor
    func selectDirectory(targetURL: URL, prompt: SessionFolderAccessPrompt) -> URL?
}

protocol SessionFolderOpening {
    @MainActor
    func open(_ url: URL) -> Bool
}

public final class SessionFolderAccessStore {
    private let defaults: UserDefaults
    private let selector: SessionFolderDirectorySelecting
    private let opener: SessionFolderOpening
    private let bookmarker: SessionFolderBookmarking
    private let fileManager: FileManager

    public convenience init(defaults: UserDefaults = .standard) {
        self.init(
            defaults: defaults,
            selector: OpenPanelSessionFolderSelector(),
            opener: WorkspaceSessionFolderOpener(),
            bookmarker: SecurityScopedSessionFolderBookmarker(),
            fileManager: .default
        )
    }

    init(
        defaults: UserDefaults,
        selector: SessionFolderDirectorySelecting,
        opener: SessionFolderOpening,
        bookmarker: SessionFolderBookmarking,
        fileManager: FileManager = .default
    ) {
        self.defaults = defaults
        self.selector = selector
        self.opener = opener
        self.bookmarker = bookmarker
        self.fileManager = fileManager
    }

    public func hasStoredAuthorization(for path: String?) -> Bool {
        guard let targetURL = Self.normalizedDirectoryURL(for: path) else {
            return false
        }
        return defaults.data(forKey: bookmarkKey(for: targetURL)) != nil
    }

    @MainActor
    public func openFolder(at path: String, prompt: SessionFolderAccessPrompt) throws {
        guard let targetURL = Self.normalizedDirectoryURL(for: path) else {
            throw SessionFolderAccessError.notFound(path)
        }

        let authorizedURL: URL
        if let savedURL = try savedAuthorizedURL(for: targetURL) {
            authorizedURL = savedURL
        } else {
            guard let selectedURL = selector.selectDirectory(targetURL: targetURL, prompt: prompt) else {
                throw SessionFolderAccessError.selectionCancelled
            }

            let normalizedSelectedURL = Self.normalizedDirectoryURL(for: selectedURL.path) ?? selectedURL.standardizedFileURL
            guard normalizedSelectedURL.path == targetURL.path else {
                throw SessionFolderAccessError.invalidDirectory(
                    expectedPath: targetURL.path,
                    selectedPath: normalizedSelectedURL.path
                )
            }

            try saveAuthorization(for: targetURL, selectedURL: normalizedSelectedURL)
            authorizedURL = normalizedSelectedURL
        }

        let didAccess = authorizedURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                authorizedURL.stopAccessingSecurityScopedResource()
            }
        }

        guard directoryExists(at: authorizedURL.path) else {
            throw SessionFolderAccessError.notFound(targetURL.path)
        }

        guard opener.open(authorizedURL) else {
            throw SessionFolderAccessError.openFailed(targetURL.path)
        }
    }

    private func savedAuthorizedURL(for targetURL: URL) throws -> URL? {
        let key = bookmarkKey(for: targetURL)
        guard let data = defaults.data(forKey: key) else {
            return nil
        }

        let resolved: SessionFolderResolvedBookmark
        do {
            resolved = try bookmarker.resolveBookmarkData(data)
        } catch {
            defaults.removeObject(forKey: key)
            throw SessionFolderAccessError.authorizationExpired(targetURL.path)
        }

        if resolved.isStale {
            defaults.removeObject(forKey: key)
            throw SessionFolderAccessError.authorizationExpired(targetURL.path)
        }

        let resolvedURL = Self.normalizedDirectoryURL(for: resolved.url.path) ?? resolved.url.standardizedFileURL
        guard resolvedURL.path == targetURL.path else {
            defaults.removeObject(forKey: key)
            throw SessionFolderAccessError.invalidDirectory(
                expectedPath: targetURL.path,
                selectedPath: resolvedURL.path
            )
        }

        return resolvedURL
    }

    private func saveAuthorization(for targetURL: URL, selectedURL: URL) throws {
        let data = try bookmarker.bookmarkData(for: selectedURL)
        defaults.set(data, forKey: bookmarkKey(for: targetURL))
    }

    private func directoryExists(at path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return fileManager.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    func bookmarkKey(for targetURL: URL) -> String {
        let pathData = Data(targetURL.path.utf8)
        return "session.folder.bookmark.\(pathData.base64EncodedString())"
    }

    static func normalizedDirectoryURL(for path: String?) -> URL? {
        guard let path else {
            return nil
        }

        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "/" else {
            return nil
        }

        return URL(fileURLWithPath: trimmed, isDirectory: true).standardizedFileURL
    }
}

private struct SecurityScopedSessionFolderBookmarker: SessionFolderBookmarking {
    func bookmarkData(for url: URL) throws -> Data {
        try url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    func resolveBookmarkData(_ data: Data) throws -> SessionFolderResolvedBookmark {
        var isStale = false
        let url = try URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        return SessionFolderResolvedBookmark(url: url, isStale: isStale)
    }
}

private struct OpenPanelSessionFolderSelector: SessionFolderDirectorySelecting {
    @MainActor
    func selectDirectory(targetURL: URL, prompt: SessionFolderAccessPrompt) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.showsHiddenFiles = true
        panel.directoryURL = targetURL
        panel.title = prompt.title
        panel.message = prompt.message
        panel.prompt = prompt.prompt

        return panel.runModal() == .OK ? panel.url : nil
    }
}

private struct WorkspaceSessionFolderOpener: SessionFolderOpening {
    @MainActor
    func open(_ url: URL) -> Bool {
        NSWorkspace.shared.open(url)
    }
}
