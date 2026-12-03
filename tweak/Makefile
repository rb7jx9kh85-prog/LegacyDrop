ARCHS = armv7
TARGET = iphone:clang:9.3:6.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = LegacyDropShare
LegacyDropShare_FILES = Tweak.x
LegacyDropShare_CFLAGS = -fno-objc-arc -fno-modules -Wno-deprecated-declarations -Wno-deprecated-module-dot-map
LegacyDropShare_FRAMEWORKS = UIKit Foundation
LegacyDropShare_LDFLAGS = -lSystem

include $(THEOS_MAKE_PATH)/tweak.mk
