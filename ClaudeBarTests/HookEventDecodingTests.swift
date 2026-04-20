import XCTest
@testable import ClaudeBar

final class HookEventDecodingTests: XCTestCase {

    // MARK: - Original Tests

    func testDecodePostToolUseEvent() throws {
        let json = """
        {
            "session_id": "abc123",
            "transcript_path": "~/.claude/projects/test/transcript.jsonl",
            "cwd": "/Users/cengo/my-project",
            "hook_event_name": "PostToolUse",
            "tool_name": "Bash",
            "tool_input": {"command": "npm test"},
            "permission_mode": "default"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.sessionId, "abc123")
        XCTAssertEqual(event.cwd, "/Users/cengo/my-project")
        XCTAssertEqual(event.hookEventName, "PostToolUse")
        XCTAssertEqual(event.toolName, "Bash")
        XCTAssertEqual(event.toolInput?["command"]?.stringValue, "npm test")
        XCTAssertEqual(event.permissionMode, "default")
    }

    func testDecodeSessionStartEvent() throws {
        let json = """
        {
            "session_id": "session-xyz",
            "cwd": "/Users/cengo/project",
            "hook_event_name": "SessionStart"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.sessionId, "session-xyz")
        XCTAssertEqual(event.hookEventName, "SessionStart")
        XCTAssertTrue(event.isSessionEvent)
        XCTAssertNil(event.toolName)
    }

    func testToolSummaryWithCommand() throws {
        let json = """
        {
            "session_id": "s1",
            "hook_event_name": "PostToolUse",
            "tool_name": "Bash",
            "tool_input": {"command": "git status"}
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.toolSummary, "Bash: git status")
        XCTAssertEqual(event.toolIcon, "terminal")
    }

    func testToolSummaryWithFilePath() throws {
        let json = """
        {
            "session_id": "s1",
            "hook_event_name": "PostToolUse",
            "tool_name": "Read",
            "tool_input": {"file_path": "/Users/cengo/project/src/main.swift"}
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.toolSummary, "Read: main.swift")
        XCTAssertEqual(event.toolIcon, "doc.text")
    }

    func testFailureEvent() throws {
        let json = """
        {
            "session_id": "s1",
            "hook_event_name": "PostToolUseFailure",
            "tool_name": "Bash",
            "tool_input": {"command": "invalid-command"}
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertTrue(event.isFailure)
        XCTAssertFalse(event.isSessionEvent)
    }

    func testDecodeWithMissingOptionalFields() throws {
        let json = """
        {
            "session_id": "minimal",
            "hook_event_name": "Stop"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.sessionId, "minimal")
        XCTAssertEqual(event.hookEventName, "Stop")
        XCTAssertNil(event.toolName)
        XCTAssertNil(event.cwd)
        XCTAssertNil(event.transcriptPath)
        XCTAssertNil(event.toolInput)
    }

    // MARK: - New Event Decoding Tests

    func testDecodeSessionStartWithModel() throws {
        let json = """
        {
            "session_id": "s-model",
            "cwd": "/project",
            "hook_event_name": "SessionStart",
            "source": "cli",
            "model": "claude-sonnet-4-20250514"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.hookEventName, "SessionStart")
        XCTAssertEqual(event.source, "cli")
        XCTAssertEqual(event.model, "claude-sonnet-4-20250514")
        XCTAssertTrue(event.isSessionEvent)
        XCTAssertFalse(event.isSubagentEvent)
        XCTAssertEqual(event.toolSummary, "Session started (claude-sonnet-4-20250514)")
        XCTAssertEqual(event.toolIcon, "play.circle")
    }

    func testDecodeUserPromptSubmit() throws {
        let json = """
        {
            "session_id": "s-prompt",
            "hook_event_name": "UserPromptSubmit",
            "prompt": "Fix the login bug",
            "is_interrupt": false
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.hookEventName, "UserPromptSubmit")
        XCTAssertEqual(event.prompt, "Fix the login bug")
        XCTAssertEqual(event.isInterrupt, false)
        XCTAssertTrue(event.isUserEvent)
        XCTAssertFalse(event.isSystemEvent)
        XCTAssertEqual(event.toolSummary, "Prompt: Fix the login bug")
        XCTAssertEqual(event.toolIcon, "text.bubble")
    }

    func testDecodeSubagentStart() throws {
        let json = """
        {
            "session_id": "s-agent",
            "hook_event_name": "SubagentStart",
            "agent_id": "agent-123",
            "agent_type": "codegen"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.hookEventName, "SubagentStart")
        XCTAssertEqual(event.agentId, "agent-123")
        XCTAssertEqual(event.agentType, "codegen")
        XCTAssertTrue(event.isSubagentEvent)
        XCTAssertEqual(event.toolSummary, "Subagent started: codegen")
        XCTAssertEqual(event.toolIcon, "arrow.triangle.branch")
    }

    func testDecodeTaskCompleted() throws {
        let json = """
        {
            "session_id": "s-task",
            "hook_event_name": "TaskCompleted",
            "task_id": "task-456",
            "task_subject": "Implement auth middleware"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.hookEventName, "TaskCompleted")
        XCTAssertEqual(event.taskId, "task-456")
        XCTAssertEqual(event.taskSubject, "Implement auth middleware")
        XCTAssertEqual(event.toolSummary, "Task done: Implement auth middleware")
    }

