import Foundation
import XCTest
@testable import AetherRouteKit

final class Phase2LiveLogsTests: XCTestCase {
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    func testRingBufferEvictsOldestEntriesAtCapacityAndFiltersByLevelModuleKeyword() {
        var buffer = LiveLogRingBuffer(capacity: 3)
        buffer.append(level: .debug, module: "dns", message: "resolve example.com")
        buffer.append(level: .info, module: "tunnel", message: "connected to HK-01")
        buffer.append(level: .warn, module: "rules", message: "rule fallback match")
        buffer.append(level: .error, module: "tunnel", message: "upstream handshake failed")

        XCTAssertEqual(buffer.count, 3)
        let all = buffer.snapshot()
        XCTAssertEqual(all.map(\.level), [.info, .warn, .error])
        XCTAssertEqual(all.first?.message, "connected to HK-01")

        let onlyErrors = buffer.filtered(level: .error, module: nil, query: "")
        XCTAssertEqual(onlyErrors.count, 1)
        XCTAssertEqual(onlyErrors.first?.module, "tunnel")

        let tunnelOnly = buffer.filtered(level: nil, module: "tunnel", query: "handshake")
        XCTAssertEqual(tunnelOnly.count, 1)
        XCTAssertEqual(tunnelOnly.first?.level, .error)

        let exported = LiveLogRingBuffer.exportText(entries: all)
        XCTAssertTrue(exported.contains("[INFO]"))
        XCTAssertTrue(exported.contains("[WARN]"))
        XCTAssertTrue(exported.contains("[ERROR]"))
        XCTAssertTrue(exported.contains("upstream handshake failed"))

        buffer.clear()
        XCTAssertEqual(buffer.count, 0)
    }

    func testLiveLogParserExtractsSeverityAndModuleFromDiagnosticLines() {
        let parsedWarn = LiveLogParser.parseLine(
            "2026-12-06T09:00:00Z [WARN] [dns] fallback resolver timed out",
            defaultModule: "app"
        )
        XCTAssertEqual(parsedWarn?.level, .warn)
        XCTAssertEqual(parsedWarn?.module, "dns")
        XCTAssertTrue(parsedWarn?.message.contains("fallback resolver timed out") == true)

        let parsedErr = LiveLogParser.parseLine(
            "stage=providerMessage failed error=timeout",
            defaultModule: "transparent-proxy"
        )
        XCTAssertEqual(parsedErr?.level, .error)
        XCTAssertEqual(parsedErr?.module, "transparent-proxy")
    }

    func testLogsPageIsWiredInSidebarAndIsolatedFromTunnelManager() throws {
        let contentView = try String(
            contentsOf: repoRoot.appendingPathComponent("Sources/AetherRouteApp/ContentView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(contentView.contains("case logs"), "AppSection must include .logs")
        XCTAssertTrue(contentView.contains("LiveLogsPageView"), "ContentView must render LiveLogsPageView")

        let tunnelManager = try String(
            contentsOf: repoRoot.appendingPathComponent("Sources/AetherRouteApp/TunnelManager.swift"),
            encoding: .utf8
        )
        XCTAssertFalse(
            tunnelManager.contains("@Published var liveLogs"),
            "Live logs MUST NOT be a @Published property on TunnelManager to protect UI performance budget"
        )
    }
}
