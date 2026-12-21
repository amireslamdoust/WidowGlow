#include "razer_usb.h"

#include <IOKit/IOCFPlugIn.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/usb/IOUSBLib.h>
#include <IOKit/usb/USB.h>
#include <CoreFoundation/CoreFoundation.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define RAZER_VID 0x1532
#define RAZER_PID_BLACKWIDOW_V3 0x024E
#define RAZER_REPORT_LEN 90
#define RAZER_WAIT_US 600

struct razer_usb_device {
    IOUSBDeviceInterface **dev;
    int opened;
    int exclusive_access;
    uint16_t report_index;
    int32_t last_error;
};

static const UInt16 kIndexCandidates[] = {0x03, 0x02, 0x00};

static io_iterator_t copy_usb_iterator(const char **matched_class) {
    const char *classes[] = {kIOUSBDeviceClassName, "IOUSBHostDevice"};
    for (size_t i = 0; i < 2; i++) {
        CFMutableDictionaryRef matching = IOServiceMatching(classes[i]);
        if (matching == NULL) {
            continue;
        }
        io_iterator_t iterator = IO_OBJECT_NULL;
        kern_return_t kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator);
        if (kr == kIOReturnSuccess && iterator != IO_OBJECT_NULL) {
            io_object_t first = IOIteratorNext(iterator);
            if (first != IO_OBJECT_NULL) {
                IOObjectRelease(first);
                IOIteratorReset(iterator);
                if (matched_class) {
                    *matched_class = classes[i];
                }
                return iterator;
            }
            IOObjectRelease(iterator);
        }
    }
    return IO_OBJECT_NULL;
}

static IOUSBDeviceInterface **create_device_interface(io_service_t usb_device, int32_t *out_error) {
    IOCFPlugInInterface **plugin = NULL;
    SInt32 score = 0;
    kern_return_t kr = IOCreatePlugInInterfaceForService(
        usb_device,
        kIOUSBDeviceUserClientTypeID,
        kIOCFPlugInInterfaceID,
        &plugin,
        &score
    );
    if (kr != kIOReturnSuccess || plugin == NULL) {
        if (out_error) {
            *out_error = kr;
        }
        return NULL;
    }

    IOUSBDeviceInterface **dev = NULL;
    HRESULT hr = (*plugin)->QueryInterface(
        plugin,
        CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID),
        (LPVOID *)&dev
    );
    (*plugin)->Release(plugin);
    if (hr != 0 || dev == NULL) {
        if (out_error) {
            *out_error = (int32_t)hr;
        }
        return NULL;
    }
    return dev;
}

static int read_ids(IOUSBDeviceInterface **dev, UInt16 *vendor, UInt16 *product) {
    if ((*dev)->GetDeviceVendor(dev, vendor) != kIOReturnSuccess) {
        return 0;
    }
    if ((*dev)->GetDeviceProduct(dev, product) != kIOReturnSuccess) {
        return 0;
    }
    return 1;
}

static int is_stall_or_pipe_error(IOReturn kr) {
    return kr == kIOUSBPipeStalled
        || kr == kIOReturnNotResponding
        || kr == kIOReturnNoBandwidth
        || kr == kIOReturnAborted
        || kr == kIOReturnUnderrun
        || kr == kIOReturnOverrun
        || kr == kIOUSBWrongPIDErr
        || kr == kIOReturnNotReady;
}

static IOReturn device_request(
    IOUSBDeviceInterface **dev,
    UInt8 bmRequestType,
    UInt8 bRequest,
    UInt16 wValue,
    UInt16 wIndex,
    UInt16 wLength,
    void *pData
) {
    IOUSBDevRequest request;
    memset(&request, 0, sizeof(request));
    request.bmRequestType = bmRequestType;
    request.bRequest = bRequest;
    request.wValue = wValue;
    request.wIndex = wIndex;
    request.wLength = wLength;
    request.pData = pData;
    return (*dev)->DeviceRequest(dev, &request);
}

