#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <CoreBluetooth/CoreBluetooth.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <dlfcn.h>

// ============================================================================
// BLE Continuity / Nearby Recovery Parser (ported from nearby_probe.m)
// ============================================================================

static NSDictionary *RecoveryFieldsFromData(NSData *data) {
    if (!data || data.length < 2) return nil;
    const uint8_t *b = (const uint8_t *)data.bytes;
    if (b[0] != 0x4c || b[1] != 0x00) return nil;
    NSDictionary *match = nil;
    for (NSUInteger pos = 2; pos < data.length; ) {
        if (data.length - pos < 2) return nil;
        uint8_t type = b[pos++];
        uint8_t length = b[pos++];
        if (length > data.length - pos) return nil;
        if (type == 0x0f && length >= 3 && b[pos + 1] == 0x25) {
            if ((b[pos] & 0x80) && length < 5) return nil;
            match = @{
                @"nearbyActionType": @37,
                @"nearbyActionFlags": @(b[pos]),
                @"nearbyActionLength": @(length)
            };
        }
        pos += length;
    }
    return match;
}

// ============================================================================
//
