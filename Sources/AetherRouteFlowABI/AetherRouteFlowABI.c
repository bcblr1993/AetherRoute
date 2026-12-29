#include "AetherRouteFlowABI.h"

#include <string.h>

extern int32_t clash_flow_engine_create(
    const uint8_t *,
    size_t,
    const uint8_t *,
    size_t,
    const clash_flow_engine_options_v1_t *,
    clash_flow_engine_t **
);
extern int32_t clash_flow_engine_begin_shutdown_v1(
    clash_flow_engine_t *
);
extern int32_t clash_flow_engine_destroy(
    clash_flow_engine_t *
);
extern int32_t clash_flow_engine_set_routing_mode_v1(
    clash_flow_engine_t *,
    int32_t
);
extern int32_t clash_flow_selector_snapshot_v1(
    clash_flow_engine_t *,
    const uint8_t *,
    size_t,
    uint8_t *,
    size_t,
    size_t *
);
extern int32_t clash_flow_selector_select_v1(
    clash_flow_engine_t *,
    const uint8_t *,
    size_t,
    const uint8_t *,
    size_t
);
extern int32_t clash_flow_selector_latency_v1(
    clash_flow_engine_t *,
    const uint8_t *,
    size_t,
    const uint8_t *,
    size_t,
    uint32_t,
    uint8_t *,
    size_t,
    size_t *
);
extern int32_t clash_flow_selector_active_latency_v1(
    clash_flow_engine_t *,
    const uint8_t *,
    size_t,
    const uint8_t *,
    size_t,
    uint32_t,
    uint8_t *,
    size_t,
    size_t *
);
extern int32_t clash_flow_telemetry_snapshot_v1(
    clash_flow_engine_t *,
    uint32_t,
    uint8_t *,
    size_t,
    size_t *
);
extern int32_t clash_flow_tcp_create(
    clash_flow_engine_t *,
    const uint8_t *,
    size_t,
    const uint8_t *,
    size_t,
    clash_flow_t **
);
extern int32_t clash_flow_udp_create(
    clash_flow_engine_t *,
    const uint8_t *,
    size_t,
    clash_flow_t **
);
extern int32_t clash_flow_telemetry_snapshot_v2(
    clash_flow_engine_t *,
    uint32_t,
    uint8_t *,
    size_t,
    size_t *
);
extern int32_t clash_flow_telemetry_snapshot_v3(
    clash_flow_engine_t *,
    uint32_t,
    uint8_t *,
    size_t,
    size_t *
);
extern int32_t clash_flow_telemetry_snapshot_v4(
    clash_flow_engine_t *,
    uint32_t,
    uint8_t *,
    size_t,
    size_t *
);
extern int32_t clash_flow_engine_reset_network_state_v1(
    clash_flow_engine_t *,
    uint32_t
);
extern int32_t clash_flow_close_connections_v1(
    clash_flow_engine_t *,
    const uint8_t *,
    size_t,
    uint64_t *
);
extern int32_t clash_flow_tcp_create_v2(
    clash_flow_engine_t *,
    const uint8_t *,
    size_t,
    const uint8_t *,
    size_t,
    const uint8_t *,
    size_t,
    clash_flow_t **
);
extern int32_t clash_flow_udp_create_v2(
    clash_flow_engine_t *,
    const uint8_t *,
    size_t,
    const uint8_t *,
    size_t,
    clash_flow_t **
);
extern int32_t clash_flow_activate(clash_flow_t *);
extern int32_t clash_flow_tcp_write(
    clash_flow_t *,
    const uint8_t *,
    size_t,
    uint64_t,
    clash_flow_completion_t,
    void *
);
extern int32_t clash_flow_tcp_finish_write(
    clash_flow_t *,
    uint64_t,
    clash_flow_completion_t,
    void *
);
extern int32_t clash_flow_tcp_read(
    clash_flow_t *,
    size_t,
    uint64_t,
    clash_flow_tcp_read_completion_t,
    void *
);
extern int32_t clash_flow_udp_write(
    clash_flow_t *,
    const clash_flow_datagram_v1_t *,
    size_t,
    uint64_t,
    clash_flow_completion_t,
    void *
);
extern int32_t clash_flow_udp_read(
    clash_flow_t *,
    size_t,
    size_t,
    uint64_t,
    clash_flow_udp_read_completion_t,
    void *
);
extern int32_t clash_flow_cancel(clash_flow_t *);
extern int32_t clash_flow_destroy(clash_flow_t *);
extern int32_t clash_flow_mitm_notifications_json_v1(
    clash_flow_engine_t *,
    uint8_t *,
    size_t,
    size_t *
);
extern int32_t clash_flow_dns_queries_json_v1(
    clash_flow_engine_t *,
    uint8_t *,
    size_t,
    size_t *
);

