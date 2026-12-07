TARGET = iphone:clang:6.1:6.0
ARCHS = armv7

THEOS ?= $(HOME)/theos
include $(THEOS)/makefiles/common.mk

# Two dylibs, one package: the iPhone app (ScoreCenter) and the iPad app
# (ScoreCenterXL) are separate builds with their own routes, so each gets its own
# code instead of one dylib answering for both.
TWEAK_NAME = RESPN RESPNPad
# The store and the alert code are one copy each, built into both dylibs: the
# two apps are separate processes and cannot share an object, so they share the
# preferences domain instead (ESPNStore.h) and each runs its own check.
RESPN_FILES = Tweak.xm ESPNStore.m ESPNNotify.m ESPNNotifier.m
RESPN_FRAMEWORKS = Foundation UIKit CoreGraphics
# -marm is REQUIRED, not an optimisation choice.
#
# With the modern Xcode toolchain, a plain armv7 dylib is compiled Thumb-2 but
# ld writes EVEN pointers into __DATA,__mod_init_func. iOS 6's dyld calls those
# pointers as ARM code, decodes the Thumb stream as garbage and the process dies
# with SIGILL ("Illegal instruction: 4") before main() -- which looks exactly
# like "the tweak never loaded" / "Substrate is broken".
# Never drop this flag.
RESPN_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function -marm
RESPNPad_FILES = PadTweak.xm ESPNStore.m ESPNNotify.m ESPNNotifier.m
RESPNPad_FRAMEWORKS = Foundation UIKit CoreGraphics MediaPlayer
RESPNPad_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function -marm

include $(THEOS_MAKE_PATH)/tweak.mk

# Settings > RE-SPN: the favourites, the two notices, the check interval, the
# iPad's default board and a test notice.
SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk

# Theos can leave the dylib unsigned; iOS 6 traps an unsigned injected dylib.
after-all::
	for d in RESPN RESPNPad; do \
		ldid -S $(THEOS_OBJ_DIR)/$$d.dylib && \
		otool -l $(THEOS_OBJ_DIR)/$$d.dylib | grep -q LC_CODE_SIGNATURE || exit 1; \
	done
