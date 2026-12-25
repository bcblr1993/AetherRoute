// Run only inside the logged-in test VM, against its isolated review fixture.
// Never send global input. AX output is limited to identifiers and assertions.
import Cocoa

func fail(_ reason: String) -> Never {
    print("FAIL: \(reason)")
    exit(1)
}

guard CommandLine.arguments.count == 2, let pid = Int32(CommandLine.arguments[1]),
      let app = NSRunningApplication(processIdentifier: pid),
      app.bundleIdentifier == "com.aetherroute.desktop.ui-review",
      let url = app.bundleURL?.resolvingSymlinksInPath(),
      url.path.hasPrefix("/private/tmp/aetherroute-ui-tests.") || url.path.hasPrefix("/tmp/aetherroute-ui-tests."),
      AXIsProcessTrusted(), CGPreflightPostEventAccess() else {
    fail("Expected isolated UI review process and authorized VM accessibility session")
}
let target = AXUIElementCreateApplication(pid)

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var result: CFTypeRef?
    AXUIElementCopyAttributeValue(element, name as CFString, &result)
    return result
}

func find(_ id: String, in node: AXUIElement, depth: Int = 0) -> AXUIElement? {
    if attribute(node, "AXIdentifier") as? String == id { return node }
    guard depth < 40 else { return nil }
    for child in attribute(node, "AXChildren") as? [AXUIElement] ?? [] {
        if let result = find(id, in: child, depth: depth + 1) { return result }
    }
    return nil
}

func waitFor(_ description: String, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(5)
    repeat {
        if condition() { return }
        usleep(100_000)
    } while Date() < deadline
    fail(description)
}

func send(_ code: CGKeyCode, command: Bool = false) {
    guard !app.isTerminated else { fail("Review process exited") }
    for down in [true, false] {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
        else { fail("Unable to create key event") }
        event.flags = command ? .maskCommand : []
        event.postToPid(pid)
    }
    usleep(250_000)
}

func expectField(_ id: String, length: Int) {
    waitFor("\(id) should be focused and contain \(length) characters") {
        guard let field = attribute(target, "AXFocusedUIElement") else { return false }
        let node = field as! AXUIElement
        return attribute(node, "AXIdentifier") as? String == id
            && attribute(node, "AXRole") as? String == "AXTextField"
            && (attribute(node, "AXValue") as? String)?.count == length
    }
}

waitFor("Rules fixture did not open") { find("rule-test-field", in: target) != nil }
send(48) // Tab
expectField("rule-test-field", length: 0)
send(7) // x
expectField("rule-test-field", length: 1)
send(26, command: true) // Command-7
waitFor("Inactive rules must leave the accessibility tree") {
    find("live-logs-search", in: target) != nil && find("rule-test-field", in: target) == nil
}
send(48)
expectField("live-logs-search", length: 0)
send(7)
expectField("live-logs-search", length: 1)
send(53) // Escape
expectField("live-logs-search", length: 0)
send(23, command: true) // Command-5
waitFor("Inactive logs must leave the accessibility tree") {
    find("rule-test-field", in: target) != nil && find("live-logs-search", in: target) == nil
}
print("PASS: Tab, typing, Escape, keyboard navigation and hidden pages")

func toggleSidebar() {
    guard let toggle = find("toggle-page-sidebar", in: target),
          AXUIElementPerformAction(toggle, "AXPress" as CFString) == .success else {
        fail("Sidebar toggle unavailable")
    }
}
if #available(macOS 27, *) {
    waitFor("Sidebar not found") { find("primary-navigation-rules", in: target) != nil }
    toggleSidebar()
    waitFor("Sidebar did not collapse") { find("primary-navigation-rules", in: target) == nil }
    toggleSidebar()
    waitFor("Sidebar did not return") { find("primary-navigation-rules", in: target) != nil }
    print("PASS: sidebar hidden and restored")
}
