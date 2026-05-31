import Foundation

public enum AppPaths {
    public static let appName = "AiSignalLight"
    public static let bundleIdentifier = "com.shiguanghuxian.AiSignalLight"
    public static let appGroupIdentifier = "group.com.shiguanghuxian.AiSignalLight"

    public static var stateDirectory: URL {
        stateDirectory(
            environment: ProcessInfo.processInfo.environment,
            appGroupContainer: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier),
            applicationSupportDirectory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        )
    }

    public static func stateDirectory(
        environment: [String: String],
        appGroupContainer: URL?,
        applicationSupportDirectory: URL?
    ) -> URL {
        if let override = environment["AISIGNAL_STATE_DIR"],
           !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }

        if let legacyOverride = environment["SIGNAL_LIGHT_STATE_DIR"],
           !legacyOverride.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: legacyOverride, isDirectory: true)
        }

        if let appGroupContainer {
            return appGroupContainer
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Application Support", isDirectory: true)
                .appendingPathComponent(appName, isDirectory: true)
        }

        let base = applicationSupportDirectory
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return base.appendingPathComponent(appName, isDirectory: true)
    }

    public static var stateFile: URL {
        stateDirectory.appendingPathComponent("state.json", isDirectory: false)
    }

    public static var lockFile: URL {
        stateDirectory.appendingPathComponent("state.lock", isDirectory: false)
    }
}
