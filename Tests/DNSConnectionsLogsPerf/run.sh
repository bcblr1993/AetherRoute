#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TEST_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-dns-conn-logs-perf.XXXXXX")
trap 'find "$TEST_TEMP" -depth -delete 2>/dev/null || true' EXIT HUP INT TERM

KIT_DIR="${AETHERROUTE_KIT_CACHE_DIR:-$TEST_TEMP}"
mkdir -p "$KIT_DIR"
if [ ! -f "$KIT_DIR/libAetherRouteKit.dylib" ] || [ ! -f "$KIT_DIR/AetherRouteKit.swiftmodule" ]; then
  swiftc -Onone -num-threads 8 -swift-version 6 -warnings-as-errors -emit-library -emit-module \
    -module-name AetherRouteKit \
    "$ROOT/Sources/AetherRouteKit"/*.swift \
    -emit-module-path "$KIT_DIR/AetherRouteKit.swiftmodule" \
    -o "$KIT_DIR/libAetherRouteKit.dylib"
fi

swiftc -O -swift-version 6 -warnings-as-errors -parse-as-library \
  -I "$KIT_DIR" -L "$KIT_DIR" -lAetherRouteKit \
  -Xlinker -rpath -Xlinker "$KIT_DIR" \
  "$ROOT/Sources/AetherRouteApp/ConnectionTableItem.swift" \
  "$ROOT/Sources/AetherRouteApp/TunnelManager+DNSQueries.swift" \
  "$ROOT/Sources/AetherRouteApp/LiveLogCursor.swift" \
  "$ROOT/Sources/AetherRouteApp/LiveLogStore.swift" \
  "$ROOT/Tests/DNSConnectionsLogsPerf/main.swift" \
  -o "$TEST_TEMP/dns-conn-logs-perf"

"$TEST_TEMP/dns-conn-logs-perf"

# Structural regression guards for DNS, Connections, and Live Logs
python3 -I - "$ROOT/Sources/AetherRouteApp" <<'PY'
from pathlib import Path
import sys

app = Path(sys.argv[1])
dns = (app / "DNSPageView.swift").read_text()
conns = (app / "ConnectionsPageView.swift").read_text()
logs = (app / "LiveLogsPageView.swift").read_text()

errors = []

# 1. DNS: below-the-fold sections lazy, Tailscale monitor settled & shared queue, RecentDNSRefresh yields
if "LazyVStack(alignment: .leading, spacing: AetherVisual.sectionSpacing)" not in dns:
    errors.append("DNSPageView must lazily mount below-the-fold sections inside LazyVStack")
if "private static let tailscaleMonitorQueue" not in dns:
    errors.append("DNSPageView must reuse a static DispatchQueue for Tailscale NWPathMonitor")
recent_refresh = dns.split("private struct RecentDNSRefresh", 1)[1].split("private struct RecentDNSQueriesCard", 1)[0]
if "Task.sleep(" not in recent_refresh and "Task.yield()" not in recent_refresh:
    errors.append("DNSPageView RecentDNSRefresh must yield/settle before ingesting 2,000 connections on page switch")
recent_card = dns.split("private struct RecentDNSQueriesCard", 1)[1].split("private func filterPill(", 1)[0]
if "if pageActive" not in recent_card or "RecentDNSRefresh(telemetry: telemetry)" not in recent_card:
    errors.append("DNSPageView RecentDNSQueriesCard must mount RecentDNSRefresh only while pageActive")

# 2. Connections: preserve top chrome height while hidden, coalesce/defer table updates, skip clean refreshes, precompute distinctRules, O(distinct) outletCounts
if "topChromeHeight" not in conns:
    errors.append("ConnectionsPageView must preserve top chrome height when !pageActive to prevent NSTableView frame jumps")
if "scheduleRefreshRows" not in conns:
    errors.append("ConnectionsPageView must coalesce/defer ConnectionsListSection row refreshes out of synchronous SwiftUI/NSTableView passes")
if "rowsModel.needsRefresh(" not in conns:
    errors.append("ConnectionsPageView must skip scheduling refreshes when snapshot/filter inputs are unchanged")
if 'sectionTransitionCoalescer.deferAction(key: "connections.refresh")' not in conns:
    errors.append("ConnectionsPageView must defer dirty row refreshes through sectionTransitionCoalescer during section switches")
if "deferredTableSelectionBinding" not in conns or "Table(rows, selection: $drafts.selectedConnectionIDs)" in conns:
    errors.append("ConnectionsPageView must use deferredTableSelectionBinding so NSTableView delegate selection callbacks never synchronously re-enter ObservableObject updates")
strip_section = conns.split("private func connectionsSecondaryFilterStrip(", 1)[1].split("private func transportChip(", 1)[0]
if "Set(allConnections.lazy.map" in strip_section:
    errors.append("ConnectionsPageView connectionsSecondaryFilterStrip must not rescan 2,000 connections per render")
app_row_section = conns.split("struct ConnectionAppRow:", 1)[1].split("private struct ConnectionDestinationCell:", 1)[0]
if "private var outlets: [String]" in app_row_section:
    errors.append("ConnectionAppRow must track outletCounts dictionary rather than retaining an unbounded outlets array")

# 3. Logs: defaultScrollAnchor(.bottom), avoid eager scrollTo on mount, preformatted row display
if ".defaultScrollAnchor(.bottom)" not in logs:
    errors.append("LiveLogsPageView must use .defaultScrollAnchor(.bottom) so opening 2,000 logs is O(visible rows)")
log_row_section = logs.split("private func logRow(", 1)[1].split("private var footerBar:", 1)[0]
if "Self.timeFormatter.string(" in log_row_section or "LogSummary.text(" in log_row_section:
    errors.append("LiveLogsPageView logRow must use preformatted timestamp and summary instead of formatting inside body")

if errors:
    for err in errors:
        print(f"FAIL: {err}", file=sys.stderr)
    sys.exit(1)

print("Structural DNS/Connections/Logs perf guards passed!")
PY
