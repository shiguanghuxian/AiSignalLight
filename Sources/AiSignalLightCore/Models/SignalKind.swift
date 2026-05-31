import Foundation

public enum SignalKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case idle
    case thinking
    case working
    case toolDone = "tool_done"
    case attention
    case done
    case permission
    case blocked
    case sessionStart = "session_start"
    case sessionEnd = "session_end"
    case off
    case turnEnd = "turn_end"

    public var id: String { rawValue }

    public init?(loosely value: String) {
        let normalized = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")

        if let exact = SignalKind(rawValue: normalized) {
            self = exact
            return
        }

        switch normalized {
        case "tool", "tool_use", "pre_tool_use", "post_tool_use":
            self = .working
        case "needs_attention", "notification":
            self = .attention
        case "failed", "failure", "error", "exception":
            self = .blocked
        case "stop":
            self = .turnEnd
        default:
            return nil
        }
    }

    public static var userSelectableSignals: [SignalKind] {
        [.idle, .working, .attention, .permission, .blocked, .done, .off]
    }

    public var displaySignal: SignalKind {
        switch self {
        case .thinking, .working, .toolDone:
            return .working
        case .sessionStart, .sessionEnd:
            return .idle
        case .turnEnd:
            return .idle
        default:
            return self
        }
    }

    public var displayName: String {
        switch self {
        case .idle:
            return "空闲"
        case .thinking:
            return "思考中"
        case .working:
            return "工作中"
        case .toolDone:
            return "工具完成"
        case .attention:
            return "需要关注"
        case .done:
            return "已完成"
        case .permission:
            return "请求权限"
        case .blocked:
            return "阻塞/失败"
        case .sessionStart:
            return "会话开始"
        case .sessionEnd:
            return "会话结束"
        case .off:
            return "关闭"
        case .turnEnd:
            return "本轮结束"
        }
    }

    public var summary: String {
        switch self {
        case .idle:
            return "AI Agent 当前空闲。"
        case .thinking:
            return "AI Agent 已收到任务，正在思考。"
        case .working:
            return "AI Agent 正在使用工具、读写文件或运行测试。"
        case .toolDone:
            return "一次工具调用已结束，整体任务仍在继续。"
        case .attention:
            return "AI Agent 明确需要你看一眼或继续输入。"
        case .done:
            return "任务已完成，建议查看最终答复。"
        case .permission:
            return "AI Agent 正在等待授权。"
        case .blocked:
            return "AI Agent 遇到失败或无法继续的阻塞。"
        case .sessionStart:
            return "新的会话已开始。"
        case .sessionEnd:
            return "会话已结束，回到空闲。"
        case .off:
            return "指示灯已手动关闭。"
        case .turnEnd:
            return "当前回合结束，清除非紧急工作态。"
        }
    }

    public var humanAction: String {
        switch self.displaySignal {
        case .idle, .off:
            return "不用处理。"
        case .working:
            return "等待它继续运行。"
        case .attention, .done:
            return "方便时回到 Agent 看一眼。"
        case .permission, .blocked:
            return "请尽快处理。"
        default:
            return "不用处理。"
        }
    }

    public var priority: Int {
        switch self.displaySignal {
        case .permission, .blocked:
            return 40
        case .attention, .done:
            return 30
        case .working:
            return 20
        case .idle:
            return 10
        case .off:
            return 0
        default:
            return 10
        }
    }

    public var isRedAlert: Bool {
        displaySignal == .permission || displaySignal == .blocked
    }

    public var isYellowAlert: Bool {
        displaySignal == .attention || displaySignal == .done
    }

    public var isWorking: Bool {
        displaySignal == .working
    }
}
