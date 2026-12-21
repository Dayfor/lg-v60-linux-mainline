// SPDX-License-Identifier: GPL-2.0
/*
 * Samsung S5KGW1 image sensor driver for LG V60 ThinQ (timelm)
 * Register tables extracted from LG V60 vendor sensormodule calibration data.
 */

#include <linux/clk.h>
#include <linux/delay.h>
#include <linux/gpio/consumer.h>
#include <linux/i2c.h>
#include <linux/module.h>
#include <linux/pm_runtime.h>
#include <linux/regulator/consumer.h>
#include <linux/units.h>
#include <media/v4l2-cci.h>
#include <media/v4l2-ctrls.h>
#include <media/v4l2-device.h>
#include <media/v4l2-fwnode.h>

#include "s5kgw1_ois_fw.h"

#define S5KGW1_LINK_FREQ			1248000000ULL
#define S5KGW1_PIXEL_RATE			1920000000ULL
#define S5KGW1_MCLK_FREQ			(19200 * HZ_PER_KHZ)
#define S5KGW1_DATA_LANES			3

#define S5KGW1_REG_CHIP_ID			CCI_REG16(0x0000)
#define S5KGW1_CHIP_ID			0x0971

#define S5KGW1_REG_PAGE_SEL		CCI_REG16(0xfcfc)
#define S5KGW1_PAGE_MAIN			0x4000

#define S5KGW1_REG_CTRL_MODE		CCI_REG16(0x0100)
#define S5KGW1_MODE_STREAMING		BIT(8)
#define S5KGW1_VFLIP			BIT(1)
#define S5KGW1_HFLIP			BIT(0)

#define S5KGW1_REG_EXPOSURE		CCI_REG16(0x0202)
#define S5KGW1_EXPOSURE_MIN		4
#define S5KGW1_EXPOSURE_STEP		1
#define S5KGW1_EXPOSURE_MARGIN		16

#define S5KGW1_REG_AGAIN			CCI_REG16(0x0204)
#define S5KGW1_AGAIN_MIN			1
#define S5KGW1_AGAIN_MAX			16
#define S5KGW1_AGAIN_STEP			1
#define S5KGW1_AGAIN_DEFAULT		1
#define S5KGW1_AGAIN_SHIFT			5

#define S5KGW1_OIS_I2C_ADDR		0x3e
#define S5KGW1_OIS_CMD_IO_ADR		CCI_REG32(0xc000)
#define S5KGW1_OIS_CMD_IO_DAT		CCI_REG32(0xd000)
#define S5KGW1_OIS_CMD_REMAP_MAIN	CCI_REG32(0xf000)
#define S5KGW1_OIS_CMD_ROMVER		CCI_REG32(0xf00f)
#define S5KGW1_OIS_OLD_VER		0x20161121U
#define S5KGW1_OIS_CMD_CENTER		CCI_REG32(0xf010)
#define S5KGW1_OIS_SRV_OFF		0x00000000U
#define S5KGW1_OIS_SRV_ON		0x00000003U
#define S5KGW1_OIS_CMD_ENABLE		CCI_REG32(0xf012)
#define S5KGW1_OIS_DISABLE		0x00000000U
#define S5KGW1_OIS_ENABLE		0x00000001U
#define S5KGW1_OIS_CMD_MODE		CCI_REG32(0xf013)
#define S5KGW1_OIS_STILL_MODE		0x00000001U
#define S5KGW1_OIS_CMD_GYRO_WR		CCI_REG32(0xf01e)
#define S5KGW1_OIS_CMD_ZSRV		CCI_REG32(0xf01f)
#define S5KGW1_OIS_CMD_STATUS		CCI_REG32(0xf100)
#define S5KGW1_OIS_REG_DMA_CS		CCI_REG32(0x0100)
#define S5KGW1_OIS_REG_DMB_CS		CCI_REG32(0x0104)
#define S5KGW1_OIS_REG_PM_CS		CCI_REG32(0x0110)
#define S5KGW1_OIS_SYSDSP_REMAP		0xd000acU
#define S5KGW1_OIS_ROMINFO		0xe0500cU

#define S5KGW1_REG_VTS			CCI_REG16(0x0340)
#define S5KGW1_VTS_MAX			0xffff

#define S5KGW1_REG_TEST_PATTERN		CCI_REG16(0x0600)

#define S5KGW1_NATIVE_WIDTH		9248
#define S5KGW1_NATIVE_HEIGHT		6936

#define to_s5kgw1(_sd)			container_of(_sd, struct s5kgw1, sd)

static const s64 s5kgw1_link_freq_menu[] = {
	S5KGW1_LINK_FREQ,
};

static const u32 s5kgw1_mbus_formats[] = {
	MEDIA_BUS_FMT_SGRBG10_1X10,	MEDIA_BUS_FMT_SRGGB10_1X10,
	MEDIA_BUS_FMT_SBGGR10_1X10,	MEDIA_BUS_FMT_SGBRG10_1X10,
};

struct s5kgw1_reg_list {
	const struct cci_reg_sequence *regs;
	unsigned int num_regs;
};

struct s5kgw1_mode {
	u32 width;
	u32 height;
	u32 hts;
	u32 vts;
	u32 vts_def;
	u32 exposure;
	struct v4l2_rect crop;
	struct s5kgw1_reg_list reg_list;
};

static const char * const s5kgw1_test_pattern_menu[] = {
	"Disabled",
	"Solid colour",
	"Colour bars",
	"Fade to grey colour bars",
	"PN9",
};

static const char * const s5kgw1_supply_names[] = {
	"vdda",
	"vddio",
};

#define S5KGW1_NUM_SUPPLIES	ARRAY_SIZE(s5kgw1_supply_names)

struct s5kgw1 {
	struct device *dev;
	struct regmap *regmap;
	struct clk *mclk;
	struct gpio_desc *reset_gpio;
	struct regulator_bulk_data supplies[S5KGW1_NUM_SUPPLIES];
	struct regulator *vddd;
	struct regulator *ois_mvdd;
	struct regulator *ois_afvdd;
	struct i2c_client *ois_client;
	struct regmap *ois_regmap;

	struct v4l2_subdev sd;
	struct media_pad pad;

	struct v4l2_ctrl_handler ctrl_handler;
	struct v4l2_ctrl *link_freq;
	struct v4l2_ctrl *pixel_rate;
	struct v4l2_ctrl *hblank;
	struct v4l2_ctrl *vblank;
	struct v4l2_ctrl *exposure;
	struct v4l2_ctrl *vflip;
	struct v4l2_ctrl *hflip;

	const struct s5kgw1_mode *mode;
};

static const struct cci_reg_sequence s5kgw1_init_pre_regs[] = {
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6010), 0x0001 },
};

