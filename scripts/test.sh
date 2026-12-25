#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TEST_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-test.XXXXXX")
DERIVED_DATA_PATH=${AETHERROUTE_DERIVED_DATA_PATH:-"$TEST_TEMP/DerivedData"}
cleanup() {
  find "$TEST_TEMP" -depth -delete 2>/dev/null || true
}
trap cleanup EXIT HUP INT TERM

"$ROOT/scripts/bootstrap.sh"
"$ROOT/scripts/test_signing_overrides.sh"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_engine_dependency_security.py"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_no_embedded_keys.py"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_page_retention.py"
sh "$ROOT/Tests/EngineDependencySecurity/run.sh"
"$ROOT/scripts/test_temporary_cleanup_guards.sh"
"$ROOT/scripts/test_external_profile_sanitizer.sh"
sh "$ROOT/Tests/EngineReconnect/run.sh"
sh "$ROOT/Tests/ProxyLatencyMeasurement/run.sh"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_network_switch_gate.py"
"$ROOT/scripts/test_signed_network_extension_guards.sh"
"$ROOT/Tests/SignedNEProbe/run.sh"
"$ROOT/scripts/test_app_termination_signal_guard.sh"
"$ROOT/scripts/test_signed_local_candidate_pipeline.sh"
"$ROOT/scripts/test_signed_network_extension_evidence.sh"
"$ROOT/scripts/test_postinstall_evidence.sh"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_installed_ne_performance_collector.py"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_app_store_project.py"
"$ROOT/scripts/test_promotion_pipeline.sh"
"$ROOT/scripts/test_notarized_test_candidate_pipeline.sh"
"$ROOT/scripts/test_ui_isolation_guards.sh"
"$ROOT/scripts/test_telemetry_observation_scope.sh"
"$ROOT/scripts/test_motion_guards.sh"
"$ROOT/scripts/test_mini_spinner_guard.sh"
"$ROOT/scripts/test_proxies_lazy_share_guard.sh"
"$ROOT/scripts/test_external_controller_app_guard.sh"
"$ROOT/scripts/test_ui_design_token_guards.sh"
"$ROOT/scripts/verify_ui_design_tokens.sh"
"$ROOT/scripts/test_packet_tunnel_autorelease_scope.sh"
"$ROOT/scripts/test_packet_tunnel_telemetry_buffer_reuse.sh"
"$ROOT/scripts/validation/test_correlate_vm_host_network_1434.sh"
"$ROOT/scripts/test_core_reproducibility_guards.sh"
"$ROOT/scripts/test_release_pipeline.sh"
sh "$ROOT/scripts/test_network_state_snapshot.sh"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_parallel_acceptance_policy.py"
"$ROOT/scripts/test_distribution_modes.sh"
"$ROOT/scripts/test_bundled_routing_license_coverage.sh"
"$ROOT/scripts/test_runtime_acceptance_regressions.sh"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_large_upload_gate.py"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_subscription_differential.py"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_protocol_lab.py"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_transparent_burst_gate.py"
"$ROOT/scripts/test_payload_manifest.sh"
"$ROOT/scripts/test_source_manifest.sh"
"$ROOT/scripts/test_vm_acceptance_priming.sh"
sh "$ROOT/Tests/QAAutomation/run.sh"
sh "$ROOT/Tests/ProfileRuntimeJSON/run.sh"
"$ROOT/scripts/test_vm_matrix_lifecycle.sh"
"$ROOT/scripts/test_isolated_soak_process_cleanup.sh"
sh "$ROOT/Tests/ConnectionRows/run.sh"
sh "$ROOT/Tests/MenuProxyNodeOrder/run.sh"
sh "$ROOT/Tests/ProxyPageNodeOrder/run.sh"
sh "$ROOT/Tests/TrafficHistory/run.sh"
sh "$ROOT/Tests/SystemExtensionActivation/run.sh"
sh "$ROOT/Tests/WindowVisibility/run.sh"
sh "$ROOT/Tests/RuntimeEnvironment/run.sh"
sh "$ROOT/Tests/SparkleAutoUpdateDebounce/run.sh"
sh "$ROOT/Tests/MenuBarIcon/run.sh"
sh "$ROOT/Tests/MenuBarTraffic/run.sh"
sh "$ROOT/Tests/Atmosphere/run.sh"
sh "$ROOT/Tests/InstrumentTruth/run.sh"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_ui_memory_soak.py"
sh "$ROOT/Tests/AllowLAN/run.sh"
sh "$ROOT/Tests/LiveLogPersistence/run.sh"
sh "$ROOT/Tests/MITMWorkbench/run.sh"
sh "$ROOT/Tests/RuleHitCount/run.sh"
sh "$ROOT/Tests/ShellTelemetryCoalescing/run.sh"
sh "$ROOT/Tests/DNSConnectionsLogsPerf/run.sh"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/Tests/RulesPagePerf/check_rules_perf_guards.py"
sh "$ROOT/Tests/ExternalProfileFileWatcher/run.sh"
sh "$ROOT/Tests/CLI/run.sh"
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_lock_continuity_probe.py"
"$ROOT/scripts/test_release_soak_evidence.sh"
"$ROOT/scripts/test_remote_arm64_guards.sh"
"$ROOT/scripts/test_soak_result_verifier.sh"
"$ROOT/scripts/test_soak_trend_verifier.sh"
"$ROOT/scripts/test_update_envelope.sh"
"$ROOT/scripts/test_distribution_staging.sh"
"$ROOT/scripts/test_distribution_web.sh"
"$ROOT/scripts/test_distribution_service.sh"
"$ROOT/scripts/test_dmg_upgrade_rollback.sh"
"$ROOT/scripts/verify_independent_distribution_boundary.sh"
"$ROOT/scripts/test_large_import_performance.sh"
"$ROOT/scripts/test_udp_integrity.sh"
"$ROOT/scripts/test_tcp_performance.sh"
"$ROOT/scripts/verify_app_icon.sh"
"$ROOT/scripts/verify_localizations.sh"
"$ROOT/scripts/verify_protocol_matrix.sh"
"$ROOT/scripts/test_protocol_interop_runner.sh"
"$ROOT/scripts/verify_transparent_proxy_metadata.sh" source
"$ROOT/scripts/verify_product_metadata.sh" source
"$ROOT/scripts/verify_licenses.sh" source

