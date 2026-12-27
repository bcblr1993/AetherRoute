#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TEST_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-test.XXXXXX")
DERIVED_DATA_PATH=${AETHERROUTE_DERIVED_DATA_PATH:-"$TEST_TEMP/DerivedData"}
RELEASE_DERIVED_DATA_PATH=${AETHERROUTE_RELEASE_DERIVED_DATA_PATH:-"$TEST_TEMP/DerivedData-Release"}
LOG_DIR="$TEST_TEMP/logs"
mkdir -p "$LOG_DIR"

ACTIVE_PIDS=
cleanup() {
  set +e
  for pid in $ACTIVE_PIDS; do
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      kill -TERM "$pid" 2>/dev/null || true
    fi
  done
  find "$TEST_TEMP" -depth -delete 2>/dev/null || true
}
trap cleanup EXIT HUP INT TERM

default_jobs() {
  cpus=$(sysctl -n hw.ncpu 2>/dev/null || echo 4)
  case "$cpus" in
    ''|*[!0-9]*|0) cpus=4 ;;
  esac
  if [ "$cpus" -gt 6 ]; then
    echo 6
  else
    echo "$cpus"
  fi
}

TEST_JOBS=${AETHERROUTE_TEST_JOBS:-$(default_jobs)}
case "$TEST_JOBS" in
  ''|*[!0-9]*|0)
    echo "AETHERROUTE_TEST_JOBS must be a positive integer: $TEST_JOBS" >&2
    exit 1
    ;;
esac

JOB_INDEX=0
BATCH_IDS=
BATCH_NAMES=
BATCH_PIDS=
BATCH_FAIL=0

flush_batch() {
  [ -n "$BATCH_PIDS" ] || return 0
  idx=1
  for pid in $BATCH_PIDS; do
    job_id=$(printf '%s\n' "$BATCH_IDS" | sed -n "${idx}p")
    job_name=$(printf '%s\n' "$BATCH_NAMES" | sed -n "${idx}p")
    if wait "$pid"; then
      cat "$LOG_DIR/$job_id.log"
    else
      echo "FAIL [$job_name]" >&2
      cat "$LOG_DIR/$job_id.log" >&2
      BATCH_FAIL=1
    fi
    idx=$((idx + 1))
  done
  ACTIVE_PIDS=
  BATCH_IDS=
  BATCH_NAMES=
  BATCH_PIDS=
  if [ "$BATCH_FAIL" -ne 0 ]; then
    exit 1
  fi
}

enqueue_job() {
  max_jobs=$1
  name=$2
  shift 2
  JOB_INDEX=$((JOB_INDEX + 1))
  job_id=$JOB_INDEX
  if [ "$max_jobs" -eq 1 ]; then
    "$@"
    return 0
  fi
  (
    "$@"
  ) >"$LOG_DIR/$job_id.log" 2>&1 &
  pid=$!
  ACTIVE_PIDS="$ACTIVE_PIDS $pid"
  BATCH_PIDS="$BATCH_PIDS $pid"
  if [ -z "$BATCH_IDS" ]; then
    BATCH_IDS="$job_id"
    BATCH_NAMES="$name"
  else
    BATCH_IDS="$BATCH_IDS
$job_id"
    BATCH_NAMES="$BATCH_NAMES
$name"
  fi
  count=$(printf '%s\n' "$BATCH_PIDS" | wc -w | tr -d ' ')
  if [ "$count" -ge "$max_jobs" ]; then
    flush_batch
  fi
}

# Phase 1 (Serial): generate Xcode project once before parallel readers start.
"$ROOT/scripts/bootstrap.sh"
"$ROOT/scripts/test_signing_overrides.sh"