static const struct cci_reg_sequence s5kgw1_init_post_regs[] = {
	{ CCI_REG16(0x6000), 0x0005 },
	{ CCI_REG16(0x6214), 0xf9f0 },
	{ CCI_REG16(0x6218), 0xf150 },
	{ CCI_REG16(0x6028), 0x2001 },
	{ CCI_REG16(0x602a), 0xfb74 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x00f0 },
	{ CCI_REG16(0x6f12), 0xfeb8 },
	{ CCI_REG16(0x602a), 0xfd78 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x2de9 },
	{ CCI_REG16(0x6f12), 0xf041 },
	{ CCI_REG16(0x6f12), 0x00f0 },
	{ CCI_REG16(0x6f12), 0xf8f9 },
	{ CCI_REG16(0x6f12), 0x20b9 },
	{ CCI_REG16(0x6f12), 0x0122 },
	{ CCI_REG16(0x6f12), 0x0021 },
	{ CCI_REG16(0x6f12), 0x1648 },
	{ CCI_REG16(0x6f12), 0xfff7 },
	{ CCI_REG16(0x6f12), 0xcafb },
	{ CCI_REG16(0x6f12), 0x164d },
	{ CCI_REG16(0x6f12), 0x1548 },
	{ CCI_REG16(0x6f12), 0x0022 },
	{ CCI_REG16(0x6f12), 0xa863 },
	{ CCI_REG16(0x6f12), 0x6b6c },
	{ CCI_REG16(0x6f12), 0x1549 },
	{ CCI_REG16(0x6f12), 0x1548 },
	{ CCI_REG16(0x6f12), 0x9847 },
	{ CCI_REG16(0x6f12), 0x154e },
	{ CCI_REG16(0x6f12), 0x0022 },
	{ CCI_REG16(0x6f12), 0x1549 },
	{ CCI_REG16(0x6f12), 0xb063 },
	{ CCI_REG16(0x6f12), 0x6b6c },
	{ CCI_REG16(0x6f12), 0x1548 },
	{ CCI_REG16(0x6f12), 0x9847 },
	{ CCI_REG16(0x6f12), 0xf064 },
	{ CCI_REG16(0x6f12), 0x1448 },
	{ CCI_REG16(0x6f12), 0x00f5 },
	{ CCI_REG16(0x6f12), 0xfc64 },
	{ CCI_REG16(0x6f12), 0xb0f8 },
	{ CCI_REG16(0x6f12), 0xe077 },
	{ CCI_REG16(0x6f12), 0xf069 },
	{ CCI_REG16(0x6f12), 0x00f0 },
	{ CCI_REG16(0x6f12), 0x8af8 },
	{ CCI_REG16(0x6f12), 0x2080 },
	{ CCI_REG16(0x6f12), 0x6b6c },
	{ CCI_REG16(0x6f12), 0x0022 },
	{ CCI_REG16(0x6f12), 0x1049 },
	{ CCI_REG16(0x6f12), 0x1048 },
	{ CCI_REG16(0x6f12), 0x9847 },
	{ CCI_REG16(0x6f12), 0xf061 },
	{ CCI_REG16(0x6f12), 0x0d49 },
	{ CCI_REG16(0x6f12), 0x2780 },
	{ CCI_REG16(0x6f12), 0x43f6 },
	{ CCI_REG16(0x6f12), 0x1000 },
	{ CCI_REG16(0x6f12), 0xc1f8 },
	{ CCI_REG16(0x6f12), 0xc407 },
	{ CCI_REG16(0x6f12), 0x0d49 },
	{ CCI_REG16(0x6f12), 0x0968 },
	{ CCI_REG16(0x6f12), 0x4883 },
	{ CCI_REG16(0x6f12), 0xbde8 },
	{ CCI_REG16(0x6f12), 0xf081 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0xfd74 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0xfe21 },
	{ CCI_REG16(0x6f12), 0x2000 },
	{ CCI_REG16(0x6f12), 0x9b20 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0xfe61 },
	{ CCI_REG16(0x6f12), 0x0001 },
	{ CCI_REG16(0x6f12), 0x63ad },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0xf780 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0xfef5 },
	{ CCI_REG16(0x6f12), 0x0002 },
	{ CCI_REG16(0x6f12), 0x2773 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0x4c00 },
	{ CCI_REG16(0x6f12), 0x2002 },
	{ CCI_REG16(0x6f12), 0x0047 },
	{ CCI_REG16(0x6f12), 0x0002 },
	{ CCI_REG16(0x6f12), 0xcf27 },
	{ CCI_REG16(0x6f12), 0x2000 },
	{ CCI_REG16(0x6f12), 0x0c60 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x2de9 },
	{ CCI_REG16(0x6f12), 0xf041 },
	{ CCI_REG16(0x6f12), 0x00f0 },
	{ CCI_REG16(0x6f12), 0xadf9 },
	{ CCI_REG16(0x6f12), 0xc84d },
	{ CCI_REG16(0x6f12), 0x4ff2 },
	{ CCI_REG16(0x6f12), 0x5e54 },
	{ CCI_REG16(0x6f12), 0x0021 },
	{ CCI_REG16(0x6f12), 0x685c },
	{ CCI_REG16(0x6f12), 0x78b1 },
	{ CCI_REG16(0x6f12), 0x01eb },
	{ CCI_REG16(0x6f12), 0xc102 },
	{ CCI_REG16(0x6f12), 0x05eb },
	{ CCI_REG16(0x6f12), 0x8202 },
	{ CCI_REG16(0x6f12), 0x0a32 },
	{ CCI_REG16(0x6f12), 0x2046 },
	{ CCI_REG16(0x6f12), 0x0023 },
	{ CCI_REG16(0x6f12), 0x4ff0 },
	{ CCI_REG16(0x6f12), 0x8046 },
	{ CCI_REG16(0x6f12), 0x32f8 },
	{ CCI_REG16(0x6f12), 0x027b },
	{ CCI_REG16(0x6f12), 0x3752 },
	{ CCI_REG16(0x6f12), 0x5b1c },
	{ CCI_REG16(0x6f12), 0x801c },
	{ CCI_REG16(0x6f12), 0x122b },
	{ CCI_REG16(0x6f12), 0xf6d3 },
	{ CCI_REG16(0x6f12), 0x2434 },
	{ CCI_REG16(0x6f12), 0x491c },
	{ CCI_REG16(0x6f12), 0x0929 },
	{ CCI_REG16(0x6f12), 0xe9d3 },
	{ CCI_REG16(0x6f12), 0xbde8 },
	{ CCI_REG16(0x6f12), 0xf081 },
	{ CCI_REG16(0x6f12), 0x10b5 },
	{ CCI_REG16(0x6f12), 0x0446 },
	{ CCI_REG16(0x6f12), 0x00f0 },
	{ CCI_REG16(0x6f12), 0x92f9 },
	{ CCI_REG16(0x6f12), 0x2070 },
	{ CCI_REG16(0x6f12), 0x00f0 },
	{ CCI_REG16(0x6f12), 0x94f9 },
	{ CCI_REG16(0x6f12), 0x6070 },
	{ CCI_REG16(0x6f12), 0xb748 },
	{ CCI_REG16(0x6f12), 0x90f8 },
	{ CCI_REG16(0x6f12), 0x2e06 },
	{ CCI_REG16(0x6f12), 0x28b3 },
	{ CCI_REG16(0x6f12), 0x0228 },
	{ CCI_REG16(0x6f12), 0x29d0 },
	{ CCI_REG16(0x6f12), 0x0120 },
	{ CCI_REG16(0x6f12), 0xb449 },
	{ CCI_REG16(0x6f12), 0x0123 },
	{ CCI_REG16(0x6f12), 0x91f8 },
	{ CCI_REG16(0x6f12), 0xc115 },
	{ CCI_REG16(0x6f12), 0x4143 },
	{ CCI_REG16(0x6f12), 0xc1f3 },
	{ CCI_REG16(0x6f12), 0x4700 },
	{ CCI_REG16(0x6f12), 0x2178 },
	{ CCI_REG16(0x6f12), 0xc840 },
	{ CCI_REG16(0x6f12), 0xaf49 },
	{ CCI_REG16(0x6f12), 0xa070 },
	{ CCI_REG16(0x6f12), 0x6278 },
	{ CCI_REG16(0x6f12), 0x91f8 },
	{ CCI_REG16(0x6f12), 0xc015 },
	{ CCI_REG16(0x6f12), 0x4908 },
	{ CCI_REG16(0x6f12), 0xd140 },
	{ CCI_REG16(0x6f12), 0x4200 },
	{ CCI_REG16(0x6f12), 0x03fa },
	{ CCI_REG16(0x6f12), 0x02f0 },
	{ CCI_REG16(0x6f12), 0xe170 },
	{ CCI_REG16(0x6f12), 0x401e },
	{ CCI_REG16(0x6f12), 0x2071 },
	{ CCI_REG16(0x6f12), 0x4900 },
	{ CCI_REG16(0x6f12), 0x03fa },
	{ CCI_REG16(0x6f12), 0x01f0 },
	{ CCI_REG16(0x6f12), 0x401e },
	{ CCI_REG16(0x6f12), 0x6071 },
	{ CCI_REG16(0x6f12), 0xa648 },
	{ CCI_REG16(0x6f12), 0x90f8 },
	{ CCI_REG16(0x6f12), 0x2e06 },
	{ CCI_REG16(0x6f12), 0x0028 },
	{ CCI_REG16(0x6f12), 0x01d1 },
	{ CCI_REG16(0x6f12), 0xa549 },
	{ CCI_REG16(0x6f12), 0xc880 },
	{ CCI_REG16(0x6f12), 0x10bd },
	{ CCI_REG16(0x6f12), 0xa44a },
	{ CCI_REG16(0x6f12), 0x40f2 },
	{ CCI_REG16(0x6f12), 0x5551 },
	{ CCI_REG16(0x6f12), 0x0120 },
	{ CCI_REG16(0x6f12), 0x1180 },
	{ CCI_REG16(0x6f12), 0xd6e7 },
	{ CCI_REG16(0x6f12), 0x9f48 },
	{ CCI_REG16(0x6f12), 0x90f8 },
	{ CCI_REG16(0x6f12), 0x7a09 },
	{ CCI_REG16(0x6f12), 0xd2e7 },
	{ CCI_REG16(0x6f12), 0x010c },
	{ CCI_REG16(0x6f12), 0xc900 },
	{ CCI_REG16(0x6f12), 0x80b2 },
	{ CCI_REG16(0x6f12), 0x4242 },
	{ CCI_REG16(0x6f12), 0x1040 },
	{ CCI_REG16(0x6f12), 0xb0fa },
	{ CCI_REG16(0x6f12), 0x80f0 },
	{ CCI_REG16(0x6f12), 0xa1f5 },
	{ CCI_REG16(0x6f12), 0x4231 },
	{ CCI_REG16(0x6f12), 0xc0f1 },
	{ CCI_REG16(0x6f12), 0x1f00 },
	{ CCI_REG16(0x6f12), 0x0844 },
	{ CCI_REG16(0x6f12), 0x80b2 },
	{ CCI_REG16(0x6f12), 0x7047 },
	{ CCI_REG16(0x6f12), 0x2de9 },
	{ CCI_REG16(0x6f12), 0xf047 },
	{ CCI_REG16(0x6f12), 0x9849 },
	{ CCI_REG16(0x6f12), 0x8146 },
	{ CCI_REG16(0x6f12), 0x0888 },
	{ CCI_REG16(0x6f12), 0x934a },
	{ CCI_REG16(0x6f12), 0x92f8 },
	{ CCI_REG16(0x6f12), 0x7131 },
	{ CCI_REG16(0x6f12), 0x00ee },
	{ CCI_REG16(0x6f12), 0x103a },
	{ CCI_REG16(0x6f12), 0xb8ee },
	{ CCI_REG16(0x6f12), 0x400a },
	{ CCI_REG16(0x6f12), 0x9fed },
	{ CCI_REG16(0x6f12), 0x941a },
	{ CCI_REG16(0x6f12), 0x31ee },
	{ CCI_REG16(0x6f12), 0x400a },
	{ CCI_REG16(0x6f12), 0xc0ee },
	{ CCI_REG16(0x6f12), 0x010a },
	{ CCI_REG16(0x6f12), 0x00ee },
	{ CCI_REG16(0x6f12), 0x100a },
	{ CCI_REG16(0x6f12), 0xb8ee },
	{ CCI_REG16(0x6f12), 0x400a },
	{ CCI_REG16(0x6f12), 0x20ee },
	{ CCI_REG16(0x6f12), 0x800a },
	{ CCI_REG16(0x6f12), 0xfcee },
	{ CCI_REG16(0x6f12), 0xc00a },
	{ CCI_REG16(0x6f12), 0x10ee },
	{ CCI_REG16(0x6f12), 0x900a },
	{ CCI_REG16(0x6f12), 0x0880 },
	{ CCI_REG16(0x6f12), 0x8b1c },
	{ CCI_REG16(0x6f12), 0x1888 },
	{ CCI_REG16(0x6f12), 0x92f8 },
	{ CCI_REG16(0x6f12), 0x7011 },
	{ CCI_REG16(0x6f12), 0x00ee },
	{ CCI_REG16(0x6f12), 0x901a },
	{ CCI_REG16(0x6f12), 0xf8ee },
	{ CCI_REG16(0x6f12), 0x600a },
	{ CCI_REG16(0x6f12), 0x71ee },
	{ CCI_REG16(0x6f12), 0x600a },
	{ CCI_REG16(0x6f12), 0xc0ee },
	{ CCI_REG16(0x6f12), 0x811a },
	{ CCI_REG16(0x6f12), 0x00ee },
	{ CCI_REG16(0x6f12), 0x900a },
	{ CCI_REG16(0x6f12), 0xf8ee },
	{ CCI_REG16(0x6f12), 0x600a },
	{ CCI_REG16(0x6f12), 0x61ee },
	{ CCI_REG16(0x6f12), 0xa00a },
	{ CCI_REG16(0x6f12), 0xf4ee },
	{ CCI_REG16(0x6f12), 0xc00a },
	{ CCI_REG16(0x6f12), 0xf1ee },
	{ CCI_REG16(0x6f12), 0x10fa },
	{ CCI_REG16(0x6f12), 0x01dc },
	{ CCI_REG16(0x6f12), 0xf0ee },
	{ CCI_REG16(0x6f12), 0x400a },
	{ CCI_REG16(0x6f12), 0xfcee },
	{ CCI_REG16(0x6f12), 0xe00a },
	{ CCI_REG16(0x6f12), 0x10ee },
	{ CCI_REG16(0x6f12), 0x900a },
	{ CCI_REG16(0x6f12), 0x1880 },
	{ CCI_REG16(0x6f12), 0x7c49 },
	{ CCI_REG16(0x6f12), 0x891e },
	{ CCI_REG16(0x6f12), 0x0888 },
	{ CCI_REG16(0x6f12), 0x9246 },
	{ CCI_REG16(0x6f12), 0x92f8 },
	{ CCI_REG16(0x6f12), 0x7221 },
	{ CCI_REG16(0x6f12), 0x00ee },
	{ CCI_REG16(0x6f12), 0x902a },
	{ CCI_REG16(0x6f12), 0xf8ee },
	{ CCI_REG16(0x6f12), 0x600a },
	{ CCI_REG16(0x6f12), 0x71ee },
	{ CCI_REG16(0x6f12), 0x600a },
	{ CCI_REG16(0x6f12), 0xc0ee },
	{ CCI_REG16(0x6f12), 0x811a },
	{ CCI_REG16(0x6f12), 0x00ee },
	{ CCI_REG16(0x6f12), 0x900a },
	{ CCI_REG16(0x6f12), 0xf8ee },
	{ CCI_REG16(0x6f12), 0x600a },
	{ CCI_REG16(0x6f12), 0x61ee },
	{ CCI_REG16(0x6f12), 0xa00a },
	{ CCI_REG16(0x6f12), 0xf4ee },
	{ CCI_REG16(0x6f12), 0xc00a },
	{ CCI_REG16(0x6f12), 0xf1ee },
	{ CCI_REG16(0x6f12), 0x10fa },
	{ CCI_REG16(0x6f12), 0x01dd },
	{ CCI_REG16(0x6f12), 0xb0ee },
	{ CCI_REG16(0x6f12), 0x600a },
	{ CCI_REG16(0x6f12), 0xbcee },
	{ CCI_REG16(0x6f12), 0xc00a },
	{ CCI_REG16(0x6f12), 0x10ee },
	{ CCI_REG16(0x6f12), 0x100a },
	{ CCI_REG16(0x6f12), 0x0880 },
	{ CCI_REG16(0x6f12), 0x6e48 },
	{ CCI_REG16(0x6f12), 0x90f8 },
	{ CCI_REG16(0x6f12), 0x2c11 },
	{ CCI_REG16(0x6f12), 0x0229 },
	{ CCI_REG16(0x6f12), 0x01d1 },
	{ CCI_REG16(0x6f12), 0xb0f8 },
	{ CCI_REG16(0x6f12), 0x2e91 },
	{ CCI_REG16(0x6f12), 0x6b4e },
	{ CCI_REG16(0x6f12), 0xdff8 },
	{ CCI_REG16(0x6f12), 0xb081 },
	{ CCI_REG16(0x6f12), 0x0024 },
	{ CCI_REG16(0x6f12), 0x4246 },
	{ CCI_REG16(0x6f12), 0x18f8 },
	{ CCI_REG16(0x6f12), 0x0410 },
	{ CCI_REG16(0x6f12), 0xc9b3 },
	{ CCI_REG16(0x6f12), 0x4fea },
	{ CCI_REG16(0x6f12), 0xd900 },
	{ CCI_REG16(0x6f12), 0x0229 },
	{ CCI_REG16(0x6f12), 0x03d1 },
	{ CCI_REG16(0x6f12), 0xd6f8 },
	{ CCI_REG16(0x6f12), 0xfc13 },
	{ CCI_REG16(0x6f12), 0x4843 },
	{ CCI_REG16(0x6f12), 0x400b },
	{ CCI_REG16(0x6f12), 0x02eb },
	{ CCI_REG16(0x6f12), 0x4401 },
	{ CCI_REG16(0x6f12), 0x4b88 },
	{ CCI_REG16(0x6f12), 0x8342 },
	{ CCI_REG16(0x6f12), 0x01d3 },
	{ CCI_REG16(0x6f12), 0x0020 },
	{ CCI_REG16(0x6f12), 0x03e0 },
	{ CCI_REG16(0x6f12), 0xc988 },
	{ CCI_REG16(0x6f12), 0x8142 },
	{ CCI_REG16(0x6f12), 0x03d8 },
	{ CCI_REG16(0x6f12), 0x0220 },
	{ CCI_REG16(0x6f12), 0x3119 },
	{ CCI_REG16(0x6f12), 0x81f8 },
	{ CCI_REG16(0x6f12), 0x940a },
	{ CCI_REG16(0x6f12), 0x04eb },
	{ CCI_REG16(0x6f12), 0x4400 },
	{ CCI_REG16(0x6f12), 0x0025 },
	{ CCI_REG16(0x6f12), 0x08eb },
	{ CCI_REG16(0x6f12), 0x0017 },
	{ CCI_REG16(0x6f12), 0x16e0 },
	{ CCI_REG16(0x6028), 0x2002 },
	{ CCI_REG16(0x602a), 0x0000 },
	{ CCI_REG16(0x6f12), 0x04eb },
	{ CCI_REG16(0x6f12), 0x4403 },
	{ CCI_REG16(0x6f12), 0x1b01 },
	{ CCI_REG16(0x6f12), 0x03eb },
	{ CCI_REG16(0x6f12), 0x4101 },
	{ CCI_REG16(0x6f12), 0x3319 },
	{ CCI_REG16(0x6f12), 0x93f8 },
	{ CCI_REG16(0x6f12), 0x943a },
	{ CCI_REG16(0x6f12), 0x03eb },
	{ CCI_REG16(0x6f12), 0x0802 },
	{ CCI_REG16(0x6f12), 0x0a44 },
	{ CCI_REG16(0x6f12), 0x0aeb },
	{ CCI_REG16(0x6f12), 0x0411 },
	{ CCI_REG16(0x6f12), 0x01eb },
	{ CCI_REG16(0x6f12), 0x4501 },
	{ CCI_REG16(0x6f12), 0x5289 },
	{ CCI_REG16(0x6f12), 0xb1f8 },
	{ CCI_REG16(0x6f12), 0x4e11 },
	{ CCI_REG16(0x6f12), 0xfff7 },
	{ CCI_REG16(0x6f12), 0xd5fa },
	{ CCI_REG16(0x6f12), 0x6d1c },
	{ CCI_REG16(0x6f12), 0x082d },
	{ CCI_REG16(0x6f12), 0x06d2 },
	{ CCI_REG16(0x6f12), 0x05eb },
	{ CCI_REG16(0x6f12), 0x4501 },
	{ CCI_REG16(0x6f12), 0x07eb },
	{ CCI_REG16(0x6f12), 0x4100 },
	{ CCI_REG16(0x6f12), 0xc089 },
	{ CCI_REG16(0x6f12), 0x0028 },
	{ CCI_REG16(0x6f12), 0xe1d1 },
	{ CCI_REG16(0x6f12), 0x641c },
	{ CCI_REG16(0x6f12), 0x022c },
	{ CCI_REG16(0x6f12), 0xbed3 },
	{ CCI_REG16(0x6f12), 0xbde8 },
	{ CCI_REG16(0x6f12), 0xf087 },
	{ CCI_REG16(0x6f12), 0x2de9 },
	{ CCI_REG16(0x6f12), 0xf74f },
	{ CCI_REG16(0x6f12), 0x8b46 },
	{ CCI_REG16(0x6f12), 0x4849 },
	{ CCI_REG16(0x6f12), 0x49f2 },
	{ CCI_REG16(0x6f12), 0x0d00 },
	{ CCI_REG16(0x6f12), 0x1446 },
	{ CCI_REG16(0x6f12), 0xa1f8 },
	{ CCI_REG16(0x6f12), 0x6200 },
	{ CCI_REG16(0x6f12), 0x5946 },
	{ CCI_REG16(0x6f12), 0x0098 },
	{ CCI_REG16(0x6f12), 0xfdf7 },
	{ CCI_REG16(0x6f12), 0x1fff },
	{ CCI_REG16(0x6f12), 0x9bf8 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x0228 },
	{ CCI_REG16(0x6f12), 0x6ed1 },
	{ CCI_REG16(0x6f12), 0x424a },
	{ CCI_REG16(0x6f12), 0x4ff0 },
	{ CCI_REG16(0x6f12), 0x010a },
	{ CCI_REG16(0x6f12), 0x4ff4 },
	{ CCI_REG16(0x6f12), 0x805e },
	{ CCI_REG16(0x6f12), 0x82f8 },
	{ CCI_REG16(0x6f12), 0x03a1 },
	{ CCI_REG16(0x6f12), 0xc4f8 },
	{ CCI_REG16(0x6f12), 0x0ce0 },
	{ CCI_REG16(0x6f12), 0x6088 },
	{ CCI_REG16(0x6f12), 0xe188 },
	{ CCI_REG16(0x6f12), 0x0002 },
	{ CCI_REG16(0x6f12), 0xb0fb },
	{ CCI_REG16(0x6f12), 0xf1f0 },
	{ CCI_REG16(0x6f12), 0x3149 },
	{ CCI_REG16(0x6f12), 0x85b2 },
	{ CCI_REG16(0x6f12), 0x0020 },
	{ CCI_REG16(0x6f12), 0xb1f8 },
	{ CCI_REG16(0x6f12), 0x6e11 },
	{ CCI_REG16(0x6f12), 0x9146 },
	{ CCI_REG16(0x6f12), 0x0e03 },
	{ CCI_REG16(0x6f12), 0x99f8 },
	{ CCI_REG16(0x6f12), 0x0411 },
	{ CCI_REG16(0x6f12), 0x00eb },
	{ CCI_REG16(0x6f12), 0x4008 },
	{ CCI_REG16(0x6f12), 0x01eb },
	{ CCI_REG16(0x6f12), 0x4101 },
	{ CCI_REG16(0x6f12), 0x09eb },
	{ CCI_REG16(0x6f12), 0x0111 },
	{ CCI_REG16(0x6f12), 0x01eb },
	{ CCI_REG16(0x6f12), 0x8803 },
	{ CCI_REG16(0x6f12), 0xb3f8 },
	{ CCI_REG16(0x6f12), 0x0cc1 },
	{ CCI_REG16(0x6f12), 0xb3f8 },
	{ CCI_REG16(0x6f12), 0x0811 },
	{ CCI_REG16(0x6f12), 0xb6fb },
	{ CCI_REG16(0x6f12), 0xfcfc },
	{ CCI_REG16(0x6f12), 0xb3f8 },
	{ CCI_REG16(0x6f12), 0x0a21 },
	{ CCI_REG16(0x6f12), 0xc3f8 },
	{ CCI_REG16(0x6f12), 0x10c1 },
	{ CCI_REG16(0x6f12), 0x09eb },
	{ CCI_REG16(0x6f12), 0x400c },
	{ CCI_REG16(0x6f12), 0xbcf8 },
	{ CCI_REG16(0x6f12), 0x9030 },
	{ CCI_REG16(0x6f12), 0x03b1 },
	{ CCI_REG16(0x6f12), 0x1946 },
	{ CCI_REG16(0x6f12), 0xbcf8 },
	{ CCI_REG16(0x6f12), 0x9830 },
	{ CCI_REG16(0x6f12), 0x03b1 },
	{ CCI_REG16(0x6f12), 0x1a46 },
	{ CCI_REG16(0x6f12), 0x0b02 },
	{ CCI_REG16(0x6f12), 0xb3fb },
	{ CCI_REG16(0x6f12), 0xf2f3 },
	{ CCI_REG16(0x6f12), 0x9bb2 },
	{ CCI_REG16(0x6f12), 0x09eb },
	{ CCI_REG16(0x6f12), 0x8808 },
	{ CCI_REG16(0x6f12), 0xb6fb },
	{ CCI_REG16(0x6f12), 0xf3f7 },
	{ CCI_REG16(0x6f12), 0xa8f8 },
	{ CCI_REG16(0x6f12), 0xc811 },
	{ CCI_REG16(0x6f12), 0x09eb },
	{ CCI_REG16(0x6f12), 0x8001 },
	{ CCI_REG16(0x6f12), 0xa8f8 },
	{ CCI_REG16(0x6f12), 0xca21 },
	{ CCI_REG16(0x6f12), 0xa8f8 },
	{ CCI_REG16(0x6f12), 0xcc31 },
	{ CCI_REG16(0x6f12), 0x401c },
	{ CCI_REG16(0x6f12), 0xc1f8 },
	{ CCI_REG16(0x6f12), 0xf871 },
	{ CCI_REG16(0x6f12), 0x0428 },
	{ CCI_REG16(0x6f12), 0xccdb },
	{ CCI_REG16(0x6f12), 0x7146 },
	{ CCI_REG16(0x6f12), 0x8d42 },
	{ CCI_REG16(0x6f12), 0x04d9 },
	{ CCI_REG16(0x6f12), 0x89f8 },
	{ CCI_REG16(0x6f12), 0x02a1 },
	{ CCI_REG16(0x6f12), 0xa560 },
	{ CCI_REG16(0x6f12), 0x7546 },
	{ CCI_REG16(0x6f12), 0x03e0 },
	{ CCI_REG16(0x6f12), 0x0022 },
	{ CCI_REG16(0x6f12), 0x89f8 },
	{ CCI_REG16(0x6f12), 0x0221 },
	{ CCI_REG16(0x6f12), 0xa160 },
	{ CCI_REG16(0x6f12), 0x009a },
	{ CCI_REG16(0x6f12), 0xe808 },
	{ CCI_REG16(0x6f12), 0x1060 },
	{ CCI_REG16(0x6f12), 0x134a },
	{ CCI_REG16(0x6f12), 0xa2f8 },
	{ CCI_REG16(0x6f12), 0xd201 },
	{ CCI_REG16(0x6f12), 0x9bf8 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x2070 },
	{ CCI_REG16(0x6f12), 0x0098 },
	{ CCI_REG16(0x6f12), 0x4ff6 },
	{ CCI_REG16(0x6f12), 0xff72 },
	{ CCI_REG16(0x6f12), 0x0068 },
	{ CCI_REG16(0x6f12), 0x02ea },
	{ CCI_REG16(0x6f12), 0xc000 },
	{ CCI_REG16(0x6f12), 0xa080 },
	{ CCI_REG16(0x6f12), 0x2a03 },
	{ CCI_REG16(0x6f12), 0xb2fb },
	{ CCI_REG16(0x6f12), 0xf0f0 },
	{ CCI_REG16(0x6f12), 0x8842 },
	{ CCI_REG16(0x6f12), 0x05d0 },
	{ CCI_REG16(0x6f12), 0x89f8 },
	{ CCI_REG16(0x6f12), 0x02a1 },
	{ CCI_REG16(0x6f12), 0xa168 },
	{ CCI_REG16(0x6f12), 0x4143 },
	{ CCI_REG16(0x6f12), 0x080b },
	{ CCI_REG16(0x6f12), 0xa060 },
	{ CCI_REG16(0x6f12), 0xbde8 },
	{ CCI_REG16(0x6f12), 0xfe8f },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0xfc00 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0x8810 },
	{ CCI_REG16(0x6f12), 0x4001 },
	{ CCI_REG16(0x6f12), 0xb000 },
	{ CCI_REG16(0x6f12), 0x4001 },
	{ CCI_REG16(0x6f12), 0xbc06 },
	{ CCI_REG16(0x6f12), 0x4001 },
	{ CCI_REG16(0x6f12), 0x991c },
	{ CCI_REG16(0x6f12), 0x42c8 },
	{ CCI_REG16(0x6f12), 0x0000 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0x8070 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0x4c00 },
	{ CCI_REG16(0x6f12), 0x2000 },
	{ CCI_REG16(0x6f12), 0x2000 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0x56a0 },
	{ CCI_REG16(0x6f12), 0x2001 },
	{ CCI_REG16(0x6f12), 0xf800 },
	{ CCI_REG16(0x6f12), 0x40f6 },
	{ CCI_REG16(0x6f12), 0x0b2c },
	{ CCI_REG16(0x6f12), 0xc0f2 },
	{ CCI_REG16(0x6f12), 0x020c },
	{ CCI_REG16(0x6f12), 0x6047 },
	{ CCI_REG16(0x6f12), 0x4df2 },
	{ CCI_REG16(0x6f12), 0x0f2c },
	{ CCI_REG16(0x6f12), 0xc0f2 },
	{ CCI_REG16(0x6f12), 0x020c },
	{ CCI_REG16(0x6f12), 0x6047 },
	{ CCI_REG16(0x6f12), 0x4df2 },
	{ CCI_REG16(0x6f12), 0x973c },
	{ CCI_REG16(0x6f12), 0xc0f2 },
	{ CCI_REG16(0x6f12), 0x020c },
	{ CCI_REG16(0x6f12), 0x6047 },
	{ CCI_REG16(0x6f12), 0x4df2 },
	{ CCI_REG16(0x6f12), 0x8f3c },
	{ CCI_REG16(0x6f12), 0xc0f2 },
	{ CCI_REG16(0x6f12), 0x020c },
	{ CCI_REG16(0x6f12), 0x6047 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6000), 0x0005 },
	{ CCI_REG16(0x001e), 0x5a15 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x36ca), 0x1fff },
	{ CCI_REG16(0x36cc), 0x1fff },
	{ CCI_REG16(0x368c), 0x387f },
	{ CCI_REG16(0x368e), 0xfffc },
	{ CCI_REG16(0x37b0), 0x000a },
	{ CCI_REG16(0x37b4), 0x0014 },
	{ CCI_REG16(0x37b6), 0x0013 },
	{ CCI_REG16(0x37b2), 0x0018 },
	{ CCI_REG16(0x37ba), 0x0011 },
	{ CCI_REG16(0x3684), 0x5008 },
	{ CCI_REG16(0x235c), 0x0009 },
	{ CCI_REG16(0x37a8), 0x0000 },
	{ CCI_REG16(0x3680), 0x0000 },
	{ CCI_REG16(0x3682), 0x0280 },
	{ CCI_REG16(0x36da), 0xc000 },
	{ CCI_REG16(0x37a0), 0x0000 },
	{ CCI_REG16(0x2594), 0x002b },
	{ CCI_REG16(0x259c), 0x05ea },
	{ CCI_REG16(0x25a4), 0x05ff },
	{ CCI_REG16(0x25ac), 0x05ff },
	{ CCI_REG16(0x25b4), 0x002b },
	{ CCI_REG16(0x25bc), 0x05ea },
	{ CCI_REG16(0x25c4), 0x05ff },
	{ CCI_REG16(0x25cc), 0x05ff },
	{ CCI_REG16(0x3690), 0xffea },
	{ CCI_REG16(0x285c), 0x0101 },
	{ CCI_REG16(0x286c), 0x0234 },
	{ CCI_REG16(0x2474), 0x0110 },
	{ CCI_REG16(0x247c), 0x00f8 },
	{ CCI_REG16(0x3694), 0x000f },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x2c62), 0x8001 },
	{ CCI_REG16(0x2c64), 0x8001 },
	{ CCI_REG16(0x2c66), 0x8001 },
	{ CCI_REG16(0x2c68), 0x8001 },
	{ CCI_REG16(0x2c6a), 0x8030 },
	{ CCI_REG16(0x2c6c), 0x8030 },
	{ CCI_REG16(0x2c6e), 0x8030 },
	{ CCI_REG16(0x2c70), 0x8030 },
	{ CCI_REG16(0x236c), 0x0009 },
	{ CCI_REG16(0x249c), 0x000a },
	{ CCI_REG16(0x3686), 0x0808 },
	{ CCI_REG16(0x37a2), 0x002d },
	{ CCI_REG16(0x1388), 0x0080 },
	{ CCI_REG16(0x2124), 0x0100 },
	{ CCI_REG16(0x2126), 0x1e00 },
	{ CCI_REG16(0x200a), 0x0000 },
	{ CCI_REG16(0x2010), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xfc00), 0x0001 },
	{ CCI_REG16(0xfc02), 0x0101 },
	{ CCI_REG16(0xfc04), 0x0000 },
	{ CCI_REG16(0xfc06), 0x0000 },
	{ CCI_REG16(0xfc08), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0114), 0x0200 },
	{ CCI_REG16(0x040c), 0x0000 },
	{ CCI_REG16(0x0400), 0x1010 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x3652), 0x0401 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0fe8), 0x3600 },
	{ CCI_REG16(0x0b06), 0x0101 },
	{ CCI_REG16(0x0fea), 0x1240 },
	{ CCI_REG16(0x0bc8), 0x0001 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x22fe), 0x0303 },
	{ CCI_REG16(0x4fd6), 0x060d },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0d80), 0x1388 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0x8680), 0x0001 },
	{ CCI_REG16(0x8682), 0x0000 },
	{ CCI_REG16(0x8680), 0x0101 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x207a), 0x0a00 },
	{ CCI_REG16(0x4fa0), 0x0104 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xf84a), 0x0100 },
	{ CCI_REG16(0xf88c), 0x0000 },
	{ CCI_REG16(0xf8a6), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x593c), 0x0108 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xf800), 0x0200 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x593e), 0x1002 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xf80e), 0x0000 },
	{ CCI_REG16(0xf81c), 0x0000 },
	{ CCI_REG16(0xf828), 0x0000 },
	{ CCI_REG16(0xf82a), 0x0000 },
	{ CCI_REG16(0xf82c), 0x0000 },
	{ CCI_REG16(0xf82e), 0x0000 },
	{ CCI_REG16(0xf83a), 0x0000 },
	{ CCI_REG16(0xf846), 0x0000 },
	{ CCI_REG16(0xf848), 0x0000 },
	{ CCI_REG16(0xf806), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x5960), 0x0500 },
	{ CCI_REG16(0x5964), 0x3f01 },
	{ CCI_REG16(0x5970), 0x3f00 },
	{ CCI_REG16(0x59a0), 0x3f00 },
	{ CCI_REG16(0x59a4), 0x3f01 },
	{ CCI_REG16(0x59b0), 0x3f00 },
	{ CCI_REG16(0x59e0), 0x3f00 },
	{ CCI_REG16(0x59e4), 0x3f01 },
	{ CCI_REG16(0x5a20), 0x3f00 },
	{ CCI_REG16(0x5a24), 0x3f01 },
	{ CCI_REG16(0x591e), 0x0040 },
	{ CCI_REG16(0x5920), 0x0040 },
	{ CCI_REG16(0x5922), 0x0040 },
	{ CCI_REG16(0x5924), 0x0040 },
	{ CCI_REG16(0x5926), 0xffc0 },
	{ CCI_REG16(0x5928), 0xffc0 },
	{ CCI_REG16(0x592a), 0xffc0 },
	{ CCI_REG16(0x592c), 0xffc0 },
	{ CCI_REG16(0x5878), 0x0204 },
	{ CCI_REG16(0x37bc), 0x0100 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xfd6e), 0x0200 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x37c4), 0x0001 },
	{ CCI_REG16(0x37c6), 0x0008 },
	{ CCI_REG16(0x37c8), 0x0002 },
	{ CCI_REG16(0x37ca), 0x0010 },
	{ CCI_REG16(0x37cc), 0x0000 },
	{ CCI_REG16(0x1ff4), 0x0101 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xf8a0), 0x0050 },
	{ CCI_REG16(0xf8a2), 0x0060 },
	{ CCI_REG16(0xf8a4), 0x0070 },
	{ CCI_REG16(0xf890), 0x0000 },
	{ CCI_REG16(0xf892), 0x0000 },
	{ CCI_REG16(0xf894), 0x0000 },
	{ CCI_REG16(0xf896), 0x0000 },
	{ CCI_REG16(0xf898), 0x0000 },
	{ CCI_REG16(0xf89a), 0x0000 },
	{ CCI_REG16(0xf89c), 0x0000 },
	{ CCI_REG16(0xf89e), 0x0000 },
	{ CCI_REG16(0xf8d8), 0x0000 },
	{ CCI_REG16(0xf8da), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x40f8), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0b2e), 0x0001 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x642e), 0x0052 },
	{ CCI_REG16(0x6430), 0x0000 },
	{ CCI_REG16(0x815e), 0x0047 },
	{ CCI_REG16(0x8160), 0x0004 },
	{ CCI_REG16(0x816e), 0x0048 },
	{ CCI_REG16(0x8170), 0x0004 },
	{ CCI_REG16(0x817e), 0x0049 },
	{ CCI_REG16(0x8180), 0x0004 },
	{ CCI_REG16(0x85ee), 0x00a4 },
	{ CCI_REG16(0x85f0), 0x0004 },
	{ CCI_REG16(0x85fe), 0x00a5 },
	{ CCI_REG16(0x8600), 0x0004 },
	{ CCI_REG16(0x860e), 0x00a6 },
	{ CCI_REG16(0x8610), 0x0004 },
	{ CCI_REG16(0x861e), 0x00a7 },
	{ CCI_REG16(0x8620), 0x0004 },
	{ CCI_REG16(0x862e), 0x00a8 },
	{ CCI_REG16(0x8630), 0x0004 },
	{ CCI_REG16(0x863e), 0x00a9 },
	{ CCI_REG16(0x8640), 0x0004 },
	{ CCI_REG16(0x864e), 0x00aa },
	{ CCI_REG16(0x8650), 0x0004 },
	{ CCI_REG16(0x865e), 0x00ab },
	{ CCI_REG16(0x8660), 0x0004 },
	{ CCI_REG16(0x866e), 0x00ac },
	{ CCI_REG16(0x8670), 0x0004 },
	{ CCI_REG16(0x867e), 0x00ad },
	{ CCI_REG16(0x8680), 0x0004 },
	{ CCI_REG16(0x868e), 0x00ae },
	{ CCI_REG16(0x8690), 0x0004 },
	{ CCI_REG16(0x869e), 0x00af },
	{ CCI_REG16(0x86a0), 0x0004 },
	{ CCI_REG16(0x81c2), 0x003c },
	{ CCI_REG16(0x81c4), 0x003c },
	{ CCI_REG16(0x81c6), 0x003c },
	{ CCI_REG16(0x81c8), 0x003c },
	{ CCI_REG16(0x81ca), 0x003c },
	{ CCI_REG16(0x81cc), 0x003c },
	{ CCI_REG16(0x642c), 0x0078 },
	{ CCI_REG16(0x87be), 0x00d0 },
	{ CCI_REG16(0x87c0), 0x0020 },
	{ CCI_REG16(0x87ce), 0x00d1 },
	{ CCI_REG16(0x87d0), 0x0020 },
	{ CCI_REG16(0x87de), 0x00d2 },
	{ CCI_REG16(0x87e0), 0x0020 },
	{ CCI_REG16(0x3dd6), 0x0000 },
	{ CCI_REG16(0x3dda), 0x0000 },
	{ CCI_REG16(0x3ddc), 0x0000 },
	{ CCI_REG16(0x3dde), 0x0000 },
	{ CCI_REG16(0x3de0), 0x0000 },
	{ CCI_REG16(0x3de4), 0x0000 },
	{ CCI_REG16(0x3de6), 0x0000 },
	{ CCI_REG16(0x3dea), 0x0000 },
	{ CCI_REG16(0x3dec), 0x0000 },
	{ CCI_REG16(0x3dee), 0x0000 },
	{ CCI_REG16(0x3df0), 0x0000 },
	{ CCI_REG16(0x3df4), 0x0000 },
	{ CCI_REG16(0x1336), 0x2000 },
	{ CCI_REG16(0x4fa4), 0xc804 },
	{ CCI_REG16(0x4fa6), 0x00ff },
	{ CCI_REG16(0x4fa8), 0x0704 },
	{ CCI_REG16(0x4faa), 0x0c00 },
	{ CCI_REG16(0x4fac), 0x0700 },
	{ CCI_REG16(0x4fbc), 0x1e00 },
	{ CCI_REG16(0x4fba), 0x2640 },
	{ CCI_REG16(0x4fc2), 0x001e },
	{ CCI_REG16(0x4fc4), 0x0014 },
	{ CCI_REG16(0x4fbe), 0x0100 },
	{ CCI_REG16(0x4fc0), 0x0170 },
	{ CCI_REG16(0x5042), 0x1388 },
	{ CCI_REG16(0x4fae), 0x0400 },
	{ CCI_REG16(0x4fca), 0x0002 },
	{ CCI_REG16(0x4fcc), 0x0003 },
	{ CCI_REG16(0x4fc6), 0x0040 },
	{ CCI_REG16(0x4fc8), 0x0037 },
	{ CCI_REG16(0x4fa0), 0x0105 },
	{ CCI_REG16(0x4fa2), 0x080a },
	{ CCI_REG16(0x4fa4), 0xff04 },
	{ CCI_REG16(0x5012), 0x036d },
	{ CCI_REG16(0x4fea), 0x0008 },
	{ CCI_REG16(0x4fec), 0x0707 },
	{ CCI_REG16(0x4fee), 0x0606 },
	{ CCI_REG16(0x4ff0), 0x0504 },
	{ CCI_REG16(0x4ff2), 0x0301 },
	{ CCI_REG16(0x4ff4), 0x050b },
	{ CCI_REG16(0x4ff6), 0x0d0f },
	{ CCI_REG16(0x4ff8), 0x1216 },
	{ CCI_REG16(0x4ffa), 0x1718 },
	{ CCI_REG16(0x5010), 0x0100 },
	{ CCI_REG16(0x4fe6), 0x0505 },
	{ CCI_REG16(0x4fe8), 0x0402 },
	{ CCI_REG16(0x5040), 0x06d0 },
	{ CCI_REG16(0x6444), 0x0001 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0x4f4c), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x2336), 0xfffe },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xf8c2), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x134c), 0x0340 },
	{ CCI_REG16(0x505e), 0x123d },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0fe8), 0x1000 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x5056), 0x1000 },
	{ CCI_REG16(0x5058), 0x2000 },
	{ CCI_REG16(0x505a), 0x5000 },
	{ CCI_REG16(0x505c), 0x6000 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xfd70), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x36ce), 0x0001 },
	{ CCI_REG16(0x36d0), 0x0003 },
	{ CCI_REG16(0x36d2), 0x000e },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6000), 0x0085 },
};