static int32_t engine_create_adapter(
    const uint8_t *profile,
    size_t profile_length,
    const uint8_t *cwd,
    size_t cwd_length,
    const clash_flow_engine_options_v1_t *options,
    void **output
) {
    return clash_flow_engine_create(
        profile,
        profile_length,
        cwd,
        cwd_length,
        options,
        (clash_flow_engine_t **)output
    );
}

static int32_t engine_destroy_adapter(void *engine) {
    return clash_flow_engine_destroy((clash_flow_engine_t *)engine);
}

static int32_t engine_set_routing_mode_adapter(void *engine, int32_t mode) {
    return clash_flow_engine_set_routing_mode_v1(
        (clash_flow_engine_t *)engine,
        mode
    );
}

static int32_t selector_snapshot_adapter(
    void *engine,
    const uint8_t *group,
    size_t group_length,
    uint8_t *output,
    size_t output_capacity,
    size_t *required_length
) {
    return clash_flow_selector_snapshot_v1(
        (clash_flow_engine_t *)engine,
        group,
        group_length,
        output,
        output_capacity,
        required_length
    );
}

static int32_t selector_select_adapter(
    void *engine,
    const uint8_t *group,
    size_t group_length,
    const uint8_t *member,
    size_t member_length
) {
    return clash_flow_selector_select_v1(
        (clash_flow_engine_t *)engine,
        group,
        group_length,
        member,
        member_length
    );
}

static int32_t selector_latency_adapter(
    void *engine,
    const uint8_t *group,
    size_t group_length,
    const uint8_t *url,
    size_t url_length,
    uint32_t timeout_millis,
    uint8_t *output,
    size_t output_capacity,
    size_t *required_length
) {
    return clash_flow_selector_latency_v1(
        (clash_flow_engine_t *)engine,
        group,
        group_length,
        url,
        url_length,
        timeout_millis,
        output,
        output_capacity,
        required_length
    );
}

static int32_t selector_active_latency_adapter(
    void *engine,
    const uint8_t *group,
    size_t group_length,
    const uint8_t *url,
    size_t url_length,
    uint32_t timeout_millis,
    uint8_t *output,
    size_t output_capacity,
    size_t *required_length
) {
    return clash_flow_selector_active_latency_v1(
        (clash_flow_engine_t *)engine,
        group,
        group_length,
        url,
        url_length,
        timeout_millis,
        output,
        output_capacity,
        required_length
    );
}

static int32_t telemetry_snapshot_adapter(
    void *engine,
    uint32_t maximum_connections,
    uint8_t *output,
    size_t output_capacity,
    size_t *required_length
) {
    return clash_flow_telemetry_snapshot_v1(
        (clash_flow_engine_t *)engine,
        maximum_connections,
        output,
        output_capacity,
        required_length
    );
}

static int32_t tcp_create_adapter(
    void *engine,
    const uint8_t *source,
    size_t source_length,
    const uint8_t *destination,
    size_t destination_length,
    void **output
) {
    return clash_flow_tcp_create(
        (clash_flow_engine_t *)engine,
        source,
        source_length,
        destination,
        destination_length,
        (clash_flow_t **)output
    );
}

static int32_t udp_create_adapter(
    void *engine,
    const uint8_t *source,
    size_t source_length,
    void **output
) {
    return clash_flow_udp_create(
        (clash_flow_engine_t *)engine,
        source,
        source_length,
        (clash_flow_t **)output
    );
}

