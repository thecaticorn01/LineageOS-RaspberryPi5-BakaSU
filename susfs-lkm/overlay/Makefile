# SPDX-License-Identifier: GPL-2.0
# Kleaf/kbuild external-module entry point for susfs4ksu-lkm. The real build
# directives live in Kbuild (an exact copy of upstream kernel/Makefile, whose
# own all:/clean: targets kbuild ignores). Kleaf runs `make -C <this dir>` with
# no goal, so the default target forwards the build into the kernel tree.
modules modules_install clean:
	$(MAKE) -C $(KERNEL_SRC) M=$(M) $(KBUILD_OPTIONS) $(@)

.PHONY: modules modules_install clean
