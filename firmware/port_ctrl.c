/*
 * Copyright (c) 2026, BlueRetro Port Control Extension
 * SPDX-License-Identifier: Apache-2.0
 */

#include <stdio.h>
#include <string.h>
#include <esp_attr.h>
#include <nvs.h>
#include "zephyr/types.h"
#include "tools/util.h"
#include "adapter/adapter.h"
#include "adapter/config.h"
#include "wired/wired_bare.h"
#include "port_ctrl.h"

#define PORT_CTRL_NVS_NAMESPACE "port_ctrl"
#define PORT_CTRL_NVS_KEY       "cfg"
#define PORT_CTRL_NVS_MAGIC     0x42525043 /* "BRPC" */
#define PORT_CTRL_NVS_VERSION   1

struct port_ctrl_nvs_blob {
    uint32_t magic;
    uint8_t version;
    struct port_ctrl_cfg ports[PORT_CTRL_MAX_PORTS];
} __packed;

static const uint8_t port_ctrl_default_combo[BR_COMBO_CNT] = {
    PAD_LM, PAD_RM, PAD_MM, PAD_RB_UP, PAD_RB_LEFT,
    PAD_RB_RIGHT, PAD_RB_DOWN, PAD_LD_UP, PAD_LD_DOWN, PAD_MS
};

static struct port_ctrl_cfg port_cfgs[PORT_CTRL_MAX_PORTS] = {
    { .state = PORT_CTRL_STATE_BT, .preset = PORT_CTRL_PRESET_XBOX },
    { .state = PORT_CTRL_STATE_BT, .preset = PORT_CTRL_PRESET_XBOX },
    { .state = PORT_CTRL_STATE_BT, .preset = PORT_CTRL_PRESET_XBOX },
    { .state = PORT_CTRL_STATE_BT, .preset = PORT_CTRL_PRESET_XBOX },
};

/* Kept in DRAM so Core 1 bare-metal drivers can read it safely during flash ops */
static DRAM_ATTR volatile uint16_t port_ctrl_enable_mask = 0xFFFF;
static bool port_ctrl_nvs_loaded = false;

static void port_ctrl_rebuild_mask(void) {
    uint16_t mask = 0xFFF0; /* Keep virtual ports >= 4 unaffected */

    for (uint8_t i = 0; i < PORT_CTRL_MAX_PORTS; i++) {
        if (port_cfgs[i].state == PORT_CTRL_STATE_BT) {
            mask |= BIT(i);
        }
    }
    port_ctrl_enable_mask = mask;
}

static esp_err_t port_ctrl_save_nvs(void) {
#ifdef CONFIG_BLUERETRO_QEMU
    return ESP_OK;
#else
    nvs_handle_t nvs;
    esp_err_t err;
    struct port_ctrl_nvs_blob blob = {
        .magic = PORT_CTRL_NVS_MAGIC,
        .version = PORT_CTRL_NVS_VERSION,
    };

    memcpy(blob.ports, port_cfgs, sizeof(blob.ports));

    err = nvs_open(PORT_CTRL_NVS_NAMESPACE, NVS_READWRITE, &nvs);
    if (err != ESP_OK) {
        printf("# %s: nvs_open failed (%d)\n", __FUNCTION__, err);
        return err;
    }

    err = nvs_set_blob(nvs, PORT_CTRL_NVS_KEY, &blob, sizeof(blob));
    if (err == ESP_OK) {
        err = nvs_commit(nvs);
    }
    if (err != ESP_OK) {
        printf("# %s: nvs write/commit failed (%d)\n", __FUNCTION__, err);
    }

    nvs_close(nvs);
    return err;
#endif
}

