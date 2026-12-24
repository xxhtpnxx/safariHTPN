export THEOS_PACKAGE_SCHEME = rootless
TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = MobileSafari

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SafariHTPN
SafariHTPN_FILES = $(wildcard Sources/*.m) $(wildcard Sources/*.mm)
SafariHTPN_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-arc-performSelector-leaks
SafariHTPN_FRAMEWORKS = UIKit WebKit UniformTypeIdentifiers

include $(THEOS_MAKE_PATH)/tweak.mk

# Trang trong app Cài đặt
BUNDLE_NAME = SafariHTPNPrefs
SafariHTPNPrefs_FILES = Prefs/RootController.m
SafariHTPNPrefs_CFLAGS = -fobjc-arc
SafariHTPNPrefs_FRAMEWORKS = UIKit
SafariHTPNPrefs_LDFLAGS = -F$(THEOS_PROJECT_DIR)/Vendor -framework Preferences
SafariHTPNPrefs_RESOURCE_DIRS = Prefs/Resources
SafariHTPNPrefs_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