static const struct cci_reg_sequence s5kgw1_mode_4624x3468_regs[] = {
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6000), 0x0005 },
	{ CCI_REG16(0x0136), 0x1300 },
	{ CCI_REG16(0x013e), 0x00c8 },
	{ CCI_REG16(0x081e), 0x0900 },
	{ CCI_REG16(0x081c), 0x0000 },
	{ CCI_REG16(0x6b5c), 0xe222 },
	{ CCI_REG16(0x6b5e), 0x00ff },
	{ CCI_REG16(0x6b76), 0xe000 },
	{ CCI_REG16(0x6a12), 0x0001 },
<<<<<<< HEAD
	{ CCI_REG16(0xf446), 0x023f },
	{ CCI_REG16(0xf448), 0x00a1 },
	{ CCI_REG16(0x011c), 0x0101 },
	{ CCI_REG16(0x0344), 0x0900 },
	{ CCI_REG16(0x0346), 0x06c0 },
	{ CCI_REG16(0x0348), 0x1b3f },
	{ CCI_REG16(0x034a), 0x145f },
	{ CCI_REG16(0x034c), 0x1210 },
	{ CCI_REG16(0x034e), 0x0d8c },
	{ CCI_REG16(0x0350), 0x0018 },
	{ CCI_REG16(0x0352), 0x000a },
	{ CCI_REG16(0x0380), 0x0001 },
	{ CCI_REG16(0x0382), 0x0001 },
	{ CCI_REG16(0x0384), 0x0001 },
	{ CCI_REG16(0x0386), 0x0001 },
	{ CCI_REG16(0x0900), 0x0011 },
=======
	{ CCI_REG16(0xf446), 0x0007 },
	{ CCI_REG16(0xf448), 0x0000 },
	{ CCI_REG16(0x011c), 0x0101 },
	{ CCI_REG16(0x0344), 0x0000 },
	{ CCI_REG16(0x0346), 0x0000 },
	{ CCI_REG16(0x0348), 0x243f },
	{ CCI_REG16(0x034a), 0x1b1f },
	{ CCI_REG16(0x034c), 0x1210 },
	{ CCI_REG16(0x034e), 0x0d8c },
	{ CCI_REG16(0x0350), 0x0008 },
	{ CCI_REG16(0x0352), 0x0002 },
	{ CCI_REG16(0x0380), 0x0002 },
	{ CCI_REG16(0x0382), 0x0002 },
	{ CCI_REG16(0x0384), 0x0002 },
	{ CCI_REG16(0x0386), 0x0002 },
	{ CCI_REG16(0x0900), 0x2222 },
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0x0404), 0x1000 },
	{ CCI_REG16(0x0408), 0x0100 },
	{ CCI_REG16(0x040a), 0x0100 },
	{ CCI_REG16(0x0304), 0x0002 },
	{ CCI_REG16(0x030c), 0x0000 },
	{ CCI_REG16(0x0306), 0x004b },
	{ CCI_REG16(0x0302), 0x0001 },
	{ CCI_REG16(0x0300), 0x0003 },
	{ CCI_REG16(0x030e), 0x0003 },
	{ CCI_REG16(0x0312), 0x0000 },
	{ CCI_REG16(0x0310), 0x00c3 },
	{ CCI_REG16(0x030a), 0x0001 },
	{ CCI_REG16(0x0308), 0x0008 },
<<<<<<< HEAD
	{ CCI_REG16(0x0342), 0x4524 },
	{ CCI_REG16(0x0340), 0x0e1a },
=======
	{ CCI_REG16(0x0342), 0x20e0 },
	{ CCI_REG16(0x0340), 0x1db4 },
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0x021e), 0x0000 },
	{ CCI_REG16(0x0d00), 0x0101 },
	{ CCI_REG16(0x0d02), 0x0101 },
	{ CCI_REG16(0x0114), 0x0201 },
<<<<<<< HEAD
	{ CCI_REG16(0x0d06), 0x0128 },
	{ CCI_REG16(0x0d08), 0x06d0 },
	{ CCI_REG16(0x0b08), 0x0001 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x4fb0), 0x0201 },
	{ CCI_REG16(0x1376), 0x14ff },
	{ CCI_REG16(0x36d6), 0x04de },
	{ CCI_REG16(0x36d8), 0x40ae },
	{ CCI_REG16(0x3670), 0x0000 },
	{ CCI_REG16(0x36aa), 0x0020 },
	{ CCI_REG16(0x36ac), 0x0028 },
	{ CCI_REG16(0x36ae), 0x0030 },
	{ CCI_REG16(0x36b0), 0x0038 },
	{ CCI_REG16(0x2090), 0x0100 },
	{ CCI_REG16(0x3670), 0x0001 },
	{ CCI_REG16(0x3672), 0x0000 },
	{ CCI_REG16(0x3678), 0x0705 },
	{ CCI_REG16(0x2000), 0x0000 },
	{ CCI_REG16(0x2002), 0x0200 },
	{ CCI_REG16(0x2006), 0x0200 },
	{ CCI_REG16(0x200c), 0x0000 },
	{ CCI_REG16(0x200e), 0x0000 },
	{ CCI_REG16(0x2012), 0x0000 },
	{ CCI_REG16(0x2014), 0x0000 },
	{ CCI_REG16(0x21bc), 0x0003 },
	{ CCI_REG16(0x21be), 0x0003 },
	{ CCI_REG16(0x21c0), 0x1100 },
	{ CCI_REG16(0x593c), 0x0110 },
	{ CCI_REG16(0x593e), 0x0802 },
	{ CCI_REG16(0x5940), 0x0402 },
	{ CCI_REG16(0x58ec), 0x0000 },
	{ CCI_REG16(0x5932), 0x0100 },
	{ CCI_REG16(0x5934), 0x0001 },
	{ CCI_REG16(0x5936), 0x0100 },
	{ CCI_REG16(0x5930), 0x0001 },
	{ CCI_REG16(0x5932), 0x0100 },
	{ CCI_REG16(0x5940), 0x0401 },
	{ CCI_REG16(0x5942), 0x0043 },
	{ CCI_REG16(0x5944), 0x0085 },
	{ CCI_REG16(0x5946), 0x06c7 },
	{ CCI_REG16(0x5948), 0x060d },
	{ CCI_REG16(0x594a), 0x004f },
	{ CCI_REG16(0x594c), 0x0089 },
	{ CCI_REG16(0x594e), 0x06cb },
	{ CCI_REG16(0x5950), 0x0602 },
=======
	{ CCI_REG16(0x0d06), 0x0248 },
	{ CCI_REG16(0x0d08), 0x0d8c },
	{ CCI_REG16(0x0b08), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x4fb0), 0x0301 },
	{ CCI_REG16(0x1376), 0x26ff },
	{ CCI_REG16(0x36d6), 0x44de },
	{ CCI_REG16(0x36d8), 0x40ae },
	{ CCI_REG16(0x3670), 0x0000 },
	{ CCI_REG16(0x36aa), 0x0020 },
	{ CCI_REG16(0x36ac), 0x0021 },
	{ CCI_REG16(0x36ae), 0x0030 },
	{ CCI_REG16(0x36b0), 0x0031 },
	{ CCI_REG16(0x2090), 0x0100 },
	{ CCI_REG16(0x3670), 0x0005 },
	{ CCI_REG16(0x3672), 0x0000 },
	{ CCI_REG16(0x3678), 0x0705 },
	{ CCI_REG16(0x2000), 0x0100 },
	{ CCI_REG16(0x2002), 0x00bf },
	{ CCI_REG16(0x2006), 0x00c0 },
	{ CCI_REG16(0x200c), 0x4000 },
	{ CCI_REG16(0x200e), 0xf402 },
	{ CCI_REG16(0x2012), 0x0003 },
	{ CCI_REG16(0x2014), 0xf404 },
	{ CCI_REG16(0x21bc), 0x0000 },
	{ CCI_REG16(0x21be), 0x0001 },
	{ CCI_REG16(0x21c0), 0x0000 },
	{ CCI_REG16(0x593c), 0x0108 },
	{ CCI_REG16(0x593e), 0x0402 },
	{ CCI_REG16(0x5940), 0x0402 },
	{ CCI_REG16(0x58ec), 0x010f },
	{ CCI_REG16(0x5932), 0x0102 },
	{ CCI_REG16(0x5934), 0x0202 },
	{ CCI_REG16(0x5936), 0x0200 },
	{ CCI_REG16(0x5930), 0x0000 },
	{ CCI_REG16(0x5932), 0x0002 },
	{ CCI_REG16(0x5940), 0x0406 },
	{ CCI_REG16(0x5942), 0x0247 },
	{ CCI_REG16(0x5944), 0x0282 },
	{ CCI_REG16(0x5946), 0x01c3 },
	{ CCI_REG16(0x5948), 0x0100 },
	{ CCI_REG16(0x594a), 0x0241 },
	{ CCI_REG16(0x594c), 0x0284 },
	{ CCI_REG16(0x594e), 0x01c5 },
	{ CCI_REG16(0x5950), 0x0102 },
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0x5968), 0x3f00 },
	{ CCI_REG16(0x596c), 0x3f01 },
	{ CCI_REG16(0x5974), 0x3f01 },
	{ CCI_REG16(0x5978), 0x3f00 },
	{ CCI_REG16(0x597c), 0x3f01 },
	{ CCI_REG16(0x59a8), 0x3f00 },
	{ CCI_REG16(0x59ac), 0x3f01 },
	{ CCI_REG16(0x59b4), 0x3f01 },
	{ CCI_REG16(0x59b8), 0x3f00 },
	{ CCI_REG16(0x59bc), 0x3f01 },
	{ CCI_REG16(0x59e8), 0x3f00 },
	{ CCI_REG16(0x59ec), 0x3f01 },
	{ CCI_REG16(0x59f0), 0x3f00 },
	{ CCI_REG16(0x59f4), 0x3f01 },
	{ CCI_REG16(0x59f8), 0x3f00 },
	{ CCI_REG16(0x59fc), 0x3f01 },
	{ CCI_REG16(0x5a28), 0x3f00 },
	{ CCI_REG16(0x5a2c), 0x3f01 },
	{ CCI_REG16(0x5a30), 0x3f00 },
	{ CCI_REG16(0x5a34), 0x3f01 },
	{ CCI_REG16(0x5a38), 0x3f00 },
	{ CCI_REG16(0x5a3c), 0x3f01 },
	{ CCI_REG16(0x587a), 0x0202 },
<<<<<<< HEAD
	{ CCI_REG16(0x37c2), 0x0100 },
	{ CCI_REG16(0x6432), 0x0001 },
	{ CCI_REG16(0x8162), 0x03ff },
	{ CCI_REG16(0x8164), 0x03ff },
	{ CCI_REG16(0x8166), 0x03ff },
	{ CCI_REG16(0x8168), 0x03ff },
	{ CCI_REG16(0x816a), 0x03ff },
	{ CCI_REG16(0x816c), 0x03ff },
	{ CCI_REG16(0x8172), 0x03ff },
	{ CCI_REG16(0x8174), 0x03ff },
	{ CCI_REG16(0x8176), 0x03ff },
	{ CCI_REG16(0x8178), 0x03ff },
	{ CCI_REG16(0x817a), 0x03ff },
	{ CCI_REG16(0x817c), 0x03ff },
	{ CCI_REG16(0x8182), 0x03ff },
	{ CCI_REG16(0x8184), 0x03ff },
	{ CCI_REG16(0x8186), 0x03ff },
	{ CCI_REG16(0x8188), 0x03ff },
	{ CCI_REG16(0x818a), 0x03ff },
	{ CCI_REG16(0x818c), 0x03ff },
	{ CCI_REG16(0x85f2), 0x0005 },
	{ CCI_REG16(0x85f4), 0x0005 },
	{ CCI_REG16(0x85f6), 0x0005 },
	{ CCI_REG16(0x85f8), 0x0005 },
	{ CCI_REG16(0x85fa), 0x0005 },
	{ CCI_REG16(0x85fc), 0x0005 },
	{ CCI_REG16(0x8602), 0x0006 },
	{ CCI_REG16(0x8604), 0x0006 },
	{ CCI_REG16(0x8606), 0x0006 },
	{ CCI_REG16(0x8608), 0x0006 },
	{ CCI_REG16(0x860a), 0x0006 },
	{ CCI_REG16(0x860c), 0x0006 },
	{ CCI_REG16(0x8612), 0x0008 },
	{ CCI_REG16(0x8614), 0x0008 },
	{ CCI_REG16(0x8616), 0x0008 },
	{ CCI_REG16(0x8618), 0x0008 },
	{ CCI_REG16(0x861a), 0x0008 },
	{ CCI_REG16(0x861c), 0x0008 },
	{ CCI_REG16(0x8622), 0x000c },
	{ CCI_REG16(0x8624), 0x000c },
	{ CCI_REG16(0x8626), 0x000c },
	{ CCI_REG16(0x8628), 0x000c },
	{ CCI_REG16(0x862a), 0x000c },
	{ CCI_REG16(0x862c), 0x000c },
	{ CCI_REG16(0x8632), 0x0005 },
	{ CCI_REG16(0x8634), 0x0005 },
	{ CCI_REG16(0x8636), 0x0005 },
	{ CCI_REG16(0x8638), 0x0005 },
	{ CCI_REG16(0x863a), 0x0005 },
	{ CCI_REG16(0x863c), 0x0005 },
	{ CCI_REG16(0x8642), 0x0006 },
	{ CCI_REG16(0x8644), 0x0006 },
	{ CCI_REG16(0x8646), 0x0006 },
	{ CCI_REG16(0x8648), 0x0006 },
	{ CCI_REG16(0x864a), 0x0006 },
	{ CCI_REG16(0x864c), 0x0006 },
	{ CCI_REG16(0x8652), 0x0008 },
	{ CCI_REG16(0x8654), 0x0008 },
	{ CCI_REG16(0x8656), 0x0008 },
	{ CCI_REG16(0x8658), 0x0008 },
	{ CCI_REG16(0x865a), 0x0008 },
	{ CCI_REG16(0x865c), 0x0008 },
	{ CCI_REG16(0x8662), 0x000c },
	{ CCI_REG16(0x8664), 0x000c },
	{ CCI_REG16(0x8666), 0x000c },
	{ CCI_REG16(0x8668), 0x000c },
	{ CCI_REG16(0x866a), 0x000c },
	{ CCI_REG16(0x866c), 0x000c },
	{ CCI_REG16(0x8672), 0x0005 },
	{ CCI_REG16(0x8674), 0x0005 },
	{ CCI_REG16(0x8676), 0x0005 },
	{ CCI_REG16(0x8678), 0x0005 },
	{ CCI_REG16(0x867a), 0x0005 },
	{ CCI_REG16(0x867c), 0x0005 },
	{ CCI_REG16(0x8682), 0x0006 },
	{ CCI_REG16(0x8684), 0x0006 },
	{ CCI_REG16(0x8686), 0x0006 },
	{ CCI_REG16(0x8688), 0x0006 },
	{ CCI_REG16(0x868a), 0x0006 },
	{ CCI_REG16(0x868c), 0x0006 },
	{ CCI_REG16(0x8692), 0x0008 },
	{ CCI_REG16(0x8694), 0x0008 },
	{ CCI_REG16(0x8696), 0x0008 },
	{ CCI_REG16(0x8698), 0x0008 },
	{ CCI_REG16(0x869a), 0x0008 },
	{ CCI_REG16(0x869c), 0x0008 },
	{ CCI_REG16(0x86a2), 0x000c },
	{ CCI_REG16(0x86a4), 0x000c },
	{ CCI_REG16(0x86a6), 0x000c },
	{ CCI_REG16(0x86a8), 0x000c },
	{ CCI_REG16(0x86aa), 0x000c },
	{ CCI_REG16(0x86ac), 0x000c },
	{ CCI_REG16(0x5270), 0x0100 },
	{ CCI_REG16(0x87c2), 0x01f4 },
	{ CCI_REG16(0x87c4), 0x01f4 },
	{ CCI_REG16(0x87c6), 0x01f4 },
	{ CCI_REG16(0x87c8), 0x01f4 },
	{ CCI_REG16(0x87ca), 0x01f4 },
	{ CCI_REG16(0x87cc), 0x01f4 },
	{ CCI_REG16(0x87d2), 0x012c },
	{ CCI_REG16(0x87d4), 0x012c },
	{ CCI_REG16(0x87d6), 0x012c },
	{ CCI_REG16(0x87d8), 0x012c },
	{ CCI_REG16(0x87da), 0x012c },
	{ CCI_REG16(0x87dc), 0x012c },
	{ CCI_REG16(0x87e2), 0x00c8 },
	{ CCI_REG16(0x87e4), 0x00c8 },
	{ CCI_REG16(0x87e6), 0x00c8 },
	{ CCI_REG16(0x87e8), 0x00c8 },
	{ CCI_REG16(0x87ea), 0x00c8 },
	{ CCI_REG16(0x87ec), 0x00c8 },
	{ CCI_REG16(0x3dd4), 0x0100 },
	{ CCI_REG16(0x3dd8), 0x4000 },
	{ CCI_REG16(0x3de2), 0x0004 },
	{ CCI_REG16(0x3de8), 0x0400 },
	{ CCI_REG16(0x3df2), 0x0040 },
	{ CCI_REG16(0x8342), 0x00c7 },
	{ CCI_REG16(0x8344), 0x00c7 },
	{ CCI_REG16(0x8346), 0x00c7 },
	{ CCI_REG16(0x8348), 0x00c7 },
	{ CCI_REG16(0x834a), 0x00c7 },
	{ CCI_REG16(0x834c), 0x00c7 },
	{ CCI_REG16(0x8352), 0x00e1 },
	{ CCI_REG16(0x8354), 0x00e1 },
	{ CCI_REG16(0x8356), 0x00e1 },
	{ CCI_REG16(0x8358), 0x00e1 },
	{ CCI_REG16(0x835a), 0x00e1 },
	{ CCI_REG16(0x835c), 0x00e1 },
	{ CCI_REG16(0x8212), 0x00b2 },
	{ CCI_REG16(0x8214), 0x00b2 },
	{ CCI_REG16(0x8216), 0x00b2 },
	{ CCI_REG16(0x8218), 0x00b2 },
	{ CCI_REG16(0x821a), 0x00b2 },
	{ CCI_REG16(0x821c), 0x00b2 },
	{ CCI_REG16(0x8222), 0x00e1 },
	{ CCI_REG16(0x8224), 0x00e1 },
	{ CCI_REG16(0x8226), 0x00e1 },
	{ CCI_REG16(0x8228), 0x00e1 },
	{ CCI_REG16(0x822a), 0x00e1 },
	{ CCI_REG16(0x822c), 0x00e1 },
	{ CCI_REG16(0x8452), 0x00a6 },
	{ CCI_REG16(0x8454), 0x00a6 },
	{ CCI_REG16(0x8456), 0x00a6 },
	{ CCI_REG16(0x8458), 0x00a6 },
	{ CCI_REG16(0x845a), 0x00a6 },
	{ CCI_REG16(0x845c), 0x00a6 },
	{ CCI_REG16(0x8462), 0x00e1 },
	{ CCI_REG16(0x8464), 0x00e1 },
	{ CCI_REG16(0x8466), 0x00e1 },
	{ CCI_REG16(0x8468), 0x00e1 },
	{ CCI_REG16(0x846a), 0x00e1 },
	{ CCI_REG16(0x846c), 0x00e1 },
	{ CCI_REG16(0x8572), 0x0103 },
	{ CCI_REG16(0x8574), 0x0103 },
	{ CCI_REG16(0x8576), 0x0103 },
	{ CCI_REG16(0x8578), 0x0103 },
	{ CCI_REG16(0x857a), 0x0103 },
	{ CCI_REG16(0x857c), 0x0103 },
	{ CCI_REG16(0x8582), 0x0105 },
	{ CCI_REG16(0x8584), 0x0105 },
	{ CCI_REG16(0x8586), 0x0105 },
	{ CCI_REG16(0x8588), 0x0105 },
	{ CCI_REG16(0x858a), 0x0105 },
	{ CCI_REG16(0x858c), 0x0105 },
	{ CCI_REG16(0x3ea4), 0x0002 },
	{ CCI_REG16(0x3e00), 0x0200 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xfd4e), 0x0000 },
	{ CCI_REG16(0xfd50), 0x0000 },
	{ CCI_REG16(0xfc00), 0x0101 },
	{ CCI_REG16(0xfc0a), 0x003f },
	{ CCI_REG16(0xfc0c), 0x0030 },
	{ CCI_REG16(0xfc0e), 0x003f },
	{ CCI_REG16(0xfc10), 0x0030 },
	{ CCI_REG16(0xfc12), 0x003f },
	{ CCI_REG16(0xfc14), 0x0030 },
	{ CCI_REG16(0xfc16), 0x003f },
	{ CCI_REG16(0xfc18), 0x0030 },
	{ CCI_REG16(0xfc1a), 0x003f },
	{ CCI_REG16(0xfc1c), 0x0030 },
	{ CCI_REG16(0xfc1e), 0x003f },
	{ CCI_REG16(0xfc20), 0x0030 },
	{ CCI_REG16(0xfc22), 0x003f },
	{ CCI_REG16(0xfc24), 0x0030 },
	{ CCI_REG16(0xfc26), 0x003f },
	{ CCI_REG16(0xfc28), 0x0030 },
	{ CCI_REG16(0xfc2a), 0x003f },
	{ CCI_REG16(0xfc2c), 0x0030 },
	{ CCI_REG16(0xfc2e), 0x0030 },
	{ CCI_REG16(0xfc30), 0x003f },
	{ CCI_REG16(0xfc32), 0x0030 },
	{ CCI_REG16(0xfc34), 0x003f },
	{ CCI_REG16(0xfc36), 0x0030 },
	{ CCI_REG16(0xfc38), 0x003f },
	{ CCI_REG16(0xfc3a), 0x0030 },
	{ CCI_REG16(0xfc3c), 0x003f },
	{ CCI_REG16(0xfc3e), 0x0030 },
	{ CCI_REG16(0xfc40), 0x003f },
	{ CCI_REG16(0xfc42), 0x0030 },
	{ CCI_REG16(0xfc44), 0x003f },
	{ CCI_REG16(0xfc46), 0x0030 },
	{ CCI_REG16(0xfc48), 0x003f },
	{ CCI_REG16(0xfc4a), 0x0030 },
	{ CCI_REG16(0xfc4c), 0x003f },
	{ CCI_REG16(0xfc4e), 0x0030 },
	{ CCI_REG16(0xfc50), 0x003f },
	{ CCI_REG16(0xfc52), 0x003f },
	{ CCI_REG16(0xfc54), 0x0030 },
	{ CCI_REG16(0xfc56), 0x003f },
	{ CCI_REG16(0xfc58), 0x0030 },
	{ CCI_REG16(0xfc5a), 0x003f },
	{ CCI_REG16(0xfc5c), 0x0030 },
	{ CCI_REG16(0xfc5e), 0x003f },
	{ CCI_REG16(0xfc60), 0x0030 },
	{ CCI_REG16(0xfc62), 0x003f },
	{ CCI_REG16(0xfc64), 0x0030 },
	{ CCI_REG16(0xfc66), 0x003f },
	{ CCI_REG16(0xfc68), 0x0030 },
	{ CCI_REG16(0xfc6a), 0x003f },
	{ CCI_REG16(0xfc6c), 0x0030 },
	{ CCI_REG16(0xfc6e), 0x003f },
	{ CCI_REG16(0xfc70), 0x0030 },
	{ CCI_REG16(0xfc72), 0x003f },
	{ CCI_REG16(0xfc74), 0x0030 },
	{ CCI_REG16(0xfc76), 0x0030 },
	{ CCI_REG16(0xfc78), 0x003f },
	{ CCI_REG16(0xfc7a), 0x0030 },
	{ CCI_REG16(0xfc7c), 0x003f },
	{ CCI_REG16(0xfc7e), 0x0030 },
	{ CCI_REG16(0xfc80), 0x003f },
	{ CCI_REG16(0xfc82), 0x0030 },
	{ CCI_REG16(0xfc84), 0x003f },
	{ CCI_REG16(0xfc86), 0x0030 },
	{ CCI_REG16(0xfc88), 0x003f },
	{ CCI_REG16(0xfc8a), 0x0030 },
	{ CCI_REG16(0xfc8c), 0x003f },
	{ CCI_REG16(0xfc8e), 0x0030 },
	{ CCI_REG16(0xfc90), 0x003f },
	{ CCI_REG16(0xfc92), 0x0030 },
	{ CCI_REG16(0xfc94), 0x003f },
	{ CCI_REG16(0xfc96), 0x0030 },
	{ CCI_REG16(0xfc98), 0x003f },
	{ CCI_REG16(0xf808), 0x00e4 },
	{ CCI_REG16(0xf80a), 0x004e },
	{ CCI_REG16(0xf802), 0x5050 },
	{ CCI_REG16(0xf804), 0x0505 },
