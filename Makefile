ARCHS = arm64
TARGET = iphone:clang:16.5:14.0
THEOS ?= $(HOME)/theos
export THEOS_PACKAGE_SCHEME = rootless
export DEBUG = 0
FINALPACKAGE = 1
# 版本号统一以 control 文件为准，避免 Makefile 与 control 不同步。
INSTALL_TARGET_PROCESSES = Aweme
export DY1201_BUILD_TIME := $(if $(DY1201_BUILD_TIME),$(DY1201_BUILD_TIME),$(shell TZ=Asia/Shanghai date '+%Y-%m-%d %H:%M'))

include $(THEOS)/makefiles/common.mk
TWEAK_NAME = DY1201
DY1201_FILES = $(wildcard Sources/*.m)
DY1201_CFLAGS = -fobjc-arc -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations -ISources -ffile-prefix-map=$(CURDIR)=. -fdebug-prefix-map=$(CURDIR)=. -DDY1201_BUILD_TIME='"$(DY1201_BUILD_TIME)"'
DY1201_FRAMEWORKS = UIKit Foundation QuartzCore WebKit AVKit AVFoundation QuickLook UserNotifications ImageIO JavaScriptCore
DY1201_LIBRARIES = sqlite3
DY1201_LDFLAGS = -lobjc
include $(THEOS_MAKE_PATH)/tweak.mk
