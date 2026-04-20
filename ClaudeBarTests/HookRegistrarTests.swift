import XCTest
@testable import ClaudeBar

final class HookRegistrarTests: XCTestCase {

    func testHookURLGeneration() {
        let url = Constants.hookURL(port: 52429, event: "PostToolUse")
        XCTAssertEqual(url, "http://localhost:52429/hooks/PostToolUse")
    }

    func testAllHookEventsAreDefined() {
        let expected = [
            "PreToolUse", "PostToolUse", "PostToolUseFailure",
            "Stop", "Notification", "SessionStart", "SessionEnd",
            "UserPromptSubmit", "PermissionRequest",
            "SubagentStart", "SubagentStop",
            "TaskCompleted", "TeammateIdle",
            "PreCompact"
        ]
        XCTAssertEqual(Constants.hookEvents, expected)
        XCTAssertEqual(Constants.hookEvents.count, 14)
    }

    func testHookCommandGeneration() {
        let cmd = Constants.hookCommand(port: 52429, event: "PostToolUse")
        XCTAssertTrue(cmd.contains("curl"))
        XCTAssertTrue(cmd.contains("http://localhost:52429/hooks/PostToolUse"))
        XCTAssertTrue(cmd.contains("-d @-"))
    }

    func testLegacyEventsAreDefined() {
        XCTAssertEqual(Constants.legacyHookEvents, [
            "InstructionsLoaded", "ConfigChange",
            "WorktreeCreate", "WorktreeRemove"
        ])
    }

    func testPortRange() {
        XCTAssertEqual(Constants.portRange.lowerBound, 52429)
        XCTAssertEqual(Constants.portRange.upperBound, 52439)
    }

    func testDefaultPort() {
        XCTAssertEqual(Constants.defaultPort, 52429)
    }
}
