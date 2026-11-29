// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

// Prints how CoreGraphics fills and couples the fields of scroll events, and
// what AppKit reads from them.
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>

typedef struct __IOHIDEvent *IOHIDEventRef;
extern IOHIDEventRef CGEventCopyIOHIDEvent(CGEventRef);
typedef IOHIDEventRef (*CreateScroll)(CFAllocatorRef, uint64_t, double, double, double, uint32_t);
typedef double (*GetFloat)(IOHIDEventRef, uint32_t);
typedef void (*SetFloat)(IOHIDEventRef, uint32_t, double);

static const struct {
    const char *name;
    uint32_t field;
    int fixed;
} FIELDS[] = {
    {"line1", 11, 0},   {"line2", 12, 0},     {"fixed1", 93, 1}, {"fixed2", 94, 1},
    {"point1", 96, 0},  {"point2", 97, 0},    {"cont", 88, 0},   {"phase", 99, 0},
    {"count", 100, 0},  {"momentum", 123, 0}, {"acc1", 176, 0},  {"acc2", 175, 0},
    {"raw1", 178, 0},   {"raw2", 177, 0},
};

static void dump(const char *label, CGEventRef e) {
    printf("%-34s", label);
    for (size_t i = 0; i < sizeof FIELDS / sizeof *FIELDS; i++) {
        if (FIELDS[i].fixed)
            printf(" %s=%g", FIELDS[i].name, CGEventGetDoubleValueField(e, FIELDS[i].field));
        else
            printf(" %s=%lld", FIELDS[i].name, CGEventGetIntegerValueField(e, FIELDS[i].field));
    }
    printf(" fixed1i=%lld line1d=%g point1d=%g", CGEventGetIntegerValueField(e, 93),
           CGEventGetDoubleValueField(e, 11), CGEventGetDoubleValueField(e, 96));
    NSEvent *ns = [NSEvent eventWithCGEvent:e];
    printf(" | ns.dY=%g sdY=%g dX=%g sdX=%g precise=%d", ns.deltaY, ns.scrollingDeltaY, ns.deltaX,
           ns.scrollingDeltaX, ns.hasPreciseScrollingDeltas);
    IOHIDEventRef hid = CGEventCopyIOHIDEvent(e);
    printf(" hid=%s\n", hid ? "yes" : "no");
    if (hid) CFRelease(hid);
}

static CGEventRef make(CGEventSourceRef source, CGScrollEventUnit unit, int32_t y, int32_t x) {
    return CGEventCreateScrollWheelEvent2(source, unit, 2, y, x, 0);
}

static void label(char *buffer, size_t size, const char *format, ...) {
    va_list args;
    va_start(args, format);
    vsnprintf(buffer, size, format, args);
    va_end(args);
}

