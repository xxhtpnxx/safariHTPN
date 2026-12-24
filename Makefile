ifeq ($(THEOS_PACKAGE_SCHEME),rootless)
TARGET := iphone:clang:latest:15.0
else
TARGET := iphone:clang:latest:14.0
endif
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = MobileSafari

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SafariHTPN
SafariHTPN_FILES = $(wildcard Sources/*.m) $(wildcard Sources/*.mm)
SafariHTPN_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-arc-performSelector-leaks
SafariHTPN_FRAMEWORKS = UIKit WebKit UniformTypeIdentifiers

include $(THEOS_MAKE_PATH)/tweak.mk