# Phase 2 (Parallel): self-contained unit, guard, and Swift-CLI suites.
enqueue_job "$TEST_JOBS" test_engine_dependency_security env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_engine_dependency_security.py"
enqueue_job "$TEST_JOBS" test_no_embedded_keys env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_no_embedded_keys.py"
enqueue_job "$TEST_JOBS" test_page_retention env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_page_retention.py"
enqueue_job "$TEST_JOBS" EngineDependencySecurity sh "$ROOT/Tests/EngineDependencySecurity/run.sh"
enqueue_job "$TEST_JOBS" test_temporary_cleanup_guards "$ROOT/scripts/test_temporary_cleanup_guards.sh"
enqueue_job "$TEST_JOBS" test_external_profile_sanitizer "$ROOT/scripts/test_external_profile_sanitizer.sh"
enqueue_job "$TEST_JOBS" EngineReconnect sh "$ROOT/Tests/EngineReconnect/run.sh"
enqueue_job "$TEST_JOBS" ProxyLatencyMeasurement sh "$ROOT/Tests/ProxyLatencyMeasurement/run.sh"
enqueue_job "$TEST_JOBS" test_network_switch_gate env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_network_switch_gate.py"
enqueue_job "$TEST_JOBS" test_signed_network_extension_guards "$ROOT/scripts/test_signed_network_extension_guards.sh"
enqueue_job "$TEST_JOBS" SignedNEProbe "$ROOT/Tests/SignedNEProbe/run.sh"
enqueue_job "$TEST_JOBS" test_app_termination_signal_guard "$ROOT/scripts/test_app_termination_signal_guard.sh"
enqueue_job "$TEST_JOBS" test_signed_local_candidate_pipeline "$ROOT/scripts/test_signed_local_candidate_pipeline.sh"
enqueue_job "$TEST_JOBS" test_signed_network_extension_evidence "$ROOT/scripts/test_signed_network_extension_evidence.sh"
enqueue_job "$TEST_JOBS" test_postinstall_evidence "$ROOT/scripts/test_postinstall_evidence.sh"
enqueue_job "$TEST_JOBS" test_installed_ne_performance_collector env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_installed_ne_performance_collector.py"
enqueue_job "$TEST_JOBS" test_app_store_project env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_app_store_project.py"
enqueue_job "$TEST_JOBS" test_promotion_pipeline "$ROOT/scripts/test_promotion_pipeline.sh"
enqueue_job "$TEST_JOBS" test_notarized_test_candidate_pipeline "$ROOT/scripts/test_notarized_test_candidate_pipeline.sh"
enqueue_job "$TEST_JOBS" test_ui_isolation_guards "$ROOT/scripts/test_ui_isolation_guards.sh"
enqueue_job "$TEST_JOBS" test_telemetry_observation_scope "$ROOT/scripts/test_telemetry_observation_scope.sh"
enqueue_job "$TEST_JOBS" test_motion_guards "$ROOT/scripts/test_motion_guards.sh"
enqueue_job "$TEST_JOBS" test_mini_spinner_guard "$ROOT/scripts/test_mini_spinner_guard.sh"
enqueue_job "$TEST_JOBS" test_proxies_lazy_share_guard "$ROOT/scripts/test_proxies_lazy_share_guard.sh"
enqueue_job "$TEST_JOBS" test_external_controller_app_guard "$ROOT/scripts/test_external_controller_app_guard.sh"
enqueue_job "$TEST_JOBS" test_ui_design_token_guards "$ROOT/scripts/test_ui_design_token_guards.sh"
enqueue_job "$TEST_JOBS" verify_ui_design_tokens "$ROOT/scripts/verify_ui_design_tokens.sh"
enqueue_job "$TEST_JOBS" test_packet_tunnel_autorelease_scope "$ROOT/scripts/test_packet_tunnel_autorelease_scope.sh"
enqueue_job "$TEST_JOBS" test_packet_tunnel_telemetry_buffer_reuse "$ROOT/scripts/test_packet_tunnel_telemetry_buffer_reuse.sh"
enqueue_job "$TEST_JOBS" test_correlate_vm_host_network_1434 "$ROOT/scripts/validation/test_correlate_vm_host_network_1434.sh"
enqueue_job "$TEST_JOBS" test_core_reproducibility_guards "$ROOT/scripts/test_core_reproducibility_guards.sh"
enqueue_job "$TEST_JOBS" test_release_pipeline "$ROOT/scripts/test_release_pipeline.sh"
enqueue_job "$TEST_JOBS" test_network_state_snapshot sh "$ROOT/scripts/test_network_state_snapshot.sh"
enqueue_job "$TEST_JOBS" test_parallel_acceptance_policy env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_parallel_acceptance_policy.py"
enqueue_job "$TEST_JOBS" test_distribution_modes "$ROOT/scripts/test_distribution_modes.sh"
enqueue_job "$TEST_JOBS" test_bundled_routing_license_coverage "$ROOT/scripts/test_bundled_routing_license_coverage.sh"
enqueue_job "$TEST_JOBS" test_runtime_acceptance_regressions "$ROOT/scripts/test_runtime_acceptance_regressions.sh"
enqueue_job "$TEST_JOBS" test_large_upload_gate env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_large_upload_gate.py"
enqueue_job "$TEST_JOBS" test_subscription_differential env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_subscription_differential.py"
enqueue_job "$TEST_JOBS" test_protocol_lab env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_protocol_lab.py"
enqueue_job "$TEST_JOBS" test_transparent_burst_gate env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_transparent_burst_gate.py"
enqueue_job "$TEST_JOBS" test_payload_manifest "$ROOT/scripts/test_payload_manifest.sh"
enqueue_job "$TEST_JOBS" test_source_manifest "$ROOT/scripts/test_source_manifest.sh"
enqueue_job "$TEST_JOBS" test_vm_acceptance_priming "$ROOT/scripts/test_vm_acceptance_priming.sh"
enqueue_job "$TEST_JOBS" QAAutomation sh "$ROOT/Tests/QAAutomation/run.sh"
enqueue_job "$TEST_JOBS" ProfileRuntimeJSON sh "$ROOT/Tests/ProfileRuntimeJSON/run.sh"
enqueue_job "$TEST_JOBS" test_vm_matrix_lifecycle "$ROOT/scripts/test_vm_matrix_lifecycle.sh"
enqueue_job "$TEST_JOBS" test_isolated_soak_process_cleanup "$ROOT/scripts/test_isolated_soak_process_cleanup.sh"
enqueue_job "$TEST_JOBS" ConnectionRows sh "$ROOT/Tests/ConnectionRows/run.sh"
enqueue_job "$TEST_JOBS" MenuProxyNodeOrder sh "$ROOT/Tests/MenuProxyNodeOrder/run.sh"
enqueue_job "$TEST_JOBS" ProxyPageNodeOrder sh "$ROOT/Tests/ProxyPageNodeOrder/run.sh"
enqueue_job "$TEST_JOBS" TrafficHistory sh "$ROOT/Tests/TrafficHistory/run.sh"
enqueue_job "$TEST_JOBS" SystemExtensionActivation sh "$ROOT/Tests/SystemExtensionActivation/run.sh"
enqueue_job "$TEST_JOBS" WindowVisibility sh "$ROOT/Tests/WindowVisibility/run.sh"
enqueue_job "$TEST_JOBS" RuntimeEnvironment sh "$ROOT/Tests/RuntimeEnvironment/run.sh"
enqueue_job "$TEST_JOBS" SparkleAutoUpdateDebounce sh "$ROOT/Tests/SparkleAutoUpdateDebounce/run.sh"
enqueue_job "$TEST_JOBS" MenuBarIcon sh "$ROOT/Tests/MenuBarIcon/run.sh"
enqueue_job "$TEST_JOBS" MenuBarTraffic sh "$ROOT/Tests/MenuBarTraffic/run.sh"
enqueue_job "$TEST_JOBS" Atmosphere sh "$ROOT/Tests/Atmosphere/run.sh"
enqueue_job "$TEST_JOBS" InstrumentTruth sh "$ROOT/Tests/InstrumentTruth/run.sh"
enqueue_job "$TEST_JOBS" test_ui_memory_soak env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_ui_memory_soak.py"
enqueue_job "$TEST_JOBS" AllowLAN sh "$ROOT/Tests/AllowLAN/run.sh"
enqueue_job "$TEST_JOBS" LiveLogPersistence sh "$ROOT/Tests/LiveLogPersistence/run.sh"
enqueue_job "$TEST_JOBS" MITMWorkbench sh "$ROOT/Tests/MITMWorkbench/run.sh"
enqueue_job "$TEST_JOBS" RuleHitCount sh "$ROOT/Tests/RuleHitCount/run.sh"
enqueue_job "$TEST_JOBS" ShellTelemetryCoalescing sh "$ROOT/Tests/ShellTelemetryCoalescing/run.sh"
enqueue_job "$TEST_JOBS" DNSConnectionsLogsPerf sh "$ROOT/Tests/DNSConnectionsLogsPerf/run.sh"
enqueue_job "$TEST_JOBS" check_rules_perf_guards env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/Tests/RulesPagePerf/check_rules_perf_guards.py"
enqueue_job "$TEST_JOBS" ExternalProfileFileWatcher sh "$ROOT/Tests/ExternalProfileFileWatcher/run.sh"
enqueue_job "$TEST_JOBS" CLI sh "$ROOT/Tests/CLI/run.sh"
enqueue_job "$TEST_JOBS" test_lock_continuity_probe env PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/test_lock_continuity_probe.py"
enqueue_job "$TEST_JOBS" test_release_soak_evidence "$ROOT/scripts/test_release_soak_evidence.sh"
enqueue_job "$TEST_JOBS" test_remote_arm64_guards "$ROOT/scripts/test_remote_arm64_guards.sh"
enqueue_job "$TEST_JOBS" test_soak_result_verifier "$ROOT/scripts/test_soak_result_verifier.sh"
enqueue_job "$TEST_JOBS" test_soak_trend_verifier "$ROOT/scripts/test_soak_trend_verifier.sh"
enqueue_job "$TEST_JOBS" test_update_envelope "$ROOT/scripts/test_update_envelope.sh"
enqueue_job "$TEST_JOBS" test_distribution_staging "$ROOT/scripts/test_distribution_staging.sh"
enqueue_job "$TEST_JOBS" test_distribution_web "$ROOT/scripts/test_distribution_web.sh"
enqueue_job "$TEST_JOBS" test_distribution_service "$ROOT/scripts/test_distribution_service.sh"
enqueue_job "$TEST_JOBS" verify_independent_distribution_boundary "$ROOT/scripts/verify_independent_distribution_boundary.sh"
enqueue_job "$TEST_JOBS" verify_app_icon "$ROOT/scripts/verify_app_icon.sh"
enqueue_job "$TEST_JOBS" verify_localizations "$ROOT/scripts/verify_localizations.sh"
enqueue_job "$TEST_JOBS" verify_protocol_matrix "$ROOT/scripts/verify_protocol_matrix.sh"
enqueue_job "$TEST_JOBS" test_protocol_interop_runner "$ROOT/scripts/test_protocol_interop_runner.sh"
enqueue_job "$TEST_JOBS" verify_transparent_proxy_metadata "$ROOT/scripts/verify_transparent_proxy_metadata.sh" source
enqueue_job "$TEST_JOBS" verify_product_metadata "$ROOT/scripts/verify_product_metadata.sh" source
enqueue_job "$TEST_JOBS" verify_licenses "$ROOT/scripts/verify_licenses.sh" source
flush_batch

