// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

// Makes a virtual pointer with wlroots' virtual-pointer protocol, which sway
// offers even when it has no input device, and keeps it for as long as its
// standard input stays open, doing what each line of it says:
//
//   move X Y        moves to the point (X, Y) of an output WIDTH by HEIGHT
//   wheel N         turns the wheel by N notches, down when N is positive
//   click BUTTON    presses and releases left, right, or middle
//   sleep MS        waits that long
//
// Usage: vptrd WIDTH HEIGHT < commands
#include <linux/input-event-codes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <wayland-client.h>

#include "wlr-virtual-pointer-unstable-v1-client-protocol.h"

static struct wl_seat *seat;
static struct zwlr_virtual_pointer_manager_v1 *manager;

static void global(void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version) {
    if (!strcmp(interface, wl_seat_interface.name)) {
        seat = wl_registry_bind(registry, name, &wl_seat_interface, 1);
    } else if (!strcmp(interface, zwlr_virtual_pointer_manager_v1_interface.name)) {
        manager = wl_registry_bind(registry, name, &zwlr_virtual_pointer_manager_v1_interface, 1);
    }
}

static void global_remove(void *data, struct wl_registry *registry, uint32_t name) {}

static const struct wl_registry_listener listener = {global, global_remove};

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: vptrd WIDTH HEIGHT\n");
        return 2;
    }
    uint32_t width = atoi(argv[1]), height = atoi(argv[2]);
    struct wl_display *display = wl_display_connect(NULL);
    if (!display) {
        fprintf(stderr, "vptrd: no display\n");
        return 1;
    }
    wl_registry_add_listener(wl_display_get_registry(display), &listener, NULL);
    wl_display_roundtrip(display);
    if (!seat || !manager) {
        fprintf(stderr, "vptrd: no seat or no virtual pointer manager\n");
        return 1;
    }
    struct zwlr_virtual_pointer_v1 *pointer = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(manager, seat);
    wl_display_roundtrip(display);
    puts("ready");
    fflush(stdout);
    char line[256];
    uint32_t time = 1000;
    while (fgets(line, sizeof line, stdin)) {
        int a, b;
        char word[32];
        time += 50;
        if (sscanf(line, "move %d %d", &a, &b) == 2) {
            zwlr_virtual_pointer_v1_motion_absolute(pointer, time, a, b, width, height);
            zwlr_virtual_pointer_v1_frame(pointer);
        } else if (sscanf(line, "wheel %d", &a) == 1) {
            for (int i = 0; i < abs(a); i++) {
                zwlr_virtual_pointer_v1_axis_source(pointer, WL_POINTER_AXIS_SOURCE_WHEEL);
                zwlr_virtual_pointer_v1_axis_discrete(pointer, time, WL_POINTER_AXIS_VERTICAL_SCROLL,
                                                      wl_fixed_from_int(a > 0 ? 15 : -15), a > 0 ? 1 : -1);
                zwlr_virtual_pointer_v1_frame(pointer);
                wl_display_roundtrip(display);
                usleep(40000);
                time += 40;
            }
        } else if (sscanf(line, "click %31s", word) == 1) {
            uint32_t button = !strcmp(word, "right") ? BTN_RIGHT : !strcmp(word, "middle") ? BTN_MIDDLE : BTN_LEFT;
            zwlr_virtual_pointer_v1_button(pointer, time, button, WL_POINTER_BUTTON_STATE_PRESSED);
            zwlr_virtual_pointer_v1_frame(pointer);
            wl_display_roundtrip(display);
            usleep(80000);
            zwlr_virtual_pointer_v1_button(pointer, time + 80, button, WL_POINTER_BUTTON_STATE_RELEASED);
            zwlr_virtual_pointer_v1_frame(pointer);
        } else if (sscanf(line, "sleep %d", &a) == 1) {
            usleep(a * 1000);
        } else {
            fprintf(stderr, "vptrd: unknown line %s", line);
        }
        wl_display_roundtrip(display);
        puts("done");
        fflush(stdout);
    }
    zwlr_virtual_pointer_v1_destroy(pointer);
    wl_display_roundtrip(display);
    return 0;
}