=======
	{ CCI_REG16(0x37c2), 0x0200 },
	{ CCI_REG16(0x6432), 0x0000 },
	{ CCI_REG16(0x8162), 0x0019 },
	{ CCI_REG16(0x8164), 0x0019 },
	{ CCI_REG16(0x8166), 0x0019 },
	{ CCI_REG16(0x8168), 0x0019 },
	{ CCI_REG16(0x816a), 0x0019 },
	{ CCI_REG16(0x816c), 0x0019 },
	{ CCI_REG16(0x8172), 0x0019 },
	{ CCI_REG16(0x8174), 0x0019 },
	{ CCI_REG16(0x8176), 0x0019 },
	{ CCI_REG16(0x8178), 0x0019 },
	{ CCI_REG16(0x817a), 0x0019 },
	{ CCI_REG16(0x817c), 0x0019 },
	{ CCI_REG16(0x8182), 0x0019 },
	{ CCI_REG16(0x8184), 0x0019 },
	{ CCI_REG16(0x8186), 0x0019 },
	{ CCI_REG16(0x8188), 0x0019 },
	{ CCI_REG16(0x818a), 0x0019 },
	{ CCI_REG16(0x818c), 0x0019 },
	{ CCI_REG16(0x85f2), 0x0004 },
	{ CCI_REG16(0x85f4), 0x0004 },
	{ CCI_REG16(0x85f6), 0x0004 },
	{ CCI_REG16(0x85f8), 0x0004 },
	{ CCI_REG16(0x85fa), 0x0004 },
	{ CCI_REG16(0x85fc), 0x0004 },
	{ CCI_REG16(0x8602), 0x0004 },
	{ CCI_REG16(0x8604), 0x0004 },
	{ CCI_REG16(0x8606), 0x0004 },
	{ CCI_REG16(0x8608), 0x0004 },
	{ CCI_REG16(0x860a), 0x0004 },
	{ CCI_REG16(0x860c), 0x0004 },
	{ CCI_REG16(0x8612), 0x0005 },
	{ CCI_REG16(0x8614), 0x0005 },
	{ CCI_REG16(0x8616), 0x0005 },
	{ CCI_REG16(0x8618), 0x0005 },
	{ CCI_REG16(0x861a), 0x0005 },
	{ CCI_REG16(0x861c), 0x0005 },
	{ CCI_REG16(0x8622), 0x0006 },
	{ CCI_REG16(0x8624), 0x0006 },
	{ CCI_REG16(0x8626), 0x0006 },
	{ CCI_REG16(0x8628), 0x0006 },
	{ CCI_REG16(0x862a), 0x0006 },
	{ CCI_REG16(0x862c), 0x0006 },
	{ CCI_REG16(0x8632), 0x0004 },
	{ CCI_REG16(0x8634), 0x0004 },
	{ CCI_REG16(0x8636), 0x0004 },
	{ CCI_REG16(0x8638), 0x0004 },
	{ CCI_REG16(0x863a), 0x0004 },
	{ CCI_REG16(0x863c), 0x0004 },
	{ CCI_REG16(0x8642), 0x0004 },
	{ CCI_REG16(0x8644), 0x0004 },
	{ CCI_REG16(0x8646), 0x0004 },
	{ CCI_REG16(0x8648), 0x0004 },
	{ CCI_REG16(0x864a), 0x0004 },
	{ CCI_REG16(0x864c), 0x0004 },
	{ CCI_REG16(0x8652), 0x0005 },
	{ CCI_REG16(0x8654), 0x0005 },
	{ CCI_REG16(0x8656), 0x0005 },
	{ CCI_REG16(0x8658), 0x0005 },
	{ CCI_REG16(0x865a), 0x0005 },
	{ CCI_REG16(0x865c), 0x0005 },
	{ CCI_REG16(0x8662), 0x0006 },
	{ CCI_REG16(0x8664), 0x0006 },
	{ CCI_REG16(0x8666), 0x0006 },
	{ CCI_REG16(0x8668), 0x0006 },
	{ CCI_REG16(0x866a), 0x0006 },
	{ CCI_REG16(0x866c), 0x0006 },
	{ CCI_REG16(0x8672), 0x0004 },
	{ CCI_REG16(0x8674), 0x0004 },
	{ CCI_REG16(0x8676), 0x0004 },
	{ CCI_REG16(0x8678), 0x0004 },
	{ CCI_REG16(0x867a), 0x0004 },
	{ CCI_REG16(0x867c), 0x0004 },
	{ CCI_REG16(0x8682), 0x0004 },
	{ CCI_REG16(0x8684), 0x0004 },
	{ CCI_REG16(0x8686), 0x0004 },
	{ CCI_REG16(0x8688), 0x0004 },
	{ CCI_REG16(0x868a), 0x0004 },
	{ CCI_REG16(0x868c), 0x0004 },
	{ CCI_REG16(0x8692), 0x0005 },
	{ CCI_REG16(0x8694), 0x0005 },
	{ CCI_REG16(0x8696), 0x0005 },
	{ CCI_REG16(0x8698), 0x0005 },
	{ CCI_REG16(0x869a), 0x0005 },
	{ CCI_REG16(0x869c), 0x0005 },
	{ CCI_REG16(0x86a2), 0x0006 },
	{ CCI_REG16(0x86a4), 0x0006 },
	{ CCI_REG16(0x86a6), 0x0006 },
	{ CCI_REG16(0x86a8), 0x0006 },
	{ CCI_REG16(0x86aa), 0x0006 },
	{ CCI_REG16(0x86ac), 0x0006 },
	{ CCI_REG16(0x5270), 0x0000 },
	{ CCI_REG16(0x87c2), 0x0032 },
	{ CCI_REG16(0x87c4), 0x0032 },
	{ CCI_REG16(0x87c6), 0x0032 },
	{ CCI_REG16(0x87c8), 0x0032 },
	{ CCI_REG16(0x87ca), 0x0032 },
	{ CCI_REG16(0x87cc), 0x0032 },
	{ CCI_REG16(0x87d2), 0x0092 },
	{ CCI_REG16(0x87d4), 0x0092 },
	{ CCI_REG16(0x87d6), 0x0092 },
	{ CCI_REG16(0x87d8), 0x0092 },
	{ CCI_REG16(0x87da), 0x0092 },
	{ CCI_REG16(0x87dc), 0x0092 },
	{ CCI_REG16(0x87e2), 0x0028 },
	{ CCI_REG16(0x87e4), 0x0028 },
	{ CCI_REG16(0x87e6), 0x0028 },
	{ CCI_REG16(0x87e8), 0x0028 },
	{ CCI_REG16(0x87ea), 0x0028 },
	{ CCI_REG16(0x87ec), 0x0028 },
	{ CCI_REG16(0x3dd4), 0x0000 },
	{ CCI_REG16(0x3dd8), 0x0000 },
	{ CCI_REG16(0x3de2), 0x0000 },
	{ CCI_REG16(0x3de8), 0x0000 },
	{ CCI_REG16(0x3df2), 0x0000 },
	{ CCI_REG16(0x8342), 0x00a0 },
	{ CCI_REG16(0x8344), 0x00a0 },
	{ CCI_REG16(0x8346), 0x00a0 },
	{ CCI_REG16(0x8348), 0x00a0 },
	{ CCI_REG16(0x834a), 0x00a0 },
	{ CCI_REG16(0x834c), 0x00a0 },
	{ CCI_REG16(0x8352), 0x00f0 },
	{ CCI_REG16(0x8354), 0x00f0 },
	{ CCI_REG16(0x8356), 0x00f0 },
	{ CCI_REG16(0x8358), 0x00f0 },
	{ CCI_REG16(0x835a), 0x00f0 },
	{ CCI_REG16(0x835c), 0x00f0 },
	{ CCI_REG16(0x8212), 0x0080 },
	{ CCI_REG16(0x8214), 0x0080 },
	{ CCI_REG16(0x8216), 0x0080 },
	{ CCI_REG16(0x8218), 0x0080 },
	{ CCI_REG16(0x821a), 0x0080 },
	{ CCI_REG16(0x821c), 0x0080 },
	{ CCI_REG16(0x8222), 0x00c3 },
	{ CCI_REG16(0x8224), 0x00c3 },
	{ CCI_REG16(0x8226), 0x00c3 },
	{ CCI_REG16(0x8228), 0x00c3 },
	{ CCI_REG16(0x822a), 0x00c3 },
	{ CCI_REG16(0x822c), 0x00c3 },
	{ CCI_REG16(0x8452), 0x008c },
	{ CCI_REG16(0x8454), 0x008c },
	{ CCI_REG16(0x8456), 0x008c },
	{ CCI_REG16(0x8458), 0x008c },
	{ CCI_REG16(0x845a), 0x008c },
	{ CCI_REG16(0x845c), 0x008c },
	{ CCI_REG16(0x8462), 0x0104 },
	{ CCI_REG16(0x8464), 0x0104 },
	{ CCI_REG16(0x8466), 0x0104 },
	{ CCI_REG16(0x8468), 0x0104 },
	{ CCI_REG16(0x846a), 0x0104 },
	{ CCI_REG16(0x846c), 0x0104 },
	{ CCI_REG16(0x8572), 0x0127 },
	{ CCI_REG16(0x8574), 0x0127 },
	{ CCI_REG16(0x8576), 0x0127 },
	{ CCI_REG16(0x8578), 0x0127 },
	{ CCI_REG16(0x857a), 0x0127 },
	{ CCI_REG16(0x857c), 0x0127 },
	{ CCI_REG16(0x8582), 0x010a },
	{ CCI_REG16(0x8584), 0x010a },
	{ CCI_REG16(0x8586), 0x010a },
	{ CCI_REG16(0x8588), 0x010a },
	{ CCI_REG16(0x858a), 0x010a },
	{ CCI_REG16(0x858c), 0x010a },
	{ CCI_REG16(0x3ea4), 0x0002 },
	{ CCI_REG16(0x3e00), 0x0200 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xfd4e), 0x4000 },
	{ CCI_REG16(0xfd50), 0x0003 },
	{ CCI_REG16(0xfc00), 0x0001 },
	{ CCI_REG16(0xfc0a), 0x0015 },
	{ CCI_REG16(0xfc0c), 0x0000 },
	{ CCI_REG16(0xfc0e), 0x002a },
	{ CCI_REG16(0xfc10), 0x0000 },
	{ CCI_REG16(0xfc12), 0x0015 },
	{ CCI_REG16(0xfc14), 0x0000 },
	{ CCI_REG16(0xfc16), 0x002a },
	{ CCI_REG16(0xfc18), 0x0000 },
	{ CCI_REG16(0xfc1a), 0x0015 },
	{ CCI_REG16(0xfc1c), 0x0000 },
	{ CCI_REG16(0xfc1e), 0x002a },
	{ CCI_REG16(0xfc20), 0x0000 },
	{ CCI_REG16(0xfc22), 0x0015 },
	{ CCI_REG16(0xfc24), 0x0000 },
	{ CCI_REG16(0xfc26), 0x002a },
	{ CCI_REG16(0xfc28), 0x0000 },
	{ CCI_REG16(0xfc2a), 0x003f },
	{ CCI_REG16(0xfc2c), 0x0000 },
	{ CCI_REG16(0xfc2e), 0x0005 },
	{ CCI_REG16(0xfc30), 0x0000 },
	{ CCI_REG16(0xfc32), 0x002a },
	{ CCI_REG16(0xfc34), 0x0000 },
	{ CCI_REG16(0xfc36), 0x0005 },
	{ CCI_REG16(0xfc38), 0x0000 },
	{ CCI_REG16(0xfc3a), 0x002a },
	{ CCI_REG16(0xfc3c), 0x0000 },
	{ CCI_REG16(0xfc3e), 0x0005 },
	{ CCI_REG16(0xfc40), 0x0000 },
	{ CCI_REG16(0xfc42), 0x002a },
	{ CCI_REG16(0xfc44), 0x0000 },
	{ CCI_REG16(0xfc46), 0x0005 },
	{ CCI_REG16(0xfc48), 0x0000 },
	{ CCI_REG16(0xfc4a), 0x002a },
	{ CCI_REG16(0xfc4c), 0x0000 },
	{ CCI_REG16(0xfc4e), 0x003f },
	{ CCI_REG16(0xfc50), 0x0000 },
	{ CCI_REG16(0xfc52), 0x0010 },
	{ CCI_REG16(0xfc54), 0x0000 },
	{ CCI_REG16(0xfc56), 0x0020 },
	{ CCI_REG16(0xfc58), 0x0000 },
	{ CCI_REG16(0xfc5a), 0x0010 },
	{ CCI_REG16(0xfc5c), 0x0000 },
	{ CCI_REG16(0xfc5e), 0x0020 },
	{ CCI_REG16(0xfc60), 0x0000 },
	{ CCI_REG16(0xfc62), 0x0010 },
	{ CCI_REG16(0xfc64), 0x0000 },
	{ CCI_REG16(0xfc66), 0x0020 },
	{ CCI_REG16(0xfc68), 0x0000 },
	{ CCI_REG16(0xfc6a), 0x0010 },
	{ CCI_REG16(0xfc6c), 0x0000 },
	{ CCI_REG16(0xfc6e), 0x0020 },
	{ CCI_REG16(0xfc70), 0x0000 },
	{ CCI_REG16(0xfc72), 0x0030 },
	{ CCI_REG16(0xfc74), 0x0000 },
	{ CCI_REG16(0xfc76), 0x0005 },
	{ CCI_REG16(0xfc78), 0x0000 },
	{ CCI_REG16(0xfc7a), 0x0020 },
	{ CCI_REG16(0xfc7c), 0x0000 },
	{ CCI_REG16(0xfc7e), 0x0005 },
	{ CCI_REG16(0xfc80), 0x0000 },
	{ CCI_REG16(0xfc82), 0x0020 },
	{ CCI_REG16(0xfc84), 0x0000 },
	{ CCI_REG16(0xfc86), 0x0005 },
	{ CCI_REG16(0xfc88), 0x0000 },
	{ CCI_REG16(0xfc8a), 0x0020 },
	{ CCI_REG16(0xfc8c), 0x0000 },
	{ CCI_REG16(0xfc8e), 0x0005 },
	{ CCI_REG16(0xfc90), 0x0000 },
	{ CCI_REG16(0xfc92), 0x0020 },
	{ CCI_REG16(0xfc94), 0x0000 },
	{ CCI_REG16(0xfc96), 0x0035 },
	{ CCI_REG16(0xfc98), 0x0000 },
	{ CCI_REG16(0xf808), 0x004e },
	{ CCI_REG16(0xf80a), 0x00e4 },
	{ CCI_REG16(0xf802), 0x5050 },
	{ CCI_REG16(0xf804), 0x5050 },
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0xf80c), 0x0000 },
	{ CCI_REG16(0xf810), 0x0000 },
	{ CCI_REG16(0xf812), 0x0000 },
	{ CCI_REG16(0xf814), 0x0000 },
	{ CCI_REG16(0xf816), 0x0000 },
	{ CCI_REG16(0xf818), 0x0000 },
	{ CCI_REG16(0xf81a), 0x0000 },
	{ CCI_REG16(0xf81e), 0x0000 },
	{ CCI_REG16(0xf820), 0x0000 },
	{ CCI_REG16(0xf822), 0x0000 },
	{ CCI_REG16(0xf824), 0x0000 },
	{ CCI_REG16(0xf826), 0x0000 },
	{ CCI_REG16(0xf830), 0x0000 },
	{ CCI_REG16(0xf832), 0x0000 },
	{ CCI_REG16(0xf834), 0x0000 },
	{ CCI_REG16(0xf836), 0x0000 },
	{ CCI_REG16(0xf838), 0x0000 },
	{ CCI_REG16(0xf83c), 0x0000 },
	{ CCI_REG16(0xf83e), 0x0000 },
	{ CCI_REG16(0xf840), 0x0000 },
	{ CCI_REG16(0xf842), 0x0000 },
	{ CCI_REG16(0xf844), 0x0000 },
<<<<<<< HEAD
	{ CCI_REG16(0xf88e), 0x0000 },
	{ CCI_REG16(0xf8dc), 0x05d0 },
	{ CCI_REG16(0xf8de), 0x0370 },
	{ CCI_REG16(0xf8e0), 0xc000 },
	{ CCI_REG16(0xf8e2), 0x2011 },
	{ CCI_REG16(0xf8e4), 0x0080 },
	{ CCI_REG16(0xf8e6), 0x0000 },
	{ CCI_REG16(0xf8e8), 0x2000 },
	{ CCI_REG16(0xf8ea), 0x0008 },
	{ CCI_REG16(0xf8ec), 0x0300 },
	{ CCI_REG16(0xf8ee), 0x2011 },
	{ CCI_REG16(0xf8f0), 0x0080 },
	{ CCI_REG16(0xf8f2), 0x0c00 },
	{ CCI_REG16(0xf8f4), 0x2011 },
	{ CCI_REG16(0xf8f6), 0x0080 },
	{ CCI_REG16(0xf8f8), 0x3000 },
	{ CCI_REG16(0xf8fa), 0x2011 },
	{ CCI_REG16(0xf8fc), 0x0080 },
	{ CCI_REG16(0xfd70), 0x1400 },
	{ CCI_REG16(0xfd72), 0x1400 },
=======
	{ CCI_REG16(0xf88e), 0x0100 },
	{ CCI_REG16(0xf8dc), 0x05e8 },
	{ CCI_REG16(0xf8de), 0x0050 },
	{ CCI_REG16(0xf8e0), 0x8800 },
	{ CCI_REG16(0xf8e2), 0x2011 },
	{ CCI_REG16(0xf8e4), 0x0040 },
	{ CCI_REG16(0xf8e6), 0x0000 },
	{ CCI_REG16(0xf8e8), 0x2000 },
	{ CCI_REG16(0xf8ea), 0x0004 },
	{ CCI_REG16(0xf8ec), 0x1100 },
	{ CCI_REG16(0xf8ee), 0x2011 },
	{ CCI_REG16(0xf8f0), 0x0040 },
	{ CCI_REG16(0xf8f2), 0x2200 },
	{ CCI_REG16(0xf8f4), 0x2011 },
	{ CCI_REG16(0xf8f6), 0x0040 },
	{ CCI_REG16(0xf8f8), 0x4400 },
	{ CCI_REG16(0xf8fa), 0x2011 },
	{ CCI_REG16(0xf8fc), 0x0040 },
	{ CCI_REG16(0xfd70), 0x0000 },
	{ CCI_REG16(0xfd72), 0x0000 },
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6000), 0x0085 },
	{ CCI_REG16(0x6214), 0xf9f0 },
	{ CCI_REG16(0x6218), 0xf9f0 },
};

<<<<<<< HEAD
static const struct cci_reg_sequence s5kgw1_mode_4624x2600_30fps_regs[] = {
=======
static const struct cci_reg_sequence s5kgw1_mode_4624x2600_60fps_regs[] = {
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6000), 0x0005 },
	{ CCI_REG16(0x0136), 0x1300 },
	{ CCI_REG16(0x013e), 0x00c8 },
	{ CCI_REG16(0x081e), 0x0900 },
	{ CCI_REG16(0x081c), 0x0000 },
	{ CCI_REG16(0x6b5c), 0xe222 },
	{ CCI_REG16(0x6b5e), 0x00ff },
	{ CCI_REG16(0x6b76), 0xe000 },
	{ CCI_REG16(0x6a12), 0x0001 },
<<<<<<< HEAD
	{ CCI_REG16(0xf446), 0x023f },
	{ CCI_REG16(0xf448), 0x00a1 },
	{ CCI_REG16(0x011c), 0x0101 },
	{ CCI_REG16(0x0344), 0x0900 },
	{ CCI_REG16(0x0346), 0x0860 },
	{ CCI_REG16(0x0348), 0x1b3f },
	{ CCI_REG16(0x034a), 0x12bf },
	{ CCI_REG16(0x034c), 0x1210 },
	{ CCI_REG16(0x034e), 0x0a28 },
	{ CCI_REG16(0x0350), 0x0018 },
	{ CCI_REG16(0x0352), 0x001c },
	{ CCI_REG16(0x0380), 0x0001 },
	{ CCI_REG16(0x0382), 0x0001 },
	{ CCI_REG16(0x0384), 0x0001 },
	{ CCI_REG16(0x0386), 0x0001 },
	{ CCI_REG16(0x0900), 0x0011 },
=======
	{ CCI_REG16(0xf446), 0x0007 },
	{ CCI_REG16(0xf448), 0x0000 },
	{ CCI_REG16(0x011c), 0x0101 },
	{ CCI_REG16(0x0344), 0x0000 },
	{ CCI_REG16(0x0346), 0x0360 },
	{ CCI_REG16(0x0348), 0x243f },
	{ CCI_REG16(0x034a), 0x17bf },
	{ CCI_REG16(0x034c), 0x1210 },
	{ CCI_REG16(0x034e), 0x0a28 },
	{ CCI_REG16(0x0350), 0x0008 },
	{ CCI_REG16(0x0352), 0x0004 },
	{ CCI_REG16(0x0380), 0x0002 },
	{ CCI_REG16(0x0382), 0x0002 },
	{ CCI_REG16(0x0384), 0x0002 },
	{ CCI_REG16(0x0386), 0x0002 },
	{ CCI_REG16(0x0900), 0x2222 },
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0x0404), 0x1000 },
	{ CCI_REG16(0x0408), 0x0100 },
	{ CCI_REG16(0x040a), 0x0100 },
	{ CCI_REG16(0x0304), 0x0002 },
	{ CCI_REG16(0x030c), 0x0000 },
	{ CCI_REG16(0x0306), 0x004b },
	{ CCI_REG16(0x0302), 0x0001 },
	{ CCI_REG16(0x0300), 0x0003 },
	{ CCI_REG16(0x030e), 0x0003 },
	{ CCI_REG16(0x0312), 0x0000 },
	{ CCI_REG16(0x0310), 0x00c3 },
	{ CCI_REG16(0x030a), 0x0001 },
	{ CCI_REG16(0x0308), 0x0008 },
<<<<<<< HEAD
	{ CCI_REG16(0x0342), 0x5a28 },
	{ CCI_REG16(0x0340), 0x0ad4 },
=======
	{ CCI_REG16(0x0342), 0x2e4a },
	{ CCI_REG16(0x0340), 0x0a8c },
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0x021e), 0x0000 },
	{ CCI_REG16(0x0d00), 0x0101 },
	{ CCI_REG16(0x0d02), 0x0101 },
	{ CCI_REG16(0x0114), 0x0201 },
<<<<<<< HEAD
	{ CCI_REG16(0x0d06), 0x0128 },
	{ CCI_REG16(0x0d08), 0x0530 },
	{ CCI_REG16(0x0b08), 0x0001 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x4fb0), 0x0201 },
	{ CCI_REG16(0x1376), 0x14ff },
	{ CCI_REG16(0x36d6), 0x04de },
	{ CCI_REG16(0x36d8), 0x40ae },
	{ CCI_REG16(0x3670), 0x0000 },
	{ CCI_REG16(0x36aa), 0x0020 },
	{ CCI_REG16(0x36ac), 0x0028 },
	{ CCI_REG16(0x36ae), 0x0030 },
	{ CCI_REG16(0x36b0), 0x0038 },
	{ CCI_REG16(0x2090), 0x0100 },
	{ CCI_REG16(0x3670), 0x0001 },
	{ CCI_REG16(0x3672), 0x0000 },
	{ CCI_REG16(0x3678), 0x0705 },
	{ CCI_REG16(0x2000), 0x0000 },
	{ CCI_REG16(0x2002), 0x0200 },
	{ CCI_REG16(0x2006), 0x0200 },
	{ CCI_REG16(0x200c), 0x0000 },
	{ CCI_REG16(0x200e), 0x0000 },
	{ CCI_REG16(0x2012), 0x0000 },
	{ CCI_REG16(0x2014), 0x0000 },
	{ CCI_REG16(0x21bc), 0x0003 },
	{ CCI_REG16(0x21be), 0x0003 },
	{ CCI_REG16(0x21c0), 0x1100 },
	{ CCI_REG16(0x593c), 0x0110 },
	{ CCI_REG16(0x593e), 0x0802 },
	{ CCI_REG16(0x5940), 0x0402 },
	{ CCI_REG16(0x58ec), 0x0000 },
	{ CCI_REG16(0x5932), 0x0100 },
	{ CCI_REG16(0x5934), 0x0001 },
	{ CCI_REG16(0x5936), 0x0100 },
	{ CCI_REG16(0x5930), 0x0001 },
	{ CCI_REG16(0x5932), 0x0100 },
	{ CCI_REG16(0x5940), 0x0401 },
	{ CCI_REG16(0x5942), 0x0043 },
	{ CCI_REG16(0x5944), 0x0085 },
	{ CCI_REG16(0x5946), 0x06c7 },
	{ CCI_REG16(0x5948), 0x060d },
	{ CCI_REG16(0x594a), 0x004f },
	{ CCI_REG16(0x594c), 0x0089 },
	{ CCI_REG16(0x594e), 0x06cb },
	{ CCI_REG16(0x5950), 0x0602 },
