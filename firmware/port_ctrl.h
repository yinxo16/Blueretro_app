/*
 * Copyright (c) 2026, BlueRetro Port Control Extension
 * SPDX-License-Identifier: Apache-2.0
 */

#ifndef _PORT_CTRL_H_
#define _PORT_CTRL_H_

#include <stdint.h>
#include <stdbool.h>
#include <esp_err.h>

#define PORT_CTRL_MAX_PORTS       4

#define PORT_CTRL_CMD_GET_STATUS  0x01
#define PORT_CTRL_CMD_SET_PORT    0x02

#define PORT_CTRL_STATE_WIRED     0x00
#define PORT_CTRL_STATE_BT        0x01

#define PORT_CTRL_PRESET_XBOX     0x00
#define PORT_CTRL_PRESET_SWITCH   0x01
#define PORT_CTRL_PRESET_PS4      0x02
#define PORT_CTRL_PRESET_MAX      0x03

struct port_ctrl_cfg {
    uint8_t state;
    uint8_t preset;
} __attribute__((__packed__));

struct port_ctrl_cmd {
    uint8_t cmd;
    uint8_t port_idx;
    uint8_t state;
    uint8_t preset;
} __attribute__((__packed__));

void port_ctrl_init_nvs(void);
void port_ctrl_apply_all_presets(void);
void port_ctrl_reset_nvs(void);
esp_err_t port_ctrl_get_port(uint8_t port_idx, uint8_t *state, uint8_t *preset);
esp_err_t port_ctrl_set_port(uint8_t port_idx, uint8_t state, uint8_t preset);
uint16_t port_ctrl_get_enable_mask(void);
bool port_ctrl_is_port_enabled(uint8_t port_idx);

#endif /* _PORT_CTRL_H_ */
