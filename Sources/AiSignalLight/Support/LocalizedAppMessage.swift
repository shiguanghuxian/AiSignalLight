import AiSignalLightCore
import AiSignalLightAppSupport
import Foundation

enum LocalizedAppMessage: Equatable {
    case key(String)
    case format(String, String)
    case raw(String)

    func text(using localization: LocalizationStore) -> String {
        switch self {
        case .key(let key):
            return localization.t(key)
        case .format(let key, let value):
            return localization.t(key, value)
        case .raw(let value):
            return value
        }
    }

    static func error(_ error: Error) -> LocalizedAppMessage {
        if let accessError = error as? HookConfigurationAccessError {
            switch accessError {
            case .selectionCancelled:
                return .key("hook.message.selectionCancelled")
            case .invalidDirectory(let provider):
                switch provider {
                case .codex:
                    return .key("hook.message.invalidCodexDirectory")
                case .claude:
                    return .key("hook.message.invalidClaudeDirectory")
                }
            }
        }

        if let folderError = error as? SessionFolderAccessError {
            switch folderError {
            case .selectionCancelled:
                return .key("session.folder.selectionCancelled")
            case .invalidDirectory(let expectedPath, _):
                return .format("session.folder.invalidSelection", expectedPath)
            case .authorizationExpired(let path):
                return .format("session.folder.authorizationExpired", path)
            case .notFound(let path):
                return .format("session.folder.notFound", path)
            case .openFailed(let path):
                return .format("session.folder.openFailed", path)
            }
        }

        guard let storeError = error as? SignalStateStoreError else {
            return .raw("\(error)")
        }

        switch storeError {
        case .cannotOpenLock(let path):
            return .format("error.cannotOpenLock", path)
        case .cannotEncode:
            return .key("error.cannotEncode")
        }
    }
}