# Phase 3 (Serial): entitlements, pure performance benchmarks, and shared-DerivedData Xcode builds.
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

"$ROOT/scripts/test_udp_integrity.sh"
"$ROOT/scripts/test_tcp_performance.sh"

AETHERROUTE_RELEASE_DERIVED_DATA_PATH="$RELEASE_DERIVED_DATA_PATH" \
  "$ROOT/scripts/test_dmg_upgrade_rollback.sh"
AETHERROUTE_SKIP_BOOTSTRAP=1 \
  AETHERROUTE_RELEASE_DERIVED_DATA_PATH="$RELEASE_DERIVED_DATA_PATH" \
  "$ROOT/scripts/test_large_import_performance.sh"

# Runs unit tests with -scheme AetherRouteUnitTests via test_product_build.sh
# Gate assertion: Performance measurement fixture escaped into the standard app build
AETHERROUTE_SKIP_BOOTSTRAP=1 \
  AETHERROUTE_DERIVED_DATA_PATH="$DERIVED_DATA_PATH" \
  AETHERROUTE_SOURCE_PACKAGES_SEED="$RELEASE_DERIVED_DATA_PATH/SourcePackages" \
  "$ROOT/scripts/test_product_build.sh"
AETHERROUTE_PRODUCTS_DIR="$DERIVED_DATA_PATH/Build/Products/Debug" \
  AETHERROUTE_REQUIRE_SPARKLE=1 \
  sh "$ROOT/Tests/AetherRouteTests/run.sh"

