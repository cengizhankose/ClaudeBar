import XCTest
@testable import ClaudeBar

final class ProcessMonitorTests: XCTestCase {

    func testSessionCreation() {
        let session = ClaudeSession(pid: 1234, cwd: "/Users/cengo/project")

        XCTAssertEqual(session.pid, 1234)
        XCTAssertEqual(session.cwd, "/Users/cengo/project")
        XCTAssertEqual(session.projectName, "project")
        XCTAssertEqual(session.toolCallCount, 0)
        XCTAssertNil(session.currentTool)
        XCTAssertNil(session.modelName)
        XCTAssertNil(session.lastPrompt)
        XCTAssertEqual(session.subagentCount, 0)
    }

    func testSessionStatusRefresh() {
        var session = ClaudeSession(pid: 1234, cwd: "/tmp")
        session.status = .active
        session.lastActivity = Date().addingTimeInterval(-60) // 60 seconds ago
        session.refreshStatus()

        XCTAssertEqual(session.status, .idle)
        XCTAssertNil(session.currentTool)
    }

    func testSessionUpdateFromHook() throws {
        var session = ClaudeSession(pid: 1234, cwd: "/tmp")

        let json = """
        {
            "session_id": "hook-session",
            "cwd": "/Users/cengo/project",
            "hook_event_name": "PostToolUse",
            "tool_name": "Bash",
            "tool_input": {"command": "ls"}
        }
        """

        let event = try JSONDecoder().decode(HookEvent.self, from: json.data(using: .utf8)!)
        session.updateFromHook(event)

        XCTAssertEqual(session.sessionId, "hook-session")
        XCTAssertEqual(session.cwd, "/Users/cengo/project")
        XCTAssertEqual(session.status, .active)
        XCTAssertEqual(session.toolCallCount, 1)
        XCTAssertEqual(session.currentTool, "Bash")
    }

    func testProjectNameExtraction() {
        let session = ClaudeSession(pid: 1, cwd: "/Users/cengo/dev/my-awesome-project")
        XCTAssertEqual(session.projectName, "my-awesome-project")
    }

    func testActivityItemCreation() throws {
        let json = """
        {
            "session_id": "s1",
            "cwd": "/Users/cengo/project",
            "hook_event_name": "PostToolUse",
            "tool_name": "Bash",
            "tool_input": {"command": "npm test"}
        }
        """

        let event = try JSONDecoder().decode(HookEvent.self, from: json.data(using: .utf8)!)
        let item = ActivityItem(from: event, projectName: "project")

        XCTAssertEqual(item.sessionId, "s1")
        XCTAssertEqual(item.projectName, "project")
        XCTAssertEqual(item.toolName, "Bash")
        XCTAssertFalse(item.isFailure)
    }

    func testActivityFilterMatching() throws {
        let json = """
        {
            "session_id": "s1",
            "hook_event_name": "PostToolUse",
            "tool_name": "Bash",
            "tool_input": {"command": "echo hi"}
        }
        """
        let event = try JSONDecoder().decode(HookEvent.self, from: json.data(using: .utf8)!)
        let item = ActivityItem(from: event, projectName: "test")

        XCTAssertTrue(ActivityItem.Filter.all.matches(item))
        XCTAssertTrue(ActivityItem.Filter.bash.matches(item))
        XCTAssertFalse(ActivityItem.Filter.fileOps.matches(item))
        XCTAssertFalse(ActivityItem.Filter.web.matches(item))
    }

    func testDailyStatsDecoding() throws {
        let json = """
        {
            "version": 2,
            "lastComputedDate": "2026-03-08",
            "dailyActivity": [
                {
                    "date": "2026-03-08",
                    "messageCount": 100,
                    "sessionCount": 5,
                    "toolCallCount": 50
                }
            ]
        }
        """

        let cache = try JSONDecoder().decode(StatsCache.self, from: json.data(using: .utf8)!)
        XCTAssertEqual(cache.version, 2)
        XCTAssertEqual(cache.dailyActivity.count, 1)
        XCTAssertEqual(cache.dailyActivity[0].messageCount, 100)
        XCTAssertEqual(cache.dailyActivity[0].shortLabel, "Mar 8")
    }

    // MARK: - New Session Tracking Tests

