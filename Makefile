TARGET := iphone:clang:latest:14.0
ARCHS = arm64

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = HomeGestureTS

HomeGestureTS_FILES = $(wildcard src/*.m)
HomeGestureTS_FRAMEWORKS = UIKit Foundation
HomeGestureTS_CFLAGS = -fobjc-arc
HomeGestureTS_CODESIGN_FLAGS = -Sentitlements.plist
HomeGestureTS_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/application.mk