static int32_t telemetry_snapshot_v2_adapter(
    void *engine,
    uint32_t maximum_connections,
    uint8_t *output,
    size_t output_capacity,
    size_t *required_length
) {
    return clash_flow_telemetry_snapshot_v2(
        (clash_flow_engine_t *)engine,
        maximum_connections,
        output,
        output_capacity,
        required_length
    );
}

static int32_t telemetry_snapshot_v3_adapter(
    void *engine,
    uint32_t maximum_connections,
    uint8_t *output,
    size_t output_capacity,
    size_t *required_length
) {
    return clash_flow_telemetry_snapshot_v3(
        (clash_flow_engine_t *)engine,
        maximum_connections,
        output,
        output_capacity,
        required_length
    );
}

static int32_t telemetry_snapshot_v4_adapter(
    void *engine,
    uint32_t maximum_connections,
    uint8_t *output,
    size_t output_capacity,
    size_t *required_length
) {
    return clash_flow_telemetry_snapshot_v4(
        (clash_flow_engine_t *)engine,
        maximum_connections,
        output,
        output_capacity,
        required_length
    );
}

static int32_t reset_network_state_v1_adapter(
    void *engine,
    uint32_t interface_index
) {
    return clash_flow_engine_reset_network_state_v1(
        (clash_flow_engine_t *)engine,
        interface_index
    );
}

static int32_t reload_rules_v1_adapter(
    void *engine,
    const uint8_t *profile,
    size_t profile_length,
    const uint8_t *cwd,
    size_t cwd_length,
    int32_t reload_outbounds
) {
    return clash_flow_reload_rules_v1(
        (clash_flow_engine_t *)engine,
        profile,
        profile_length,
        cwd,
        cwd_length,
        reload_outbounds
    );
}

static int32_t set_mitm_config_v1_adapter(
    void *engine,
    const uint8_t *config_json,
    size_t config_json_length
) {
    return clash_flow_set_mitm_config_v1(
        (clash_flow_engine_t *)engine,
        config_json,
        config_json_length
    );
}

static int32_t http_captures_v1_adapter(
    void *engine,
    uint8_t *output,
    size_t output_capacity,
    size_t *required_length
) {
    return clash_flow_http_captures_v1(
        (clash_flow_engine_t *)engine,
        output,
        output_capacity,
        required_length
    );
}

static int32_t mitm_notifications_json_v1_adapter(
    void *engine,
    uint8_t *output,
    size_t output_capacity,
    size_t *required_length
) {
    return clash_flow_mitm_notifications_json_v1(
        (clash_flow_engine_t *)engine,
        output,
        output_capacity,
        required_length
    );
}

static int32_t dns_queries_json_v1_adapter(
    void *engine,
    uint8_t *output,
    size_t output_capacity,
    size_t *required_length
) {
    return clash_flow_dns_queries_json_v1(
        (clash_flow_engine_t *)engine,
        output,
        output_capacity,
        required_length
    );
}

static int32_t close_connections_v1_adapter(
    void *engine,
    const uint8_t *request,
    size_t request_length,
    uint64_t *closed_count
) {
    return clash_flow_close_connections_v1(
        (clash_flow_engine_t *)engine,
        request,
        request_length,
        closed_count
    );
}

static int32_t tcp_create_v2_adapter(
    void *engine,
    const uint8_t *source,
    size_t source_length,
    const uint8_t *destination,
    size_t destination_length,
    const uint8_t *source_app,
    size_t source_app_length,
    void **output
) {
    return clash_flow_tcp_create_v2(
        (clash_flow_engine_t *)engine,
        source,
        source_length,
        destination,
        destination_length,
        source_app,
        source_app_length,
        (clash_flow_t **)output
    );
}

static int32_t udp_create_v2_adapter(
    void *engine,
    const uint8_t *source,
    size_t source_length,
    const uint8_t *source_app,
    size_t source_app_length,
    void **output
) {
    return clash_flow_udp_create_v2(
        (clash_flow_engine_t *)engine,
        source,
        source_length,
        source_app,
        source_app_length,
        (clash_flow_t **)output
    );
}

