TARGET = iphone:clang:6.1:6.0
ARCHS = armv7

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = ESPNRemote
ESPNRemote_FILES = Remote.xm
# -marm is mandatory on iOS 6: a Thumb-2 build puts even pointers in
# __mod_init_func, dyld calls them as ARM and the app dies with SIGILL.
ESPNRemote_CFLAGS = -fobjc-arc -marm
ESPNRemote_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics
# The store's and the notifier's own functions are in the app's dylib, not in
# this one: they are looked up when the app loads them, not when this links.
ESPNRemote_LDFLAGS = -undefined dynamic_lookup

include $(THEOS)/makefiles/tweak.mk
