#ifndef RAZER_USB_H
#define RAZER_USB_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct razer_usb_device razer_usb_device;

typedef struct razer_usb_probe_info {
    int found;
    uint16_t vendor_id;
    uint16_t product_id;
    int open_attempted;
    int open_succeeded;
    int exclusive_access;
    int32_t open_result;
    int32_t last_error;
    uint16_t report_index;
    char matching_class[32];
} razer_usb_probe_info;

/// Enumerate USB devices and fill probe information for VID 0x1532 / PID 0x024E.
/// Does not keep the device open.
int razer_usb_probe(razer_usb_probe_info *info);

/// Open the BlackWidow V3 USB device. Returns NULL on failure and writes the
/// IOReturn code to out_error when out_error is not NULL.
razer_usb_device *razer_usb_open(int32_t *out_error);

void razer_usb_close(razer_usb_device *device);

int razer_usb_is_open(const razer_usb_device *device);

/// Returns 1 when the open handle still answers GetDeviceVendor.
int razer_usb_is_alive(razer_usb_device *device);

typedef void (*razer_usb_event_cb)(int attached, void *context);

/// Watch for BlackWidow V3 attach and detach. Safe to call more than once.
int razer_usb_watch_start(razer_usb_event_cb callback, void *context);

void razer_usb_watch_stop(void);

uint16_t razer_usb_report_index(const razer_usb_device *device);

int32_t razer_usb_last_error(const razer_usb_device *device);

/// SET_REPORT of a 90-byte packet. Returns 0 on success, otherwise an IOReturn.
int32_t razer_usb_set_report(razer_usb_device *device, const uint8_t *packet, uint16_t length);

/// GET_REPORT into a 90-byte buffer. Returns 0 on success, otherwise an IOReturn.
int32_t razer_usb_get_report(razer_usb_device *device, uint8_t *packet, uint16_t length);

#ifdef __cplusplus
}
#endif

#endif
