#!/usr/bin/env swift
// wezterm-focus CLI — Diagnostic & testing tool for WeztermFocus SDK
//
// Usage:
//   wezterm-focus list                         List all panes
//   wezterm-focus focus --pane-id <ID>         Focus pane by ID
//   wezterm-focus focus --cwd <PATH>           Focus pane by CWD match
//   wezterm-focus focus --tty <TTY>            Focus pane by TTY
//   wezterm-focus focus --pid <PID>            Focus pane by PID (TTY + CWD)
//   wezterm-focus switch-workspace <SLOT>      Switch workspace (1-7)
//   wezterm-focus test                         Run diagnostic

import Foundation

let sdk = WeztermFocus(config: WeztermConfig(verbose: true))

// MARK: - Commands

func cmdList() {
    let panes = sdk.listPanes()
    if panes.isEmpty {
        print("[wezterm-focus] No panes found. Is WezTerm running?")
        return
    }

    let slots = sdk.workspaceSlots(from: panes)
    print("Found \(panes.count) panes across \(slots.count) workspaces\n")

    print("Workspace Slots:")
    for s in slots {
        let paneCount = panes.filter { $0.workspace == s.name }.count
        print("  CMD+CTRL+\(s.slot): \"\(s.name)\" (\(paneCount) panes)")
    }
    print()

    let header = "pane".padding(toLength: 6, withPad: " ", startingAt: 0)
        + "tab".padding(toLength: 6, withPad: " ", startingAt: 0)
        + "win".padding(toLength: 6, withPad: " ", startingAt: 0)
        + "workspace".padding(toLength: 22, withPad: " ", startingAt: 0)
        + "tty".padding(toLength: 16, withPad: " ", startingAt: 0)
        + "act".padding(toLength: 5, withPad: " ", startingAt: 0)
        + "cwd"
    print(header)
    print(String(repeating: "-", count: 110))

    for pane in panes.sorted(by: { ($0.workspace, $0.tab_id, $0.pane_id) < ($1.workspace, $1.tab_id, $1.pane_id) }) {
        let line = "\(pane.pane_id)".padding(toLength: 6, withPad: " ", startingAt: 0)
            + "\(pane.tab_id)".padding(toLength: 6, withPad: " ", startingAt: 0)
            + "\(pane.window_id)".padding(toLength: 6, withPad: " ", startingAt: 0)
            + pane.workspace.padding(toLength: 22, withPad: " ", startingAt: 0)
            + pane.tty_name.padding(toLength: 16, withPad: " ", startingAt: 0)
            + (pane.is_active ? "yes" : "no").padding(toLength: 5, withPad: " ", startingAt: 0)
            + pane.cwdPath
        print(line)
    }
}

func cmdFocus(paneId: Int?, cwd: String?, tty: String?, pid: Int32?) {
    let panes = sdk.listPanes()
    if panes.isEmpty {
        print("[error] No panes found. Is WezTerm running?")
        return
    }

    var target: WeztermPane?

    if let paneId = paneId {
        print("[match] Finding pane by ID: \(paneId)")
        target = panes.first { $0.pane_id == paneId }
        if target == nil {
            print("[error] No pane with id \(paneId)")
            return
        }
    } else if let pid = pid, let cwd = cwd {
        print("[match] Finding pane by PID \(pid) + CWD \(cwd)")
        target = sdk.findPane(forPID: pid, cwd: cwd, in: panes)
        if target == nil {
            print("[error] No pane matching pid=\(pid) cwd=\(cwd)")
            return
        }
    } else if let tty = tty {
        print("[match] Finding pane by TTY: \(tty)")
        target = sdk.findPane(byTTY: tty, in: panes)
        if target == nil {
            print("[error] No pane with tty \(tty)")
            return
        }
    } else if let cwd = cwd {
        print("[match] Finding pane by CWD: \(cwd)")
        target = sdk.findPane(byCWD: cwd, in: panes)
        if let t = target {
            print("[match] Best match: pane \(t.pane_id) (cwd: \(t.cwdPath))")
        } else {
            print("[error] No pane matching cwd \(cwd)")
            print("[info] Available CWDs:")
            for p in panes {
                print("  pane \(p.pane_id): \(p.cwdPath)")
            }
            return
        }
    } else {
        print("[error] Specify --pane-id, --cwd, --tty, or --pid + --cwd")
        return
    }

    let result = sdk.focus(pane: target!, allPanes: panes)
    print()
    print("=== Focus Result ===")
    for step in result.steps {
        print("  \(step.success ? "OK" : "FAIL"): \(step.name) — \(step.detail)")
    }
    print("  Overall: \(result.success ? "SUCCESS" : "FAILED")")
    if let err = result.error {
        print("  Error: \(err)")
    }
}

