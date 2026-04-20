# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Development

```bash
# Generate Xcode project from project.yml (requires xcodegen)
xcodegen generate

# Build from command line
xcodebuild -project ClaudeBar.xcodeproj -scheme ClaudeBar -configuration Debug build

# Run tests
xcodebuild -project ClaudeBar.xcodeproj -scheme ClaudeBarTests -configuration Debug test

# Open in Xcode
open ClaudeBar.xcodeproj
```

The project uses **xcodegen** — edit `project.yml` for target/build settings changes, then regenerate. Do not edit `ClaudeBar.xcodeproj` directly.

## Architecture

ClaudeBar is a macOS menu bar app (LSUIElement, no dock icon) that monitors Claude Code sessions in real-time. Built with Swift 5.9, SwiftUI, macOS 14.0+, zero third-party dependencies.

### Data Flow — Three Parallel Pipelines

All three pipelines converge on `AppState` (the single `@Observable` state container), with all mutations serialized to MainActor:

1. **HTTP Hook Server** (`HookHTTPServer`) — Event-driven, immediate. Listens on localhost:52429-52439 via `NWListener`. Receives POST requests from Claude Code hooks, decodes `HookEvent` JSON, updates sessions and activity feed. Always returns HTTP 200 to never block Claude.

2. **Process Monitor** (`ProcessMonitor`) — Polling every 5s. Runs `ps aux` + `lsof` to discover Claude processes and their working directories. Acts as fallback when hooks aren't registered.

3. **File Watcher** (`FileWatcher`) — FSEvents-based. Monitors `~/.claude/` for `stats-cache.json` changes to update usage statistics.

### Key Relationships

- `ClaudeBarApp` (entry point) → creates `AppState` + starts all services
- `AppState` → owns all app state: sessions dict, activity feed (capped at 500), daily stats, UI state
- `HookRegistrar` → manages hook entries in `~/.claude/settings.json` (registers/deregisters ClaudeBar's HTTP hooks for 7 event types)
- `StatsReader` → parses `~/.claude/stats-cache.json` for historical usage data

### Concurrency Model

Services are `@unchecked Sendable` with manual thread safety via DispatchQueues. Background work uses `Task.detached`. All `AppState` mutations dispatch to main thread via `DispatchQueue.main.async` or `MainActor.run`.

### Constants

All tunable values (ports, intervals, file paths, dimensions) are centralized in `Constants.swift`.

### Views

Tab-based MenuBarExtra popover: Sessions → Activity → Stats → Settings. Pure SwiftUI with no ViewControllers. Reusable components live in `Views/Components/`.