static int32_t activate_adapter(void *flow) {
    return clash_flow_activate((clash_flow_t *)flow);
}

static int32_t tcp_write_adapter(
    void *flow,
    const uint8_t *data,
    size_t length,
    uint64_t token,
    clash_flow_completion_t completion,
    void *context
) {
    return clash_flow_tcp_write(
        (clash_flow_t *)flow,
        data,
        length,
        token,
        completion,
        context
    );
}

static int32_t tcp_finish_write_adapter(
    void *flow,
    uint64_t token,
    clash_flow_completion_t completion,
    void *context
) {
    return clash_flow_tcp_finish_write(
        (clash_flow_t *)flow,
        token,
        completion,
        context
    );
}

static int32_t tcp_read_adapter(
    void *flow,
    size_t maximum_bytes,
    uint64_t token,
    clash_flow_tcp_read_completion_t completion,
    void *context
) {
    return clash_flow_tcp_read(
        (clash_flow_t *)flow,
        maximum_bytes,
        token,
        completion,
        context
    );
}

static int32_t udp_write_adapter(
    void *flow,
    const clash_flow_datagram_v1_t *datagrams,
    size_t count,
    uint64_t token,
    clash_flow_completion_t completion,
    void *context
) {
    return clash_flow_udp_write(
        (clash_flow_t *)flow,
        datagrams,
        count,
        token,
        completion,
        context
    );
}

static int32_t udp_read_adapter(
    void *flow,
    size_t maximum_datagrams,
    size_t maximum_bytes,
    uint64_t token,
    clash_flow_udp_read_completion_t completion,
    void *context
) {
    return clash_flow_udp_read(
        (clash_flow_t *)flow,
        maximum_datagrams,
        maximum_bytes,
        token,
        completion,
        context
    );
}

static int32_t cancel_adapter(void *flow) {
    return clash_flow_cancel((clash_flow_t *)flow);
}

static int32_t destroy_adapter(void *flow) {
    return clash_flow_destroy((clash_flow_t *)flow);
}

int32_t aetherroute_flow_abi_load_v2(aetherroute_flow_abi_v2_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->engine_create = engine_create_adapter;
    output->engine_destroy = engine_destroy_adapter;
    output->selector_snapshot = selector_snapshot_adapter;
    output->selector_select = selector_select_adapter;
    output->selector_latency = selector_latency_adapter;
    output->telemetry_snapshot = telemetry_snapshot_adapter;
    output->tcp_create = tcp_create_adapter;
    output->udp_create = udp_create_adapter;
    output->activate = activate_adapter;
    output->tcp_write = tcp_write_adapter;
    output->tcp_finish_write = tcp_finish_write_adapter;
    output->tcp_read = tcp_read_adapter;
    output->udp_write = udp_write_adapter;
    output->udp_read = udp_read_adapter;
    output->cancel = cancel_adapter;
    output->destroy = destroy_adapter;
    return 1;
}

int32_t aetherroute_flow_abi_load_v3(aetherroute_flow_abi_v3_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->v2.struct_size = sizeof(output->v2);
    if (aetherroute_flow_abi_load_v2(&output->v2) != 1) {
        memset(output, 0, sizeof(*output));
        output->struct_size = struct_size;
        return 0;
    }
    output->engine_set_routing_mode = engine_set_routing_mode_adapter;
    return 1;
}

int32_t aetherroute_flow_abi_load_v4(aetherroute_flow_abi_v4_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->v3.struct_size = sizeof(output->v3);
    if (aetherroute_flow_abi_load_v3(&output->v3) != 1) {
        memset(output, 0, sizeof(*output));
        output->struct_size = struct_size;
        return 0;
    }
    output->selector_active_latency = selector_active_latency_adapter;
    return 1;
}