func cmdSwitchWorkspace(slot: Int) {
    print("[workspace] Switching to slot \(slot)...")
    let ok = sdk.switchWorkspace(slot: slot)
    print("[workspace] Result: \(ok ? "OK" : "FAILED")")
}

func cmdTest() {
    print("=== WezTerm Focus Diagnostic ===\n")

    // 1. Check CLI binary
    print("1. Checking WezTerm CLI...")
    if FileManager.default.isExecutableFile(atPath: sdk.config.cliPath) {
        print("   OK: \(sdk.config.cliPath)")
    } else {
        print("   FAIL: \(sdk.config.cliPath) not found")
        return
    }

    // 2. List panes
    print("\n2. Listing panes...")
    let panes = sdk.listPanes()
    print("   Found \(panes.count) panes")
    if panes.isEmpty {
        print("   FAIL: No panes")
        return
    }

    // 3. CWD parsing
    print("\n3. CWD parsing (first 3 panes)...")
    for pane in panes.prefix(3) {
        let exists = FileManager.default.fileExists(atPath: pane.cwdPath)
        print("   \(pane.pane_id): \(pane.cwdPath) [exists=\(exists)]")
    }

    // 4. Workspace slots
    print("\n4. Workspace slots...")
    let slots = sdk.workspaceSlots(from: panes)
    for s in slots {
        print("   \(s.slot): \"\(s.name)\"")
    }

    // 5. Mux-level activation
    print("\n5. Testing mux-level activation (pane \(panes[0].pane_id))...")
    let result = sdk.focus(pane: panes[0], allPanes: panes)
    for step in result.steps {
        print("   \(step.success ? "OK" : "FAIL"): \(step.name) — \(step.detail)")
    }

    print("\n=== Diagnostic complete ===")
}

// MARK: - Argument Parsing

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else {
    print("""
    wezterm-focus — WezTerm pane focus SDK & diagnostic tool

    Commands:
      list                         List all panes
      focus --pane-id <ID>         Focus pane by ID
      focus --cwd <PATH>           Focus pane by CWD match
      focus --tty <TTY>            Focus pane by TTY
      focus --pid <PID> --cwd <P>  Focus by PID + CWD
      switch-workspace <SLOT>      Switch workspace (1-7)
      test                         Run diagnostic
    """)
    exit(0)
}

switch command {
case "list":
    cmdList()

case "focus":
    var paneId: Int?
    var cwd: String?
    var tty: String?
    var pid: Int32?
    var i = 1
    while i < args.count {
        switch args[i] {
        case "--pane-id":
            i += 1; if i < args.count { paneId = Int(args[i]) }
        case "--cwd":
            i += 1; if i < args.count { cwd = args[i] }
        case "--tty":
            i += 1; if i < args.count { tty = args[i] }
        case "--pid":
            i += 1; if i < args.count { pid = Int32(args[i]) }
        default:
            break
        }
        i += 1
    }
    cmdFocus(paneId: paneId, cwd: cwd, tty: tty, pid: pid)

case "switch-workspace":
    if args.count > 1, let slot = Int(args[1]) {
        cmdSwitchWorkspace(slot: slot)
    } else {
        print("Usage: wezterm-focus switch-workspace <SLOT>")
    }

case "test":
    cmdTest()

default:
    print("Unknown command: \(command)")
    exit(1)
}