=======
	{ CCI_REG16(0x0d06), 0x0248 },
	{ CCI_REG16(0x0d08), 0x0a28 },
	{ CCI_REG16(0x0b08), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x4fb0), 0x0301 },
	{ CCI_REG16(0x1376), 0x26ff },
	{ CCI_REG16(0x36d6), 0x44de },
	{ CCI_REG16(0x36d8), 0x40ae },
	{ CCI_REG16(0x3670), 0x0000 },
	{ CCI_REG16(0x36aa), 0x0020 },
	{ CCI_REG16(0x36ac), 0x0021 },
	{ CCI_REG16(0x36ae), 0x0030 },
	{ CCI_REG16(0x36b0), 0x0031 },
	{ CCI_REG16(0x2090), 0x0100 },
	{ CCI_REG16(0x3670), 0x0005 },
	{ CCI_REG16(0x3672), 0x0000 },
	{ CCI_REG16(0x3678), 0x0705 },
	{ CCI_REG16(0x2000), 0x0100 },
	{ CCI_REG16(0x2002), 0x00bf },
	{ CCI_REG16(0x2006), 0x00c0 },
	{ CCI_REG16(0x200c), 0x4000 },
	{ CCI_REG16(0x200e), 0xf402 },
	{ CCI_REG16(0x2012), 0x0003 },
	{ CCI_REG16(0x2014), 0xf404 },
	{ CCI_REG16(0x21bc), 0x0000 },
	{ CCI_REG16(0x21be), 0x0001 },
	{ CCI_REG16(0x21c0), 0x0000 },
	{ CCI_REG16(0x593c), 0x0108 },
	{ CCI_REG16(0x593e), 0x0402 },
	{ CCI_REG16(0x5940), 0x0402 },
	{ CCI_REG16(0x58ec), 0x010f },
	{ CCI_REG16(0x5932), 0x0102 },
	{ CCI_REG16(0x5934), 0x0202 },
	{ CCI_REG16(0x5936), 0x0200 },
	{ CCI_REG16(0x5930), 0x0000 },
	{ CCI_REG16(0x5932), 0x0002 },
	{ CCI_REG16(0x5940), 0x0406 },
	{ CCI_REG16(0x5942), 0x0247 },
	{ CCI_REG16(0x5944), 0x0282 },
	{ CCI_REG16(0x5946), 0x01c3 },
	{ CCI_REG16(0x5948), 0x0100 },
	{ CCI_REG16(0x594a), 0x0241 },
	{ CCI_REG16(0x594c), 0x0284 },
	{ CCI_REG16(0x594e), 0x01c5 },
	{ CCI_REG16(0x5950), 0x0102 },
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0x5968), 0x3f00 },
	{ CCI_REG16(0x596c), 0x3f01 },
	{ CCI_REG16(0x5974), 0x3f01 },
	{ CCI_REG16(0x5978), 0x3f00 },
	{ CCI_REG16(0x597c), 0x3f01 },
	{ CCI_REG16(0x59a8), 0x3f00 },
	{ CCI_REG16(0x59ac), 0x3f01 },
	{ CCI_REG16(0x59b4), 0x3f01 },
	{ CCI_REG16(0x59b8), 0x3f00 },
	{ CCI_REG16(0x59bc), 0x3f01 },
	{ CCI_REG16(0x59e8), 0x3f00 },
	{ CCI_REG16(0x59ec), 0x3f01 },
	{ CCI_REG16(0x59f0), 0x3f00 },
	{ CCI_REG16(0x59f4), 0x3f01 },
	{ CCI_REG16(0x59f8), 0x3f00 },
	{ CCI_REG16(0x59fc), 0x3f01 },
	{ CCI_REG16(0x5a28), 0x3f00 },
	{ CCI_REG16(0x5a2c), 0x3f01 },
	{ CCI_REG16(0x5a30), 0x3f00 },
	{ CCI_REG16(0x5a34), 0x3f01 },
	{ CCI_REG16(0x5a38), 0x3f00 },
	{ CCI_REG16(0x5a3c), 0x3f01 },
	{ CCI_REG16(0x587a), 0x0202 },
<<<<<<< HEAD
	{ CCI_REG16(0x37c2), 0x0100 },
	{ CCI_REG16(0x6432), 0x0001 },
	{ CCI_REG16(0x8162), 0x03ff },
	{ CCI_REG16(0x8164), 0x03ff },
	{ CCI_REG16(0x8166), 0x03ff },
	{ CCI_REG16(0x8168), 0x03ff },
	{ CCI_REG16(0x816a), 0x03ff },
	{ CCI_REG16(0x816c), 0x03ff },
	{ CCI_REG16(0x8172), 0x03ff },
	{ CCI_REG16(0x8174), 0x03ff },
	{ CCI_REG16(0x8176), 0x03ff },
	{ CCI_REG16(0x8178), 0x03ff },
	{ CCI_REG16(0x817a), 0x03ff },
	{ CCI_REG16(0x817c), 0x03ff },
	{ CCI_REG16(0x8182), 0x03ff },
	{ CCI_REG16(0x8184), 0x03ff },
	{ CCI_REG16(0x8186), 0x03ff },
	{ CCI_REG16(0x8188), 0x03ff },
	{ CCI_REG16(0x818a), 0x03ff },
	{ CCI_REG16(0x818c), 0x03ff },
	{ CCI_REG16(0x85f2), 0x0005 },
	{ CCI_REG16(0x85f4), 0x0005 },
	{ CCI_REG16(0x85f6), 0x0005 },
	{ CCI_REG16(0x85f8), 0x0005 },
	{ CCI_REG16(0x85fa), 0x0005 },
	{ CCI_REG16(0x85fc), 0x0005 },
	{ CCI_REG16(0x8602), 0x0006 },
	{ CCI_REG16(0x8604), 0x0006 },
	{ CCI_REG16(0x8606), 0x0006 },
	{ CCI_REG16(0x8608), 0x0006 },
	{ CCI_REG16(0x860a), 0x0006 },
	{ CCI_REG16(0x860c), 0x0006 },
	{ CCI_REG16(0x8612), 0x0008 },
	{ CCI_REG16(0x8614), 0x0008 },
	{ CCI_REG16(0x8616), 0x0008 },
	{ CCI_REG16(0x8618), 0x0008 },
	{ CCI_REG16(0x861a), 0x0008 },
	{ CCI_REG16(0x861c), 0x0008 },
	{ CCI_REG16(0x8622), 0x000c },
	{ CCI_REG16(0x8624), 0x000c },
	{ CCI_REG16(0x8626), 0x000c },
	{ CCI_REG16(0x8628), 0x000c },
	{ CCI_REG16(0x862a), 0x000c },
	{ CCI_REG16(0x862c), 0x000c },
	{ CCI_REG16(0x8632), 0x0005 },
	{ CCI_REG16(0x8634), 0x0005 },
	{ CCI_REG16(0x8636), 0x0005 },
	{ CCI_REG16(0x8638), 0x0005 },
	{ CCI_REG16(0x863a), 0x0005 },
	{ CCI_REG16(0x863c), 0x0005 },
	{ CCI_REG16(0x8642), 0x0006 },
	{ CCI_REG16(0x8644), 0x0006 },
	{ CCI_REG16(0x8646), 0x0006 },
	{ CCI_REG16(0x8648), 0x0006 },
	{ CCI_REG16(0x864a), 0x0006 },
	{ CCI_REG16(0x864c), 0x0006 },
	{ CCI_REG16(0x8652), 0x0008 },
	{ CCI_REG16(0x8654), 0x0008 },
	{ CCI_REG16(0x8656), 0x0008 },
	{ CCI_REG16(0x8658), 0x0008 },
	{ CCI_REG16(0x865a), 0x0008 },
	{ CCI_REG16(0x865c), 0x0008 },
	{ CCI_REG16(0x8662), 0x000c },
	{ CCI_REG16(0x8664), 0x000c },
	{ CCI_REG16(0x8666), 0x000c },
	{ CCI_REG16(0x8668), 0x000c },
	{ CCI_REG16(0x866a), 0x000c },
	{ CCI_REG16(0x866c), 0x000c },
	{ CCI_REG16(0x8672), 0x0005 },
	{ CCI_REG16(0x8674), 0x0005 },
	{ CCI_REG16(0x8676), 0x0005 },
	{ CCI_REG16(0x8678), 0x0005 },
	{ CCI_REG16(0x867a), 0x0005 },
	{ CCI_REG16(0x867c), 0x0005 },
	{ CCI_REG16(0x8682), 0x0006 },
	{ CCI_REG16(0x8684), 0x0006 },
	{ CCI_REG16(0x8686), 0x0006 },
	{ CCI_REG16(0x8688), 0x0006 },
	{ CCI_REG16(0x868a), 0x0006 },
	{ CCI_REG16(0x868c), 0x0006 },
	{ CCI_REG16(0x8692), 0x0008 },
	{ CCI_REG16(0x8694), 0x0008 },
	{ CCI_REG16(0x8696), 0x0008 },
	{ CCI_REG16(0x8698), 0x0008 },
	{ CCI_REG16(0x869a), 0x0008 },
	{ CCI_REG16(0x869c), 0x0008 },
	{ CCI_REG16(0x86a2), 0x000c },
	{ CCI_REG16(0x86a4), 0x000c },
	{ CCI_REG16(0x86a6), 0x000c },
	{ CCI_REG16(0x86a8), 0x000c },
	{ CCI_REG16(0x86aa), 0x000c },
	{ CCI_REG16(0x86ac), 0x000c },
	{ CCI_REG16(0x5270), 0x0100 },
	{ CCI_REG16(0x87c2), 0x01f4 },
	{ CCI_REG16(0x87c4), 0x01f4 },
	{ CCI_REG16(0x87c6), 0x01f4 },
	{ CCI_REG16(0x87c8), 0x01f4 },
	{ CCI_REG16(0x87ca), 0x01f4 },
	{ CCI_REG16(0x87cc), 0x01f4 },
	{ CCI_REG16(0x87d2), 0x012c },
	{ CCI_REG16(0x87d4), 0x012c },
	{ CCI_REG16(0x87d6), 0x012c },
	{ CCI_REG16(0x87d8), 0x012c },
	{ CCI_REG16(0x87da), 0x012c },
	{ CCI_REG16(0x87dc), 0x012c },
	{ CCI_REG16(0x87e2), 0x00c8 },
	{ CCI_REG16(0x87e4), 0x00c8 },
	{ CCI_REG16(0x87e6), 0x00c8 },
	{ CCI_REG16(0x87e8), 0x00c8 },
	{ CCI_REG16(0x87ea), 0x00c8 },
	{ CCI_REG16(0x87ec), 0x00c8 },
	{ CCI_REG16(0x3dd4), 0x0100 },
	{ CCI_REG16(0x3dd8), 0x4000 },
	{ CCI_REG16(0x3de2), 0x0004 },
	{ CCI_REG16(0x3de8), 0x0400 },
	{ CCI_REG16(0x3df2), 0x0040 },
	{ CCI_REG16(0x8342), 0x00c7 },
	{ CCI_REG16(0x8344), 0x00c7 },
	{ CCI_REG16(0x8346), 0x00c7 },
	{ CCI_REG16(0x8348), 0x00c7 },
	{ CCI_REG16(0x834a), 0x00c7 },
	{ CCI_REG16(0x834c), 0x00c7 },
	{ CCI_REG16(0x8352), 0x00e1 },
	{ CCI_REG16(0x8354), 0x00e1 },
	{ CCI_REG16(0x8356), 0x00e1 },
	{ CCI_REG16(0x8358), 0x00e1 },
	{ CCI_REG16(0x835a), 0x00e1 },
	{ CCI_REG16(0x835c), 0x00e1 },
	{ CCI_REG16(0x8212), 0x00b2 },
	{ CCI_REG16(0x8214), 0x00b2 },
	{ CCI_REG16(0x8216), 0x00b2 },
	{ CCI_REG16(0x8218), 0x00b2 },
	{ CCI_REG16(0x821a), 0x00b2 },
	{ CCI_REG16(0x821c), 0x00b2 },
	{ CCI_REG16(0x8222), 0x00e1 },
	{ CCI_REG16(0x8224), 0x00e1 },
	{ CCI_REG16(0x8226), 0x00e1 },
	{ CCI_REG16(0x8228), 0x00e1 },
	{ CCI_REG16(0x822a), 0x00e1 },
	{ CCI_REG16(0x822c), 0x00e1 },
	{ CCI_REG16(0x8452), 0x00a6 },
	{ CCI_REG16(0x8454), 0x00a6 },
	{ CCI_REG16(0x8456), 0x00a6 },
	{ CCI_REG16(0x8458), 0x00a6 },
	{ CCI_REG16(0x845a), 0x00a6 },
	{ CCI_REG16(0x845c), 0x00a6 },
	{ CCI_REG16(0x8462), 0x00e1 },
	{ CCI_REG16(0x8464), 0x00e1 },
	{ CCI_REG16(0x8466), 0x00e1 },
	{ CCI_REG16(0x8468), 0x00e1 },
	{ CCI_REG16(0x846a), 0x00e1 },
	{ CCI_REG16(0x846c), 0x00e1 },
	{ CCI_REG16(0x8572), 0x0103 },
	{ CCI_REG16(0x8574), 0x0103 },
	{ CCI_REG16(0x8576), 0x0103 },
	{ CCI_REG16(0x8578), 0x0103 },
	{ CCI_REG16(0x857a), 0x0103 },
	{ CCI_REG16(0x857c), 0x0103 },
	{ CCI_REG16(0x8582), 0x0105 },
	{ CCI_REG16(0x8584), 0x0105 },
	{ CCI_REG16(0x8586), 0x0105 },
	{ CCI_REG16(0x8588), 0x0105 },
	{ CCI_REG16(0x858a), 0x0105 },
	{ CCI_REG16(0x858c), 0x0105 },
	{ CCI_REG16(0x3ea4), 0x0002 },
	{ CCI_REG16(0x3e00), 0x0200 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xfd4e), 0x0000 },
	{ CCI_REG16(0xfd50), 0x0000 },
	{ CCI_REG16(0xfc00), 0x0101 },
	{ CCI_REG16(0xfc0a), 0x003f },
	{ CCI_REG16(0xfc0c), 0x0030 },
	{ CCI_REG16(0xfc0e), 0x003f },
	{ CCI_REG16(0xfc10), 0x0030 },
	{ CCI_REG16(0xfc12), 0x003f },
	{ CCI_REG16(0xfc14), 0x0030 },
	{ CCI_REG16(0xfc16), 0x003f },
	{ CCI_REG16(0xfc18), 0x0030 },
	{ CCI_REG16(0xfc1a), 0x003f },
	{ CCI_REG16(0xfc1c), 0x0030 },
	{ CCI_REG16(0xfc1e), 0x003f },
	{ CCI_REG16(0xfc20), 0x0030 },
	{ CCI_REG16(0xfc22), 0x003f },
	{ CCI_REG16(0xfc24), 0x0030 },
	{ CCI_REG16(0xfc26), 0x003f },
	{ CCI_REG16(0xfc28), 0x0030 },
	{ CCI_REG16(0xfc2a), 0x003f },
	{ CCI_REG16(0xfc2c), 0x0030 },
	{ CCI_REG16(0xfc2e), 0x0030 },
	{ CCI_REG16(0xfc30), 0x003f },
	{ CCI_REG16(0xfc32), 0x0030 },
	{ CCI_REG16(0xfc34), 0x003f },
	{ CCI_REG16(0xfc36), 0x0030 },
	{ CCI_REG16(0xfc38), 0x003f },
	{ CCI_REG16(0xfc3a), 0x0030 },
	{ CCI_REG16(0xfc3c), 0x003f },
	{ CCI_REG16(0xfc3e), 0x0030 },
	{ CCI_REG16(0xfc40), 0x003f },
	{ CCI_REG16(0xfc42), 0x0030 },
	{ CCI_REG16(0xfc44), 0x003f },
	{ CCI_REG16(0xfc46), 0x0030 },
	{ CCI_REG16(0xfc48), 0x003f },
	{ CCI_REG16(0xfc4a), 0x0030 },
	{ CCI_REG16(0xfc4c), 0x003f },
	{ CCI_REG16(0xfc4e), 0x0030 },
	{ CCI_REG16(0xfc50), 0x003f },
	{ CCI_REG16(0xfc52), 0x003f },
	{ CCI_REG16(0xfc54), 0x0030 },
	{ CCI_REG16(0xfc56), 0x003f },
	{ CCI_REG16(0xfc58), 0x0030 },
	{ CCI_REG16(0xfc5a), 0x003f },
	{ CCI_REG16(0xfc5c), 0x0030 },
	{ CCI_REG16(0xfc5e), 0x003f },
	{ CCI_REG16(0xfc60), 0x0030 },
	{ CCI_REG16(0xfc62), 0x003f },
	{ CCI_REG16(0xfc64), 0x0030 },
	{ CCI_REG16(0xfc66), 0x003f },
	{ CCI_REG16(0xfc68), 0x0030 },
	{ CCI_REG16(0xfc6a), 0x003f },
	{ CCI_REG16(0xfc6c), 0x0030 },
	{ CCI_REG16(0xfc6e), 0x003f },
	{ CCI_REG16(0xfc70), 0x0030 },
	{ CCI_REG16(0xfc72), 0x003f },
	{ CCI_REG16(0xfc74), 0x0030 },
	{ CCI_REG16(0xfc76), 0x0030 },
	{ CCI_REG16(0xfc78), 0x003f },
	{ CCI_REG16(0xfc7a), 0x0030 },
	{ CCI_REG16(0xfc7c), 0x003f },
	{ CCI_REG16(0xfc7e), 0x0030 },
	{ CCI_REG16(0xfc80), 0x003f },
	{ CCI_REG16(0xfc82), 0x0030 },
	{ CCI_REG16(0xfc84), 0x003f },
	{ CCI_REG16(0xfc86), 0x0030 },
	{ CCI_REG16(0xfc88), 0x003f },
	{ CCI_REG16(0xfc8a), 0x0030 },
	{ CCI_REG16(0xfc8c), 0x003f },
	{ CCI_REG16(0xfc8e), 0x0030 },
	{ CCI_REG16(0xfc90), 0x003f },
	{ CCI_REG16(0xfc92), 0x0030 },
	{ CCI_REG16(0xfc94), 0x003f },
	{ CCI_REG16(0xfc96), 0x0030 },
	{ CCI_REG16(0xfc98), 0x003f },
	{ CCI_REG16(0xf808), 0x00e4 },
	{ CCI_REG16(0xf80a), 0x004e },
	{ CCI_REG16(0xf802), 0x5050 },
	{ CCI_REG16(0xf804), 0x0505 },
