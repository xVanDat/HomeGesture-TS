TARGET := iphone:clang:latest:14.0
ARCHS = arm64

include $(THEOS)/makefiles/common.mk

TOOL_NAME = homegesturehelper

homegesturehelper_FILES = main.m
homegesturehelper_FRAMEWORKS = Foundation
homegesturehelper_CFLAGS = -fobjc-arc
homegesturehelper_CODESIGN_FLAGS = -Sentitlements.plist
homegesturehelper_INSTALL_PATH = /usr/local/bin

include $(THEOS_MAKE_PATH)/tool.mk
