#
# BakaSU manager app for LineageOS (optional).
#
# The kernel side of BakaSU is built into the kernel (CONFIG_KSU=y). The
# manager app is only needed to grant root to apps and manage modules. Run
# vendor/bakasu/fetch-manager.sh before building to bundle it; otherwise the
# build continues without it and the manager APK can be installed manually.
#

ifneq ($(wildcard vendor/bakasu/prebuilt/BakaSU.apk),)
PRODUCT_PACKAGES += \
    BakaSUManager
endif
