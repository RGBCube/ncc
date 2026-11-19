{
  perSystem =
    { pkgs, ... }:
    {
      packages.fast-workspace-switch = pkgs.callPackage (
        {
          stdenv,
          writeText,
          lib,
        }:
        stdenv.mkDerivation {
          pname = "fast-workspace-switch";
          version = "1.1.0";

          # SLOP: START
          src = writeText "fast-workspace-switch.m" /* objective-c */ ''
            #import <AppKit/AppKit.h>
            #include <dlfcn.h>
            #include <errno.h>
            #include <float.h>
            #include <mach/mach_time.h>
            #include <signal.h>
            #include <stdint.h>
            #include <stdlib.h>
            #include <string.h>
            #include <time.h>

            enum {
              PreferenceSetupMs = 250,
              PhaseGapMs = 50,
              GestureSettleMs = 150,
            };

            enum {
              GestureEventType = 30,
              GestureMarkerType = 29,
              DockSwipeType = 23,
              VelocityType = 9,
              SwipeSourceMarker = 33231,
              FixedPointScale = 65536,
            };

            typedef enum {
              GestureBegin = 1,
              GestureChange = 2,
              GestureEnd = 4,
            } SwipePhase;

            /* DockSwipe's private HID records, in Darwin's native little-endian format. */
            typedef struct __attribute__((packed)) {
              uint64_t timestamp, sender, options;
              uint32_t count;
            } HIDHeader;

            typedef struct __attribute__((packed)) {
              uint32_t size, type, options, depth;
              int32_t x, y, z;
              uint32_t mask;
              uint16_t motion, flavor;
              int32_t progress;
            } DockSwipe;

            typedef struct __attribute__((packed)) {
              uint32_t size, type, options, depth;
              int32_t x, y, z;
            } Velocity;

            _Static_assert(sizeof(HIDHeader) == 28, "Unexpected HID header layout");
            _Static_assert(sizeof(DockSwipe) == 40, "Unexpected DockSwipe layout");
            _Static_assert(sizeof(Velocity) == 28, "Unexpected velocity layout");

            static volatile sig_atomic_t interrupted;
            static CFStringRef const gestureKey =
                CFSTR("com.apple.trackpad.fourFingerHorizSwipeGesture");

            static void onSignal(int number) {
              interrupted = number;
            }

            static void waitMilliseconds(unsigned milliseconds) {
              struct timespec remaining = {
                .tv_sec = milliseconds / 1000,
                .tv_nsec = (milliseconds % 1000) * 1000000L,
              };
              while (nanosleep(&remaining, &remaining) && errno == EINTR) {}
            }

            static CGEventRef createSwipe(double magnitude, SwipePhase phase) {
              CGEventRef event = CGEventCreate(NULL);
              if (!event) return NULL;

              uint64_t timestamp = mach_absolute_time();
              double sign = magnitude < 0 ? -1 : 1;
              double progress = phase == GestureBegin ? 0 : magnitude;
              double velocity = sign * 150;

              /* Field 0x87 stores the float's bits, not its integer conversion. */
              float floatProgress = (float)progress;
              int32_t progressBits;
              memcpy(&progressBits, &floatProgress, sizeof(progressBits));

              /* CGEvent's private gesture fields, matching the BTT-style sender. */
              CGEventSetIntegerValueField(event, 0x37, GestureEventType);
              CGEventSetIntegerValueField(event, 0x6e, DockSwipeType);
              CGEventSetIntegerValueField(event, 0x84, phase);
              CGEventSetIntegerValueField(event, 0x86, phase);
              CGEventSetDoubleValueField(event, 0x7c, progress);
              CGEventSetIntegerValueField(event, 0x87, progressBits);
              CGEventSetIntegerValueField(event, 0x7b, 1);  /* Motion */
              CGEventSetIntegerValueField(event, 0xa5, 1);  /* Flags */
              CGEventSetDoubleValueField(event, 0x77, FLT_TRUE_MIN);
              CGEventSetDoubleValueField(event, 0x8b, FLT_TRUE_MIN);
              CGEventSetIntegerValueField(event, 0x29, SwipeSourceMarker);
              CGEventSetIntegerValueField(event, 0x88, 0);
              CGEventSetDoubleValueField(event, 0x7d, 0.1);
              CGEventSetDoubleValueField(event, 0x8a, 3);   /* Flavor */
              CGEventSetDoubleValueField(event, 0xa9, (double)timestamp);
              if (phase == GestureEnd) {
                CGEventSetDoubleValueField(event, 0x81, velocity);
                CGEventSetDoubleValueField(event, 0x82, velocity);
              }

              struct __attribute__((packed)) {
                HIDHeader header;
                DockSwipe swipe;
                Velocity velocity;
              } payload = {
                .header = {
                  .timestamp = timestamp,
                  .count = phase == GestureEnd ? 2 : 1,
                },
                .swipe = {
                  .size = sizeof(DockSwipe),
                  .type = DockSwipeType,
                  .options = phase << 24,
                  .x = (int32_t)(0.1 * FixedPointScale),
                  .motion = 1,
                  .flavor = 3,
                  /* The begin record uses a signed one-unit fixed-point nudge. */
                  .progress = phase == GestureBegin ? (int32_t)sign
                                                   : (int32_t)(progress * FixedPointScale),
                },
                .velocity = {
                  .size = sizeof(Velocity),
                  .type = VelocityType,
                  .depth = 1,
                  .x = (int32_t)(velocity * FixedPointScale),
                },
              };
              size_t payloadSize = sizeof(HIDHeader) + sizeof(DockSwipe);
              if (phase == GestureEnd) payloadSize += sizeof(Velocity);

              NSMutableData *data = [CFBridgingRelease(CGEventCreateData(NULL, event)) mutableCopy];
              CFRelease(event);
              if (!data) return NULL;

              /* Private field 4205: big-endian length/tag, followed by the HID records. */
              uint8_t fieldHeader[] = {
                (uint8_t)(payloadSize >> 8), (uint8_t)payloadSize, 0x10, 0x6d,
              };
              [data appendBytes:fieldHeader length:sizeof(fieldHeader)];
              [data appendBytes:&payload length:payloadSize];
              return CGEventCreateFromData(NULL, (__bridge CFDataRef)data);
            }

            static BOOL postSwipe(double magnitude) {
              CGEventRef marker = CGEventCreate(NULL);
              if (!marker) return NO;
              CGEventSetIntegerValueField(marker, 0x37, GestureMarkerType);
              CGEventSetIntegerValueField(marker, 0x29, SwipeSourceMarker);

              const SwipePhase phases[] = {GestureBegin, GestureChange, GestureEnd};
              BOOL ok = YES;
              for (size_t i = 0; i < sizeof(phases) / sizeof(phases[0]); i++) {
                CGEventRef event = createSwipe(magnitude, phases[i]);
                if (!event) {
                  ok = NO;
                  break;
                }
                CGEventPost(kCGSessionEventTap, event);
                CGEventPost(kCGSessionEventTap, marker);
                CFRelease(event);
                if (phases[i] != GestureEnd) waitMilliseconds(PhaseGapMs);
              }
              CFRelease(marker);
              return ok;
            }

            /* Scale gesture progress to the Space count on the pointer's display. */
            static NSUInteger spacesUnderPointer(void) {
              void *library = dlopen(
                  "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
                  RTLD_NOW | RTLD_LOCAL);
              int (*connection)(void) = library ? dlsym(library, "SLSMainConnectionID") : NULL;
              CFArrayRef (*copySpaces)(int) =
                  library ? dlsym(library, "SLSCopyManagedDisplaySpaces") : NULL;
              CFUUIDRef (*displayUUID)(CGDirectDisplayID) =
                  dlsym(RTLD_DEFAULT, "CGDisplayCreateUUIDFromDisplayID");
              if (!connection || !copySpaces || !displayUUID) return 2;

              CGEventRef event = CGEventCreate(NULL);
              if (!event) return 2;
              CGPoint point = CGEventGetLocation(event);
              CFRelease(event);

              CGDirectDisplayID display;
              uint32_t count;
              if (CGGetDisplaysWithPoint(point, 1, &display, &count) || count != 1) return 2;
              CFUUIDRef uuid = displayUUID(display);
              if (!uuid) return 2;
              NSString *displayName = CFBridgingRelease(CFUUIDCreateString(NULL, uuid));
              CFRelease(uuid);

              NSArray *displays = CFBridgingRelease(copySpaces(connection()));
              for (NSDictionary *entry in displays) {
                if ([entry[@"Display Identifier"] isEqual:displayName]) {
                  return MAX([entry[@"Spaces"] count], 2);
                }
              }
              return 2;
            }

            static BOOL synchronizePreferences(void) {
              return CFPreferencesSynchronize(kCFPreferencesAnyApplication,
                  kCFPreferencesCurrentUser, kCFPreferencesCurrentHost);
            }

            static BOOL setGesturePreference(id value) {
              CFPreferencesSetValue(gestureKey, (__bridge CFPropertyListRef)value,
                  kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost);
              BOOL ok = synchronizePreferences();
              [NSDistributedNotificationCenter.defaultCenter
                  postNotificationName:@"4FHorizSwipeDidChangeNotification"
                  object:nil userInfo:nil deliverImmediately:YES];
              return ok;
            }

            static BOOL switchWorkspaces(double magnitude, uint64_t count) {
              id original = CFBridgingRelease(CFPreferencesCopyValue(gestureKey,
                  kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost));
              BOOL needsOverride = ![original isEqual:@2];
              BOOL attemptedSwipe = NO;
              BOOL ok = YES;

              @try {
                if (needsOverride) {
                  ok = setGesturePreference(@2);
                  if (ok) waitMilliseconds(PreferenceSetupMs);
                }
                /* Finish a begun gesture, then stop before starting another. */
                for (uint64_t i = 0; ok && !interrupted && i < count; i++) {
                  if (i) waitMilliseconds(GestureSettleMs);
                  if (interrupted) break;
                  attemptedSwipe = YES;
                  ok = postSwipe(magnitude);
                }
              } @finally {
                /* Posting is asynchronous; allow the last gesture to settle. */
                if (attemptedSwipe) waitMilliseconds(GestureSettleMs);
                /* Restoring nil removes an originally absent key. */
                if (needsOverride && !setGesturePreference(original)) {
                  fputs("Could not synchronize restored gesture preference.\n", stderr);
                  ok = NO;
                }
              }
              return ok;
            }

            static BOOL parseCount(const char *text, uint64_t *count) {
              if (!*text) return NO;
              for (const char *p = text; *p; p++) {
                if (*p < '0' || *p > '9') return NO;
              }
              errno = 0;
              *count = strtoull(text, NULL, 10);
              return !errno && *count > 0;
            }

            int main(int argc, char **argv) {
              @autoreleasepool {
                uint64_t count;
                if (argc != 3 || (strcmp(argv[1], "left") && strcmp(argv[1], "right")) ||
                    !parseCount(argv[2], &count)) {
                  fprintf(stderr, "Usage: %s left|right COUNT\n", argv[0]);
                  return 1;
                }
                signal(SIGINT, onSignal);
                signal(SIGTERM, onSignal);
                signal(SIGHUP, onSignal);

                BOOL ok = NO;
                @try {
                  NSUInteger spaces = spacesUnderPointer();
                  double direction = strcmp(argv[1], "left") == 0 ? 1 : -1;
                  double magnitude = direction * 0.55 * (1 + 1.0 / (spaces - 1));
                  if (!synchronizePreferences()) {
                    fputs("Cannot read gesture preferences.\n", stderr);
                    return 1;
                  }
                  ok = switchWorkspaces(magnitude, count);
                } @catch (NSException *exception) {
                  fprintf(stderr, "%s\n", exception.reason.UTF8String);
                  ok = NO;
                }
                return interrupted ? 128 + interrupted : (ok ? 0 : 1);
              }
            }
          '';
          # SLOP: END

          dontUnpack = true;
          dontConfigure = true;

          buildPhase = /* bash */ ''
            $CC -O2 -fobjc-arc -Wall -Wextra \
              -framework AppKit \
              -framework CoreGraphics \
              -framework CoreFoundation \
              -o fast-workspace-switch $src
          '';

          installPhase = /* bash */ ''
            mkdir --parents "$out/bin"
            install --mode=755 fast-workspace-switch "$out/bin/"
          '';

          meta = {
            description = "Fast workspace switcher for Darwin";
            platforms = lib.platforms.darwin;
            mainProgram = "fast-workspace-switch";
          };
        }
      ) { };
    };
}
