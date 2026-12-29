#include "AetherRouteFlowABI.h"

int main(void) {
    aetherroute_flow_abi_v2_t v2 = {0};
    v2.struct_size = (uint32_t)sizeof(v2);
    if (aetherroute_flow_abi_load_v2(&v2) != 1) {
        return 1;
    }
    aetherroute_flow_abi_v3_t v3 = {0};
    v3.struct_size = (uint32_t)sizeof(v3);
    if (aetherroute_flow_abi_load_v3(&v3) != 1) {
        return 2;
    }
    if (v3.engine_set_routing_mode == NULL) {
        return 3;
    }
    aetherroute_flow_abi_v4_t v4 = {0};
    v4.struct_size = (uint32_t)sizeof(v4);
    if (aetherroute_flow_abi_load_v4(&v4) != 1) {
        return 4;
    }
    if (v4.selector_active_latency == NULL) {
        return 5;
    }
    aetherroute_flow_abi_v5_t v5 = {0};
    v5.struct_size = (uint32_t)sizeof(v5);
    if (aetherroute_flow_abi_load_v5(&v5) != 1) {
        return 6;
    }
    if (v5.v4.selector_active_latency == NULL
        || v5.tcp_create_v2 == NULL
        || v5.udp_create_v2 == NULL
        || v5.telemetry_snapshot_v2 == NULL) {
        return 7;
    }
    aetherroute_flow_abi_v6_t v6 = {0};
    v6.struct_size = (uint32_t)sizeof(v6);
    if (aetherroute_flow_abi_load_v6(&v6) != 1) {
        return 9;
    }
    if (v6.v5.telemetry_snapshot_v2 == NULL
        || v6.close_connections_v1 == NULL
        || v6.telemetry_snapshot_v3 == NULL) {
        return 10;
    }
    /* A caller built against a different table size is refused. */
    aetherroute_flow_abi_v5_t mismatched = {0};
    mismatched.struct_size = (uint32_t)sizeof(v4);
    if (aetherroute_flow_abi_load_v5(&mismatched) != 0) {
        return 8;
    }
    aetherroute_flow_abi_v6_t mismatched_v6 = {0};
    mismatched_v6.struct_size = (uint32_t)sizeof(v5);
    if (aetherroute_flow_abi_load_v6(&mismatched_v6) != 0) {
        return 11;
    }
    aetherroute_flow_abi_v7_t v7 = {0};
    v7.struct_size = (uint32_t)sizeof(v7);
    if (aetherroute_flow_abi_load_v7(&v7) != 1) {
        return 12;
    }
    if (v7.v6.telemetry_snapshot_v3 == NULL
        || v7.v6.close_connections_v1 == NULL
        || v7.telemetry_snapshot_v4 == NULL) {
        return 13;
    }
    aetherroute_flow_abi_v7_t mismatched_v7 = {0};
    mismatched_v7.struct_size = (uint32_t)sizeof(v6);
    if (aetherroute_flow_abi_load_v7(&mismatched_v7) != 0) {
        return 14;
    }
    aetherroute_flow_abi_v8_t v8 = {0};
    v8.struct_size = (uint32_t)sizeof(v8);
    if (aetherroute_flow_abi_load_v8(&v8) != 1) {
        return 15;
    }
    if (v8.v7.telemetry_snapshot_v4 == NULL
        || v8.v7.v6.close_connections_v1 == NULL
        || v8.reset_network_state_v1 == NULL) {
        return 16;
    }
    aetherroute_flow_abi_v8_t mismatched_v8 = {0};
    mismatched_v8.struct_size = (uint32_t)sizeof(v7);
    if (aetherroute_flow_abi_load_v8(&mismatched_v8) != 0) {
        return 17;
    }
    aetherroute_flow_abi_v9_t v9 = {0};
    v9.struct_size = (uint32_t)sizeof(v9);
    if (aetherroute_flow_abi_load_v9(&v9) != 1) {
        return 18;
    }
    if (v9.v8.reset_network_state_v1 == NULL
        || v9.reload_rules_v1 == NULL) {
        return 19;
    }
    aetherroute_flow_abi_v9_t mismatched_v9 = {0};
    mismatched_v9.struct_size = (uint32_t)sizeof(v8);
    if (aetherroute_flow_abi_load_v9(&mismatched_v9) != 0) {
        return 20;
    }

    aetherroute_flow_abi_v10_t v10 = {0};
    v10.struct_size = (uint32_t)sizeof(v10);
    if (aetherroute_flow_abi_load_v10(&v10) != 1) {
        return 21;
    }
    if (v10.v9.reload_rules_v1 == NULL
        || v10.set_mitm_config_v1 == NULL
        || v10.http_captures_v1 == NULL) {
        return 22;
    }
    aetherroute_flow_abi_v10_t mismatched_v10 = {0};
    mismatched_v10.struct_size = (uint32_t)sizeof(v9);
    if (aetherroute_flow_abi_load_v10(&mismatched_v10) != 0) {
        return 23;
    }

    aetherroute_flow_abi_v11_t v11 = {0};
    v11.struct_size = (uint32_t)sizeof(v11);
    if (aetherroute_flow_abi_load_v11(&v11) != 1) {
        return 24;
    }
    if (v11.v10.http_captures_v1 == NULL
        || v11.mitm_notifications_json_v1 == NULL
        || v11.dns_queries_json_v1 == NULL) {
        return 25;
    }
    aetherroute_flow_abi_v11_t mismatched_v11 = {0};
    mismatched_v11.struct_size = (uint32_t)sizeof(v10);
    if (aetherroute_flow_abi_load_v11(&mismatched_v11) != 0) {
        return 26;
    }

    aetherroute_flow_abi_v12_t v12 = {0};
    v12.struct_size = (uint32_t)sizeof(v12);
    if (aetherroute_flow_abi_load_v12(&v12) != 1) {
        return 27;
    }
    if (v12.v11.dns_queries_json_v1 == NULL
        || v12.engine_begin_shutdown_v1 == NULL) {
        return 28;
    }
    aetherroute_flow_abi_v12_t mismatched_v12 = {0};
    mismatched_v12.struct_size = (uint32_t)sizeof(v11);
    return aetherroute_flow_abi_load_v12(&mismatched_v12) == 0 ? 0 : 29;
}