static IOReturn transfer_with_fallback(
    razer_usb_device *device,
    UInt8 bmRequestType,
    UInt8 bRequest,
    uint8_t *packet,
    uint16_t length
) {
    UInt16 preferred[3];
    preferred[0] = device->report_index;
    preferred[1] = 0x02;
    preferred[2] = 0x00;
    if (device->report_index != 0x03) {
        preferred[1] = 0x03;
        preferred[2] = (device->report_index == 0x02) ? 0x00 : 0x02;
    }

    IOReturn last = kIOReturnError;
    for (int i = 0; i < 3; i++) {
        UInt16 index = preferred[i];
        int duplicate = 0;
        for (int j = 0; j < i; j++) {
            if (preferred[j] == index) {
                duplicate = 1;
                break;
            }
        }
        if (duplicate) {
            continue;
        }

        last = device_request(
            device->dev,
            bmRequestType,
            bRequest,
            0x0300,
            index,
            length,
            packet
        );
        if (last == kIOReturnSuccess) {
            device->report_index = index;
            device->last_error = 0;
            return last;
        }
        if (!is_stall_or_pipe_error(last) && last != kIOReturnNotOpen) {
            // Keep trying the remaining indexes for interface mismatches.
        }
    }

    device->last_error = last;
    return last;
}

int razer_usb_probe(razer_usb_probe_info *info) {
    if (info == NULL) {
        return -1;
    }
    memset(info, 0, sizeof(*info));
    info->report_index = 0x03;
    snprintf(info->matching_class, sizeof(info->matching_class), "%s", kIOUSBDeviceClassName);

    const char *matched = NULL;
    io_iterator_t iterator = copy_usb_iterator(&matched);
    if (iterator == IO_OBJECT_NULL) {
        info->last_error = kIOReturnNoDevice;
        return 0;
    }
    if (matched) {
        snprintf(info->matching_class, sizeof(info->matching_class), "%s", matched);
    }

    io_service_t usb_device;
    while ((usb_device = IOIteratorNext(iterator))) {
        int32_t plugin_error = 0;
        IOUSBDeviceInterface **dev = create_device_interface(usb_device, &plugin_error);
        IOObjectRelease(usb_device);
        if (dev == NULL) {
            info->last_error = plugin_error;
            continue;
        }

        UInt16 vendor = 0;
        UInt16 product = 0;
        if (!read_ids(dev, &vendor, &product) || vendor != RAZER_VID || product != RAZER_PID_BLACKWIDOW_V3) {
            (*dev)->Release(dev);
            continue;
        }

        info->found = 1;
        info->vendor_id = vendor;
        info->product_id = product;
        info->open_attempted = 1;
        IOReturn open_result = (*dev)->USBDeviceOpen(dev);
        info->open_result = open_result;
        if (open_result == kIOReturnSuccess) {
            info->open_succeeded = 1;
            (*dev)->USBDeviceClose(dev);
        } else if (open_result == kIOReturnExclusiveAccess) {
            info->exclusive_access = 1;
            info->open_succeeded = 0;
        } else {
            info->last_error = open_result;
        }

        (*dev)->Release(dev);
        IOObjectRelease(iterator);
        return info->found;
    }

    IOObjectRelease(iterator);
    if (!info->found && info->last_error == 0) {
        info->last_error = kIOReturnNoDevice;
    }
    return 0;
}

razer_usb_device *razer_usb_open(int32_t *out_error) {
    if (out_error) {
        *out_error = 0;
    }

    const char *matched = NULL;
    io_iterator_t iterator = copy_usb_iterator(&matched);
    if (iterator == IO_OBJECT_NULL) {
        if (out_error) {
            *out_error = kIOReturnNoDevice;
        }
        return NULL;
    }

    io_service_t usb_device;
    while ((usb_device = IOIteratorNext(iterator))) {
        int32_t plugin_error = 0;
        IOUSBDeviceInterface **dev = create_device_interface(usb_device, &plugin_error);
        IOObjectRelease(usb_device);
        if (dev == NULL) {
            if (out_error) {
                *out_error = plugin_error;
            }
            continue;
        }

        UInt16 vendor = 0;
        UInt16 product = 0;
        if (!read_ids(dev, &vendor, &product) || vendor != RAZER_VID || product != RAZER_PID_BLACKWIDOW_V3) {
            (*dev)->Release(dev);
            continue;
        }

        razer_usb_device *handle = calloc(1, sizeof(razer_usb_device));
        if (handle == NULL) {
            (*dev)->Release(dev);
            IOObjectRelease(iterator);
            if (out_error) {
                *out_error = kIOReturnNoMemory;
            }
            return NULL;
        }

        handle->dev = dev;
        handle->report_index = 0x03;
        IOReturn open_result = (*dev)->USBDeviceOpen(dev);
        if (open_result == kIOReturnSuccess) {
            handle->opened = 1;
        } else if (open_result == kIOReturnExclusiveAccess) {
            // Control requests on pipe 0 can still succeed on macOS.
            handle->opened = 0;
            handle->exclusive_access = 1;
        } else {
            handle->last_error = open_result;
            (*dev)->Release(dev);
            free(handle);
            if (out_error) {
                *out_error = open_result;
            }
            continue;
        }

        IOObjectRelease(iterator);
        return handle;
    }

    IOObjectRelease(iterator);
    if (out_error && *out_error == 0) {
        *out_error = kIOReturnNoDevice;
    }
    return NULL;
}