static void port_ctrl_reset_base_mapping(uint8_t port_idx) {
    struct in_cfg *in_cfg = &config.in_cfg[port_idx];
    uint32_t j = 0;

    in_cfg->map_size = KBM_MAX + BR_COMBO_CNT;

    for (; j < KBM_MAX; j++) {
        in_cfg->map_cfg[j].src_btn = j;
        in_cfg->map_cfg[j].dst_btn = j;
        in_cfg->map_cfg[j].dst_id = port_idx;
        in_cfg->map_cfg[j].perc_max = 100;
        in_cfg->map_cfg[j].perc_threshold = 50;
        in_cfg->map_cfg[j].perc_deadzone = 135;
        in_cfg->map_cfg[j].turbo = 0;
        in_cfg->map_cfg[j].algo = 0;
    }
    for (uint32_t k = 0; k < BR_COMBO_CNT; j++, k++) {
        in_cfg->map_cfg[j].src_btn = port_ctrl_default_combo[k];
        in_cfg->map_cfg[j].dst_btn = k + BR_COMBO_BASE_1;
        in_cfg->map_cfg[j].dst_id = port_idx;
        in_cfg->map_cfg[j].perc_max = 100;
        in_cfg->map_cfg[j].perc_threshold = 50;
        in_cfg->map_cfg[j].perc_deadzone = 135;
        in_cfg->map_cfg[j].turbo = 0;
        in_cfg->map_cfg[j].algo = 0;
    }
}

static void port_ctrl_apply_preset(uint8_t port_idx, uint8_t preset) {
    struct in_cfg *in_cfg;

    if (port_idx >= PORT_CTRL_MAX_PORTS) {
        return;
    }

    in_cfg = &config.in_cfg[port_idx];
    port_ctrl_reset_base_mapping(port_idx);

    switch (preset) {
        case PORT_CTRL_PRESET_XBOX:
            /* Standard 1:1 Xbox positional layout (A=Down, B=Right, X=Left, Y=Up) */
            break;

        case PORT_CTRL_PRESET_SWITCH:
            /* Nintendo Switch layout: swap A<->B (Down<->Right) and X<->Y (Left<->Up) */
            in_cfg->map_cfg[PAD_RB_DOWN].dst_btn = PAD_RB_RIGHT;
            in_cfg->map_cfg[PAD_RB_RIGHT].dst_btn = PAD_RB_DOWN;
            in_cfg->map_cfg[PAD_RB_LEFT].dst_btn = PAD_RB_UP;
            in_cfg->map_cfg[PAD_RB_UP].dst_btn = PAD_RB_LEFT;
            break;

        case PORT_CTRL_PRESET_PS4:
            /* DualShock 4 layout: Touchpad click acts as Select/Back */
            in_cfg->map_cfg[PAD_MQ].dst_btn = PAD_MS;
            /* On N64/GC swap L1/L2 and R1/R2 for natural shoulder trigger feel; keep native on PSX/PS2 */
            if (wired_adapter.system_id != PSX && wired_adapter.system_id != PS2) {
                in_cfg->map_cfg[PAD_LM].dst_btn = PAD_LS;
                in_cfg->map_cfg[PAD_LS].dst_btn = PAD_LM;
                in_cfg->map_cfg[PAD_RM].dst_btn = PAD_RS;
                in_cfg->map_cfg[PAD_RS].dst_btn = PAD_RM;
            }
            break;

        default:
            break;
    }
}

void port_ctrl_init_nvs(void) {
    for (uint8_t i = 0; i < PORT_CTRL_MAX_PORTS; i++) {
        port_cfgs[i].state = PORT_CTRL_STATE_BT;
        port_cfgs[i].preset = PORT_CTRL_PRESET_XBOX;
    }
    port_ctrl_rebuild_mask();

#ifndef CONFIG_BLUERETRO_QEMU
    nvs_handle_t nvs;
    esp_err_t err = nvs_open(PORT_CTRL_NVS_NAMESPACE, NVS_READONLY, &nvs);
    if (err == ESP_OK) {
        struct port_ctrl_nvs_blob blob = {0};
        size_t size = sizeof(blob);

        err = nvs_get_blob(nvs, PORT_CTRL_NVS_KEY, &blob, &size);
        if (err == ESP_OK && size == sizeof(blob)
            && blob.magic == PORT_CTRL_NVS_MAGIC
            && blob.version == PORT_CTRL_NVS_VERSION) {
            for (uint8_t i = 0; i < PORT_CTRL_MAX_PORTS; i++) {
                port_cfgs[i].state = (blob.ports[i].state == PORT_CTRL_STATE_WIRED)
                    ? PORT_CTRL_STATE_WIRED : PORT_CTRL_STATE_BT;
                port_cfgs[i].preset = (blob.ports[i].preset < PORT_CTRL_PRESET_MAX)
                    ? blob.ports[i].preset : PORT_CTRL_PRESET_XBOX;
            }
            port_ctrl_rebuild_mask();
            port_ctrl_nvs_loaded = true;
            printf("# %s: Loaded NVS port_ctrl mask=0x%02X\n", __FUNCTION__, port_ctrl_enable_mask);
        }
        else {
            printf("# %s: No valid NVS port_ctrl blob, using defaults\n", __FUNCTION__);
        }
        nvs_close(nvs);
    }
#endif
}