int32_t aetherroute_flow_abi_load_v5(aetherroute_flow_abi_v5_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->v4.struct_size = sizeof(output->v4);
    if (aetherroute_flow_abi_load_v4(&output->v4) != 1) {
        memset(output, 0, sizeof(*output));
        output->struct_size = struct_size;
        return 0;
    }
    output->tcp_create_v2 = tcp_create_v2_adapter;
    output->udp_create_v2 = udp_create_v2_adapter;
    output->telemetry_snapshot_v2 = telemetry_snapshot_v2_adapter;
    return 1;
}

int32_t aetherroute_flow_abi_load_v6(aetherroute_flow_abi_v6_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->v5.struct_size = sizeof(output->v5);
    if (aetherroute_flow_abi_load_v5(&output->v5) != 1) {
        memset(output, 0, sizeof(*output));
        output->struct_size = struct_size;
        return 0;
    }
    output->close_connections_v1 = close_connections_v1_adapter;
    output->telemetry_snapshot_v3 = telemetry_snapshot_v3_adapter;
    return 1;
}

int32_t aetherroute_flow_abi_load_v7(aetherroute_flow_abi_v7_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->v6.struct_size = sizeof(output->v6);
    if (aetherroute_flow_abi_load_v6(&output->v6) != 1) {
        memset(output, 0, sizeof(*output));
        output->struct_size = struct_size;
        return 0;
    }
    output->telemetry_snapshot_v4 = telemetry_snapshot_v4_adapter;
    return 1;
}

int32_t aetherroute_flow_abi_load_v8(aetherroute_flow_abi_v8_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->v7.struct_size = sizeof(output->v7);
    if (aetherroute_flow_abi_load_v7(&output->v7) != 1) {
        memset(output, 0, sizeof(*output));
        output->struct_size = struct_size;
        return 0;
    }
    output->reset_network_state_v1 = reset_network_state_v1_adapter;
    return 1;
}

int32_t aetherroute_flow_abi_load_v9(aetherroute_flow_abi_v9_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->v8.struct_size = sizeof(output->v8);
    if (aetherroute_flow_abi_load_v8(&output->v8) != 1) {
        memset(output, 0, sizeof(*output));
        output->struct_size = struct_size;
        return 0;
    }
    output->reload_rules_v1 = reload_rules_v1_adapter;
    return 1;
}

int32_t aetherroute_flow_abi_load_v10(aetherroute_flow_abi_v10_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->v9.struct_size = sizeof(output->v9);
    if (aetherroute_flow_abi_load_v9(&output->v9) != 1) {
        memset(output, 0, sizeof(*output));
        output->struct_size = struct_size;
        return 0;
    }
    output->set_mitm_config_v1 = set_mitm_config_v1_adapter;
    output->http_captures_v1 = http_captures_v1_adapter;
    return 1;
}

static int32_t engine_begin_shutdown_v1_adapter(void *engine) {
    return clash_flow_engine_begin_shutdown_v1((clash_flow_engine_t *)engine);
}

int32_t aetherroute_flow_abi_load_v11(aetherroute_flow_abi_v11_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->v10.struct_size = sizeof(output->v10);
    if (aetherroute_flow_abi_load_v10(&output->v10) != 1) {
        memset(output, 0, sizeof(*output));
        output->struct_size = struct_size;
        return 0;
    }
    output->mitm_notifications_json_v1 = mitm_notifications_json_v1_adapter;
    output->dns_queries_json_v1 = dns_queries_json_v1_adapter;
    return 1;
}

int32_t aetherroute_flow_abi_load_v12(aetherroute_flow_abi_v12_t *output) {
    if (output == NULL || output->struct_size != sizeof(*output)) {
        return 0;
    }
    const uint32_t struct_size = output->struct_size;
    memset(output, 0, sizeof(*output));
    output->struct_size = struct_size;
    output->v11.struct_size = sizeof(output->v11);
    if (aetherroute_flow_abi_load_v11(&output->v11) != 1) {
        memset(output, 0, sizeof(*output));
        output->struct_size = struct_size;
        return 0;
    }
    output->engine_begin_shutdown_v1 = engine_begin_shutdown_v1_adapter;
    return 1;
}
