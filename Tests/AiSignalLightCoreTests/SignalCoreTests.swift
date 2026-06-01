import XCTest
@testable import AiSignalLightCore

final class SignalCoreTests: XCTestCase {
    func testAggregateKeepsPermissionOverOtherStates() {
        let aggregate = SessionAggregator.aggregate([
            "a": SessionRecord(signal: .working, updatedAt: 1),
            "b": SessionRecord(signal: .attention, updatedAt: 1),
            "c": SessionRecord(signal: .permission, updatedAt: 1)
        ])

        XCTAssertEqual(aggregate, .permission)
    }

    func testAggregateKeepsAttentionOverWorking() {
        let aggregate = SessionAggregator.aggregate([
            "a": SessionRecord(signal: .working, updatedAt: 1),
            "b": SessionRecord(signal: .done, updatedAt: 1)
        ])

        XCTAssertEqual(aggregate, .attention)
    }

    func testCodexStopMapsToTurnEnd() {
        let input = HookInput(eventName: "Stop", payload: [:])

        XCTAssertEqual(CodexHookMapper.chooseSignal(for: input), .turnEnd)
    }

    func testStopHookSuccessOutputIsValidJSON() throws {
        let input = HookInput(eventName: "Stop", payload: [:])
        let output = try XCTUnwrap(CodexHookMapper.successStdoutData(for: input))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: output) as? [String: Any])

        XCTAssertEqual(object["continue"] as? Bool, true)
    }

    func testSubagentStopHookSuccessOutputIsValidJSON() throws {
        let input = HookInput(eventName: "SubagentStop", payload: [:])
        let output = try XCTUnwrap(CodexHookMapper.successStdoutData(for: input))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: output) as? [String: Any])

        XCTAssertEqual(object["continue"] as? Bool, true)
    }

    func testNonStopHookSuccessOutputIsEmpty() {
        XCTAssertNil(CodexHookMapper.successStdoutData(for: HookInput(eventName: "PreToolUse", payload: [:])))
        XCTAssertNil(CodexHookMapper.successStdoutData(for: HookInput(eventName: "PostToolUse", payload: [:])))
        XCTAssertNil(CodexHookMapper.successStdoutData(for: HookInput(eventName: "UserPromptSubmit", payload: [:])))
    }

    func testFailedPayloadMapsToBlocked() {
        let input = HookInput(eventName: "PostToolUse", payload: ["status": "failed"])

        XCTAssertEqual(CodexHookMapper.chooseSignal(for: input), .blocked)
    }

    func testPromptTextContainingErrorDoesNotMapToBlocked() {
        let input = HookInput(eventName: "UserPromptSubmit", payload: ["prompt": "please fix this error"])

        XCTAssertEqual(CodexHookMapper.chooseSignal(for: input), .thinking)
    }

    func testSessionKeyFallsBackToCwd() {
        let input = HookInput(eventName: "Stop", payload: ["cwd": "/tmp/project"])

        XCTAssertEqual(CodexHookMapper.sessionKey(for: input, environment: [:]), "cwd:/tmp/project")
    }

    func testSessionKeyFallsBackToNestedCwd() {
        let input = HookInput(eventName: "Stop", payload: ["tool": ["workspace_dir": "/tmp/nested-project"]])

        XCTAssertEqual(CodexHookMapper.sessionKey(for: input, environment: [:]), "cwd:/tmp/nested-project")
    }

    func testWorkingDirectoryWritesFromPayloadCwd() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiSignalLightWorkingDirectoryTests-\(UUID().uuidString)", isDirectory: true)
        let store = SignalStateStore(
            stateFile: root.appendingPathComponent("state.json"),
            lockFile: root.appendingPathComponent("state.lock")
        )
        let input = HookInput(eventName: "PreToolUse", payload: ["cwd": "/tmp/project"])
        let workingDirectory = CodexHookMapper.workingDirectory(
            for: input,
            environment: [:],
            currentDirectory: "/"
        )

        let document = try store.applySessionSignal(
            sessionKey: CodexHookMapper.sessionKey(for: input, environment: [:]),
            signal: .working,
            eventName: input.eventName,
            workingDirectory: workingDirectory
        )

        XCTAssertEqual(document.sessions["cwd:/tmp/project"]?.workingDirectory, "/tmp/project")
    }

    func testWorkingDirectoryPersistsWithExplicitSessionID() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiSignalLightExplicitSessionDirectoryTests-\(UUID().uuidString)", isDirectory: true)
        let store = SignalStateStore(
            stateFile: root.appendingPathComponent("state.json"),
            lockFile: root.appendingPathComponent("state.lock")
        )
        let input = HookInput(
            eventName: "PreToolUse",
            payload: ["session_id": "session-1", "cwd": "/tmp/project"]
        )

        let document = try store.applySessionSignal(
            sessionKey: CodexHookMapper.sessionKey(for: input, environment: [:]),
            signal: .working,
            eventName: input.eventName,
            workingDirectory: CodexHookMapper.workingDirectory(for: input, environment: [:], currentDirectory: "/")
        )

        XCTAssertEqual(document.sessions["session-1"]?.workingDirectory, "/tmp/project")
    }

    func testWorkingDirectoryFindsNestedPayloadPath() {
        let input = HookInput(
            eventName: "PreToolUse",
            payload: ["tool": ["workspace_dir": "/tmp/nested-project"]]
        )

        XCTAssertEqual(
            CodexHookMapper.workingDirectory(for: input, environment: [:], currentDirectory: "/"),
            "/tmp/nested-project"
        )
    }

    func testLegacyCwdSessionKeyResolvesWorkingDirectory() {
        XCTAssertEqual(
            SessionRecord.workingDirectory(fromSessionKey: "cwd:/tmp/legacy-project"),
            "/tmp/legacy-project"
        )
    }

    func testSessionRecordDecodesWithoutWorkingDirectory() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiSignalLightLegacyStateDecodeTests-\(UUID().uuidString)", isDirectory: true)
        let stateFile = root.appendingPathComponent("state.json")
        let store = SignalStateStore(
            stateFile: stateFile,
            lockFile: root.appendingPathComponent("state.lock")
        )
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try """
        {
          "version": 1,
          "signal": "working",
          "sessions": {
            "cwd:/tmp/legacy-project": {
              "signal": "working",
              "updatedAt": 1,
              "eventName": "PreToolUse"
            }
          },
          "updatedAt": 1,
          "source": "hook"
        }
        """.write(to: stateFile, atomically: true, encoding: .utf8)

        let document = store.read()

        XCTAssertEqual(document.sessions["cwd:/tmp/legacy-project"]?.workingDirectory, nil)
        XCTAssertEqual(
            document.sessions["cwd:/tmp/legacy-project"]?.resolvedWorkingDirectory(sessionKey: "cwd:/tmp/legacy-project"),
            "/tmp/legacy-project"
        )
    }

    func testStateDirectoryPrefersAppGroupContainer() {
        let group = URL(fileURLWithPath: "/tmp/group-container", isDirectory: true)
        let appSupport = URL(fileURLWithPath: "/tmp/application-support", isDirectory: true)

        XCTAssertEqual(
            AppPaths.stateDirectory(environment: [:], appGroupContainer: group, applicationSupportDirectory: appSupport).path,
            "/tmp/group-container/Library/Application Support/AiSignalLight"
        )
    }

    func testStateDirectoryEnvironmentOverrideBeatsAppGroupContainer() {
        let group = URL(fileURLWithPath: "/tmp/group-container", isDirectory: true)
        let appSupport = URL(fileURLWithPath: "/tmp/application-support", isDirectory: true)

        XCTAssertEqual(
            AppPaths.stateDirectory(
                environment: ["AISIGNAL_STATE_DIR": "/tmp/custom-state"],
                appGroupContainer: group,
                applicationSupportDirectory: appSupport
            ).path,
            "/tmp/custom-state"
        )
    }

    func testTurnEndDoesNotClearRedAlert() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiSignalLightCoreTests-\(UUID().uuidString)", isDirectory: true)
        let store = SignalStateStore(
            stateFile: root.appendingPathComponent("state.json"),
            lockFile: root.appendingPathComponent("state.lock")
        )

        _ = try store.applySessionSignal(sessionKey: "a", signal: .permission, eventName: "PermissionRequest")
        let document = try store.applySessionSignal(sessionKey: "a", signal: .turnEnd, eventName: "Stop")

        XCTAssertEqual(document.signal, .permission)
        XCTAssertEqual(document.sessions["a"]?.signal, .permission)
    }

    func testCodexHookInstallMergesExistingHooksAndEnablesFeature() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiSignalLightHookTests-\(UUID().uuidString)", isDirectory: true)
        let hooksFile = root.appendingPathComponent(".codex/hooks.json")
        let configFile = root.appendingPathComponent(".codex/config.toml")
        let claudeFile = root.appendingPathComponent(".claude/settings.json")
        try FileManager.default.createDirectory(at: hooksFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try """
        {
          "hooks": {
            "PreToolUse": [
              {
                "hooks": [
                  {
                    "type": "command",
                    "command": "echo keep-me",
                    "timeout": 1
                  }
                ]
              }
            ]
          }
        }
        """.write(to: hooksFile, atomically: true, encoding: .utf8)
        try "model = \"test\"\n\n[features]\ncodex_hooks = false\n".write(to: configFile, atomically: true, encoding: .utf8)

        let installer = HookConfigurationInstaller(
            codexHooksFile: hooksFile,
            codexConfigFile: configFile,
            claudeSettingsFile: claudeFile
        )

        let status = try installer.installCodex(commandPrefix: "/tmp/aisignalctl")
        let hooksText = try String(contentsOf: hooksFile, encoding: .utf8)
        let configText = try String(contentsOf: configFile, encoding: .utf8)

        XCTAssertTrue(status.isInstalled)
        XCTAssertTrue(hooksText.contains("echo keep-me"))
        XCTAssertTrue(hooksText.contains("aisignalctl codex-hook PreToolUse"))
        XCTAssertTrue(hooksText.contains("aisignalctl codex-hook PermissionRequest"))
        XCTAssertTrue(configText.contains("hooks = true"))
        XCTAssertFalse(configText.contains("codex_hooks ="))
    }

    func testCodexHookInstallUpgradesHooksFalseAndRemovesDeprecatedFeature() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiSignalLightHookFeatureMigrationTests-\(UUID().uuidString)", isDirectory: true)
        let hooksFile = root.appendingPathComponent(".codex/hooks.json")
        let configFile = root.appendingPathComponent(".codex/config.toml")
        let claudeFile = root.appendingPathComponent(".claude/settings.json")
        try FileManager.default.createDirectory(at: hooksFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try """
        [features]
        hooks = false
        codex_hooks = true

        [model_providers.test]
        name = "keep-me"
        """.write(to: configFile, atomically: true, encoding: .utf8)

        let installer = HookConfigurationInstaller(
            codexHooksFile: hooksFile,
            codexConfigFile: configFile,
            claudeSettingsFile: claudeFile
        )

        let status = try installer.installCodex(commandPrefix: "/tmp/aisignalctl")
        let configText = try String(contentsOf: configFile, encoding: .utf8)

        XCTAssertTrue(status.isInstalled)
        XCTAssertTrue(configText.contains("hooks = true"))
        XCTAssertFalse(configText.contains("codex_hooks ="))
        XCTAssertTrue(configText.contains("[model_providers.test]"))
    }

    func testCodexHookStatusDetectsDisabledFeature() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiSignalLightHookDisabledTests-\(UUID().uuidString)", isDirectory: true)
        let hooksFile = root.appendingPathComponent(".codex/hooks.json")
        let configFile = root.appendingPathComponent(".codex/config.toml")
        let claudeFile = root.appendingPathComponent(".claude/settings.json")
        try FileManager.default.createDirectory(at: hooksFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try """
        {
          "hooks": {
            "SessionStart": [{"hooks": [{"type": "command", "command": "/tmp/aisignalctl codex-hook SessionStart"}], "matcher": ""}],
            "UserPromptSubmit": [{"hooks": [{"type": "command", "command": "/tmp/aisignalctl codex-hook UserPromptSubmit"}], "matcher": ""}],
            "PreToolUse": [{"hooks": [{"type": "command", "command": "/tmp/aisignalctl codex-hook PreToolUse"}], "matcher": ""}],
            "PostToolUse": [{"hooks": [{"type": "command", "command": "/tmp/aisignalctl codex-hook PostToolUse"}], "matcher": ""}],
            "PermissionRequest": [{"hooks": [{"type": "command", "command": "/tmp/aisignalctl codex-hook PermissionRequest"}], "matcher": ""}],
            "Stop": [{"hooks": [{"type": "command", "command": "/tmp/aisignalctl codex-hook Stop"}], "matcher": ""}],
            "SessionEnd": [{"hooks": [{"type": "command", "command": "/tmp/aisignalctl codex-hook SessionEnd"}], "matcher": ""}]
          }
        }
        """.write(to: hooksFile, atomically: true, encoding: .utf8)
        try "[features]\ncodex_hooks = false\n".write(to: configFile, atomically: true, encoding: .utf8)

        let installer = HookConfigurationInstaller(
            codexHooksFile: hooksFile,
            codexConfigFile: configFile,
            claudeSettingsFile: claudeFile
        )

        let status = installer.status(for: .codex, commandPrefix: "/tmp/aisignalctl")
        XCTAssertFalse(status.isInstalled)
        XCTAssertEqual(status.connectionState, .codexFeatureDisabled)
    }

    func testCodexHookStatusIgnoresDeprecatedFeatureKey() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiSignalLightDeprecatedHookFeatureTests-\(UUID().uuidString)", isDirectory: true)
        let hooksFile = root.appendingPathComponent(".codex/hooks.json")
        let configFile = root.appendingPathComponent(".codex/config.toml")
        let claudeFile = root.appendingPathComponent(".claude/settings.json")
        try writeInstalledCodexHooks(to: hooksFile)
        try "[features]\ncodex_hooks = true\n".write(to: configFile, atomically: true, encoding: .utf8)

        let installer = HookConfigurationInstaller(
            codexHooksFile: hooksFile,
            codexConfigFile: configFile,
            claudeSettingsFile: claudeFile
        )

        let status = installer.status(for: .codex, commandPrefix: "/tmp/aisignalctl")
        XCTAssertFalse(status.isInstalled)
        XCTAssertEqual(status.connectionState, .codexFeatureDisabled)
    }

    func testCodexHookRemoveRecognizesPreviousExternalCliPath() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiSignalLightHookMigrationTests-\(UUID().uuidString)", isDirectory: true)
        let hooksFile = root.appendingPathComponent(".codex/hooks.json")
        let configFile = root.appendingPathComponent(".codex/config.toml")
        let claudeFile = root.appendingPathComponent(".claude/settings.json")
        try FileManager.default.createDirectory(at: hooksFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try """
        {
          "hooks": {
            "PreToolUse": [
              {
                "hooks": [
                  {
                    "type": "command",
                    "command": "/old/dist/aisignalctl codex-hook PreToolUse",
                    "timeout": 5
                  },
                  {
                    "type": "command",
                    "command": "echo keep-me",
                    "timeout": 1
                  }
                ],
                "matcher": ""
              }
            ]
          }
        }
        """.write(to: hooksFile, atomically: true, encoding: .utf8)

        let installer = HookConfigurationInstaller(
            codexHooksFile: hooksFile,
            codexConfigFile: configFile,
            claudeSettingsFile: claudeFile
        )

        _ = try installer.installCodex(commandPrefix: "/Applications/AiSignalLight.app/Contents/MacOS/aisignalctl")
        let hooksText = try String(contentsOf: hooksFile, encoding: .utf8)
        XCTAssertFalse(hooksText.contains("/old/dist/aisignalctl codex-hook PreToolUse"))
        XCTAssertTrue(hooksText.contains("AiSignalLight.app"))
        XCTAssertTrue(hooksText.contains("codex-hook PreToolUse"))
        XCTAssertTrue(hooksText.contains("echo keep-me"))
    }

    func testClaudeHookInstallAndRemoveOnlyManagedCommands() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiSignalLightClaudeHookTests-\(UUID().uuidString)", isDirectory: true)
        let hooksFile = root.appendingPathComponent(".codex/hooks.json")
        let configFile = root.appendingPathComponent(".codex/config.toml")
        let claudeFile = root.appendingPathComponent(".claude/settings.json")
        try FileManager.default.createDirectory(at: claudeFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try """
        {
          "hooks": {
            "Stop": [
              {
                "hooks": [
                  {
                    "type": "command",
                    "command": "echo keep-me",
                    "timeout": 1
                  }
                ],
                "matcher": ""
              }
            ]
          }
        }
        """.write(to: claudeFile, atomically: true, encoding: .utf8)

        let installer = HookConfigurationInstaller(
            codexHooksFile: hooksFile,
            codexConfigFile: configFile,
            claudeSettingsFile: claudeFile
        )

        XCTAssertTrue(try installer.installClaude(commandPrefix: "/tmp/aisignalctl").isInstalled)
        var settingsText = try String(contentsOf: claudeFile, encoding: .utf8)
        XCTAssertTrue(settingsText.contains("echo keep-me"))
        XCTAssertTrue(settingsText.contains("aisignalctl codex-hook"))
        XCTAssertTrue(settingsText.contains("PostToolUseFailure"))

        XCTAssertFalse(try installer.removeClaude(commandPrefix: "/tmp/aisignalctl").isInstalled)
        settingsText = try String(contentsOf: claudeFile, encoding: .utf8)
        XCTAssertTrue(settingsText.contains("echo keep-me"))
        XCTAssertFalse(settingsText.contains("aisignalctl codex-hook"))
    }

    private func writeInstalledCodexHooks(to url: URL, commandPrefix: String = "/tmp/aisignalctl") throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let events = [
            "SessionStart",
            "UserPromptSubmit",
            "PreToolUse",
            "PostToolUse",
            "PermissionRequest",
            "Stop",
            "SessionEnd"
        ]
        let eventEntries = events.map { event in
            """
                "\(event)": [{"hooks": [{"type": "command", "command": "\(commandPrefix) codex-hook \(event)"}], "matcher": ""}]
            """
        }.joined(separator: ",\n")

        try """
        {
          "hooks": {
        \(eventEntries)
          }
        }
        """.write(to: url, atomically: true, encoding: .utf8)
    }
}