=======
	{ CCI_REG16(0x37c2), 0x0200 },
	{ CCI_REG16(0x6432), 0x0000 },
	{ CCI_REG16(0x8162), 0x0019 },
	{ CCI_REG16(0x8164), 0x0019 },
	{ CCI_REG16(0x8166), 0x0019 },
	{ CCI_REG16(0x8168), 0x0019 },
	{ CCI_REG16(0x816a), 0x0019 },
	{ CCI_REG16(0x816c), 0x0019 },
	{ CCI_REG16(0x8172), 0x0019 },
	{ CCI_REG16(0x8174), 0x0019 },
	{ CCI_REG16(0x8176), 0x0019 },
	{ CCI_REG16(0x8178), 0x0019 },
	{ CCI_REG16(0x817a), 0x0019 },
	{ CCI_REG16(0x817c), 0x0019 },
	{ CCI_REG16(0x8182), 0x0019 },
	{ CCI_REG16(0x8184), 0x0019 },
	{ CCI_REG16(0x8186), 0x0019 },
	{ CCI_REG16(0x8188), 0x0019 },
	{ CCI_REG16(0x818a), 0x0019 },
	{ CCI_REG16(0x818c), 0x0019 },
	{ CCI_REG16(0x85f2), 0x0004 },
	{ CCI_REG16(0x85f4), 0x0004 },
	{ CCI_REG16(0x85f6), 0x0004 },
	{ CCI_REG16(0x85f8), 0x0004 },
	{ CCI_REG16(0x85fa), 0x0004 },
	{ CCI_REG16(0x85fc), 0x0004 },
	{ CCI_REG16(0x8602), 0x0004 },
	{ CCI_REG16(0x8604), 0x0004 },
	{ CCI_REG16(0x8606), 0x0004 },
	{ CCI_REG16(0x8608), 0x0004 },
	{ CCI_REG16(0x860a), 0x0004 },
	{ CCI_REG16(0x860c), 0x0004 },
	{ CCI_REG16(0x8612), 0x0005 },
	{ CCI_REG16(0x8614), 0x0005 },
	{ CCI_REG16(0x8616), 0x0005 },
	{ CCI_REG16(0x8618), 0x0005 },
	{ CCI_REG16(0x861a), 0x0005 },
	{ CCI_REG16(0x861c), 0x0005 },
	{ CCI_REG16(0x8622), 0x0006 },
	{ CCI_REG16(0x8624), 0x0006 },
	{ CCI_REG16(0x8626), 0x0006 },
	{ CCI_REG16(0x8628), 0x0006 },
	{ CCI_REG16(0x862a), 0x0006 },
	{ CCI_REG16(0x862c), 0x0006 },
	{ CCI_REG16(0x8632), 0x0004 },
	{ CCI_REG16(0x8634), 0x0004 },
	{ CCI_REG16(0x8636), 0x0004 },
	{ CCI_REG16(0x8638), 0x0004 },
	{ CCI_REG16(0x863a), 0x0004 },
	{ CCI_REG16(0x863c), 0x0004 },
	{ CCI_REG16(0x8642), 0x0004 },
	{ CCI_REG16(0x8644), 0x0004 },
	{ CCI_REG16(0x8646), 0x0004 },
	{ CCI_REG16(0x8648), 0x0004 },
	{ CCI_REG16(0x864a), 0x0004 },
	{ CCI_REG16(0x864c), 0x0004 },
	{ CCI_REG16(0x8652), 0x0005 },
	{ CCI_REG16(0x8654), 0x0005 },
	{ CCI_REG16(0x8656), 0x0005 },
	{ CCI_REG16(0x8658), 0x0005 },
	{ CCI_REG16(0x865a), 0x0005 },
	{ CCI_REG16(0x865c), 0x0005 },
	{ CCI_REG16(0x8662), 0x0006 },
	{ CCI_REG16(0x8664), 0x0006 },
	{ CCI_REG16(0x8666), 0x0006 },
	{ CCI_REG16(0x8668), 0x0006 },
	{ CCI_REG16(0x866a), 0x0006 },
	{ CCI_REG16(0x866c), 0x0006 },
	{ CCI_REG16(0x8672), 0x0004 },
	{ CCI_REG16(0x8674), 0x0004 },
	{ CCI_REG16(0x8676), 0x0004 },
	{ CCI_REG16(0x8678), 0x0004 },
	{ CCI_REG16(0x867a), 0x0004 },
	{ CCI_REG16(0x867c), 0x0004 },
	{ CCI_REG16(0x8682), 0x0004 },
	{ CCI_REG16(0x8684), 0x0004 },
	{ CCI_REG16(0x8686), 0x0004 },
	{ CCI_REG16(0x8688), 0x0004 },
	{ CCI_REG16(0x868a), 0x0004 },
	{ CCI_REG16(0x868c), 0x0004 },
	{ CCI_REG16(0x8692), 0x0005 },
	{ CCI_REG16(0x8694), 0x0005 },
	{ CCI_REG16(0x8696), 0x0005 },
	{ CCI_REG16(0x8698), 0x0005 },
	{ CCI_REG16(0x869a), 0x0005 },
	{ CCI_REG16(0x869c), 0x0005 },
	{ CCI_REG16(0x86a2), 0x0006 },
	{ CCI_REG16(0x86a4), 0x0006 },
	{ CCI_REG16(0x86a6), 0x0006 },
	{ CCI_REG16(0x86a8), 0x0006 },
	{ CCI_REG16(0x86aa), 0x0006 },
	{ CCI_REG16(0x86ac), 0x0006 },
	{ CCI_REG16(0x5270), 0x0000 },
	{ CCI_REG16(0x87c2), 0x0032 },
	{ CCI_REG16(0x87c4), 0x0032 },
	{ CCI_REG16(0x87c6), 0x0032 },
	{ CCI_REG16(0x87c8), 0x0032 },
	{ CCI_REG16(0x87ca), 0x0032 },
	{ CCI_REG16(0x87cc), 0x0032 },
	{ CCI_REG16(0x87d2), 0x0092 },
	{ CCI_REG16(0x87d4), 0x0092 },
	{ CCI_REG16(0x87d6), 0x0092 },
	{ CCI_REG16(0x87d8), 0x0092 },
	{ CCI_REG16(0x87da), 0x0092 },
	{ CCI_REG16(0x87dc), 0x0092 },
	{ CCI_REG16(0x87e2), 0x0028 },
	{ CCI_REG16(0x87e4), 0x0028 },
	{ CCI_REG16(0x87e6), 0x0028 },
	{ CCI_REG16(0x87e8), 0x0028 },
	{ CCI_REG16(0x87ea), 0x0028 },
	{ CCI_REG16(0x87ec), 0x0028 },
	{ CCI_REG16(0x3dd4), 0x0000 },
	{ CCI_REG16(0x3dd8), 0x0000 },
	{ CCI_REG16(0x3de2), 0x0000 },
	{ CCI_REG16(0x3de8), 0x0000 },
	{ CCI_REG16(0x3df2), 0x0000 },
	{ CCI_REG16(0x8342), 0x00a0 },
	{ CCI_REG16(0x8344), 0x00a0 },
	{ CCI_REG16(0x8346), 0x00a0 },
	{ CCI_REG16(0x8348), 0x00a0 },
	{ CCI_REG16(0x834a), 0x00a0 },
	{ CCI_REG16(0x834c), 0x00a0 },
	{ CCI_REG16(0x8352), 0x00f0 },
	{ CCI_REG16(0x8354), 0x00f0 },
	{ CCI_REG16(0x8356), 0x00f0 },
	{ CCI_REG16(0x8358), 0x00f0 },
	{ CCI_REG16(0x835a), 0x00f0 },
	{ CCI_REG16(0x835c), 0x00f0 },
	{ CCI_REG16(0x8212), 0x0080 },
	{ CCI_REG16(0x8214), 0x0080 },
	{ CCI_REG16(0x8216), 0x0080 },
	{ CCI_REG16(0x8218), 0x0080 },
	{ CCI_REG16(0x821a), 0x0080 },
	{ CCI_REG16(0x821c), 0x0080 },
	{ CCI_REG16(0x8222), 0x00c3 },
	{ CCI_REG16(0x8224), 0x00c3 },
	{ CCI_REG16(0x8226), 0x00c3 },
	{ CCI_REG16(0x8228), 0x00c3 },
	{ CCI_REG16(0x822a), 0x00c3 },
	{ CCI_REG16(0x822c), 0x00c3 },
	{ CCI_REG16(0x8452), 0x008c },
	{ CCI_REG16(0x8454), 0x008c },
	{ CCI_REG16(0x8456), 0x008c },
	{ CCI_REG16(0x8458), 0x008c },
	{ CCI_REG16(0x845a), 0x008c },
	{ CCI_REG16(0x845c), 0x008c },
	{ CCI_REG16(0x8462), 0x0104 },
	{ CCI_REG16(0x8464), 0x0104 },
	{ CCI_REG16(0x8466), 0x0104 },
	{ CCI_REG16(0x8468), 0x0104 },
	{ CCI_REG16(0x846a), 0x0104 },
	{ CCI_REG16(0x846c), 0x0104 },
	{ CCI_REG16(0x8572), 0x0127 },
	{ CCI_REG16(0x8574), 0x0127 },
	{ CCI_REG16(0x8576), 0x0127 },
	{ CCI_REG16(0x8578), 0x0127 },
	{ CCI_REG16(0x857a), 0x0127 },
	{ CCI_REG16(0x857c), 0x0127 },
	{ CCI_REG16(0x8582), 0x010a },
	{ CCI_REG16(0x8584), 0x010a },
	{ CCI_REG16(0x8586), 0x010a },
	{ CCI_REG16(0x8588), 0x010a },
	{ CCI_REG16(0x858a), 0x010a },
	{ CCI_REG16(0x858c), 0x010a },
	{ CCI_REG16(0x3ea4), 0x0002 },
	{ CCI_REG16(0x3e00), 0x0200 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xfd4e), 0x4000 },
	{ CCI_REG16(0xfd50), 0x0003 },
	{ CCI_REG16(0xfc00), 0x0001 },
	{ CCI_REG16(0xfc0a), 0x0015 },
	{ CCI_REG16(0xfc0c), 0x0000 },
	{ CCI_REG16(0xfc0e), 0x002a },
	{ CCI_REG16(0xfc10), 0x0000 },
	{ CCI_REG16(0xfc12), 0x0015 },
	{ CCI_REG16(0xfc14), 0x0000 },
	{ CCI_REG16(0xfc16), 0x002a },
	{ CCI_REG16(0xfc18), 0x0000 },
	{ CCI_REG16(0xfc1a), 0x0015 },
	{ CCI_REG16(0xfc1c), 0x0000 },
	{ CCI_REG16(0xfc1e), 0x002a },
	{ CCI_REG16(0xfc20), 0x0000 },
	{ CCI_REG16(0xfc22), 0x0015 },
	{ CCI_REG16(0xfc24), 0x0000 },
	{ CCI_REG16(0xfc26), 0x002a },
	{ CCI_REG16(0xfc28), 0x0000 },
	{ CCI_REG16(0xfc2a), 0x003f },
	{ CCI_REG16(0xfc2c), 0x0000 },
	{ CCI_REG16(0xfc2e), 0x0005 },
	{ CCI_REG16(0xfc30), 0x0000 },
	{ CCI_REG16(0xfc32), 0x002a },
	{ CCI_REG16(0xfc34), 0x0000 },
	{ CCI_REG16(0xfc36), 0x0005 },
	{ CCI_REG16(0xfc38), 0x0000 },
	{ CCI_REG16(0xfc3a), 0x002a },
	{ CCI_REG16(0xfc3c), 0x0000 },
	{ CCI_REG16(0xfc3e), 0x0005 },
	{ CCI_REG16(0xfc40), 0x0000 },
	{ CCI_REG16(0xfc42), 0x002a },
	{ CCI_REG16(0xfc44), 0x0000 },
	{ CCI_REG16(0xfc46), 0x0005 },
	{ CCI_REG16(0xfc48), 0x0000 },
	{ CCI_REG16(0xfc4a), 0x002a },
	{ CCI_REG16(0xfc4c), 0x0000 },
	{ CCI_REG16(0xfc4e), 0x003f },
	{ CCI_REG16(0xfc50), 0x0000 },
	{ CCI_REG16(0xfc52), 0x0010 },
	{ CCI_REG16(0xfc54), 0x0000 },
	{ CCI_REG16(0xfc56), 0x0020 },
	{ CCI_REG16(0xfc58), 0x0000 },
	{ CCI_REG16(0xfc5a), 0x0010 },
	{ CCI_REG16(0xfc5c), 0x0000 },
	{ CCI_REG16(0xfc5e), 0x0020 },
	{ CCI_REG16(0xfc60), 0x0000 },
	{ CCI_REG16(0xfc62), 0x0010 },
	{ CCI_REG16(0xfc64), 0x0000 },
	{ CCI_REG16(0xfc66), 0x0020 },
	{ CCI_REG16(0xfc68), 0x0000 },
	{ CCI_REG16(0xfc6a), 0x0010 },
	{ CCI_REG16(0xfc6c), 0x0000 },
	{ CCI_REG16(0xfc6e), 0x0020 },
	{ CCI_REG16(0xfc70), 0x0000 },
	{ CCI_REG16(0xfc72), 0x0030 },
	{ CCI_REG16(0xfc74), 0x0000 },
	{ CCI_REG16(0xfc76), 0x0005 },
	{ CCI_REG16(0xfc78), 0x0000 },
	{ CCI_REG16(0xfc7a), 0x0020 },
	{ CCI_REG16(0xfc7c), 0x0000 },
	{ CCI_REG16(0xfc7e), 0x0005 },
	{ CCI_REG16(0xfc80), 0x0000 },
	{ CCI_REG16(0xfc82), 0x0020 },
	{ CCI_REG16(0xfc84), 0x0000 },
	{ CCI_REG16(0xfc86), 0x0005 },
	{ CCI_REG16(0xfc88), 0x0000 },
	{ CCI_REG16(0xfc8a), 0x0020 },
	{ CCI_REG16(0xfc8c), 0x0000 },
	{ CCI_REG16(0xfc8e), 0x0005 },
	{ CCI_REG16(0xfc90), 0x0000 },
	{ CCI_REG16(0xfc92), 0x0020 },
	{ CCI_REG16(0xfc94), 0x0000 },
	{ CCI_REG16(0xfc96), 0x0035 },
	{ CCI_REG16(0xfc98), 0x0000 },
	{ CCI_REG16(0xf808), 0x004e },
	{ CCI_REG16(0xf80a), 0x00e4 },
	{ CCI_REG16(0xf802), 0x5050 },
	{ CCI_REG16(0xf804), 0x5050 },
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0xf80c), 0x0000 },
	{ CCI_REG16(0xf810), 0x0000 },
	{ CCI_REG16(0xf812), 0x0000 },
	{ CCI_REG16(0xf814), 0x0000 },
	{ CCI_REG16(0xf816), 0x0000 },
	{ CCI_REG16(0xf818), 0x0000 },
	{ CCI_REG16(0xf81a), 0x0000 },
	{ CCI_REG16(0xf81e), 0x0000 },
	{ CCI_REG16(0xf820), 0x0000 },
	{ CCI_REG16(0xf822), 0x0000 },
	{ CCI_REG16(0xf824), 0x0000 },
	{ CCI_REG16(0xf826), 0x0000 },
	{ CCI_REG16(0xf830), 0x0000 },
	{ CCI_REG16(0xf832), 0x0000 },
	{ CCI_REG16(0xf834), 0x0000 },
	{ CCI_REG16(0xf836), 0x0000 },
	{ CCI_REG16(0xf838), 0x0000 },
	{ CCI_REG16(0xf83c), 0x0000 },
	{ CCI_REG16(0xf83e), 0x0000 },
	{ CCI_REG16(0xf840), 0x0000 },
	{ CCI_REG16(0xf842), 0x0000 },
	{ CCI_REG16(0xf844), 0x0000 },
<<<<<<< HEAD
	{ CCI_REG16(0xf88e), 0x0000 },
	{ CCI_REG16(0xf8dc), 0x05d0 },
	{ CCI_REG16(0xf8de), 0x0370 },
	{ CCI_REG16(0xf8e0), 0xc000 },
	{ CCI_REG16(0xf8e2), 0x2011 },
	{ CCI_REG16(0xf8e4), 0x0080 },
	{ CCI_REG16(0xf8e6), 0x0000 },
	{ CCI_REG16(0xf8e8), 0x2000 },
	{ CCI_REG16(0xf8ea), 0x0008 },
	{ CCI_REG16(0xf8ec), 0x0300 },
	{ CCI_REG16(0xf8ee), 0x2011 },
	{ CCI_REG16(0xf8f0), 0x0080 },
	{ CCI_REG16(0xf8f2), 0x0c00 },
	{ CCI_REG16(0xf8f4), 0x2011 },
	{ CCI_REG16(0xf8f6), 0x0080 },
	{ CCI_REG16(0xf8f8), 0x3000 },
	{ CCI_REG16(0xf8fa), 0x2011 },
	{ CCI_REG16(0xf8fc), 0x0080 },
	{ CCI_REG16(0xfd70), 0x1400 },
	{ CCI_REG16(0xfd72), 0x1400 },
=======
	{ CCI_REG16(0xf88e), 0x0100 },
	{ CCI_REG16(0xf8dc), 0x05e8 },
	{ CCI_REG16(0xf8de), 0x0050 },
	{ CCI_REG16(0xf8e0), 0x8800 },
	{ CCI_REG16(0xf8e2), 0x2011 },
	{ CCI_REG16(0xf8e4), 0x0040 },
	{ CCI_REG16(0xf8e6), 0x0000 },
	{ CCI_REG16(0xf8e8), 0x2000 },
	{ CCI_REG16(0xf8ea), 0x0004 },
	{ CCI_REG16(0xf8ec), 0x1100 },
	{ CCI_REG16(0xf8ee), 0x2011 },
	{ CCI_REG16(0xf8f0), 0x0040 },
	{ CCI_REG16(0xf8f2), 0x2200 },
	{ CCI_REG16(0xf8f4), 0x2011 },
	{ CCI_REG16(0xf8f6), 0x0040 },
	{ CCI_REG16(0xf8f8), 0x4400 },
	{ CCI_REG16(0xf8fa), 0x2011 },
	{ CCI_REG16(0xf8fc), 0x0040 },
	{ CCI_REG16(0xfd70), 0x0000 },
	{ CCI_REG16(0xfd72), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6000), 0x0085 },
	{ CCI_REG16(0x6214), 0xf9f0 },
	{ CCI_REG16(0x6218), 0xf9f0 },
};