void razer_usb_close(razer_usb_device *device) {
    if (device == NULL) {
        return;
    }
    if (device->dev != NULL) {
        if (device->opened) {
            (*device->dev)->USBDeviceClose(device->dev);
        }
        (*device->dev)->Release(device->dev);
        device->dev = NULL;
    }
    free(device);
}

int razer_usb_is_open(const razer_usb_device *device) {
    return device != NULL && device->dev != NULL;
}

int razer_usb_is_alive(razer_usb_device *device) {
    if (device == NULL || device->dev == NULL) {
        return 0;
    }
    UInt16 vendor = 0;
    IOReturn kr = (*device->dev)->GetDeviceVendor(device->dev, &vendor);
    if (kr != kIOReturnSuccess || vendor != RAZER_VID) {
        device->last_error = kr == kIOReturnSuccess ? kIOReturnNoDevice : kr;
        return 0;
    }
    return 1;
}

static razer_usb_event_cb g_watch_cb = NULL;
static void *g_watch_ctx = NULL;
static pthread_t g_watch_thread;
static int g_watch_running = 0;
static CFRunLoopRef g_watch_loop = NULL;
static IONotificationPortRef g_notify_port = NULL;
static io_iterator_t g_matched_iter = IO_OBJECT_NULL;
static io_iterator_t g_terminated_iter = IO_OBJECT_NULL;

static int service_is_blackwidow(io_service_t service) {
    int matched = 0;
    CFTypeRef vendor_ref = IORegistryEntryCreateCFProperty(service, CFSTR(kUSBVendorID), kCFAllocatorDefault, 0);
    CFTypeRef product_ref = IORegistryEntryCreateCFProperty(service, CFSTR(kUSBProductID), kCFAllocatorDefault, 0);
    int vendor = 0;
    int product = 0;
    if (vendor_ref && CFGetTypeID(vendor_ref) == CFNumberGetTypeID()) {
        CFNumberGetValue((CFNumberRef)vendor_ref, kCFNumberIntType, &vendor);
    }
    if (product_ref && CFGetTypeID(product_ref) == CFNumberGetTypeID()) {
        CFNumberGetValue((CFNumberRef)product_ref, kCFNumberIntType, &product);
    }
    matched = (vendor == RAZER_VID && product == RAZER_PID_BLACKWIDOW_V3);
    if (vendor_ref) {
        CFRelease(vendor_ref);
    }
    if (product_ref) {
        CFRelease(product_ref);
    }
    return matched;
}

static void drain_iterator(io_iterator_t iterator, int attached, int notify) {
    io_service_t service;
    int found = 0;
    while ((service = IOIteratorNext(iterator))) {
        if (service_is_blackwidow(service)) {
            found = 1;
        }
        IOObjectRelease(service);
    }
    if (notify && found && g_watch_cb) {
        g_watch_cb(attached, g_watch_ctx);
    }
}

static void matched_callback(void *refcon, io_iterator_t iterator) {
    (void)refcon;
    drain_iterator(iterator, 1, 1);
}

static void terminated_callback(void *refcon, io_iterator_t iterator) {
    (void)refcon;
    drain_iterator(iterator, 0, 1);
}