void port_ctrl_apply_all_presets(void) {
    if (!port_ctrl_nvs_loaded) {
        return;
    }
    for (uint8_t i = 0; i < PORT_CTRL_MAX_PORTS; i++) {
        port_ctrl_apply_preset(i, port_cfgs[i].preset);
    }
}

void port_ctrl_reset_nvs(void) {
    for (uint8_t i = 0; i < PORT_CTRL_MAX_PORTS; i++) {
        port_cfgs[i].state = PORT_CTRL_STATE_BT;
        port_cfgs[i].preset = PORT_CTRL_PRESET_XBOX;
    }
    port_ctrl_rebuild_mask();

#ifndef CONFIG_BLUERETRO_QEMU
    nvs_handle_t nvs;
    if (nvs_open(PORT_CTRL_NVS_NAMESPACE, NVS_READWRITE, &nvs) == ESP_OK) {
        nvs_erase_all(nvs);
        nvs_commit(nvs);
        nvs_close(nvs);
    }
#endif
}

esp_err_t port_ctrl_get_port(uint8_t port_idx, uint8_t *state, uint8_t *preset) {
    if (port_idx >= PORT_CTRL_MAX_PORTS || state == NULL || preset == NULL) {
        return ESP_ERR_INVALID_ARG;
    }

    *state = port_cfgs[port_idx].state;
    *preset = port_cfgs[port_idx].preset;
    return ESP_OK;
}

esp_err_t port_ctrl_set_port(uint8_t port_idx, uint8_t state, uint8_t preset) {
    if (port_idx >= PORT_CTRL_MAX_PORTS
        || state > PORT_CTRL_STATE_BT
        || preset >= PORT_CTRL_PRESET_MAX) {
        return ESP_ERR_INVALID_ARG;
    }

    bool preset_changed = (port_cfgs[port_idx].preset != preset);

    port_cfgs[port_idx].state = state;
    port_cfgs[port_idx].preset = preset;
    port_ctrl_nvs_loaded = true;
    port_ctrl_rebuild_mask();

    if (preset_changed) {
        port_ctrl_apply_preset(port_idx, preset);
        config_update(config_get_src());
    }

    if (state == PORT_CTRL_STATE_WIRED) {
        adapter_init_buffer(port_idx);
    }

    /* Apply hardware Hi-Z / active state immediately on the wired driver */
    wired_bare_port_set_state(port_idx, state == PORT_CTRL_STATE_BT);

    /* Persist port state & preset in NVS flash */
    esp_err_t err = port_ctrl_save_nvs();

    printf("# %s: Port %u -> state=%u (%s), preset=%u, mask=0x%02X\n",
        __FUNCTION__, port_idx, state,
        (state == PORT_CTRL_STATE_BT) ? "BT" : "WIRED/Hi-Z",
        preset, port_ctrl_enable_mask);

    return err;
}

uint16_t IRAM_ATTR port_ctrl_get_enable_mask(void) {
    return port_ctrl_enable_mask;
}

bool IRAM_ATTR port_ctrl_is_port_enabled(uint8_t port_idx) {
    if (port_idx >= PORT_CTRL_MAX_PORTS) {
        return true;
    }
    return (port_ctrl_enable_mask & BIT(port_idx)) != 0;
}