static const struct cci_reg_sequence s5kgw1_mode_2320x1304_120fps_regs[] = {
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6000), 0x0005 },
	{ CCI_REG16(0x0136), 0x1300 },
	{ CCI_REG16(0x013e), 0x00c8 },
	{ CCI_REG16(0x081e), 0x0900 },
	{ CCI_REG16(0x081c), 0x0000 },
	{ CCI_REG16(0x6b5c), 0xe222 },
	{ CCI_REG16(0x6b5e), 0x00ff },
	{ CCI_REG16(0x6b76), 0xe000 },
	{ CCI_REG16(0x6a12), 0x0000 },
	{ CCI_REG16(0xf446), 0x0007 },
	{ CCI_REG16(0xf448), 0x0000 },
	{ CCI_REG16(0x011c), 0x0101 },
	{ CCI_REG16(0x0344), 0x0900 },
	{ CCI_REG16(0x0346), 0x0860 },
	{ CCI_REG16(0x0348), 0x1b3f },
	{ CCI_REG16(0x034a), 0x12bf },
	{ CCI_REG16(0x034c), 0x0910 },
	{ CCI_REG16(0x034e), 0x0518 },
	{ CCI_REG16(0x0350), 0x0008 },
	{ CCI_REG16(0x0352), 0x000c },
	{ CCI_REG16(0x0380), 0x0002 },
	{ CCI_REG16(0x0382), 0x0002 },
	{ CCI_REG16(0x0384), 0x0002 },
	{ CCI_REG16(0x0386), 0x0002 },
	{ CCI_REG16(0x0900), 0x2222 },
	{ CCI_REG16(0x0404), 0x1000 },
	{ CCI_REG16(0x0408), 0x0100 },
	{ CCI_REG16(0x040a), 0x0100 },
	{ CCI_REG16(0x0304), 0x0002 },
	{ CCI_REG16(0x030c), 0x0000 },
	{ CCI_REG16(0x0306), 0x004b },
	{ CCI_REG16(0x0302), 0x0001 },
	{ CCI_REG16(0x0300), 0x0003 },
	{ CCI_REG16(0x030e), 0x0003 },
	{ CCI_REG16(0x0312), 0x0000 },
	{ CCI_REG16(0x0310), 0x00c3 },
	{ CCI_REG16(0x030a), 0x0001 },
	{ CCI_REG16(0x0308), 0x0008 },
	{ CCI_REG16(0x0342), 0x2c02 },
	{ CCI_REG16(0x0340), 0x058c },
	{ CCI_REG16(0x021e), 0x0000 },
	{ CCI_REG16(0x0d00), 0x0101 },
	{ CCI_REG16(0x0d02), 0x0101 },
	{ CCI_REG16(0x0114), 0x0201 },
	{ CCI_REG16(0x0d06), 0x0128 },
	{ CCI_REG16(0x0d08), 0x0518 },
	{ CCI_REG16(0x0b08), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x4fb0), 0x0301 },
	{ CCI_REG16(0x1376), 0x26ff },
	{ CCI_REG16(0x36d6), 0x44de },
	{ CCI_REG16(0x36d8), 0x40ae },
	{ CCI_REG16(0x3670), 0x0000 },
	{ CCI_REG16(0x36aa), 0x0020 },
	{ CCI_REG16(0x36ac), 0x0021 },
	{ CCI_REG16(0x36ae), 0x0030 },
	{ CCI_REG16(0x36b0), 0x0031 },
	{ CCI_REG16(0x2090), 0x0100 },
	{ CCI_REG16(0x3670), 0x0005 },
	{ CCI_REG16(0x3672), 0x0000 },
	{ CCI_REG16(0x3678), 0x0705 },
	{ CCI_REG16(0x2000), 0x0100 },
	{ CCI_REG16(0x2002), 0x00bf },
	{ CCI_REG16(0x2006), 0x00c0 },
	{ CCI_REG16(0x200c), 0x4000 },
	{ CCI_REG16(0x200e), 0xf402 },
	{ CCI_REG16(0x2012), 0x0003 },
	{ CCI_REG16(0x2014), 0xf404 },
	{ CCI_REG16(0x21bc), 0x0000 },
	{ CCI_REG16(0x21be), 0x0001 },
	{ CCI_REG16(0x21c0), 0x0000 },
	{ CCI_REG16(0x593c), 0x0108 },
	{ CCI_REG16(0x593e), 0x0402 },
	{ CCI_REG16(0x5940), 0x0402 },
	{ CCI_REG16(0x58ec), 0x010f },
	{ CCI_REG16(0x5932), 0x0102 },
	{ CCI_REG16(0x5934), 0x0202 },
	{ CCI_REG16(0x5936), 0x0200 },
	{ CCI_REG16(0x5930), 0x0000 },
	{ CCI_REG16(0x5932), 0x0002 },
	{ CCI_REG16(0x5940), 0x0406 },
	{ CCI_REG16(0x5942), 0x0247 },
	{ CCI_REG16(0x5944), 0x0282 },
	{ CCI_REG16(0x5946), 0x01c3 },
	{ CCI_REG16(0x5948), 0x0100 },
	{ CCI_REG16(0x594a), 0x0241 },
	{ CCI_REG16(0x594c), 0x0284 },
	{ CCI_REG16(0x594e), 0x01c5 },
	{ CCI_REG16(0x5950), 0x0102 },
	{ CCI_REG16(0x5968), 0x3f00 },
	{ CCI_REG16(0x596c), 0x3f01 },
	{ CCI_REG16(0x5974), 0x3f01 },
	{ CCI_REG16(0x5978), 0x3f00 },
	{ CCI_REG16(0x597c), 0x3f01 },
	{ CCI_REG16(0x59a8), 0x3f00 },
	{ CCI_REG16(0x59ac), 0x3f01 },
	{ CCI_REG16(0x59b4), 0x3f01 },
	{ CCI_REG16(0x59b8), 0x3f00 },
	{ CCI_REG16(0x59bc), 0x3f01 },
	{ CCI_REG16(0x59e8), 0x3f00 },
	{ CCI_REG16(0x59ec), 0x3f01 },
	{ CCI_REG16(0x59f0), 0x3f00 },
	{ CCI_REG16(0x59f4), 0x3f01 },
	{ CCI_REG16(0x59f8), 0x3f00 },
	{ CCI_REG16(0x59fc), 0x3f01 },
	{ CCI_REG16(0x5a28), 0x3f00 },
	{ CCI_REG16(0x5a2c), 0x3f01 },
	{ CCI_REG16(0x5a30), 0x3f00 },
	{ CCI_REG16(0x5a34), 0x3f01 },
	{ CCI_REG16(0x5a38), 0x3f00 },
	{ CCI_REG16(0x5a3c), 0x3f01 },
	{ CCI_REG16(0x587a), 0x0202 },
	{ CCI_REG16(0x37c2), 0x0200 },
	{ CCI_REG16(0x6432), 0x0000 },
	{ CCI_REG16(0x8162), 0x0019 },
	{ CCI_REG16(0x8164), 0x0019 },
	{ CCI_REG16(0x8166), 0x0019 },
	{ CCI_REG16(0x8168), 0x0019 },
	{ CCI_REG16(0x816a), 0x0019 },
	{ CCI_REG16(0x816c), 0x0019 },
	{ CCI_REG16(0x8172), 0x0019 },
	{ CCI_REG16(0x8174), 0x0019 },
	{ CCI_REG16(0x8176), 0x0019 },
	{ CCI_REG16(0x8178), 0x0019 },
	{ CCI_REG16(0x817a), 0x0019 },
	{ CCI_REG16(0x817c), 0x0019 },
	{ CCI_REG16(0x8182), 0x0019 },
	{ CCI_REG16(0x8184), 0x0019 },
	{ CCI_REG16(0x8186), 0x0019 },
	{ CCI_REG16(0x8188), 0x0019 },
	{ CCI_REG16(0x818a), 0x0019 },
	{ CCI_REG16(0x818c), 0x0019 },
	{ CCI_REG16(0x85f2), 0x0004 },
	{ CCI_REG16(0x85f4), 0x0004 },
	{ CCI_REG16(0x85f6), 0x0004 },
	{ CCI_REG16(0x85f8), 0x0004 },
	{ CCI_REG16(0x85fa), 0x0004 },
	{ CCI_REG16(0x85fc), 0x0004 },
	{ CCI_REG16(0x8602), 0x0004 },
	{ CCI_REG16(0x8604), 0x0004 },
	{ CCI_REG16(0x8606), 0x0004 },
	{ CCI_REG16(0x8608), 0x0004 },
	{ CCI_REG16(0x860a), 0x0004 },
	{ CCI_REG16(0x860c), 0x0004 },
	{ CCI_REG16(0x8612), 0x0005 },
	{ CCI_REG16(0x8614), 0x0005 },
	{ CCI_REG16(0x8616), 0x0005 },
	{ CCI_REG16(0x8618), 0x0005 },
	{ CCI_REG16(0x861a), 0x0005 },
	{ CCI_REG16(0x861c), 0x0005 },
	{ CCI_REG16(0x8622), 0x0006 },
	{ CCI_REG16(0x8624), 0x0006 },
	{ CCI_REG16(0x8626), 0x0006 },
	{ CCI_REG16(0x8628), 0x0006 },
	{ CCI_REG16(0x862a), 0x0006 },
	{ CCI_REG16(0x862c), 0x0006 },
	{ CCI_REG16(0x8632), 0x0004 },
	{ CCI_REG16(0x8634), 0x0004 },
	{ CCI_REG16(0x8636), 0x0004 },
	{ CCI_REG16(0x8638), 0x0004 },
	{ CCI_REG16(0x863a), 0x0004 },
	{ CCI_REG16(0x863c), 0x0004 },
	{ CCI_REG16(0x8642), 0x0004 },
	{ CCI_REG16(0x8644), 0x0004 },
	{ CCI_REG16(0x8646), 0x0004 },
	{ CCI_REG16(0x8648), 0x0004 },
	{ CCI_REG16(0x864a), 0x0004 },
	{ CCI_REG16(0x864c), 0x0004 },
	{ CCI_REG16(0x8652), 0x0005 },
	{ CCI_REG16(0x8654), 0x0005 },
	{ CCI_REG16(0x8656), 0x0005 },
	{ CCI_REG16(0x8658), 0x0005 },
	{ CCI_REG16(0x865a), 0x0005 },
	{ CCI_REG16(0x865c), 0x0005 },
	{ CCI_REG16(0x8662), 0x0006 },
	{ CCI_REG16(0x8664), 0x0006 },
	{ CCI_REG16(0x8666), 0x0006 },
	{ CCI_REG16(0x8668), 0x0006 },
	{ CCI_REG16(0x866a), 0x0006 },
	{ CCI_REG16(0x866c), 0x0006 },
	{ CCI_REG16(0x8672), 0x0004 },
	{ CCI_REG16(0x8674), 0x0004 },
	{ CCI_REG16(0x8676), 0x0004 },
	{ CCI_REG16(0x8678), 0x0004 },
	{ CCI_REG16(0x867a), 0x0004 },
	{ CCI_REG16(0x867c), 0x0004 },
	{ CCI_REG16(0x8682), 0x0004 },
	{ CCI_REG16(0x8684), 0x0004 },
	{ CCI_REG16(0x8686), 0x0004 },
	{ CCI_REG16(0x8688), 0x0004 },
	{ CCI_REG16(0x868a), 0x0004 },
	{ CCI_REG16(0x868c), 0x0004 },
	{ CCI_REG16(0x8692), 0x0005 },
	{ CCI_REG16(0x8694), 0x0005 },
	{ CCI_REG16(0x8696), 0x0005 },
	{ CCI_REG16(0x8698), 0x0005 },
	{ CCI_REG16(0x869a), 0x0005 },
	{ CCI_REG16(0x869c), 0x0005 },
	{ CCI_REG16(0x86a2), 0x0006 },
	{ CCI_REG16(0x86a4), 0x0006 },
	{ CCI_REG16(0x86a6), 0x0006 },
	{ CCI_REG16(0x86a8), 0x0006 },
	{ CCI_REG16(0x86aa), 0x0006 },
	{ CCI_REG16(0x86ac), 0x0006 },
	{ CCI_REG16(0x5270), 0x0000 },
	{ CCI_REG16(0x87c2), 0x0032 },
	{ CCI_REG16(0x87c4), 0x0032 },
	{ CCI_REG16(0x87c6), 0x0032 },
	{ CCI_REG16(0x87c8), 0x0032 },
	{ CCI_REG16(0x87ca), 0x0032 },
	{ CCI_REG16(0x87cc), 0x0032 },
	{ CCI_REG16(0x87d2), 0x0092 },
	{ CCI_REG16(0x87d4), 0x0092 },
	{ CCI_REG16(0x87d6), 0x0092 },
	{ CCI_REG16(0x87d8), 0x0092 },
	{ CCI_REG16(0x87da), 0x0092 },
	{ CCI_REG16(0x87dc), 0x0092 },
	{ CCI_REG16(0x87e2), 0x0028 },
	{ CCI_REG16(0x87e4), 0x0028 },
	{ CCI_REG16(0x87e6), 0x0028 },
	{ CCI_REG16(0x87e8), 0x0028 },
	{ CCI_REG16(0x87ea), 0x0028 },
	{ CCI_REG16(0x87ec), 0x0028 },
	{ CCI_REG16(0x3dd4), 0x0000 },
	{ CCI_REG16(0x3dd8), 0x0000 },
	{ CCI_REG16(0x3de2), 0x0000 },
	{ CCI_REG16(0x3de8), 0x0000 },
	{ CCI_REG16(0x3df2), 0x0000 },
	{ CCI_REG16(0x8342), 0x00a0 },
	{ CCI_REG16(0x8344), 0x00a0 },
	{ CCI_REG16(0x8346), 0x00a0 },
	{ CCI_REG16(0x8348), 0x00a0 },
	{ CCI_REG16(0x834a), 0x00a0 },
	{ CCI_REG16(0x834c), 0x00a0 },
	{ CCI_REG16(0x8352), 0x00f0 },
	{ CCI_REG16(0x8354), 0x00f0 },
	{ CCI_REG16(0x8356), 0x00f0 },
	{ CCI_REG16(0x8358), 0x00f0 },
	{ CCI_REG16(0x835a), 0x00f0 },
	{ CCI_REG16(0x835c), 0x00f0 },
	{ CCI_REG16(0x8212), 0x0080 },
	{ CCI_REG16(0x8214), 0x0080 },
	{ CCI_REG16(0x8216), 0x0080 },
	{ CCI_REG16(0x8218), 0x0080 },
	{ CCI_REG16(0x821a), 0x0080 },
	{ CCI_REG16(0x821c), 0x0080 },
	{ CCI_REG16(0x8222), 0x00c3 },
	{ CCI_REG16(0x8224), 0x00c3 },
	{ CCI_REG16(0x8226), 0x00c3 },
	{ CCI_REG16(0x8228), 0x00c3 },
	{ CCI_REG16(0x822a), 0x00c3 },
	{ CCI_REG16(0x822c), 0x00c3 },
	{ CCI_REG16(0x8452), 0x008c },
	{ CCI_REG16(0x8454), 0x008c },
	{ CCI_REG16(0x8456), 0x008c },
	{ CCI_REG16(0x8458), 0x008c },
	{ CCI_REG16(0x845a), 0x008c },
	{ CCI_REG16(0x845c), 0x008c },
	{ CCI_REG16(0x8462), 0x0104 },
	{ CCI_REG16(0x8464), 0x0104 },
	{ CCI_REG16(0x8466), 0x0104 },
	{ CCI_REG16(0x8468), 0x0104 },
	{ CCI_REG16(0x846a), 0x0104 },
	{ CCI_REG16(0x846c), 0x0104 },
	{ CCI_REG16(0x8572), 0x0127 },
	{ CCI_REG16(0x8574), 0x0127 },
	{ CCI_REG16(0x8576), 0x0127 },
	{ CCI_REG16(0x8578), 0x0127 },
	{ CCI_REG16(0x857a), 0x0127 },
	{ CCI_REG16(0x857c), 0x0127 },
	{ CCI_REG16(0x8582), 0x010a },
	{ CCI_REG16(0x8584), 0x010a },
	{ CCI_REG16(0x8586), 0x010a },
	{ CCI_REG16(0x8588), 0x010a },
	{ CCI_REG16(0x858a), 0x010a },
	{ CCI_REG16(0x858c), 0x010a },
	{ CCI_REG16(0x3ea4), 0x0002 },
	{ CCI_REG16(0x3e00), 0x0200 },
	{ CCI_REG16(0xfcfc), 0x2001 },
	{ CCI_REG16(0xfd4e), 0x4000 },
	{ CCI_REG16(0xfd50), 0x0003 },
	{ CCI_REG16(0xfc00), 0x0001 },
	{ CCI_REG16(0xfc0a), 0x0015 },
	{ CCI_REG16(0xfc0c), 0x0000 },
	{ CCI_REG16(0xfc0e), 0x002a },
	{ CCI_REG16(0xfc10), 0x0000 },
	{ CCI_REG16(0xfc12), 0x0015 },
	{ CCI_REG16(0xfc14), 0x0000 },
	{ CCI_REG16(0xfc16), 0x002a },
	{ CCI_REG16(0xfc18), 0x0000 },
	{ CCI_REG16(0xfc1a), 0x0015 },
	{ CCI_REG16(0xfc1c), 0x0000 },
	{ CCI_REG16(0xfc1e), 0x002a },
	{ CCI_REG16(0xfc20), 0x0000 },
	{ CCI_REG16(0xfc22), 0x0015 },
	{ CCI_REG16(0xfc24), 0x0000 },
	{ CCI_REG16(0xfc26), 0x002a },
	{ CCI_REG16(0xfc28), 0x0000 },
	{ CCI_REG16(0xfc2a), 0x003f },
	{ CCI_REG16(0xfc2c), 0x0000 },
	{ CCI_REG16(0xfc2e), 0x0005 },
	{ CCI_REG16(0xfc30), 0x0000 },
	{ CCI_REG16(0xfc32), 0x002a },
	{ CCI_REG16(0xfc34), 0x0000 },
	{ CCI_REG16(0xfc36), 0x0005 },
	{ CCI_REG16(0xfc38), 0x0000 },
	{ CCI_REG16(0xfc3a), 0x002a },
	{ CCI_REG16(0xfc3c), 0x0000 },
	{ CCI_REG16(0xfc3e), 0x0005 },
	{ CCI_REG16(0xfc40), 0x0000 },
	{ CCI_REG16(0xfc42), 0x002a },
	{ CCI_REG16(0xfc44), 0x0000 },
	{ CCI_REG16(0xfc46), 0x0005 },
	{ CCI_REG16(0xfc48), 0x0000 },
	{ CCI_REG16(0xfc4a), 0x002a },
	{ CCI_REG16(0xfc4c), 0x0000 },
	{ CCI_REG16(0xfc4e), 0x003f },
	{ CCI_REG16(0xfc50), 0x0000 },
	{ CCI_REG16(0xfc52), 0x0010 },
	{ CCI_REG16(0xfc54), 0x0000 },
	{ CCI_REG16(0xfc56), 0x0020 },
	{ CCI_REG16(0xfc58), 0x0000 },
	{ CCI_REG16(0xfc5a), 0x0010 },
	{ CCI_REG16(0xfc5c), 0x0000 },
	{ CCI_REG16(0xfc5e), 0x0020 },
	{ CCI_REG16(0xfc60), 0x0000 },
	{ CCI_REG16(0xfc62), 0x0010 },
	{ CCI_REG16(0xfc64), 0x0000 },
	{ CCI_REG16(0xfc66), 0x0020 },
	{ CCI_REG16(0xfc68), 0x0000 },
	{ CCI_REG16(0xfc6a), 0x0010 },
	{ CCI_REG16(0xfc6c), 0x0000 },
	{ CCI_REG16(0xfc6e), 0x0020 },
	{ CCI_REG16(0xfc70), 0x0000 },
	{ CCI_REG16(0xfc72), 0x0030 },
	{ CCI_REG16(0xfc74), 0x0000 },
	{ CCI_REG16(0xfc76), 0x0005 },
	{ CCI_REG16(0xfc78), 0x0000 },
	{ CCI_REG16(0xfc7a), 0x0020 },
	{ CCI_REG16(0xfc7c), 0x0000 },
	{ CCI_REG16(0xfc7e), 0x0005 },
	{ CCI_REG16(0xfc80), 0x0000 },
	{ CCI_REG16(0xfc82), 0x0020 },
	{ CCI_REG16(0xfc84), 0x0000 },
	{ CCI_REG16(0xfc86), 0x0005 },
	{ CCI_REG16(0xfc88), 0x0000 },
	{ CCI_REG16(0xfc8a), 0x0020 },
	{ CCI_REG16(0xfc8c), 0x0000 },
	{ CCI_REG16(0xfc8e), 0x0005 },
	{ CCI_REG16(0xfc90), 0x0000 },
	{ CCI_REG16(0xfc92), 0x0020 },
	{ CCI_REG16(0xfc94), 0x0000 },
	{ CCI_REG16(0xfc96), 0x0035 },
	{ CCI_REG16(0xfc98), 0x0000 },
	{ CCI_REG16(0xf808), 0x004e },
	{ CCI_REG16(0xf80a), 0x00e4 },
	{ CCI_REG16(0xf802), 0x5050 },
	{ CCI_REG16(0xf804), 0x5050 },
	{ CCI_REG16(0xf80c), 0x0000 },
	{ CCI_REG16(0xf810), 0x0000 },
	{ CCI_REG16(0xf812), 0x0000 },
	{ CCI_REG16(0xf814), 0x0000 },
	{ CCI_REG16(0xf816), 0x0000 },
	{ CCI_REG16(0xf818), 0x0000 },
	{ CCI_REG16(0xf81a), 0x0000 },
	{ CCI_REG16(0xf81e), 0x0000 },
	{ CCI_REG16(0xf820), 0x0000 },
	{ CCI_REG16(0xf822), 0x0000 },
	{ CCI_REG16(0xf824), 0x0000 },
	{ CCI_REG16(0xf826), 0x0000 },
	{ CCI_REG16(0xf830), 0x0000 },
	{ CCI_REG16(0xf832), 0x0000 },
	{ CCI_REG16(0xf834), 0x0000 },
	{ CCI_REG16(0xf836), 0x0000 },
	{ CCI_REG16(0xf838), 0x0000 },
	{ CCI_REG16(0xf83c), 0x0000 },
	{ CCI_REG16(0xf83e), 0x0000 },
	{ CCI_REG16(0xf840), 0x0000 },
	{ CCI_REG16(0xf842), 0x0000 },
	{ CCI_REG16(0xf844), 0x0000 },
	{ CCI_REG16(0xf88e), 0x0100 },
	{ CCI_REG16(0xf8dc), 0x05e8 },
	{ CCI_REG16(0xf8de), 0x0050 },
	{ CCI_REG16(0xf8e0), 0x8800 },
	{ CCI_REG16(0xf8e2), 0x2011 },
	{ CCI_REG16(0xf8e4), 0x0040 },
	{ CCI_REG16(0xf8e6), 0x0000 },
	{ CCI_REG16(0xf8e8), 0x2000 },
	{ CCI_REG16(0xf8ea), 0x0004 },
	{ CCI_REG16(0xf8ec), 0x1100 },
	{ CCI_REG16(0xf8ee), 0x2011 },
	{ CCI_REG16(0xf8f0), 0x0040 },
	{ CCI_REG16(0xf8f2), 0x2200 },
	{ CCI_REG16(0xf8f4), 0x2011 },
	{ CCI_REG16(0xf8f6), 0x0040 },
	{ CCI_REG16(0xf8f8), 0x4400 },
	{ CCI_REG16(0xf8fa), 0x2011 },
	{ CCI_REG16(0xf8fc), 0x0040 },
	{ CCI_REG16(0xfd70), 0x0000 },
	{ CCI_REG16(0xfd72), 0x0000 },
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6000), 0x0085 },
	{ CCI_REG16(0x6214), 0xf9f0 },
	{ CCI_REG16(0x6218), 0xf9f0 },
};


<<<<<<< HEAD

=======
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
static const struct s5kgw1_mode s5kgw1_supported_modes[] = {
	{
		.width = 4624,
		.height = 3468,
<<<<<<< HEAD
		.hts = 17700,
		.vts = 3610,
		.vts_def = 3610,
		.exposure = 3000,
		.crop = {
			.left = 2304,
			.top = 1728,
			.width = 4624,
			.height = 3468,
=======
		.hts = 8416,
		.vts = 7604,
		.vts_def = 7604,
		.exposure = 3000,
		.crop = {
			.left = 0,
			.top = 0,
			.width = 9248,
			.height = 6936,
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
		},
		.reg_list = {
			.regs = s5kgw1_mode_4624x3468_regs,
			.num_regs = ARRAY_SIZE(s5kgw1_mode_4624x3468_regs),
		},
	},
	{
		.width = 4624,
		.height = 2600,
<<<<<<< HEAD
		.hts = 23080,
		.vts = 2772,
		.vts_def = 2772,
		.exposure = 2400,
		.crop = {
			.left = 2304,
			.top = 2144,
			.width = 4624,
			.height = 2600,
		},
		.reg_list = {
			.regs = s5kgw1_mode_4624x2600_30fps_regs,
			.num_regs = ARRAY_SIZE(s5kgw1_mode_4624x2600_30fps_regs),
=======
		.hts = 11850,
		.vts = 2700,
		.vts_def = 5400,
		.exposure = 3000,
		.crop = {
			.left = 0,
			.top = 868,
			.width = 9248,
			.height = 5200,
		},
		.reg_list = {
			.regs = s5kgw1_mode_4624x2600_60fps_regs,
			.num_regs = ARRAY_SIZE(s5kgw1_mode_4624x2600_60fps_regs),
		},
	},
	{
		.width = 2320,
		.height = 1304,
		.hts = 11266,
		.vts = 1420,
		.vts_def = 5680,
		.exposure = 3000,
		.crop = {
			.left = 2304,
			.top = 2164,
			.width = 4640,
			.height = 2608,
		},
		.reg_list = {
			.regs = s5kgw1_mode_2320x1304_120fps_regs,
			.num_regs = ARRAY_SIZE(s5kgw1_mode_2320x1304_120fps_regs),
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
		},
	},
};

static int s5kgw1_set_ctrl(struct v4l2_ctrl *ctrl)
{
	struct s5kgw1 *sensor = container_of(ctrl->handler, struct s5kgw1, ctrl_handler);
	const struct s5kgw1_mode *mode = sensor->mode;
	s64 exposure_max;
	int ret;

	switch (ctrl->id) {
	case V4L2_CID_HFLIP:
	case V4L2_CID_VFLIP:
		return 0;
	case V4L2_CID_VBLANK:
		exposure_max = mode->height + ctrl->val - S5KGW1_EXPOSURE_MARGIN;
		__v4l2_ctrl_modify_range(sensor->exposure,
					 sensor->exposure->minimum,
					 exposure_max,
					 sensor->exposure->step,
					 sensor->exposure->default_value);
		break;
	}

	if (!pm_runtime_get_if_active(sensor->dev))
		return 0;

	switch (ctrl->id) {
	case V4L2_CID_ANALOGUE_GAIN:
		ret = cci_write(sensor->regmap, S5KGW1_REG_AGAIN,
				ctrl->val << S5KGW1_AGAIN_SHIFT, NULL);
		break;
	case V4L2_CID_EXPOSURE:
		ret = cci_write(sensor->regmap, S5KGW1_REG_EXPOSURE, ctrl->val, NULL);
		break;
	case V4L2_CID_VBLANK:
		ret = cci_write(sensor->regmap, S5KGW1_REG_VTS,
				ctrl->val + mode->height, NULL);
		break;
	case V4L2_CID_TEST_PATTERN:
		ret = cci_write(sensor->regmap, S5KGW1_REG_TEST_PATTERN, ctrl->val, NULL);
		break;
	default:
		ret = -EINVAL;
		break;
	}

	pm_runtime_put(sensor->dev);

	return ret;
}

static const struct v4l2_ctrl_ops s5kgw1_ctrl_ops = {
	.s_ctrl = s5kgw1_set_ctrl,
};

static int s5kgw1_init_controls(struct s5kgw1 *sensor)
{
	struct v4l2_ctrl_handler *ctrl_hdlr = &sensor->ctrl_handler;
	const struct s5kgw1_mode *mode = sensor->mode;
	s64 hblank, vblank_min, vblank_def, exposure_max;
	struct v4l2_fwnode_device_properties props;
	int ret;

	v4l2_ctrl_handler_init(ctrl_hdlr, 10);

	sensor->link_freq = v4l2_ctrl_new_int_menu(ctrl_hdlr, &s5kgw1_ctrl_ops,
					V4L2_CID_LINK_FREQ,
					ARRAY_SIZE(s5kgw1_link_freq_menu) - 1,
					0, s5kgw1_link_freq_menu);
	if (sensor->link_freq)
		sensor->link_freq->flags |= V4L2_CTRL_FLAG_READ_ONLY;

	sensor->pixel_rate = v4l2_ctrl_new_std(ctrl_hdlr, &s5kgw1_ctrl_ops,
					       V4L2_CID_PIXEL_RATE,
					       0, S5KGW1_PIXEL_RATE, 1,
					       S5KGW1_PIXEL_RATE);

	hblank = mode->hts - mode->width;
	sensor->hblank = v4l2_ctrl_new_std(ctrl_hdlr, &s5kgw1_ctrl_ops,
					   V4L2_CID_HBLANK, hblank,
					   hblank, 1, hblank);
	if (sensor->hblank)
		sensor->hblank->flags |= V4L2_CTRL_FLAG_READ_ONLY;

	vblank_min = mode->vts - mode->height;
	vblank_def = mode->vts_def - mode->height;
	sensor->vblank = v4l2_ctrl_new_std(ctrl_hdlr, &s5kgw1_ctrl_ops,
					   V4L2_CID_VBLANK, vblank_min,
					   S5KGW1_VTS_MAX - mode->height, 1,
					   vblank_def);

	v4l2_ctrl_new_std(ctrl_hdlr, &s5kgw1_ctrl_ops, V4L2_CID_ANALOGUE_GAIN,
			  S5KGW1_AGAIN_MIN, S5KGW1_AGAIN_MAX,
			  S5KGW1_AGAIN_STEP, S5KGW1_AGAIN_DEFAULT);

	exposure_max = mode->vts_def - S5KGW1_EXPOSURE_MARGIN;
	sensor->exposure = v4l2_ctrl_new_std(ctrl_hdlr, &s5kgw1_ctrl_ops,
					     V4L2_CID_EXPOSURE,
					     S5KGW1_EXPOSURE_MIN,
					     exposure_max,
					     S5KGW1_EXPOSURE_STEP,
					     mode->exposure);

	v4l2_ctrl_new_std_menu_items(ctrl_hdlr, &s5kgw1_ctrl_ops,
				     V4L2_CID_TEST_PATTERN,
				     ARRAY_SIZE(s5kgw1_test_pattern_menu) - 1,
				     0, 0, s5kgw1_test_pattern_menu);

	sensor->hflip = v4l2_ctrl_new_std(ctrl_hdlr, &s5kgw1_ctrl_ops,
<<<<<<< HEAD
					  V4L2_CID_HFLIP, 0, 1, 1, 1);
=======
					  V4L2_CID_HFLIP, 0, 1, 1, 0);
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	if (sensor->hflip)
		sensor->hflip->flags |= V4L2_CTRL_FLAG_MODIFY_LAYOUT;

	sensor->vflip = v4l2_ctrl_new_std(ctrl_hdlr, &s5kgw1_ctrl_ops,
<<<<<<< HEAD
					  V4L2_CID_VFLIP, 0, 1, 1, 1);
=======
					  V4L2_CID_VFLIP, 0, 1, 1, 0);
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	if (sensor->vflip)
		sensor->vflip->flags |= V4L2_CTRL_FLAG_MODIFY_LAYOUT;

	ret = v4l2_fwnode_device_parse(sensor->dev, &props);
	if (ret)
		goto error_free_hdlr;

	ret = v4l2_ctrl_new_fwnode_properties(ctrl_hdlr, &s5kgw1_ctrl_ops, &props);
	if (ret)
		goto error_free_hdlr;

	sensor->sd.ctrl_handler = ctrl_hdlr;

	return 0;

error_free_hdlr:
	v4l2_ctrl_handler_free(ctrl_hdlr);

	return ret;
}

static int s5kgw1_ois_send(struct i2c_client *client, const u8 *buf, int len)
{
	int ret = i2c_master_send(client, buf, len);

	if (ret < 0)
		return ret;
	return (ret == len) ? 0 : -EIO;
}

static int s5kgw1_ois_poll_ready(struct s5kgw1 *sensor)
{
	u64 val = 1;
	int i, ret;

	for (i = 0; i < 20; i++) {
		ret = cci_read(sensor->ois_regmap, S5KGW1_OIS_CMD_STATUS,
			       &val, NULL);
		if (ret)
			return ret;
		if ((u32)val == 0)
			return 0;
		usleep_range(5000, 6000);
	}

	return -ETIMEDOUT;
}

static int s5kgw1_ois_download_fw(struct s5kgw1 *sensor)
{
	struct i2c_client *client = sensor->ois_client;
	static const u8 pmem_addr_cmd[5] = { 0x30, 0x00, 0x10, 0x00, 0x00 };
	static const u8 pm_cs_cmd[4] = {
		0xf0, 0x0a,
		(LC898124EP3_PMSize_9_1_1_0 >> 8) & 0xff,
		LC898124EP3_PMSize_9_1_1_0 & 0xff,
	};
	const u32 pm_bytes = LC898124EP3_PMSize_9_1_1_0 * 5U;
	const u32 dma_bytes = LC898124EP3_DMA_ByteSize_9_1_1_0 * 6U / 4U;
	const u32 dmb_bytes = LC898124EP3_DMB_ByteSize_9_1_1_0 * 6U / 4U;
	const u32 dm_total = dma_bytes + dmb_bytes;
	const u32 expected_cs = (u32)(LC898124EP3_PMCheckSum_9_1_1_0 +
				      LC898124EP3_DMA_CheckSum_9_1_1_0 +
				      LC898124EP3_DMB_CheckSum_9_1_1_0);
	u64 romver = 0, rominfo = 0, pm_cs = 0, dma_cs = 0, dmb_cs = 0;
	u8 pkt[11];
	u32 off, cs_sum;
	int ret;

	BUILD_BUG_ON(sizeof(LC898124EP3_PM_9_1_1_0) != 1415U * 5U);
	BUILD_BUG_ON(sizeof(LC898124EP3_DM_9_1_1_0) !=
		     (LC898124EP3_DMA_ByteSize_9_1_1_0 +
		      LC898124EP3_DMB_ByteSize_9_1_1_0) * 6U / 4U);

	ret = cci_read(sensor->ois_regmap, S5KGW1_OIS_CMD_ROMVER, &romver, NULL);
	if (ret)
		return ret;
	if ((u32)romver == S5KGW1_OIS_OLD_VER)
		return -ENODEV;

	cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_IO_ADR,
		  S5KGW1_OIS_ROMINFO, &ret);
	cci_read(sensor->ois_regmap, S5KGW1_OIS_CMD_IO_DAT, &rominfo, &ret);
	if (ret)
		return ret;

	if ((rominfo & 0xff) == 0x01)
		return 0; /* Firmware already active in RAM */
	if ((rominfo & 0xff) != 0x0a)
		return -EIO;

	/* 1. Download Program Memory (PM) in <= 11-byte CCI bursts */
	ret = s5kgw1_ois_send(client, pmem_addr_cmd, sizeof(pmem_addr_cmd));
	if (ret)
		return ret;

	pkt[0] = 0x40;
	for (off = 0; off < pm_bytes; off += 10) {
		u32 chunk = min_t(u32, 10U, pm_bytes - off);

		memcpy(&pkt[1], &LC898124EP3_PM_9_1_1_0[off], chunk);
		ret = s5kgw1_ois_send(client, pkt, 1 + chunk);
		if (ret)
			return ret;
	}

	ret = s5kgw1_ois_send(client, pm_cs_cmd, sizeof(pm_cs_cmd));
	if (ret)
		return ret;

	/* 2. Download Data Memory (DMA + DMB) in 6-byte CCI bursts */
	cci_write(sensor->ois_regmap, S5KGW1_OIS_REG_DMA_CS, 0, &ret);
	cci_write(sensor->ois_regmap, S5KGW1_OIS_REG_DMB_CS, 0, &ret);
	if (ret)
		return ret;

	for (off = 0; off < dm_total; off += 6) {
		u32 chunk = min_t(u32, 6U, dm_total - off);

		ret = s5kgw1_ois_send(client, &LC898124EP3_DM_9_1_1_0[off],
				      chunk);
		if (ret)
			return ret;
	}

	/* 3. Verify hardware PM + DMA + DMB checksum */
	cci_read(sensor->ois_regmap, S5KGW1_OIS_REG_PM_CS, &pm_cs, &ret);
	cci_read(sensor->ois_regmap, S5KGW1_OIS_REG_DMA_CS, &dma_cs, &ret);
	cci_read(sensor->ois_regmap, S5KGW1_OIS_REG_DMB_CS, &dmb_cs, &ret);
	if (ret)
		return ret;

	cs_sum = (u32)pm_cs + (u32)dma_cs + (u32)dmb_cs;
	if (cs_sum != expected_cs) {
		dev_warn(sensor->dev,
			 "OIS lc898124ep3 checksum mismatch: got 0x%08x, expected 0x%08x\n",
			 cs_sum, expected_cs);
		return -EIO;
	}

	/* 4. Remap to RAM execution & initialize gyro (stock sequence) */
	cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_REMAP_MAIN, 0, &ret);
	if (ret)
		return ret;
	ret = s5kgw1_ois_poll_ready(sensor);
	if (ret)
		return ret;

	cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_GYRO_WR, 0x6b800000U, &ret);
	if (ret)
		return ret;
	msleep(70);

	cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_GYRO_WR, 0x6b010000U, &ret);
	if (ret)
		return ret;
	msleep(50);

	cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_GYRO_WR, 0x1b100000U, &ret);
	if (ret)
		return ret;
	usleep_range(5000, 6000);

	cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_ZSRV, 0x00000001U, &ret);
	if (ret)
		return ret;

	dev_info(sensor->dev,
		 "OIS lc898124ep3 fw loaded (rom 0x%08x), gyro initialized\n",
		 (u32)romver);

	return 0;
}

