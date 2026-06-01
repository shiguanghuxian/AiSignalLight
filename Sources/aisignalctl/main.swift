import AiSignalLightCore
import Darwin
import Foundation

private let store = SignalStateStore()

@main
struct AISignalCtl {
    static func main() {
        do {
            try run()
        } catch {
            fputs("aisignalctl: \(error)\n", stderr)
            Foundation.exit(1)
        }
    }

    private static func run() throws {
        var arguments = Array(CommandLine.arguments.dropFirst())
        let command = arguments.first ?? "help"
        if !arguments.isEmpty {
            arguments.removeFirst()
        }

        switch command {
        case "list":
            listSignals()
        case "play":
            try play(arguments)
        case "codex-hook", "hook":
            try codexHook(arguments)
        case "status":
            try printStatus()
        case "clear":
            let document = try store.clearSessions(source: "cli")
            print("signal=\(document.signal.rawValue)")
        case "config":
            printConfig()
        case "help", "--help", "-h":
            printHelp()
        default:
            if let signal = SignalKind(loosely: command) {
                try write(signal: signal, message: nil)
            } else {
                fputs("未知命令：\(command)\n\n", stderr)
                printHelp()
                Foundation.exit(2)
            }
        }
    }

    private static func listSignals() {
        for signal in SignalKind.userSelectableSignals {
            print("\(signal.rawValue)\t\(signal.summary) \(signal.humanAction)")
        }
    }

    private static func play(_ arguments: [String]) throws {
        guard let name = arguments.first, let signal = SignalKind(loosely: name) else {
            fputs("用法：aisignalctl play <idle|working|attention|permission|blocked|done|off>\n", stderr)
            Foundation.exit(2)
        }

        try write(signal: signal, message: optionValue("--message", in: arguments))
    }

    private static func codexHook(_ arguments: [String]) throws {
        let stdin = standardInputText()
        let input = CodexHookMapper.readInput(argv: arguments, stdinText: stdin)
        let signal = CodexHookMapper.chooseSignal(for: input)
        let key = CodexHookMapper.sessionKey(for: input)
        let workingDirectory = CodexHookMapper.workingDirectory(for: input)
        let ttl = environmentDouble("AISIGNAL_SESSION_TTL_SECONDS")
            ?? environmentDouble("SIGNAL_LIGHT_SESSION_TTL_SECONDS")
            ?? 86_400

        let document = try store.applySessionSignal(
            sessionKey: key,
            signal: signal,
            eventName: input.eventName,
            message: optionValue("--message", in: arguments),
            workingDirectory: workingDirectory,
            ttl: ttl
        )

        if isVerboseHook(arguments: arguments) {
            fputs("session=\(key) signal=\(signal.rawValue) aggregate=\(document.signal.rawValue)\n", stderr)
        }

        if let output = CodexHookMapper.successStdoutData(for: input) {
            FileHandle.standardOutput.write(output)
        }
    }

    private static func printStatus() throws {
        let document = store.read()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(document)
        FileHandle.standardOutput.write(data)
        print("")
    }

    private static func printConfig() {
        print("状态文件：\(AppPaths.stateFile.path)")
        print("Codex hook 命令：aisignalctl codex-hook")
        print("")
        print("示例：")
        print("  aisignalctl play working")
        print("  aisignalctl codex-hook PreToolUse")
        print("  aisignalctl status")
    }

    private static func printHelp() {
        print(
            """
            AI Signal Light CLI

            用法：
              aisignalctl list
              aisignalctl play <signal>
              aisignalctl codex-hook [event]
              aisignalctl status
              aisignalctl clear
              aisignalctl config

            signal:
              idle, working, attention, permission, blocked, done, off
            """
        )
    }

    private static func write(signal: SignalKind, message: String?) throws {
        let document = try store.setSignal(signal, source: "cli", message: message)
        print("signal=\(document.signal.rawValue)")
    }

    private static func standardInputText() -> String {
        guard isatty(STDIN_FILENO) == 0 else {
            return ""
        }
        let data = FileHandle.standardInput.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }

    private static func optionValue(_ name: String, in arguments: [String]) -> String? {
        for (index, value) in arguments.enumerated() {
            if value == name, index + 1 < arguments.count {
                return arguments[index + 1]
            }
            if value.hasPrefix("\(name)=") {
                return String(value.dropFirst(name.count + 1))
            }
        }
        return nil
    }

    private static func environmentDouble(_ key: String) -> TimeInterval? {
        guard let raw = ProcessInfo.processInfo.environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let value = Double(raw) else {
            return nil
        }
        return value
    }

    private static func isVerboseHook(arguments: [String]) -> Bool {
        if arguments.contains("--verbose") {
            return true
        }

        let raw = ProcessInfo.processInfo.environment["AISIGNAL_HOOK_VERBOSE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return raw == "1" || raw == "true" || raw == "yes"
    }
}
