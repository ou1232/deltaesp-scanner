ARCHS = arm64
TARGET = iphone:clang:latest:14.0
INSTALL_PATH = /Applications

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = DeltaScanner

DeltaScanner_FILES = main.mm Scanner.mm
DeltaScanner_FRAMEWORKS = UIKit Foundation
DeltaScanner_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
DeltaScanner_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
