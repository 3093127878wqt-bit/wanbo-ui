ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = WanBoUI

WanBoUI_FILES = WBWEntry.m $(wildcard ../src/*.m)
WanBoUI_CFLAGS = -fobjc-arc -fblocks -I../src -I.
WanBoUI_FRAMEWORKS = UIKit Foundation Security CoreGraphics QuartzCore
WanBoUI_PRIVATE_FRAMEWORKS =

include $(THEOS_MAKE_PATH)/library.mk