    func testDecodePostToolUseFailureWithError() throws {
        let json = """
        {
            "session_id": "s-fail",
            "hook_event_name": "PostToolUseFailure",
            "tool_name": "Bash",
            "tool_input": {"command": "rm -rf /"},
            "error": "Permission denied",
            "tool_use_id": "tu-789"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertTrue(event.isFailure)
        XCTAssertEqual(event.error, "Permission denied")
        XCTAssertEqual(event.toolUseId, "tu-789")
    }

    func testDecodeWorktreeCreate() throws {
        let json = """
        {
            "session_id": "s-wt",
            "hook_event_name": "WorktreeCreate",
            "worktree_path": "/Users/cengo/dev/my-project-wt"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.hookEventName, "WorktreeCreate")
        XCTAssertEqual(event.worktreePath, "/Users/cengo/dev/my-project-wt")
        XCTAssertTrue(event.isSystemEvent)
        XCTAssertEqual(event.toolSummary, "Worktree created: my-project-wt")
        XCTAssertEqual(event.toolIcon, "folder.badge.plus")
    }

    func testDecodeConfigChange() throws {
        let json = """
        {
            "session_id": "s-cfg",
            "hook_event_name": "ConfigChange",
            "name": "model",
            "trigger": "user"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.hookEventName, "ConfigChange")
        XCTAssertEqual(event.name, "model")
        XCTAssertEqual(event.trigger, "user")
        XCTAssertTrue(event.isSystemEvent)
        XCTAssertEqual(event.toolSummary, "Config changed: model")
        XCTAssertEqual(event.toolIcon, "gearshape")
    }

    func testDecodePreCompact() throws {
        let json = """
        {
            "session_id": "s-compact",
            "hook_event_name": "PreCompact"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.hookEventName, "PreCompact")
        XCTAssertTrue(event.isSystemEvent)
        XCTAssertEqual(event.toolSummary, "Compacting context")
        XCTAssertEqual(event.toolIcon, "arrow.down.right.and.arrow.up.left")
    }

    func testDecodeInstructionsLoaded() throws {
        let json = """
        {
            "session_id": "s-instr",
            "hook_event_name": "InstructionsLoaded",
            "file_path": "/Users/cengo/.claude/CLAUDE.md"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.hookEventName, "InstructionsLoaded")
        XCTAssertEqual(event.filePath, "/Users/cengo/.claude/CLAUDE.md")
        XCTAssertTrue(event.isSystemEvent)
        XCTAssertEqual(event.toolSummary, "Instructions: CLAUDE.md")
    }

    // MARK: - Backward Compatibility

    func testOldPayloadStillDecodes() throws {
        // Minimal old-style payload with only original fields
        let json = """
        {
            "session_id": "old-session",
            "transcript_path": "~/.claude/projects/test/t.jsonl",
            "cwd": "/tmp",
            "hook_event_name": "PostToolUse",
            "tool_name": "Bash",
            "tool_input": {"command": "echo hello"},
            "tool_result": "hello",
            "permission_mode": "default"
        }
        """

        let data = json.data(using: .utf8)!
        let event = try JSONDecoder().decode(HookEvent.self, from: data)

        XCTAssertEqual(event.sessionId, "old-session")
        XCTAssertEqual(event.toolName, "Bash")
        // New fields should all be nil
        XCTAssertNil(event.source)
        XCTAssertNil(event.model)
        XCTAssertNil(event.prompt)
        XCTAssertNil(event.agentId)
        XCTAssertNil(event.agentType)
        XCTAssertNil(event.error)
        XCTAssertNil(event.isInterrupt)
        XCTAssertNil(event.worktreePath)
    }

    // MARK: - Convenience Booleans

    func testConvenienceBooleans() throws {
        let events: [(String, Bool, Bool, Bool, Bool)] = [
            // (eventName, isSession, isSubagent, isUser, isSystem)
            ("SessionStart", true, false, false, false),
            ("SessionEnd", true, false, false, false),
            ("SubagentStart", false, true, false, false),
            ("SubagentStop", false, true, false, false),
            ("UserPromptSubmit", false, false, true, false),
            ("PermissionRequest", false, false, true, false),
            ("ConfigChange", false, false, false, true),
            ("WorktreeCreate", false, false, false, true),
            ("PreCompact", false, false, false, true),
            ("PostToolUse", false, false, false, false),
        ]

        for (name, session, subagent, user, system) in events {
            let json = """
            {"session_id": "test", "hook_event_name": "\(name)"}
            """
            let event = try JSONDecoder().decode(HookEvent.self, from: json.data(using: .utf8)!)
            XCTAssertEqual(event.isSessionEvent, session, "\(name).isSessionEvent")
            XCTAssertEqual(event.isSubagentEvent, subagent, "\(name).isSubagentEvent")
            XCTAssertEqual(event.isUserEvent, user, "\(name).isUserEvent")
            XCTAssertEqual(event.isSystemEvent, system, "\(name).isSystemEvent")
        }
    }
}