static CFMutableDictionaryRef blackwidow_matching_dict(void) {
    CFMutableDictionaryRef matching = IOServiceMatching(kIOUSBDeviceClassName);
    if (matching == NULL) {
        matching = IOServiceMatching("IOUSBHostDevice");
    }
    if (matching == NULL) {
        return NULL;
    }
    int vendor = RAZER_VID;
    int product = RAZER_PID_BLACKWIDOW_V3;
    CFNumberRef vendor_ref = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &vendor);
    CFNumberRef product_ref = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &product);
    CFDictionarySetValue(matching, CFSTR(kUSBVendorID), vendor_ref);
    CFDictionarySetValue(matching, CFSTR(kUSBProductID), product_ref);
    CFRelease(vendor_ref);
    CFRelease(product_ref);
    return matching;
}

static void *watch_thread_main(void *unused) {
    (void)unused;
    g_watch_loop = CFRunLoopGetCurrent();
    g_notify_port = IONotificationPortCreate(kIOMainPortDefault);
    if (g_notify_port == NULL) {
        g_watch_running = 0;
        return NULL;
    }
    CFRunLoopAddSource(g_watch_loop, IONotificationPortGetRunLoopSource(g_notify_port), kCFRunLoopDefaultMode);

    CFMutableDictionaryRef matched = blackwidow_matching_dict();
    CFMutableDictionaryRef terminated = blackwidow_matching_dict();
    if (matched) {
        IOServiceAddMatchingNotification(
            g_notify_port,
            kIOMatchedNotification,
            matched,
            matched_callback,
            NULL,
            &g_matched_iter
        );
        drain_iterator(g_matched_iter, 1, 0);
    }
    if (terminated) {
        IOServiceAddMatchingNotification(
            g_notify_port,
            kIOTerminatedNotification,
            terminated,
            terminated_callback,
            NULL,
            &g_terminated_iter
        );
        drain_iterator(g_terminated_iter, 0, 0);
    }

    CFRunLoopRun();

    if (g_matched_iter != IO_OBJECT_NULL) {
        IOObjectRelease(g_matched_iter);
        g_matched_iter = IO_OBJECT_NULL;
    }
    if (g_terminated_iter != IO_OBJECT_NULL) {
        IOObjectRelease(g_terminated_iter);
        g_terminated_iter = IO_OBJECT_NULL;
    }
    if (g_notify_port) {
        IONotificationPortDestroy(g_notify_port);
        g_notify_port = NULL;
    }
    g_watch_loop = NULL;
    return NULL;
}

int razer_usb_watch_start(razer_usb_event_cb callback, void *context) {
    if (g_watch_running) {
        g_watch_cb = callback;
        g_watch_ctx = context;
        return 0;
    }
    g_watch_cb = callback;
    g_watch_ctx = context;
    g_watch_running = 1;
    if (pthread_create(&g_watch_thread, NULL, watch_thread_main, NULL) != 0) {
        g_watch_running = 0;
        return -1;
    }
    pthread_detach(g_watch_thread);
    return 0;
}

void razer_usb_watch_stop(void) {
    if (!g_watch_running) {
        return;
    }
    g_watch_running = 0;
    g_watch_cb = NULL;
    g_watch_ctx = NULL;
    if (g_watch_loop) {
        CFRunLoopStop(g_watch_loop);
    }
}

uint16_t razer_usb_report_index(const razer_usb_device *device) {
    return device ? device->report_index : 0x03;
}

int32_t razer_usb_last_error(const razer_usb_device *device) {
    return device ? device->last_error : kIOReturnNoDevice;
}

int32_t razer_usb_set_report(razer_usb_device *device, const uint8_t *packet, uint16_t length) {
    if (device == NULL || device->dev == NULL || packet == NULL || length != RAZER_REPORT_LEN) {
        return kIOReturnBadArgument;
    }
    uint8_t buffer[RAZER_REPORT_LEN];
    memcpy(buffer, packet, RAZER_REPORT_LEN);
    IOReturn kr = transfer_with_fallback(device, 0x21, 0x09, buffer, length);
    usleep(RAZER_WAIT_US);
    return kr;
}

int32_t razer_usb_get_report(razer_usb_device *device, uint8_t *packet, uint16_t length) {
    if (device == NULL || device->dev == NULL || packet == NULL || length != RAZER_REPORT_LEN) {
        return kIOReturnBadArgument;
    }
    memset(packet, 0, length);
    IOReturn kr = transfer_with_fallback(device, 0xA1, 0x01, packet, length);
    usleep(RAZER_WAIT_US);
    return kr;
}
