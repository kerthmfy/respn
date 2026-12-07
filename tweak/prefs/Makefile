TARGET = iphone:clang:6.1:6.0
ARCHS = armv7

THEOS ?= $(HOME)/theos
include $(THEOS)/makefiles/common.mk

# Settings > RE-SPN: favourite teams, the two alerts, the check interval and
# the iPad's default board, beside the mark and the acknowledgement.
BUNDLE_NAME = RESPNPrefs
# ESPNStore.m and ESPNNotify.m are the same sources the dylibs build, one level
# up: the page reads and writes the one preferences domain they read, never a
# copy of it.
RESPNPrefs_FILES = RESPNListController.m RESPNLeaguesController.m \
	RESPNTeamsController.m RESPNPickController.m ../ESPNStore.m ../ESPNNotify.m
RESPNPrefs_INSTALL_PATH = /Library/PreferenceBundles
# CoreGraphics too: the notice bar is laid out with CGRectGetWidth.
RESPNPrefs_FRAMEWORKS = UIKit CoreGraphics
RESPNPrefs_PRIVATE_FRAMEWORKS = Preferences
# -Wno-unused-function: ESPNRouter.h (imported for the league -> sport path map)
# is all static functions, and this page uses one of them.
# -I..: the store, the feed reader and the router's map live one level up, beside
# the two dylibs, so both build the very same copy of them.
RESPNPrefs_CFLAGS = -fobjc-arc -marm -Wno-unused-function -I.. \
	-DESPN_VERSION=\"$(shell sed -n 's/^Version: //p' ../control)\"

include $(THEOS_MAKE_PATH)/bundle.mk

# Theos can leave the bundle unsigned; iOS 6 traps an unsigned executable.
after-all::
	ldid -S $(THEOS_OBJ_DIR)/RESPNPrefs.bundle/RESPNPrefs
	otool -l $(THEOS_OBJ_DIR)/RESPNPrefs.bundle/RESPNPrefs | grep -q LC_CODE_SIGNATURE