plutil -lint \
  "$ROOT/Config/AetherRoute.entitlements" \
  "$ROOT/Config/AetherRoutePacketTunnel.entitlements" \
  "$ROOT/Config/AetherRouteTransparentProxy.entitlements" \
  "$ROOT/Config/AetherRoute.DeveloperID.entitlements" \
  "$ROOT/Config/AetherRoutePacketTunnel.DeveloperID.entitlements" \
  "$ROOT/Config/AetherRouteTransparentProxy.DeveloperID.entitlements"
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.app-sandbox' \
  "$ROOT/Config/AetherRoute.entitlements")" = true
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.files.user-selected.read-write' \
  "$ROOT/Config/AetherRoute.entitlements")" = true
if /usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.files.user-selected.read-only' \
  "$ROOT/Config/AetherRoute.entitlements" >/dev/null 2>&1; then
  echo "Host must use one explicit read-write user-selected file entitlement" >&2
  exit 1
fi
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.app-sandbox' \
  "$ROOT/Config/AetherRoutePacketTunnel.entitlements")" = true
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.developer.networking.networkextension:0' \
  "$ROOT/Config/AetherRoute.entitlements")" = app-proxy-provider
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.developer.networking.networkextension:1' \
  "$ROOT/Config/AetherRoute.entitlements")" = packet-tunnel-provider
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.developer.networking.networkextension:0' \
  "$ROOT/Config/AetherRoutePacketTunnel.entitlements")" = packet-tunnel-provider
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.developer.networking.networkextension:0' \
  "$ROOT/Config/AetherRouteTransparentProxy.entitlements")" = app-proxy-provider
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.developer.networking.networkextension:0' \
  "$ROOT/Config/AetherRoute.DeveloperID.entitlements")" = \
  app-proxy-provider-systemextension
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.developer.networking.networkextension:1' \
  "$ROOT/Config/AetherRoute.DeveloperID.entitlements")" = \
  packet-tunnel-provider-systemextension
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.developer.networking.networkextension:0' \
  "$ROOT/Config/AetherRoutePacketTunnel.DeveloperID.entitlements")" = \
  packet-tunnel-provider-systemextension
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.developer.networking.networkextension:0' \
  "$ROOT/Config/AetherRouteTransparentProxy.DeveloperID.entitlements")" = \
  app-proxy-provider-systemextension
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.developer.system-extension.install' \
  "$ROOT/Config/AetherRoute.DeveloperID.entitlements")" = true
