import Cocoa
import ApplicationServices
import Foundation

// MARK: - Accessibility Utilities

let claudeBundleId = "com.anthropic.claudefordesktop"

func axAttr(_ el: AXUIElement, _ name: String) -> AnyObject? {
    var val: AnyObject?
    if AXUIElementCopyAttributeValue(el, name as CFString, &val) == .success {
        return val
    }
    return nil
}

func axString(_ el: AXUIElement, _ name: String) -> String {
    return (axAttr(el, name) as? String) ?? ""
}

func axChildren(_ el: AXUIElement) -> [AXUIElement] {
    return (axAttr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? []
}

func cleanWebAreaTitle(_ raw: String) -> String {
    var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    for suffix in [" - Claude Code", " - Claude"] {
        if t.hasSuffix(suffix) {
            t = String(t.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
    return t
}

func cleanLinkTitle(_ link: AXUIElement) -> (clean: String, raw: String) {
    let rawTitle = axString(link, kAXTitleAttribute)
    let rawDesc = axString(link, kAXDescriptionAttribute)
    let raw = !rawTitle.isEmpty ? rawTitle : rawDesc

    // Sidebar session links usually contain an AXStaticText child with the clean title
    // (without trailing status badges like "未读回复" or "Unread reply").
    var queue: [(AXUIElement, Int)] = [(link, 0)]
    var firstStatic = ""
    while !queue.isEmpty {
        let (node, depth) = queue.removeFirst()
        if depth > 6 { continue }
        let role = axString(node, kAXRoleAttribute)
        if role == "AXStaticText" {
            let v = axString(node, kAXValueAttribute).trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty {
                firstStatic = v
                break
            }
        }
        for c in axChildren(node) {
            queue.append((c, depth + 1))
        }
    }

    let clean = !firstStatic.isEmpty ? firstStatic : raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return (clean, raw.trimmingCharacters(in: .whitespacesAndNewlines))
}

func getClaudeApp() -> (NSRunningApplication, AXUIElement)? {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: claudeBundleId)
    guard let app = apps.first else { return nil }
    let axApp = AXUIElementCreateApplication(app.processIdentifier)
    // Enable Chromium/Electron accessibility tree on demand (standard macOS AX attribute).
    AXUIElementSetAttributeValue(axApp, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    return (app, axApp)
}

func waitForWebArea(_ axApp: AXUIElement, timeout: TimeInterval = 2.0) -> (window: AXUIElement, webArea: AXUIElement, rawTitle: String)? {
    let deadline = Date().addingTimeInterval(timeout)
    while true {
        if let windows = axAttr(axApp, kAXWindowsAttribute) as? [AXUIElement] {
            for win in windows {
                if let found = findTitledWebArea(win) {
                    return (win, found.0, found.1)
                }
            }
        }
        if Date() >= deadline { return nil }
        Thread.sleep(forTimeInterval: 0.1)
    }
}

func findTitledWebArea(_ root: AXUIElement) -> (AXUIElement, String)? {
    var queue: [(AXUIElement, Int)] = [(root, 0)]
    var visited = 0
    var fallback: (AXUIElement, String)? = nil
    while !queue.isEmpty && visited < 400 {
        let (el, depth) = queue.removeFirst()
        visited += 1
        let role = axString(el, kAXRoleAttribute)
        if role == "AXWebArea" {
            let title = axString(el, kAXTitleAttribute).trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty {
                return (el, title)
            }
            if fallback == nil {
                fallback = (el, title)
            }
        }
        if depth < 14 {
            for c in axChildren(el) {
                queue.append((c, depth + 1))
            }
        }
    }
    return fallback
}

struct SessionLink {
    let title: String
    let rawTitle: String
    let element: AXUIElement
}

func findSidebarSessions(_ webArea: AXUIElement) -> [SessionLink] {
    var results: [SessionLink] = []
    var seen = Set<String>()
    var stack: [(AXUIElement, Int)] = [(webArea, 0)]
    var visited = 0

    while !stack.isEmpty && visited < 6000 {
        let (el, depth) = stack.removeLast()
        visited += 1
        let role = axString(el, kAXRoleAttribute)
        if role == "AXLink" {
            let (clean, raw) = cleanLinkTitle(el)
            // Filter out empty or navigation-only links
            if !clean.isEmpty && !seen.contains(clean) {
                seen.insert(clean)
                results.append(SessionLink(title: clean, rawTitle: raw, element: el))
            }
            continue
        }
        if depth < 26 {
            let children = axChildren(el)
            for c in children.reversed() {
                stack.append((c, depth + 1))
            }
        }
    }
    return results
}

func findComposer(_ webArea: AXUIElement) -> AXUIElement? {
    var candidates: [AXUIElement] = []
    var stack: [(AXUIElement, Int)] = [(webArea, 0)]
    var visited = 0

    while !stack.isEmpty && visited < 8000 {
        let (el, depth) = stack.removeLast()
        visited += 1
        let role = axString(el, kAXRoleAttribute)
        if role == "AXTextArea" {
            candidates.append(el)
        }
        if depth < 35 {
            let children = axChildren(el)
            for c in children.reversed() {
                stack.append((c, depth + 1))
            }
        }
    }

    // Prefer an AXTextArea whose title/description indicates a prompt composer
    for c in candidates {
        let meta = (axString(c, kAXTitleAttribute) + " " + axString(c, kAXDescriptionAttribute)).lowercased()
        if meta.contains("prompt") || meta.contains("提示") || meta.contains("message") || meta.contains("reply") || meta.contains("claude") {
            return c
        }
    }
    return candidates.last
}

func focusComposer(_ webArea: AXUIElement) -> Bool {
    guard let composer = findComposer(webArea) else { return false }
    let err = AXUIElementSetAttributeValue(composer, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    if err == .success { return true }
    // Fallback: AXPress on composer
    return AXUIElementPerformAction(composer, kAXPressAction as CFString) == .success
}

func titleMatches(_ title: String, query: String, exact: Bool) -> Bool {
    let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if exact {
        return t.caseInsensitiveCompare(q) == .orderedSame
    }
    return t.localizedCaseInsensitiveContains(q)
}

func printJSON(_ obj: [String: Any]) {
    if let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]),
       let s = String(data: data, encoding: .utf8) {
        print(s)
    }
}

// MARK: - CLI Entrypoint

let args = Array(CommandLine.arguments.dropFirst())
guard let cmd = args.first else {
    printJSON(["ok": false, "error": "missing_command"])
    exit(2)
}

if !AXIsProcessTrusted() {
    printJSON(["ok": false, "error": "accessibility_not_trusted"])
    exit(3)
}

guard let (_, axApp) = getClaudeApp() else {
    printJSON(["ok": false, "error": "claude_not_running"])
    exit(4)
}

func parseFlag(_ name: String) -> Bool {
    return args.contains(name)
}

func parseOption(_ name: String) -> String? {
    guard let idx = args.firstIndex(of: name), idx + 1 < args.count else { return nil }
    return args[idx + 1]
}

switch cmd {
case "current":
    guard let (_, webArea, rawTitle) = waitForWebArea(axApp, timeout: 2.0) else {
        printJSON(["ok": false, "error": "webarea_not_found"])
        exit(5)
    }
    let sessionTitle = cleanWebAreaTitle(rawTitle)
    let hasComposer = findComposer(webArea) != nil
    printJSON([
        "ok": true,
        "rawTitle": rawTitle,
        "sessionTitle": sessionTitle,
        "hasComposer": hasComposer
    ])

case "list":
    guard let (_, webArea, rawTitle) = waitForWebArea(axApp, timeout: 2.0) else {
        printJSON(["ok": false, "error": "webarea_not_found"])
        exit(5)
    }
    let current = cleanWebAreaTitle(rawTitle)
    let links = findSidebarSessions(webArea)
    let items: [[String: Any]] = links.map { s in
        [
            "title": s.title,
            "rawTitle": s.rawTitle,
            "active": !current.isEmpty && s.title == current
        ]
    }
    printJSON([
        "ok": true,
        "current": current,
        "sessions": items
    ])

case "select":
    guard args.count >= 2 else {
        printJSON(["ok": false, "error": "missing_query"])
        exit(2)
    }
    let query = args[1]
    let exact = parseFlag("--exact")
    let timeout = Double(parseOption("--timeout") ?? "3.5") ?? 3.5

    guard let (_, webArea, rawTitle) = waitForWebArea(axApp, timeout: 2.0) else {
        printJSON(["ok": false, "error": "webarea_not_found"])
        exit(5)
    }
    let current = cleanWebAreaTitle(rawTitle)

    // Already on the target session
    if titleMatches(current, query: query, exact: exact) {
        let focused = focusComposer(webArea)
        printJSON([
            "ok": true,
            "switched": false,
            "sessionTitle": current,
            "composerFocused": focused
        ])
        exit(0)
    }

    // Search sidebar links
    let links = findSidebarSessions(webArea)
    var matches = links.filter { titleMatches($0.title, query: query, exact: exact) }

    // If multiple substring matches exist, allow a unique exact match to disambiguate
    if matches.count > 1 && !exact {
        let exactMatches = matches.filter { titleMatches($0.title, query: query, exact: true) }
        if exactMatches.count == 1 {
            matches = exactMatches
        }
    }

    if matches.isEmpty {
        printJSON([
            "ok": false,
            "error": "session_not_found",
            "query": query,
            "current": current,
            "available": links.map { $0.title }
        ])
        exit(10)
    }

    if matches.count > 1 {
        printJSON([
            "ok": false,
            "error": "session_ambiguous",
            "query": query,
            "current": current,
            "matches": matches.map { $0.title }
        ])
        exit(11)
    }

    let target = matches[0]
    let pressErr = AXUIElementPerformAction(target.element, kAXPressAction as CFString)
    if pressErr != .success {
        printJSON([
            "ok": false,
            "error": "press_failed",
            "code": pressErr.rawValue,
            "target": target.title
        ])
        exit(12)
    }

    // Poll until AXWebArea title reflects the switched session (fail-closed!)
    let deadline = Date().addingTimeInterval(timeout)
    var verifiedTitle = ""
    var verifiedWebArea: AXUIElement? = nil
    while Date() < deadline {
        Thread.sleep(forTimeInterval: 0.12)
        if let (_, wa, rt) = waitForWebArea(axApp, timeout: 0.3) {
            let ct = cleanWebAreaTitle(rt)
            if titleMatches(ct, query: query, exact: exact) || ct == target.title {
                verifiedTitle = ct
                verifiedWebArea = wa
                break
            }
            verifiedTitle = ct
        }
    }

    guard let finalWA = verifiedWebArea else {
        printJSON([
            "ok": false,
            "error": "verify_failed",
            "query": query,
            "expected": target.title,
            "current": verifiedTitle
        ])
        exit(13)
    }

    // Wait briefly for the session's composer to mount, then focus it
    Thread.sleep(forTimeInterval: 0.2)
    let focused = focusComposer(finalWA)
    printJSON([
        "ok": true,
        "switched": true,
        "sessionTitle": verifiedTitle,
        "composerFocused": focused
    ])

case "focus-composer":
    let expected = parseOption("--expected")
    let exact = parseFlag("--exact")
    guard let (_, webArea, rawTitle) = waitForWebArea(axApp, timeout: 2.0) else {
        printJSON(["ok": false, "error": "webarea_not_found"])
        exit(5)
    }
    let current = cleanWebAreaTitle(rawTitle)
    if let exp = expected, !exp.isEmpty, !titleMatches(current, query: exp, exact: exact) {
        printJSON([
            "ok": false,
            "error": "session_mismatch",
            "expected": exp,
            "current": current
        ])
        exit(14)
    }
    let focused = focusComposer(webArea)
    printJSON([
        "ok": true,
        "sessionTitle": current,
        "composerFocused": focused
    ])

default:
    printJSON(["ok": false, "error": "unknown_command", "command": cmd])
    exit(2)
}
