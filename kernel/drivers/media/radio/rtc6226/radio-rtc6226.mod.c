#include <linux/module.h>
#include <linux/export-internal.h>
#include <linux/compiler.h>

MODULE_INFO(name, KBUILD_MODNAME);

__visible struct module __this_module
__section(".gnu.linkonce.this_module") = {
	.name = KBUILD_MODNAME,
	.init = init_module,
#ifdef CONFIG_MODULE_UNLOAD
	.exit = cleanup_module,
#endif
	.arch = MODULE_ARCH_INIT,
};

MODULE_INFO(intree, "Y");


MODULE_INFO(depends, "");

MODULE_ALIAS("i2c:rtc6226");
MODULE_ALIAS("of:N*T*Crichwave,rtc6226");
MODULE_ALIAS("of:N*T*Crichwave,rtc6226C*");
MODULE_ALIAS("of:N*T*Crtc6226");
MODULE_ALIAS("of:N*T*Crtc6226C*");

MODULE_INFO(srcversion, "EEA20DF5689C0EF87B909A4");