static void s5kgw1_ois_enable(struct s5kgw1 *sensor)
{
	int ret;

	if (!sensor->ois_regmap || !sensor->ois_client)
		return;

	ret = s5kgw1_ois_download_fw(sensor);
	if (!ret) {
		cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_CENTER,
			  S5KGW1_OIS_SRV_ON, &ret);
		if (!ret)
			ret = s5kgw1_ois_poll_ready(sensor);
		if (!ret) {
			cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_MODE,
				  S5KGW1_OIS_STILL_MODE, &ret);
			if (!ret)
				ret = s5kgw1_ois_poll_ready(sensor);
		}
		if (!ret) {
			cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_ENABLE,
				  S5KGW1_OIS_ENABLE, &ret);
			if (!ret)
				ret = s5kgw1_ois_poll_ready(sensor);
		}
	}

	if (ret)
		dev_warn_once(sensor->dev, "OIS lc898124ep3 enable failed: %d\n",
			      ret);
}

static void s5kgw1_ois_disable(struct s5kgw1 *sensor)
{
	int ret = 0;

	if (!sensor->ois_regmap)
		return;

	cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_ENABLE,
		  S5KGW1_OIS_DISABLE, &ret);
	cci_write(sensor->ois_regmap, S5KGW1_OIS_CMD_CENTER,
		  S5KGW1_OIS_SRV_OFF, &ret);
	if (ret)
		dev_warn_once(sensor->dev, "OIS lc898124ep3 disable failed: %d\n",
			      ret);
}

static int s5kgw1_enable_streams(struct v4l2_subdev *sd,
				 struct v4l2_subdev_state *state, u32 pad,
				 u64 streams_mask)
{
	struct s5kgw1 *sensor = to_s5kgw1(sd);
	const struct s5kgw1_reg_list *reg_list = &sensor->mode->reg_list;
	int ret;

	ret = pm_runtime_resume_and_get(sensor->dev);
	if (ret)
		return ret;

	ret = cci_multi_reg_write(sensor->regmap, s5kgw1_init_pre_regs,
				  ARRAY_SIZE(s5kgw1_init_pre_regs), NULL);
	if (ret)
		goto error;

	usleep_range(5 * USEC_PER_MSEC, 6 * USEC_PER_MSEC);

	cci_multi_reg_write(sensor->regmap, s5kgw1_init_post_regs,
			    ARRAY_SIZE(s5kgw1_init_post_regs), &ret);
	cci_multi_reg_write(sensor->regmap, reg_list->regs,
			    reg_list->num_regs, &ret);
	cci_write(sensor->regmap, S5KGW1_REG_PAGE_SEL, S5KGW1_PAGE_MAIN, &ret);
	if (ret)
		goto error;

	ret = __v4l2_ctrl_handler_setup(sensor->sd.ctrl_handler);

	cci_write(sensor->regmap, S5KGW1_REG_CTRL_MODE,
		  S5KGW1_MODE_STREAMING |
		  (sensor->vflip->val ? S5KGW1_VFLIP : 0) |
		  (sensor->hflip->val ? S5KGW1_HFLIP : 0), &ret);
	if (ret)
		goto error;

	s5kgw1_ois_enable(sensor);

	return 0;

error:
	dev_err(sensor->dev, "failed to start streaming: %d\n", ret);
	pm_runtime_put_autosuspend(sensor->dev);

	return ret;
}

static int s5kgw1_disable_streams(struct v4l2_subdev *sd,
				  struct v4l2_subdev_state *state, u32 pad,
				  u64 streams_mask)
{
	struct s5kgw1 *sensor = to_s5kgw1(sd);
	int ret = 0;

	s5kgw1_ois_disable(sensor);

	cci_write(sensor->regmap, S5KGW1_REG_PAGE_SEL, S5KGW1_PAGE_MAIN, &ret);
	cci_write(sensor->regmap, S5KGW1_REG_CTRL_MODE, 0, &ret);
	if (ret)
		dev_err(sensor->dev, "failed to stop streaming: %d\n", ret);

	pm_runtime_put_autosuspend(sensor->dev);

	return ret;
}

static u32 s5kgw1_get_format_code(struct s5kgw1 *sensor)
{
	unsigned int i;

	i = (sensor->vflip->val ? 2 : 0) | (sensor->hflip->val ? 1 : 0);

	return s5kgw1_mbus_formats[i];
}

static void s5kgw1_update_pad_format(struct s5kgw1 *sensor,
				     const struct s5kgw1_mode *mode,
				     struct v4l2_mbus_framefmt *fmt)
{
	fmt->code = s5kgw1_get_format_code(sensor);
	fmt->width = mode->width;
	fmt->height = mode->height;
	fmt->field = V4L2_FIELD_NONE;
	fmt->colorspace = V4L2_COLORSPACE_SRGB;
	fmt->ycbcr_enc = V4L2_YCBCR_ENC_DEFAULT;
	fmt->quantization = V4L2_QUANTIZATION_FULL_RANGE;
	fmt->xfer_func = V4L2_XFER_FUNC_NONE;
}

static int s5kgw1_set_pad_format(struct v4l2_subdev *sd,
				 struct v4l2_subdev_state *state,
				 struct v4l2_subdev_format *fmt)
{
	struct s5kgw1 *sensor = to_s5kgw1(sd);
	s64 hblank, vblank_min, vblank_def, exposure_max;
	const struct s5kgw1_mode *mode;

	mode = v4l2_find_nearest_size(s5kgw1_supported_modes,
				      ARRAY_SIZE(s5kgw1_supported_modes),
				      width, height,
				      fmt->format.width, fmt->format.height);

	s5kgw1_update_pad_format(sensor, mode, &fmt->format);

	if (fmt->which == V4L2_SUBDEV_FORMAT_TRY || sensor->mode == mode)
		goto set_format;

	hblank = mode->hts - mode->width;
	__v4l2_ctrl_modify_range(sensor->hblank, hblank, hblank, 1, hblank);

	vblank_min = mode->vts - mode->height;
	vblank_def = mode->vts_def - mode->height;
	__v4l2_ctrl_modify_range(sensor->vblank, vblank_min,
				 S5KGW1_VTS_MAX - mode->height, 1, vblank_def);
	__v4l2_ctrl_s_ctrl(sensor->vblank, vblank_def);

	exposure_max = mode->vts_def - S5KGW1_EXPOSURE_MARGIN;
	__v4l2_ctrl_modify_range(sensor->exposure, S5KGW1_EXPOSURE_MIN,
				 exposure_max, S5KGW1_EXPOSURE_STEP,
				 mode->exposure);
	__v4l2_ctrl_s_ctrl(sensor->exposure, mode->exposure);

	if (sensor->sd.ctrl_handler->error)
		return sensor->sd.ctrl_handler->error;

	sensor->mode = mode;

set_format:
	*v4l2_subdev_state_get_format(state, 0) = fmt->format;

	return 0;
}

static int s5kgw1_enum_mbus_code(struct v4l2_subdev *sd,
				 struct v4l2_subdev_state *sd_state,
				 struct v4l2_subdev_mbus_code_enum *code)
{
	struct s5kgw1 *sensor = to_s5kgw1(sd);

	if (code->index > 0)
		return -EINVAL;

	code->code = s5kgw1_get_format_code(sensor);

	return 0;
}

static int s5kgw1_enum_frame_size(struct v4l2_subdev *sd,
				  struct v4l2_subdev_state *sd_state,
				  struct v4l2_subdev_frame_size_enum *fse)
{
	struct s5kgw1 *sensor = to_s5kgw1(sd);

	if (fse->index >= ARRAY_SIZE(s5kgw1_supported_modes))
		return -EINVAL;

	if (fse->code != s5kgw1_get_format_code(sensor))
		return -EINVAL;

	fse->min_width = s5kgw1_supported_modes[fse->index].width;
	fse->max_width = fse->min_width;
	fse->min_height = s5kgw1_supported_modes[fse->index].height;
	fse->max_height = fse->min_height;

	return 0;
}

static int s5kgw1_get_selection(struct v4l2_subdev *sd,
				struct v4l2_subdev_state *sd_state,
				struct v4l2_subdev_selection *sel)
{
	struct s5kgw1 *sensor = to_s5kgw1(sd);

	if (sel->which != V4L2_SUBDEV_FORMAT_ACTIVE)
		return -EINVAL;

	switch (sel->target) {
	case V4L2_SEL_TGT_CROP:
		sel->r = sensor->mode->crop;
		return 0;
	case V4L2_SEL_TGT_NATIVE_SIZE:
	case V4L2_SEL_TGT_CROP_BOUNDS:
	case V4L2_SEL_TGT_CROP_DEFAULT:
		sel->r.left = 0;
		sel->r.top = 0;
		sel->r.width = S5KGW1_NATIVE_WIDTH;
		sel->r.height = S5KGW1_NATIVE_HEIGHT;
		return 0;
	default:
		return -EINVAL;
	}
}

static int s5kgw1_init_state(struct v4l2_subdev *sd,
			     struct v4l2_subdev_state *state)
{
	struct s5kgw1 *sensor = to_s5kgw1(sd);
	struct v4l2_subdev_format fmt = {
		.which = V4L2_SUBDEV_FORMAT_TRY,
		.pad = 0,
		.format = {
			.width = sensor->mode->width,
			.height = sensor->mode->height,
		},
	};

	s5kgw1_set_pad_format(sd, state, &fmt);

	return 0;
}

static const struct v4l2_subdev_video_ops s5kgw1_video_ops = {
	.s_stream = v4l2_subdev_s_stream_helper,
};

static const struct v4l2_subdev_pad_ops s5kgw1_pad_ops = {
	.set_fmt = s5kgw1_set_pad_format,
	.get_fmt = v4l2_subdev_get_fmt,
	.get_selection = s5kgw1_get_selection,
	.enum_mbus_code = s5kgw1_enum_mbus_code,
	.enum_frame_size = s5kgw1_enum_frame_size,
	.enable_streams = s5kgw1_enable_streams,
	.disable_streams = s5kgw1_disable_streams,
};

static const struct v4l2_subdev_ops s5kgw1_subdev_ops = {
	.video = &s5kgw1_video_ops,
	.pad = &s5kgw1_pad_ops,
};

static const struct v4l2_subdev_internal_ops s5kgw1_internal_ops = {
	.init_state = s5kgw1_init_state,
};

static const struct media_entity_operations s5kgw1_subdev_entity_ops = {
	.link_validate = v4l2_subdev_link_validate,
};

static int s5kgw1_identify_sensor(struct s5kgw1 *sensor)
{
	u64 val;
	int ret;

	ret = cci_read(sensor->regmap, S5KGW1_REG_CHIP_ID, &val, NULL);
	if (ret) {
		dev_err(sensor->dev, "failed to read chip id: %d\n", ret);
		return ret;
	}

	if (val != S5KGW1_CHIP_ID) {
		dev_err(sensor->dev, "chip id mismatch: 0x%x != 0x%llx\n",
			S5KGW1_CHIP_ID, val);
		return -ENODEV;
	}

	return 0;
}

static int s5kgw1_check_hwcfg(struct s5kgw1 *sensor)
{
	struct fwnode_handle *fwnode = dev_fwnode(sensor->dev), *ep;
	struct v4l2_fwnode_endpoint bus_cfg = {
		.bus_type = V4L2_MBUS_CSI2_CPHY,
	};
	unsigned long freq_bitmap;
	int ret;

	if (!fwnode)
		return -ENODEV;

	ep = fwnode_graph_get_next_endpoint(fwnode, NULL);
	if (!ep)
		return -EINVAL;

	ret = v4l2_fwnode_endpoint_alloc_parse(ep, &bus_cfg);
	fwnode_handle_put(ep);
	if (ret)
		return ret;

	if (bus_cfg.bus.mipi_csi2.num_data_lanes != S5KGW1_DATA_LANES) {
		dev_err(sensor->dev, "Invalid number of data lanes: %u\n",
			bus_cfg.bus.mipi_csi2.num_data_lanes);
		ret = -EINVAL;
		goto endpoint_free;
	}

	ret = v4l2_link_freq_to_bitmap(sensor->dev, bus_cfg.link_frequencies,
				       bus_cfg.nr_of_link_frequencies,
				       s5kgw1_link_freq_menu,
				       ARRAY_SIZE(s5kgw1_link_freq_menu),
				       &freq_bitmap);

endpoint_free:
	v4l2_fwnode_endpoint_free(&bus_cfg);

	return ret;
}

static int s5kgw1_power_on(struct device *dev)
{
	struct v4l2_subdev *sd = dev_get_drvdata(dev);
	struct s5kgw1 *sensor = to_s5kgw1(sd);
	int ret;

	ret = regulator_bulk_enable(S5KGW1_NUM_SUPPLIES, sensor->supplies);
	if (ret)
		return ret;

	if (sensor->vddd) {
		ret = regulator_enable(sensor->vddd);
		if (ret)
			goto disable_supplies;
	}

	if (sensor->ois_afvdd) {
		ret = regulator_enable(sensor->ois_afvdd);
		if (ret)
			goto disable_vddd;
	}

	if (sensor->ois_mvdd) {
		ret = regulator_enable(sensor->ois_mvdd);
		if (ret)
			goto disable_afvdd;
	}

	usleep_range(USEC_PER_MSEC, 2 * USEC_PER_MSEC);

	gpiod_set_value_cansleep(sensor->reset_gpio, 0);
	usleep_range(USEC_PER_MSEC, 2 * USEC_PER_MSEC);

	ret = clk_prepare_enable(sensor->mclk);
	if (ret)
		goto assert_reset;

	usleep_range(20 * USEC_PER_MSEC, 25 * USEC_PER_MSEC);

	return 0;

assert_reset:
	gpiod_set_value_cansleep(sensor->reset_gpio, 1);
	if (sensor->ois_mvdd)
		regulator_disable(sensor->ois_mvdd);
disable_afvdd:
	if (sensor->ois_afvdd)
		regulator_disable(sensor->ois_afvdd);
disable_vddd:
	if (sensor->vddd)
		regulator_disable(sensor->vddd);
disable_supplies:
	regulator_bulk_disable(S5KGW1_NUM_SUPPLIES, sensor->supplies);

	return ret;
}

static int s5kgw1_power_off(struct device *dev)
{
	struct v4l2_subdev *sd = dev_get_drvdata(dev);
	struct s5kgw1 *sensor = to_s5kgw1(sd);

	gpiod_set_value_cansleep(sensor->reset_gpio, 1);
	clk_disable_unprepare(sensor->mclk);
	if (sensor->ois_mvdd)
		regulator_disable(sensor->ois_mvdd);
	if (sensor->ois_afvdd)
		regulator_disable(sensor->ois_afvdd);
	if (sensor->vddd)
		regulator_disable(sensor->vddd);
	regulator_bulk_disable(S5KGW1_NUM_SUPPLIES, sensor->supplies);

	return 0;
}

static void s5kgw1_ois_unregister(void *data)
{
	struct s5kgw1 *sensor = data;

	i2c_unregister_device(sensor->ois_client);
}

static int s5kgw1_probe(struct i2c_client *client)
{
	struct s5kgw1 *sensor;
	unsigned long freq;
	unsigned int i;
	int ret;

	sensor = devm_kzalloc(&client->dev, sizeof(*sensor), GFP_KERNEL);
	if (!sensor)
		return -ENOMEM;

	sensor->dev = &client->dev;
	v4l2_i2c_subdev_init(&sensor->sd, client, &s5kgw1_subdev_ops);

	sensor->regmap = devm_cci_regmap_init_i2c(client, 16);
	if (IS_ERR(sensor->regmap))
		return dev_err_probe(sensor->dev, PTR_ERR(sensor->regmap),
				     "failed to init CCI\n");

	sensor->mclk = devm_v4l2_sensor_clk_get(sensor->dev, NULL);
	if (IS_ERR(sensor->mclk))
		return dev_err_probe(sensor->dev, PTR_ERR(sensor->mclk),
				     "failed to get MCLK clock\n");

	freq = clk_get_rate(sensor->mclk);
	if (freq != S5KGW1_MCLK_FREQ)
		return dev_err_probe(sensor->dev, -EINVAL,
				     "MCLK clock frequency %lu is not supported\n",
				     freq);

	ret = s5kgw1_check_hwcfg(sensor);
	if (ret)
		return dev_err_probe(sensor->dev, ret,
				     "failed to check HW configuration\n");

	sensor->reset_gpio = devm_gpiod_get_optional(sensor->dev, "reset",
						     GPIOD_OUT_HIGH);
	if (IS_ERR(sensor->reset_gpio))
		return dev_err_probe(sensor->dev, PTR_ERR(sensor->reset_gpio),
				     "cannot get reset GPIO\n");

	for (i = 0; i < S5KGW1_NUM_SUPPLIES; i++)
		sensor->supplies[i].supply = s5kgw1_supply_names[i];

	ret = devm_regulator_bulk_get(sensor->dev, S5KGW1_NUM_SUPPLIES,
				      sensor->supplies);
	if (ret)
		return dev_err_probe(sensor->dev, ret,
				     "failed to get supply regulators\n");

	sensor->vddd = devm_regulator_get_optional(sensor->dev, "vddd");
	if (IS_ERR(sensor->vddd)) {
		ret = PTR_ERR(sensor->vddd);
		if (ret != -ENODEV)
			return dev_err_probe(sensor->dev, ret,
					     "failed to get vddd regulator\n");
		sensor->vddd = NULL;
	}

	sensor->ois_mvdd = devm_regulator_get_optional(sensor->dev, "vmvdd");
	if (IS_ERR(sensor->ois_mvdd)) {
		ret = PTR_ERR(sensor->ois_mvdd);
		if (ret != -ENODEV)
			return dev_err_probe(sensor->dev, ret,
					     "failed to get OIS vmvdd regulator\n");
		sensor->ois_mvdd = NULL;
	}

	sensor->ois_afvdd = devm_regulator_get_optional(sensor->dev, "vaf");
	if (IS_ERR(sensor->ois_afvdd)) {
		ret = PTR_ERR(sensor->ois_afvdd);
		if (ret != -ENODEV)
			return dev_err_probe(sensor->dev, ret,
					     "failed to get OIS vaf regulator\n");
		sensor->ois_afvdd = NULL;
	}

	sensor->ois_client = i2c_new_ancillary_device(client, "ois",
						      S5KGW1_OIS_I2C_ADDR);
	if (IS_ERR(sensor->ois_client)) {
		dev_warn(sensor->dev, "OIS ancillary device unavailable: %ld\n",
			 PTR_ERR(sensor->ois_client));
		sensor->ois_client = NULL;
	} else {
		ret = devm_add_action_or_reset(sensor->dev,
					       s5kgw1_ois_unregister, sensor);
		if (ret)
			return ret;

		sensor->ois_regmap = devm_cci_regmap_init_i2c(sensor->ois_client,
							      16);
		if (IS_ERR(sensor->ois_regmap)) {
			dev_warn(sensor->dev, "OIS CCI regmap failed: %ld\n",
				 PTR_ERR(sensor->ois_regmap));
			sensor->ois_regmap = NULL;
		}
	}

	ret = s5kgw1_power_on(sensor->dev);
	if (ret)
		return ret;

	ret = s5kgw1_identify_sensor(sensor);
	if (ret) {
		dev_err_probe(sensor->dev, ret, "failed to find sensor\n");
		goto power_off;
	}

	sensor->mode = &s5kgw1_supported_modes[0];
	ret = s5kgw1_init_controls(sensor);
	if (ret) {
		dev_err_probe(sensor->dev, ret, "failed to init controls\n");
		goto power_off;
	}

	sensor->sd.state_lock = sensor->ctrl_handler.lock;
	sensor->sd.internal_ops = &s5kgw1_internal_ops;
	sensor->sd.flags |= V4L2_SUBDEV_FL_HAS_DEVNODE;
	sensor->sd.entity.ops = &s5kgw1_subdev_entity_ops;
	sensor->sd.entity.function = MEDIA_ENT_F_CAM_SENSOR;
	sensor->pad.flags = MEDIA_PAD_FL_SOURCE;

	ret = media_entity_pads_init(&sensor->sd.entity, 1, &sensor->pad);
	if (ret) {
		dev_err_probe(sensor->dev, ret,
			      "failed to init media entity pads\n");
		goto v4l2_ctrl_handler_free;
	}

	ret = v4l2_subdev_init_finalize(&sensor->sd);
	if (ret < 0) {
		dev_err_probe(sensor->dev, ret,
			      "failed to finalize subdev init\n");
		goto media_entity_cleanup;
	}

	pm_runtime_set_active(sensor->dev);
	pm_runtime_enable(sensor->dev);

	ret = v4l2_async_register_subdev_sensor(&sensor->sd);
	if (ret < 0) {
		dev_err_probe(sensor->dev, ret,
			      "failed to register V4L2 subdev\n");
		goto subdev_cleanup;
	}

	pm_runtime_set_autosuspend_delay(sensor->dev, 1000);
	pm_runtime_use_autosuspend(sensor->dev);
	pm_runtime_mark_last_busy(sensor->dev);
	pm_runtime_idle(sensor->dev);

	return 0;

subdev_cleanup:
	v4l2_subdev_cleanup(&sensor->sd);
	pm_runtime_disable(sensor->dev);
	pm_runtime_set_suspended(sensor->dev);

media_entity_cleanup:
	media_entity_cleanup(&sensor->sd.entity);

v4l2_ctrl_handler_free:
	v4l2_ctrl_handler_free(sensor->sd.ctrl_handler);

power_off:
	s5kgw1_power_off(sensor->dev);

	return ret;
}

static void s5kgw1_remove(struct i2c_client *client)
{
	struct v4l2_subdev *sd = i2c_get_clientdata(client);
	struct s5kgw1 *sensor = to_s5kgw1(sd);

	v4l2_async_unregister_subdev(sd);
	v4l2_subdev_cleanup(sd);
	media_entity_cleanup(&sd->entity);
	v4l2_ctrl_handler_free(sd->ctrl_handler);
	pm_runtime_disable(sensor->dev);

	if (!pm_runtime_status_suspended(sensor->dev)) {
		s5kgw1_power_off(sensor->dev);
		pm_runtime_set_suspended(sensor->dev);
	}
}

static const struct dev_pm_ops s5kgw1_pm_ops = {
	SET_RUNTIME_PM_OPS(s5kgw1_power_off, s5kgw1_power_on, NULL)
};

static const struct of_device_id s5kgw1_of_match[] = {
	{ .compatible = "samsung,s5kgw1" },
	{ /* sentinel */ }
};
MODULE_DEVICE_TABLE(of, s5kgw1_of_match);

static struct i2c_driver s5kgw1_i2c_driver = {
	.driver = {
		.name = "s5kgw1",
		.pm = &s5kgw1_pm_ops,
		.of_match_table = s5kgw1_of_match,
	},
	.probe = s5kgw1_probe,
	.remove = s5kgw1_remove,
};

module_i2c_driver(s5kgw1_i2c_driver);

MODULE_DESCRIPTION("Samsung S5KGW1 image sensor driver");
MODULE_LICENSE("GPL");