int main(void) {
    @autoreleasepool {
        char text[128];
        CGEventSourceRef hidState = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
        CGEventSourceRef privateState = CGEventSourceCreate(kCGEventSourceStatePrivate);
        printf("pixels per line: hid=%g private=%g\n", CGEventSourceGetPixelsPerLine(hidState),
               CGEventSourceGetPixelsPerLine(privateState));

        printf("\n# Created events\n");
        int32_t lines[][2] = {{1, 0}, {3, 0}, {-3, 0}, {0, 0}, {0, 2}, {1, -1}, {10, 0}};
        for (size_t i = 0; i < sizeof lines / sizeof *lines; i++) {
            CGEventRef e = make(NULL, kCGScrollEventUnitLine, lines[i][0], lines[i][1]);
            label(text, sizeof text, "line(%d,%d)", lines[i][0], lines[i][1]);
            dump(text, e);
            CFRelease(e);
        }
        int32_t pixels[][2] = {{10, 0}, {30, 0}, {-7, 0}, {5, 0}, {1, 0}, {0, -25}, {4, 0}, {15, 0}};
        for (size_t i = 0; i < sizeof pixels / sizeof *pixels; i++) {
            CGEventRef e = make(NULL, kCGScrollEventUnitPixel, pixels[i][0], pixels[i][1]);
            label(text, sizeof text, "pixel(%d,%d)", pixels[i][0], pixels[i][1]);
            dump(text, e);
            CFRelease(e);
        }

        printf("\n# Writes to one field, on line(1,0) and pixel(7,0), each continuous both ways\n");
        for (int unit = 0; unit < 2; unit++) {
            for (int cont = 0; cont < 2; cont++) {
                const char *u = unit ? "pixel(7)" : "line(1)";
                CGEventRef base = unit ? make(NULL, kCGScrollEventUnitPixel, 7, 0)
                                       : make(NULL, kCGScrollEventUnitLine, 1, 0);
                CGEventSetIntegerValueField(base, 88, cont);
                label(text, sizeof text, "%s cont=%d", u, cont);
                dump(text, base);
                CGEventRef e = CGEventCreateCopy(base);
                CGEventSetIntegerValueField(e, 11, 3);
                label(text, sizeof text, "%s cont=%d line1:=3", u, cont);
                dump(text, e);
                CFRelease(e);
                e = CGEventCreateCopy(base);
                CGEventSetIntegerValueField(e, 11, -3);
                label(text, sizeof text, "%s cont=%d line1:=-3", u, cont);
                dump(text, e);
                CFRelease(e);
                e = CGEventCreateCopy(base);
                CGEventSetDoubleValueField(e, 93, 3.0);
                label(text, sizeof text, "%s cont=%d fixed1:=3.0", u, cont);
                dump(text, e);
                CFRelease(e);
                e = CGEventCreateCopy(base);
                CGEventSetIntegerValueField(e, 96, 30);
                label(text, sizeof text, "%s cont=%d point1:=30", u, cont);
                dump(text, e);
                CFRelease(e);
                e = CGEventCreateCopy(base);
                CGEventSetIntegerValueField(e, 11, 3);
                CGEventSetDoubleValueField(e, 93, 3.0);
                CGEventSetIntegerValueField(e, 96, 30);
                label(text, sizeof text, "%s cont=%d all:=3,3.0,30", u, cont);
                dump(text, e);
                CFRelease(e);
                e = CGEventCreateCopy(base);
                CGEventSetIntegerValueField(e, 96, 30);
                CGEventSetDoubleValueField(e, 93, 3.0);
                CGEventSetIntegerValueField(e, 11, 3);
                label(text, sizeof text, "%s cont=%d all reversed order", u, cont);
                dump(text, e);
                CFRelease(e);
                e = CGEventCreateCopy(base);
                CGEventSetIntegerValueField(e, 12, 2);
                label(text, sizeof text, "%s cont=%d line2:=2", u, cont);
                dump(text, e);
                CFRelease(e);
                CFRelease(base);
            }
        }

        printf("\n# Sources with other line heights\n");
        CGEventSourceSetPixelsPerLine(privateState, 20);
        printf("private pixels per line now %g\n", CGEventSourceGetPixelsPerLine(privateState));
        CGEventRef tall = make(privateState, kCGScrollEventUnitLine, 2, 0);
        dump("line(2) from 20 px source", tall);
        CGEventSourceRef derived = CGEventCreateSourceFromEvent(tall);
        printf("source from event: %g pixels per line\n",
               derived ? CGEventSourceGetPixelsPerLine(derived) : -1.0);
        CGEventSetIntegerValueField(tall, 11, 3);
        dump("line1:=3 on 20 px source", tall);
        CFRelease(tall);
        tall = make(privateState, kCGScrollEventUnitPixel, 30, 0);
        dump("pixel(30) from 20 px source", tall);
        CFRelease(tall);

        printf("\n# HID scroll events\n");
        void *iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
        CreateScroll create = (CreateScroll)dlsym(iokit, "IOHIDEventCreateScrollEvent");
        GetFloat get = (GetFloat)dlsym(iokit, "IOHIDEventGetFloatValue");
        SetFloat set = (SetFloat)dlsym(iokit, "IOHIDEventSetFloatValue");
        printf("IOHIDEventCreateScrollEvent=%p get=%p set=%p\n", create, get, set);
        if (create && get && set) {
            IOHIDEventRef hid = create(kCFAllocatorDefault, 0, 2.0, -5.0, 0.0, 0);
            printf("created %p: x=%g y=%g\n", hid, hid ? get(hid, 6 << 16) : 0,
                   hid ? get(hid, (6 << 16) | 1) : 0);
            if (hid) {
                set(hid, (6 << 16) | 1, 7.5);
                printf("after set y=7.5: x=%g y=%g\n", get(hid, 6 << 16), get(hid, (6 << 16) | 1));
                CFRelease(hid);
            }
        }
    }
    return 0;
}