    func testSessionModelNameFromSessionStart() throws {
        var session = ClaudeSession(pid: 100, cwd: "/project")

        let json = """
        {
            "session_id": "s-model",
            "hook_event_name": "SessionStart",
            "model": "claude-sonnet-4-20250514"
        }
        """
        let event = try JSONDecoder().decode(HookEvent.self, from: json.data(using: .utf8)!)
        session.updateFromHook(event)

        XCTAssertEqual(session.modelName, "claude-sonnet-4-20250514")
    }

    func testSessionMessageCountFromPrompt() throws {
        var session = ClaudeSession(pid: 100, cwd: "/project")
        XCTAssertEqual(session.messageCount, 0)

        let json = """
        {
            "session_id": "s-prompt",
            "hook_event_name": "UserPromptSubmit",
            "prompt": "Hello"
        }
        """
        let event = try JSONDecoder().decode(HookEvent.self, from: json.data(using: .utf8)!)

        session.updateFromHook(event)
        XCTAssertEqual(session.messageCount, 1)
        XCTAssertEqual(session.lastPrompt, "Hello")

        session.updateFromHook(event)
        XCTAssertEqual(session.messageCount, 2)
    }

    func testSessionSubagentTracking() throws {
        var session = ClaudeSession(pid: 100, cwd: "/project")
        XCTAssertEqual(session.subagentCount, 0)

        let startJson = """
        {"session_id": "s", "hook_event_name": "SubagentStart", "agent_id": "a1", "agent_type": "codegen"}
        """
        let startEvent = try JSONDecoder().decode(HookEvent.self, from: startJson.data(using: .utf8)!)

        session.updateFromHook(startEvent)
        XCTAssertEqual(session.subagentCount, 1)

        session.updateFromHook(startEvent)
        XCTAssertEqual(session.subagentCount, 2)

        let stopJson = """
        {"session_id": "s", "hook_event_name": "SubagentStop", "agent_id": "a1"}
        """
        let stopEvent = try JSONDecoder().decode(HookEvent.self, from: stopJson.data(using: .utf8)!)

        session.updateFromHook(stopEvent)
        XCTAssertEqual(session.subagentCount, 1)

        session.updateFromHook(stopEvent)
        XCTAssertEqual(session.subagentCount, 0)

        // Should not go below 0
        session.updateFromHook(stopEvent)
        XCTAssertEqual(session.subagentCount, 0)
    }

    // MARK: - New Filter Tests

    func testAgentsFilterMatching() throws {
        let subagentJson = """
        {"session_id": "s1", "hook_event_name": "SubagentStart", "agent_type": "codegen"}
        """
        let event = try JSONDecoder().decode(HookEvent.self, from: subagentJson.data(using: .utf8)!)
        let item = ActivityItem(from: event, projectName: "test")

        XCTAssertTrue(ActivityItem.Filter.agents.matches(item))
        XCTAssertFalse(ActivityItem.Filter.session.matches(item))
        XCTAssertFalse(ActivityItem.Filter.system.matches(item))
    }

    func testSystemFilterMatching() throws {
        let configJson = """
        {"session_id": "s1", "hook_event_name": "ConfigChange", "name": "model"}
        """
        let event = try JSONDecoder().decode(HookEvent.self, from: configJson.data(using: .utf8)!)
        let item = ActivityItem(from: event, projectName: "test")

        XCTAssertTrue(ActivityItem.Filter.system.matches(item))
        XCTAssertFalse(ActivityItem.Filter.agents.matches(item))
        XCTAssertFalse(ActivityItem.Filter.session.matches(item))
    }

    func testSessionFilterIncludesUserPrompt() throws {
        let promptJson = """
        {"session_id": "s1", "hook_event_name": "UserPromptSubmit", "prompt": "hello"}
        """
        let event = try JSONDecoder().decode(HookEvent.self, from: promptJson.data(using: .utf8)!)
        let item = ActivityItem(from: event, projectName: "test")

        XCTAssertTrue(ActivityItem.Filter.session.matches(item))
        XCTAssertFalse(ActivityItem.Filter.agents.matches(item))
    }

    func testSessionFilterIncludesPermissionRequest() throws {
        let permJson = """
        {"session_id": "s1", "hook_event_name": "PermissionRequest"}
        """
        let event = try JSONDecoder().decode(HookEvent.self, from: permJson.data(using: .utf8)!)
        let item = ActivityItem(from: event, projectName: "test")

        XCTAssertTrue(ActivityItem.Filter.session.matches(item))
    }
}
