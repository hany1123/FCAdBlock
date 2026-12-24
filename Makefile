# FCAdBlock —— 通用去广告插件 v73（丰巢 HiveConsumer + 淘宝 Taobao4iPhone + 通用 App；运行时不依赖其它 tweak）
# 编译：make package          直接生成 Deep 档（默认 FC_VARIANT=deep）
# 如需 Pure 零 hook 对照版：FC_VARIANT=pure make package
# 巨魔注入用 .theos/obj/FCAdBlock.dylib
ARCHS = arm64
TARGET := iphone:clang:latest:13.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = FCAdBlock

# 全部是普通 Objective-C：不使用 Logos / CydiaSubstrate
FCAdBlock_FILES = $(wildcard src/*.m)
FCAdBlock_FRAMEWORKS = UIKit Foundation
FCAdBlock_CFLAGS = -fobjc-arc \
                   -Wno-deprecated-declarations -Wno-unused-variable \
                   -Wno-unused-function -Wno-unused-const-variable \
                   -DFC_SHOW_BADGE=1
FCAdBlock_LDFLAGS = -Wl,-undefined,dynamic_lookup

# v73：手机端直接编译默认即 Deep 档；FC_VARIANT=pure 时才编译零 hook 对照版
ifneq ($(FC_VARIANT),pure)
FCAdBlock_CFLAGS += -DFC_DEEP_HOOKS=1
endif

include $(THEOS_MAKE_PATH)/tweak.mk