for ENTITLEMENTS in \
  "$ROOT/Config/AetherRoute.entitlements" \
  "$ROOT/Config/AetherRoutePacketTunnel.entitlements" \
  "$ROOT/Config/AetherRouteTransparentProxy.entitlements" \
  "$ROOT/Config/AetherRoute.DeveloperID.entitlements" \
  "$ROOT/Config/AetherRoutePacketTunnel.DeveloperID.entitlements" \
  "$ROOT/Config/AetherRouteTransparentProxy.DeveloperID.entitlements"
do
  test "$(/usr/libexec/PlistBuddy -c \
    'Print :keychain-access-groups:0' "$ENTITLEMENTS")" = \
    '$(AppIdentifierPrefix)$(AETHERROUTE_KEYCHAIN_GROUP_SUFFIX)'
done
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.application-groups:0' \
  "$ROOT/Config/AetherRouteTransparentProxy.entitlements")" = \
  '$(AETHERROUTE_APP_GROUP)'
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.network.client' \
  "$ROOT/Config/AetherRouteTransparentProxy.entitlements")" = true
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.network.server' \
  "$ROOT/Config/AetherRoutePacketTunnel.entitlements")" = true
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.network.server' \
  "$ROOT/Config/AetherRoutePacketTunnel.DeveloperID.entitlements")" = true
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.network.server' \
  "$ROOT/Config/AetherRouteTransparentProxy.entitlements")" = true
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.network.server' \
  "$ROOT/Config/AetherRouteTransparentProxy.DeveloperID.entitlements")" = true
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.network.server' \
  "$ROOT/Config/AetherRoute.entitlements")" = true
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.network.server' \
  "$ROOT/Config/AetherRoute.DeveloperID.entitlements")" = true

# Runs unit tests with -scheme AetherRouteUnitTests via test_product_build.sh
# Gate assertion: Performance measurement fixture escaped into the standard app build
AETHERROUTE_DERIVED_DATA_PATH="$DERIVED_DATA_PATH" "$ROOT/scripts/test_product_build.sh"
AETHERROUTE_PRODUCTS_DIR="$DERIVED_DATA_PATH/Build/Products/Debug" \
  AETHERROUTE_REQUIRE_SPARKLE=1 \
  sh "$ROOT/Tests/AetherRouteTests/run.sh"
"$ROOT/scripts/core_smoke.sh"
"$ROOT/scripts/core_smoke_direct.sh"
"$ROOT/scripts/test_local_proxy.sh"
"$ROOT/scripts/test_http_node_dial.sh"
"$ROOT/scripts/test_manual_nodes.sh"
"$ROOT/scripts/test_profile_override_cores.sh"
"$ROOT/scripts/test_protocol_input_compatibility.sh"
"$ROOT/scripts/test_plugin_obfs_subscription_gate.sh"
"$ROOT/scripts/test_recovery_and_subscription_compat_gate.sh"