# Phase 4: core smoke benchmarks (serial) and independent protocol harnesses (parallel).
"$ROOT/scripts/core_smoke.sh"
"$ROOT/scripts/core_smoke_direct.sh"

CORE_JOBS=4
if [ "$TEST_JOBS" -lt "$CORE_JOBS" ]; then
  CORE_JOBS=$TEST_JOBS
fi
enqueue_job "$CORE_JOBS" test_local_proxy "$ROOT/scripts/test_local_proxy.sh"
enqueue_job "$CORE_JOBS" test_http_node_dial "$ROOT/scripts/test_http_node_dial.sh"
enqueue_job "$CORE_JOBS" test_manual_nodes "$ROOT/scripts/test_manual_nodes.sh"
enqueue_job "$CORE_JOBS" test_profile_override_cores "$ROOT/scripts/test_profile_override_cores.sh"
enqueue_job "$CORE_JOBS" test_protocol_input_compatibility "$ROOT/scripts/test_protocol_input_compatibility.sh"
enqueue_job "$CORE_JOBS" test_plugin_obfs_subscription_gate "$ROOT/scripts/test_plugin_obfs_subscription_gate.sh"
enqueue_job "$CORE_JOBS" test_recovery_and_subscription_compat_gate "$ROOT/scripts/test_recovery_and_subscription_compat_gate.sh"
flush_batch
