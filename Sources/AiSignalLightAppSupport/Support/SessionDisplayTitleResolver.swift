import Foundation

public enum SessionDisplayTitleResolver {
    public static let untitledSessionTitle = "session:untitled"

    public static func title(sessionKey: String, workingDirectory: String?) -> String {
        if let title = folderName(fromPath: workingDirectory) {
            return title
        }

        if sessionKey.hasPrefix("cwd:") {
            return folderName(fromPath: String(sessionKey.dropFirst(4))) ?? untitledSessionTitle
        }

        return untitledSessionTitle
    }

    private static func folderName(fromPath path: String?) -> String? {
        guard let path else {
            return nil
        }

        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "/" else {
            return nil
        }

        let name = URL(fileURLWithPath: trimmed, isDirectory: true)
            .standardizedFileURL
            .lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return name.isEmpty || name == "/" ? nil : name
    }
}
