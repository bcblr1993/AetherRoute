#!/usr/bin/env python3
"""Regression & architecture guards for Rules page performance (v4.1.0)."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "Sources/AetherRouteApp"
KIT = ROOT / "Sources/AetherRouteKit"

failures = []

def check(cond, msg):
    if not cond:
        failures.append(msg)

rules_page = (APP / "RulesPageView.swift").read_text()
hit_store = (APP / "RuleHitCountStore.swift").read_text()
app_rules = (APP / "ApplicationRulesSection.swift").read_text()
phase2 = (KIT / "Phase2UXModels.swift").read_text()

# 1. RuleHitCountStore & RuleHitCountTracker must not use O(N) Array.removeFirst() eviction
check(".removeFirst()" not in hit_store,
      "RuleHitCountStore.swift must not use O(N) Array.removeFirst() eviction")
tracker_body = phase2.split("public struct RuleHitCountTracker")[1].split("// MARK: - Connections CSV")[0]
check(".removeFirst()" not in tracker_body,
      "RuleHitCountTracker in Phase2UXModels.swift must not use O(N) Array.removeFirst() eviction")

# 2. RuleHitCountStore must gate UI objectWillChange notifications on active Rules UI observation
check("@Published private(set) var statsByNormalizedRule" not in hit_store,
      "RuleHitCountStore.swift must not unconditionally @Publish statsByNormalizedRule while Rules page is hidden")
check("func setUIObserving(" in hit_store,
      "RuleHitCountStore.swift must expose setUIObserving(_:) to suppress hidden-page notifications")
check("RuleHitCountStore.shared.setUIObserving(" in rules_page,
      "RulesPageView.swift must drive RuleHitCountStore.shared.setUIObserving(pageActive)")

# 3. RuleHitCountBadge must not do string-interpolation + split normalization on every render
badge_body = rules_page.split("private struct RuleHitCountBadge: View")[1].split("private struct RuleRow: View")[0]
check('return "\\(rule.kind),\\(criteria)"' not in badge_body,
      "RuleHitCountBadge must not interpolate and split rule key strings on every render")
check("Equatable" in badge_body,
      "RuleHitCountBadge must isolate formatted badge/date rendering behind an Equatable leaf view")

# 4. RulesPageView must unmount the glass panel tree when !pageActive (flat resident
#    memory while keeping @State rule caches on RulesView), keep middle cards lazy,
#    keep profileRulesBlock outside the middle LazyVStack (no nested LazyVStack and
#    XCUITest landmarks visible before scrolling), and defer hit-count UI observation
#    activation through sectionTransitionCoalescer.
rules_body = rules_page.split("struct RulesView: View")[1].split("private func section<Content: View>")[0]
lazy_start = rules_body.find("LazyVStack(alignment: .leading, spacing: AetherVisual.sectionSpacing + AetherVisual.s1)")
check(lazy_start != -1, "RulesView must contain the middle LazyVStack")
check("if pageActive {" in rules_body,
      "RulesView must gate its heavy panel tree on pageActive so resident CALayer memory stays bounded")
if lazy_start != -1:
    lazy_block = rules_body[lazy_start:].split("if selectedSection == .profileRules")[0]
    check("profileRulesBlock(" not in lazy_block,
          "RulesView must not nest profileRulesBlock (which has its own LazyVStack) inside the middle LazyVStack")
check('sectionTransitionCoalescer.deferAction(key: "rules.hitCountObserve")' in rules_body,
      "RulesView must defer RuleHitCountStore.shared.setUIObserving(true) through sectionTransitionCoalescer")
check('sectionTransitionCoalescer.deferAction(key: "rules.mountProfileRules")' in rules_body,
      "RulesView must defer below-the-fold profileRulesBlock mount through sectionTransitionCoalescer on switch")
check("let activeProfileID: UUID?" in rules_page.split("private struct ProfileRulesSummarySignature")[1].split("private struct IndexedProfileRule")[0],
      "ProfileRulesSummarySignature must include activeProfileID")

# 5. RulesPageView must not attach .onChange(of: tunnel.activeProfileSummary) directly (deep Equatable on 10k rules)
check(".onChange(of: tunnel.activeProfileSummary)" not in rules_page,
      "RulesPageView must observe a lightweight O(1) summary signature instead of .onChange(of: tunnel.activeProfileSummary)")

# 6. RulesPageView.rebuildDisplayedProfileRules must filter action/kind without building IndexedProfileRule when search is empty
rebuild_body = rules_page.split("private func rebuildDisplayedProfileRules()")[1].split("private struct RuleKindFilterStrip")[0]
check("if trimmed.isEmpty" in rebuild_body,
      "rebuildDisplayedProfileRules must fast-path empty search text without building 10k IndexedProfileRule searchableText strings")

# 7. ApplicationRulesAddMenu must not observe @ObservedObject var telemetry directly in its menu-building view
menu_body = app_rules.split("private struct ApplicationRulesAddMenu: View")[1].split("private struct BinaryExecutableRuleSheet")[0]
check("@ObservedObject var telemetry" not in menu_body.split("var body: some View")[0],
      "ApplicationRulesAddMenu must not observe @ObservedObject var telemetry directly in its Menu view body")

if failures:
    for item in failures:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1)

print("PASS: All Rules page performance & architecture guards passed.")
