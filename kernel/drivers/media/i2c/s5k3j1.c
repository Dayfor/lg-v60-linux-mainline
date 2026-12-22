// SPDX-License-Identifier: GPL-2.0
/*
 * Samsung S5K3J1 image sensor driver for LG V60 ThinQ (timelm)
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

#define S5K3J1_LINK_FREQ			905600000ULL
#define S5K3J1_PIXEL_RATE			806400000ULL
#define S5K3J1_MCLK_FREQ			(19200 * HZ_PER_KHZ)
#define S5K3J1_DATA_LANES			4

#define S5K3J1_REG_CHIP_ID			CCI_REG16(0x0000)
#define S5K3J1_CHIP_ID			0x30a1

#define S5K3J1_REG_PAGE_SEL		CCI_REG16(0xfcfc)
#define S5K3J1_PAGE_MAIN			0x4000

#define S5K3J1_REG_CTRL_MODE		CCI_REG16(0x0100)
#define S5K3J1_MODE_STREAMING		BIT(8)
#define S5K3J1_VFLIP			BIT(1)
#define S5K3J1_HFLIP			BIT(0)

#define S5K3J1_REG_EXPOSURE		CCI_REG16(0x0202)
#define S5K3J1_EXPOSURE_MIN		4
#define S5K3J1_EXPOSURE_STEP		1
#define S5K3J1_EXPOSURE_MARGIN		6

#define S5K3J1_REG_AGAIN			CCI_REG16(0x0204)
#define S5K3J1_AGAIN_MIN			1
#define S5K3J1_AGAIN_MAX			16
#define S5K3J1_AGAIN_STEP			1
#define S5K3J1_AGAIN_DEFAULT		1
#define S5K3J1_AGAIN_SHIFT			5

#define S5K3J1_REG_VTS			CCI_REG16(0x0340)
#define S5K3J1_VTS_MAX			0xffff

#define S5K3J1_REG_TEST_PATTERN		CCI_REG16(0x0600)

#define S5K3J1_NATIVE_WIDTH		3648
#define S5K3J1_NATIVE_HEIGHT		2736

#define to_s5k3j1(_sd)			container_of(_sd, struct s5k3j1, sd)

static const s64 s5k3j1_link_freq_menu[] = {
	S5K3J1_LINK_FREQ,
};

static const u32 s5k3j1_mbus_formats[] = {
	MEDIA_BUS_FMT_SGRBG10_1X10,	MEDIA_BUS_FMT_SRGGB10_1X10,
	MEDIA_BUS_FMT_SBGGR10_1X10,	MEDIA_BUS_FMT_SGBRG10_1X10,
};

struct s5k3j1_reg_list {
	const struct cci_reg_sequence *regs;
	unsigned int num_regs;
};

struct s5k3j1_mode {
	u32 width;
	u32 height;
	u32 hts;
	u32 vts;
	u32 exposure;
	struct v4l2_rect crop;
	struct s5k3j1_reg_list reg_list;
};

static const char * const s5k3j1_test_pattern_menu[] = {
	"Disabled",
	"Solid colour",
	"Colour bars",
	"Fade to grey colour bars",
	"PN9",
};

static const char * const s5k3j1_supply_names[] = {
	"vdda",
	"vddio",
};

#define S5K3J1_NUM_SUPPLIES	ARRAY_SIZE(s5k3j1_supply_names)

struct s5k3j1 {
	struct device *dev;
	struct regmap *regmap;
	struct clk *mclk;
	struct gpio_desc *reset_gpio;
	struct regulator_bulk_data supplies[S5K3J1_NUM_SUPPLIES];
	struct regulator *vddd;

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

	const struct s5k3j1_mode *mode;
};

static const struct cci_reg_sequence s5k3j1_init_pre_regs[] = {
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6010), 0x0001 },
};

static const struct cci_reg_sequence s5k3j1_init_post_regs[] = {
	{ CCI_REG16(0x6000), 0x0005 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6214), 0x7971 },
	{ CCI_REG16(0x6218), 0x7150 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x90c8), 0x0000 },
	{ CCI_REG16(0x90ca), 0x0000 },
	{ CCI_REG16(0x90cc), 0x0000 },
	{ CCI_REG16(0x90ce), 0x0000 },
	{ CCI_REG16(0x90d0), 0x0549 },
	{ CCI_REG16(0x90d2), 0x0448 },
	{ CCI_REG16(0x90d4), 0x054a },
	{ CCI_REG16(0x90d6), 0xc1f8 },
	{ CCI_REG16(0x90d8), 0xbc06 },
	{ CCI_REG16(0x90da), 0x101a },
	{ CCI_REG16(0x90dc), 0xa1f8 },
	{ CCI_REG16(0x90de), 0xc006 },
	{ CCI_REG16(0x90e0), 0x00f0 },
	{ CCI_REG16(0x90e2), 0x65b8 },
	{ CCI_REG16(0x90e4), 0x2000 },
	{ CCI_REG16(0x90e6), 0x926c },
	{ CCI_REG16(0x90e8), 0x2000 },
	{ CCI_REG16(0x90ea), 0x6640 },
	{ CCI_REG16(0x90ec), 0x2000 },
	{ CCI_REG16(0x90ee), 0xda00 },
	{ CCI_REG16(0x90f0), 0x2de9 },
	{ CCI_REG16(0x90f2), 0xf041 },
	{ CCI_REG16(0x90f4), 0x0646 },
	{ CCI_REG16(0x90f6), 0x3a48 },
	{ CCI_REG16(0x90f8), 0x0d46 },
	{ CCI_REG16(0x90fa), 0x0268 },
	{ CCI_REG16(0x90fc), 0x140c },
	{ CCI_REG16(0x90fe), 0x97b2 },
	{ CCI_REG16(0x9100), 0x0022 },
	{ CCI_REG16(0x9102), 0x3946 },
	{ CCI_REG16(0x9104), 0x2046 },
	{ CCI_REG16(0x9106), 0x00f0 },
	{ CCI_REG16(0x9108), 0x79f8 },
	{ CCI_REG16(0x910a), 0x2946 },
	{ CCI_REG16(0x910c), 0x3046 },
	{ CCI_REG16(0x910e), 0x00f0 },
	{ CCI_REG16(0x9110), 0x7af8 },
	{ CCI_REG16(0x9112), 0x0122 },
	{ CCI_REG16(0x9114), 0x3946 },
	{ CCI_REG16(0x9116), 0x2046 },
	{ CCI_REG16(0x9118), 0x00f0 },
	{ CCI_REG16(0x911a), 0x70f8 },
	{ CCI_REG16(0x911c), 0x3148 },
	{ CCI_REG16(0x911e), 0xd0f8 },
	{ CCI_REG16(0x9120), 0x0c05 },
	{ CCI_REG16(0x9122), 0xb0f5 },
	{ CCI_REG16(0x9124), 0x805f },
	{ CCI_REG16(0x9126), 0x09d9 },
	{ CCI_REG16(0x9128), 0x2f48 },
	{ CCI_REG16(0x912a), 0x0088 },
	{ CCI_REG16(0x912c), 0x0028 },
	{ CCI_REG16(0x912e), 0x05d0 },
	{ CCI_REG16(0x9130), 0x2e49 },
	{ CCI_REG16(0x9132), 0x0220 },
	{ CCI_REG16(0x9134), 0xa1f8 },
	{ CCI_REG16(0x9136), 0x0201 },
	{ CCI_REG16(0x9138), 0xa1f8 },
	{ CCI_REG16(0x913a), 0x1401 },
	{ CCI_REG16(0x913c), 0xbde8 },
	{ CCI_REG16(0x913e), 0xf081 },
	{ CCI_REG16(0x9140), 0x10b5 },
	{ CCI_REG16(0x9142), 0x284c },
	{ CCI_REG16(0x9144), 0x0146 },
	{ CCI_REG16(0x9146), 0xd4f8 },
	{ CCI_REG16(0x9148), 0xec05 },
	{ CCI_REG16(0x914a), 0x04f2 },
	{ CCI_REG16(0x914c), 0xec54 },
	{ CCI_REG16(0x914e), 0x00f0 },
	{ CCI_REG16(0x9150), 0x5ff8 },
	{ CCI_REG16(0x9152), 0x2068 },
	{ CCI_REG16(0x9154), 0x00f0 },
	{ CCI_REG16(0x9156), 0x61f8 },
	{ CCI_REG16(0x9158), 0x00f0 },
	{ CCI_REG16(0x915a), 0x64f8 },
	{ CCI_REG16(0x915c), 0x2168 },
	{ CCI_REG16(0x915e), 0x0844 },
	{ CCI_REG16(0x9160), 0x2060 },
	{ CCI_REG16(0x9162), 0x10bd },
	{ CCI_REG16(0x9164), 0x2de9 },
	{ CCI_REG16(0x9166), 0xf84f },
	{ CCI_REG16(0x9168), 0x8246 },
	{ CCI_REG16(0x916a), 0x1d48 },
	{ CCI_REG16(0x916c), 0x8846 },
	{ CCI_REG16(0x916e), 0x1646 },
	{ CCI_REG16(0x9170), 0x8168 },
	{ CCI_REG16(0x9172), 0x9946 },
	{ CCI_REG16(0x9174), 0x0d0c },
	{ CCI_REG16(0x9176), 0x8fb2 },
	{ CCI_REG16(0x9178), 0x0a9c },
	{ CCI_REG16(0x917a), 0x0022 },
	{ CCI_REG16(0x917c), 0x3946 },
	{ CCI_REG16(0x917e), 0x2846 },
	{ CCI_REG16(0x9180), 0x00f0 },
	{ CCI_REG16(0x9182), 0x3cf8 },
	{ CCI_REG16(0x9184), 0x4b46 },
	{ CCI_REG16(0x9186), 0x3246 },
	{ CCI_REG16(0x9188), 0x4146 },
	{ CCI_REG16(0x918a), 0x5046 },
	{ CCI_REG16(0x918c), 0x0094 },
	{ CCI_REG16(0x918e), 0x00f0 },
	{ CCI_REG16(0x9190), 0x4ef8 },
	{ CCI_REG16(0x9192), 0x0122 },
	{ CCI_REG16(0x9194), 0x3946 },
	{ CCI_REG16(0x9196), 0x2846 },
	{ CCI_REG16(0x9198), 0x00f0 },
	{ CCI_REG16(0x919a), 0x30f8 },
	{ CCI_REG16(0x919c), 0x1248 },
	{ CCI_REG16(0x919e), 0x06eb },
	{ CCI_REG16(0x91a0), 0x4801 },
	{ CCI_REG16(0x91a2), 0x4088 },
	{ CCI_REG16(0x91a4), 0x201a },
	{ CCI_REG16(0x91a6), 0x401e },
	{ CCI_REG16(0x91a8), 0xc880 },
	{ CCI_REG16(0x91aa), 0xbde8 },
	{ CCI_REG16(0x91ac), 0xf88f },
	{ CCI_REG16(0x91ae), 0x10b5 },
	{ CCI_REG16(0x91b0), 0x0022 },
	{ CCI_REG16(0x91b2), 0xaff2 },
	{ CCI_REG16(0x91b4), 0xc301 },
	{ CCI_REG16(0x91b6), 0x0e48 },
	{ CCI_REG16(0x91b8), 0x00f0 },
	{ CCI_REG16(0x91ba), 0x3ef8 },
	{ CCI_REG16(0x91bc), 0x084c },
	{ CCI_REG16(0x91be), 0x0022 },
	{ CCI_REG16(0x91c0), 0xaff2 },
	{ CCI_REG16(0x91c2), 0x8301 },
	{ CCI_REG16(0x91c4), 0x2060 },
	{ CCI_REG16(0x91c6), 0x0b48 },
	{ CCI_REG16(0x91c8), 0x00f0 },
	{ CCI_REG16(0x91ca), 0x36f8 },
	{ CCI_REG16(0x91cc), 0x0022 },
	{ CCI_REG16(0x91ce), 0xaff2 },
	{ CCI_REG16(0x91d0), 0x6b01 },
	{ CCI_REG16(0x91d2), 0x6060 },
	{ CCI_REG16(0x91d4), 0x0848 },
	{ CCI_REG16(0x91d6), 0x00f0 },
	{ CCI_REG16(0x91d8), 0x2ff8 },
	{ CCI_REG16(0x91da), 0xa060 },
	{ CCI_REG16(0x91dc), 0x10bd },
	{ CCI_REG16(0x91de), 0x0000 },
	{ CCI_REG16(0x91e0), 0x2000 },
	{ CCI_REG16(0x91e2), 0x9260 },
	{ CCI_REG16(0x91e4), 0x2000 },
	{ CCI_REG16(0x91e6), 0x6640 },
	{ CCI_REG16(0x91e8), 0x2000 },
	{ CCI_REG16(0x91ea), 0xd900 },
	{ CCI_REG16(0x91ec), 0x4000 },
	{ CCI_REG16(0x91ee), 0xb000 },
	{ CCI_REG16(0x91f0), 0x0000 },
	{ CCI_REG16(0x91f2), 0xeeaf },
	{ CCI_REG16(0x91f4), 0x0000 },
	{ CCI_REG16(0x91f6), 0xd86b },
	{ CCI_REG16(0x91f8), 0x0000 },
	{ CCI_REG16(0x91fa), 0x01f5 },
	{ CCI_REG16(0x91fc), 0x49f2 },
	{ CCI_REG16(0x91fe), 0x417c },
	{ CCI_REG16(0x9200), 0xc0f2 },
	{ CCI_REG16(0x9202), 0x000c },
	{ CCI_REG16(0x9204), 0x6047 },
	{ CCI_REG16(0x9206), 0x4ef6 },
	{ CCI_REG16(0x9208), 0xaf6c },
	{ CCI_REG16(0x920a), 0xc0f2 },
	{ CCI_REG16(0x920c), 0x000c },
	{ CCI_REG16(0x920e), 0x6047 },
	{ CCI_REG16(0x9210), 0x4df2 },
	{ CCI_REG16(0x9212), 0x835c },
	{ CCI_REG16(0x9214), 0xc0f2 },
	{ CCI_REG16(0x9216), 0x000c },
	{ CCI_REG16(0x9218), 0x6047 },
	{ CCI_REG16(0x921a), 0x4df2 },
	{ CCI_REG16(0x921c), 0xb16c },
	{ CCI_REG16(0x921e), 0xc0f2 },
	{ CCI_REG16(0x9220), 0x000c },
	{ CCI_REG16(0x9222), 0x6047 },
	{ CCI_REG16(0x9224), 0x4df2 },
	{ CCI_REG16(0x9226), 0xc16c },
	{ CCI_REG16(0x9228), 0xc0f2 },
	{ CCI_REG16(0x922a), 0x000c },
	{ CCI_REG16(0x922c), 0x6047 },
	{ CCI_REG16(0x922e), 0x40f2 },
	{ CCI_REG16(0x9230), 0xf51c },
	{ CCI_REG16(0x9232), 0xc0f2 },
	{ CCI_REG16(0x9234), 0x000c },
	{ CCI_REG16(0x9236), 0x6047 },
	{ CCI_REG16(0x9238), 0x4bf6 },
	{ CCI_REG16(0x923a), 0x535c },
	{ CCI_REG16(0x923c), 0xc0f2 },
	{ CCI_REG16(0x923e), 0x000c },
	{ CCI_REG16(0x9240), 0x6047 },
	{ CCI_REG16(0x9242), 0x0000 },
	{ CCI_REG16(0x9244), 0x0000 },
	{ CCI_REG16(0x9246), 0x0000 },
	{ CCI_REG16(0x9248), 0x0000 },
	{ CCI_REG16(0x924a), 0x0000 },
	{ CCI_REG16(0x924c), 0x0000 },
	{ CCI_REG16(0x924e), 0x0000 },
	{ CCI_REG16(0x9250), 0x30a1 },
	{ CCI_REG16(0x9252), 0x01cb },
	{ CCI_REG16(0x9254), 0x0000 },
	{ CCI_REG16(0x9256), 0x0026 },
	{ CCI_REG16(0xd900), 0x0001 },
	{ CCI_REG16(0xd902), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x6244), 0x0012 },
	{ CCI_REG16(0x6b5e), 0xff00 },
	{ CCI_REG16(0x6b60), 0x0fff },
	{ CCI_REG16(0x6b70), 0x8000 },
	{ CCI_REG16(0x6b72), 0x00aa },
	{ CCI_REG16(0x0a7a), 0x0060 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x0e38), 0x0400 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0a70), 0x0001 },
	{ CCI_REG16(0x0a72), 0x0100 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x6538), 0x0001 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0a7c), 0x0010 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x652a), 0x0001 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0a76), 0x0001 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x6500), 0x0001 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x0e00), 0x0101 },
	{ CCI_REG16(0x0e50), 0x0100 },
	{ CCI_REG16(0x0e52), 0x00ff },
	{ CCI_REG16(0x0e56), 0x0100 },
	{ CCI_REG16(0x0e5a), 0x001b },
	{ CCI_REG16(0x0e5c), 0x171b },
	{ CCI_REG16(0x0e5e), 0xf46e },
	{ CCI_REG16(0x0ec0), 0x0101 },
	{ CCI_REG16(0x0ee4), 0x0101 },
	{ CCI_REG16(0x0ee6), 0x0004 },
	{ CCI_REG16(0x11b0), 0x0815 },
	{ CCI_REG16(0x11c2), 0x0815 },
	{ CCI_REG16(0x133a), 0x0101 },
	{ CCI_REG16(0x1342), 0x01ea },
	{ CCI_REG16(0x1348), 0x041a },
	{ CCI_REG16(0x13b4), 0x003c },
	{ CCI_REG16(0x13c6), 0x0002 },
	{ CCI_REG16(0x1426), 0x0003 },
	{ CCI_REG16(0x142c), 0x000a },
	{ CCI_REG16(0x16c6), 0x0011 },
	{ CCI_REG16(0x16cc), 0x0032 },
	{ CCI_REG16(0x2782), 0x01e0 },
	{ CCI_REG16(0x2784), 0x01ea },
	{ CCI_REG16(0x2788), 0x03c0 },
	{ CCI_REG16(0x278a), 0x03b8 },
	{ CCI_REG16(0x27a0), 0x08c0 },
	{ CCI_REG16(0x27a2), 0x08c0 },
	{ CCI_REG16(0x27f4), 0x003c },
	{ CCI_REG16(0x27f6), 0x003c },
	{ CCI_REG16(0x2806), 0x0002 },
	{ CCI_REG16(0x2808), 0x0002 },
	{ CCI_REG16(0x2866), 0x0003 },
	{ CCI_REG16(0x2868), 0x0004 },
	{ CCI_REG16(0x286c), 0x001a },
	{ CCI_REG16(0x286e), 0x0016 },
	{ CCI_REG16(0x2872), 0x001d },
	{ CCI_REG16(0x2874), 0x0017 },
	{ CCI_REG16(0x2a52), 0x0260 },
	{ CCI_REG16(0x2a54), 0x0197 },
	{ CCI_REG16(0x2a58), 0x026b },
	{ CCI_REG16(0x2a5a), 0x01a2 },
	{ CCI_REG16(0x2a5e), 0x0276 },
	{ CCI_REG16(0x2a60), 0x01ad },
	{ CCI_REG16(0x2a64), 0x0281 },
	{ CCI_REG16(0x2a66), 0x01b8 },
	{ CCI_REG16(0x2a6a), 0x028c },
	{ CCI_REG16(0x2a6c), 0x01c3 },
	{ CCI_REG16(0x2a70), 0x0297 },
	{ CCI_REG16(0x2a72), 0x01ce },
	{ CCI_REG16(0x2a76), 0x02a2 },
	{ CCI_REG16(0x2a78), 0x01d9 },
	{ CCI_REG16(0x2a7c), 0x02ad },
	{ CCI_REG16(0x2a7e), 0x01e4 },
	{ CCI_REG16(0x2a82), 0x02b8 },
	{ CCI_REG16(0x2a84), 0x01ef },
	{ CCI_REG16(0x2a88), 0x02c3 },
	{ CCI_REG16(0x2a8a), 0x0297 },
	{ CCI_REG16(0x2a8e), 0x02ce },
	{ CCI_REG16(0x2a90), 0x02a2 },
	{ CCI_REG16(0x2b06), 0x0053 },
	{ CCI_REG16(0x2b08), 0x001e },
	{ CCI_REG16(0x2b0c), 0x009b },
	{ CCI_REG16(0x2b0e), 0x0047 },
	{ CCI_REG16(0x2b12), 0x009b },
	{ CCI_REG16(0x2b14), 0x004e },
	{ CCI_REG16(0x3bc2), 0x0100 },
	{ CCI_REG16(0x3bd4), 0x3005 },
	{ CCI_REG16(0x3bd6), 0x0505 },
	{ CCI_REG16(0x3bd8), 0x070c },
	{ CCI_REG16(0x3be0), 0x0701 },
	{ CCI_REG16(0x3bfa), 0x19ec },
	{ CCI_REG16(0x3d2c), 0x8007 },
	{ CCI_REG16(0x3d2e), 0x000c },
	{ CCI_REG16(0x3d34), 0x06c0 },
	{ CCI_REG16(0x3dc2), 0x06de },
	{ CCI_REG16(0x3dc4), 0x05a0 },
	{ CCI_REG16(0x3dc6), 0x076c },
	{ CCI_REG16(0x3dc8), 0x0064 },
	{ CCI_REG16(0x3dca), 0x076c },
	{ CCI_REG16(0x3dcc), 0x06e0 },
	{ CCI_REG16(0x3f6c), 0x0000 },
	{ CCI_REG16(0x3f92), 0x049e },
	{ CCI_REG16(0x3fa4), 0x0000 },
	{ CCI_REG16(0x3fdc), 0x0000 },
	{ CCI_REG16(0x5208), 0x0100 },
	{ CCI_REG16(0x520a), 0x0000 },
	{ CCI_REG16(0x5214), 0x0066 },
	{ CCI_REG16(0x521e), 0x0000 },
	{ CCI_REG16(0x5228), 0x0066 },
	{ CCI_REG16(0x5232), 0x0066 },
	{ CCI_REG16(0x523c), 0x0000 },
	{ CCI_REG16(0x5246), 0x0000 },
	{ CCI_REG16(0x5250), 0x0014 },
	{ CCI_REG16(0x525a), 0x0033 },
	{ CCI_REG16(0x5264), 0x0000 },
	{ CCI_REG16(0x526e), 0x0000 },
	{ CCI_REG16(0x5278), 0x0000 },
	{ CCI_REG16(0x5282), 0x0000 },
	{ CCI_REG16(0x528c), 0x001e },
	{ CCI_REG16(0x5296), 0x0033 },
	{ CCI_REG16(0x52ea), 0x0100 },
	{ CCI_REG16(0x52f6), 0x1000 },
	{ CCI_REG16(0x52f8), 0x1000 },
	{ CCI_REG16(0x52fa), 0x1000 },
	{ CCI_REG16(0x52fc), 0x1000 },
	{ CCI_REG16(0x52fe), 0x1000 },
	{ CCI_REG16(0x5300), 0x1000 },
	{ CCI_REG16(0x5302), 0x1000 },
	{ CCI_REG16(0x5304), 0x1000 },
	{ CCI_REG16(0x5306), 0x1000 },
	{ CCI_REG16(0x5308), 0x1000 },
	{ CCI_REG16(0x530a), 0x100c },
	{ CCI_REG16(0x530c), 0x1010 },
	{ CCI_REG16(0x530e), 0x1014 },
	{ CCI_REG16(0x5310), 0x101c },
	{ CCI_REG16(0x5312), 0x1028 },
	{ CCI_REG16(0x5394), 0x0003 },
	{ CCI_REG16(0x53b2), 0x0100 },
	{ CCI_REG16(0x53be), 0x0100 },
	{ CCI_REG16(0x5a40), 0x0100 },
	{ CCI_REG16(0x5a42), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0112), 0x0a0a },
	{ CCI_REG16(0x0116), 0x2b00 },
	{ CCI_REG16(0x0118), 0x0102 },
	{ CCI_REG16(0x021e), 0x0000 },
	{ CCI_REG16(0x0312), 0x0001 },
	{ CCI_REG16(0x0380), 0x0001 },
	{ CCI_REG16(0x0384), 0x0001 },
	{ CCI_REG16(0x0402), 0x1010 },
	{ CCI_REG16(0x0404), 0x1000 },
	{ CCI_REG16(0x080e), 0x0407 },
	{ CCI_REG16(0x0810), 0x0805 },
	{ CCI_REG16(0x0814), 0x1806 },
	{ CCI_REG16(0x0816), 0x0b00 },
	{ CCI_REG16(0x0b06), 0x0101 },
	{ CCI_REG16(0x0b84), 0x0201 },
	{ CCI_REG16(0xf45c), 0x00ff },
	{ CCI_REG16(0xf462), 0x0015 },
	{ CCI_REG16(0xf464), 0x0016 },
	{ CCI_REG16(0xf466), 0x0013 },
	{ CCI_REG16(0xf46c), 0x0010 },
	{ CCI_REG16(0xf48a), 0x0020 },
};

static const struct cci_reg_sequence s5k3j1_mode_3648x2736_regs[] = {
	{ CCI_REG16(0x6000), 0x0005 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x0d9c), 0x000a },
	{ CCI_REG16(0x0ee2), 0x0048 },
	{ CCI_REG16(0x1334), 0x0a01 },
	{ CCI_REG16(0x1336), 0x03f1 },
	{ CCI_REG16(0x3bc0), 0x0300 },
	{ CCI_REG16(0x3bde), 0x0d0f },
	{ CCI_REG16(0x3be2), 0x0102 },
	{ CCI_REG16(0x3be8), 0x0000 },
	{ CCI_REG16(0x3bea), 0x0880 },
	{ CCI_REG16(0x3bec), 0x4d04 },
	{ CCI_REG16(0x3bee), 0x0408 },
	{ CCI_REG16(0x3bfc), 0x02fd },
	{ CCI_REG16(0x3bfe), 0x22ef },
	{ CCI_REG16(0x3c00), 0x00a5 },
	{ CCI_REG16(0x3c04), 0x0637 },
	{ CCI_REG16(0x3d28), 0x48aa },
	{ CCI_REG16(0x3d2a), 0x0c4a },
	{ CCI_REG16(0x3d32), 0x0130 },
	{ CCI_REG16(0x3d36), 0x0101 },
	{ CCI_REG16(0x42e0), 0x0100 },
	{ CCI_REG16(0x4c84), 0x0000 },
	{ CCI_REG16(0x4c86), 0x0000 },
	{ CCI_REG16(0x4c88), 0x0000 },
	{ CCI_REG16(0x4c8a), 0x0000 },
	{ CCI_REG16(0x4c8c), 0x0000 },
	{ CCI_REG16(0x4c8e), 0x0000 },
	{ CCI_REG16(0x4c90), 0x0000 },
	{ CCI_REG16(0x4c92), 0x0000 },
	{ CCI_REG16(0x4c94), 0x0000 },
	{ CCI_REG16(0x4c96), 0x0000 },
	{ CCI_REG16(0x4c98), 0x0000 },
	{ CCI_REG16(0x4c9a), 0x0000 },
	{ CCI_REG16(0x4c9c), 0x0000 },
	{ CCI_REG16(0x4c9e), 0x0000 },
	{ CCI_REG16(0x4ca0), 0x0000 },
	{ CCI_REG16(0x4ca2), 0x0000 },
	{ CCI_REG16(0x4fc8), 0x0000 },
	{ CCI_REG16(0x4fca), 0x0000 },
	{ CCI_REG16(0x4fcc), 0x0000 },
	{ CCI_REG16(0x4fce), 0x0000 },
	{ CCI_REG16(0x4fd0), 0x0000 },
	{ CCI_REG16(0x4fd2), 0x0000 },
	{ CCI_REG16(0x4fd4), 0x0000 },
	{ CCI_REG16(0x4fd6), 0x0000 },
	{ CCI_REG16(0x4fd8), 0x0000 },
	{ CCI_REG16(0x4fda), 0x0000 },
	{ CCI_REG16(0x4fdc), 0x0000 },
	{ CCI_REG16(0x4fde), 0x0000 },
	{ CCI_REG16(0x4fe0), 0x0000 },
	{ CCI_REG16(0x4fe2), 0x0000 },
	{ CCI_REG16(0x4fe4), 0x0000 },
	{ CCI_REG16(0x4fe6), 0x0000 },
	{ CCI_REG16(0x9244), 0x0000 },
	{ CCI_REG16(0x9246), 0x0000 },
	{ CCI_REG16(0x9248), 0x0000 },
	{ CCI_REG16(0x924a), 0x0000 },
	{ CCI_REG16(0x924c), 0x0000 },
	{ CCI_REG16(0x924e), 0x0000 },
	{ CCI_REG16(0x9250), 0x30a1 },
	{ CCI_REG16(0x9252), 0x01cb },
	{ CCI_REG16(0x9254), 0x0000 },
	{ CCI_REG16(0x9256), 0x0026 },
	{ CCI_REG16(0xd900), 0x0001 },
	{ CCI_REG16(0xd902), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0114), 0x0301 },
	{ CCI_REG16(0x0136), 0x1333 },
	{ CCI_REG16(0x0300), 0x0005 },
	{ CCI_REG16(0x0302), 0x0001 },
	{ CCI_REG16(0x0304), 0x0003 },
	{ CCI_REG16(0x0306), 0x013b },
	{ CCI_REG16(0x030c), 0x0001 },
	{ CCI_REG16(0x030e), 0x0003 },
	{ CCI_REG16(0x0310), 0x011b },
	{ CCI_REG16(0x0340), 0x0b30 },
	{ CCI_REG16(0x0342), 0x24a8 },
	{ CCI_REG16(0x0344), 0x0148 },
	{ CCI_REG16(0x0346), 0x0000 },
	{ CCI_REG16(0x0348), 0x1dc7 },
	{ CCI_REG16(0x034a), 0x0aaf },
	{ CCI_REG16(0x034c), 0x0e40 },
	{ CCI_REG16(0x034e), 0x0ab0 },
	{ CCI_REG16(0x0350), 0x0000 },
	{ CCI_REG16(0x0352), 0x0000 },
	{ CCI_REG16(0x0382), 0x0001 },
	{ CCI_REG16(0x0386), 0x0001 },
	{ CCI_REG16(0x0812), 0x0b08 },
	{ CCI_REG16(0x0850), 0x0000 },
	{ CCI_REG16(0x0900), 0x0011 },
	{ CCI_REG16(0x0b02), 0x0103 },
	{ CCI_REG16(0x0b04), 0x0001 },
	{ CCI_REG16(0x0b80), 0x0100 },
	{ CCI_REG16(0x0b88), 0x0000 },
	{ CCI_REG16(0x0b8a), 0x0000 },
	{ CCI_REG16(0x0b8c), 0x0000 },
	{ CCI_REG16(0x0b8e), 0x0000 },
	{ CCI_REG16(0x6000), 0x0085 },
	{ CCI_REG16(0x6214), 0x7970 },
};

static const struct cci_reg_sequence s5k3j1_mode_3648x2052_regs[] = {
	{ CCI_REG16(0x6000), 0x0005 },
	{ CCI_REG16(0xfcfc), 0x2000 },
	{ CCI_REG16(0x0d9c), 0x000a },
	{ CCI_REG16(0x0ee2), 0x0048 },
	{ CCI_REG16(0x1334), 0x0a01 },
	{ CCI_REG16(0x1336), 0x03f1 },
	{ CCI_REG16(0x3bc0), 0x0300 },
	{ CCI_REG16(0x3bde), 0x0d0f },
	{ CCI_REG16(0x3be2), 0x0102 },
	{ CCI_REG16(0x3be8), 0x0000 },
	{ CCI_REG16(0x3bea), 0x0880 },
	{ CCI_REG16(0x3bec), 0x4d04 },
	{ CCI_REG16(0x3bee), 0x0408 },
	{ CCI_REG16(0x3bfc), 0x02fd },
	{ CCI_REG16(0x3bfe), 0x22ef },
	{ CCI_REG16(0x3c00), 0x00a5 },
	{ CCI_REG16(0x3c04), 0x0637 },
	{ CCI_REG16(0x3d28), 0x48aa },
	{ CCI_REG16(0x3d2a), 0x0c4a },
	{ CCI_REG16(0x3d32), 0x0130 },
	{ CCI_REG16(0x3d36), 0x0101 },
	{ CCI_REG16(0x42e0), 0x0100 },
	{ CCI_REG16(0x4c84), 0x0000 },
	{ CCI_REG16(0x4c86), 0x0000 },
	{ CCI_REG16(0x4c88), 0x0000 },
	{ CCI_REG16(0x4c8a), 0x0000 },
	{ CCI_REG16(0x4c8c), 0x0000 },
	{ CCI_REG16(0x4c8e), 0x0000 },
	{ CCI_REG16(0x4c90), 0x0000 },
	{ CCI_REG16(0x4c92), 0x0000 },
	{ CCI_REG16(0x4c94), 0x0000 },
	{ CCI_REG16(0x4c96), 0x0000 },
	{ CCI_REG16(0x4c98), 0x0000 },
	{ CCI_REG16(0x4c9a), 0x0000 },
	{ CCI_REG16(0x4c9c), 0x0000 },
	{ CCI_REG16(0x4c9e), 0x0000 },
	{ CCI_REG16(0x4ca0), 0x0000 },
	{ CCI_REG16(0x4ca2), 0x0000 },
	{ CCI_REG16(0x4fc8), 0x0000 },
	{ CCI_REG16(0x4fca), 0x0000 },
	{ CCI_REG16(0x4fcc), 0x0000 },
	{ CCI_REG16(0x4fce), 0x0000 },
	{ CCI_REG16(0x4fd0), 0x0000 },
	{ CCI_REG16(0x4fd2), 0x0000 },
	{ CCI_REG16(0x4fd4), 0x0000 },
	{ CCI_REG16(0x4fd6), 0x0000 },
	{ CCI_REG16(0x4fd8), 0x0000 },
	{ CCI_REG16(0x4fda), 0x0000 },
	{ CCI_REG16(0x4fdc), 0x0000 },
	{ CCI_REG16(0x4fde), 0x0000 },
	{ CCI_REG16(0x4fe0), 0x0000 },
	{ CCI_REG16(0x4fe2), 0x0000 },
	{ CCI_REG16(0x4fe4), 0x0000 },
	{ CCI_REG16(0x4fe6), 0x0000 },
	{ CCI_REG16(0x9244), 0x0000 },
	{ CCI_REG16(0x9246), 0x0000 },
	{ CCI_REG16(0x9248), 0x0000 },
	{ CCI_REG16(0x924a), 0x0000 },
	{ CCI_REG16(0x924c), 0x0000 },
	{ CCI_REG16(0x924e), 0x0000 },
	{ CCI_REG16(0x9250), 0x30a1 },
	{ CCI_REG16(0x9252), 0x01cb },
	{ CCI_REG16(0x9254), 0x0000 },
	{ CCI_REG16(0x9256), 0x0026 },
	{ CCI_REG16(0xd900), 0x0001 },
	{ CCI_REG16(0xd902), 0x0000 },
	{ CCI_REG16(0xfcfc), 0x4000 },
	{ CCI_REG16(0x0114), 0x0301 },
	{ CCI_REG16(0x0136), 0x1333 },
	{ CCI_REG16(0x0300), 0x0005 },
	{ CCI_REG16(0x0302), 0x0001 },
	{ CCI_REG16(0x0304), 0x0003 },
	{ CCI_REG16(0x0306), 0x013b },
	{ CCI_REG16(0x030c), 0x0001 },
	{ CCI_REG16(0x030e), 0x0003 },
	{ CCI_REG16(0x0310), 0x011b },
	{ CCI_REG16(0x0340), 0x0b30 },
	{ CCI_REG16(0x0342), 0x24a8 },
	{ CCI_REG16(0x0344), 0x0148 },
	{ CCI_REG16(0x0346), 0x0000 },
	{ CCI_REG16(0x0348), 0x1dc7 },
	{ CCI_REG16(0x034a), 0x0aaf },
	{ CCI_REG16(0x034c), 0x0e40 },
	{ CCI_REG16(0x034e), 0x0804 },
	{ CCI_REG16(0x0350), 0x0000 },
	{ CCI_REG16(0x0352), 0x0156 },
	{ CCI_REG16(0x0382), 0x0001 },
	{ CCI_REG16(0x0386), 0x0001 },
	{ CCI_REG16(0x0812), 0x0b08 },
	{ CCI_REG16(0x0850), 0x0000 },
	{ CCI_REG16(0x0900), 0x0011 },
	{ CCI_REG16(0x0b02), 0x0103 },
	{ CCI_REG16(0x0b04), 0x0001 },
	{ CCI_REG16(0x0b80), 0x0100 },
	{ CCI_REG16(0x0b88), 0x0000 },
	{ CCI_REG16(0x0b8a), 0x0000 },
	{ CCI_REG16(0x0b8c), 0x0156 },
	{ CCI_REG16(0x0b8e), 0x0804 },
	{ CCI_REG16(0x6000), 0x0085 },
	{ CCI_REG16(0x6214), 0x7970 },
};

static const struct s5k3j1_mode s5k3j1_supported_modes[] = {
	{
		.width = 3648,
		.height = 2736,
		.hts = 9384,
		.vts = 2864,
		.exposure = 1400,
		.crop = {
			.left = 0,
			.top = 0,
			.width = 3648,
			.height = 2736,
		},
		.reg_list = {
			.regs = s5k3j1_mode_3648x2736_regs,
			.num_regs = ARRAY_SIZE(s5k3j1_mode_3648x2736_regs),
		},
	},
	{
		.width = 3648,
		.height = 2052,
		.hts = 9384,
		.vts = 2864,
		.exposure = 1800,
		.crop = {
			.left = 0,
			.top = 342,
			.width = 3648,
			.height = 2052,
		},
		.reg_list = {
			.regs = s5k3j1_mode_3648x2052_regs,
			.num_regs = ARRAY_SIZE(s5k3j1_mode_3648x2052_regs),
		},
	},
};

static int s5k3j1_set_ctrl(struct v4l2_ctrl *ctrl)
{
	struct s5k3j1 *sensor = container_of(ctrl->handler, struct s5k3j1, ctrl_handler);
	const struct s5k3j1_mode *mode = sensor->mode;
	s64 exposure_max;
	int ret;

	switch (ctrl->id) {
	case V4L2_CID_HFLIP:
	case V4L2_CID_VFLIP:
		return 0;
	case V4L2_CID_VBLANK:
		exposure_max = mode->height + ctrl->val - S5K3J1_EXPOSURE_MARGIN;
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
		ret = cci_write(sensor->regmap, S5K3J1_REG_AGAIN,
				ctrl->val << S5K3J1_AGAIN_SHIFT, NULL);
		break;
	case V4L2_CID_EXPOSURE:
		ret = cci_write(sensor->regmap, S5K3J1_REG_EXPOSURE, ctrl->val, NULL);
		break;
	case V4L2_CID_VBLANK:
		ret = cci_write(sensor->regmap, S5K3J1_REG_VTS,
				ctrl->val + mode->height, NULL);
		break;
	case V4L2_CID_TEST_PATTERN:
		ret = cci_write(sensor->regmap, S5K3J1_REG_TEST_PATTERN, ctrl->val, NULL);
		break;
	default:
		ret = -EINVAL;
		break;
	}

	pm_runtime_put(sensor->dev);

	return ret;
}

static const struct v4l2_ctrl_ops s5k3j1_ctrl_ops = {
	.s_ctrl = s5k3j1_set_ctrl,
};

static int s5k3j1_init_controls(struct s5k3j1 *sensor)
{
	struct v4l2_ctrl_handler *ctrl_hdlr = &sensor->ctrl_handler;
	const struct s5k3j1_mode *mode = sensor->mode;
	s64 hblank, vblank, exposure_max;
	struct v4l2_fwnode_device_properties props;
	int ret;

	v4l2_ctrl_handler_init(ctrl_hdlr, 10);

	sensor->link_freq = v4l2_ctrl_new_int_menu(ctrl_hdlr, &s5k3j1_ctrl_ops,
					V4L2_CID_LINK_FREQ,
					ARRAY_SIZE(s5k3j1_link_freq_menu) - 1,
					0, s5k3j1_link_freq_menu);
	if (sensor->link_freq)
		sensor->link_freq->flags |= V4L2_CTRL_FLAG_READ_ONLY;

	sensor->pixel_rate = v4l2_ctrl_new_std(ctrl_hdlr, &s5k3j1_ctrl_ops,
					       V4L2_CID_PIXEL_RATE,
					       0, S5K3J1_PIXEL_RATE, 1,
					       S5K3J1_PIXEL_RATE);

	hblank = mode->hts - mode->width;
	sensor->hblank = v4l2_ctrl_new_std(ctrl_hdlr, &s5k3j1_ctrl_ops,
					   V4L2_CID_HBLANK, hblank,
					   hblank, 1, hblank);
	if (sensor->hblank)
		sensor->hblank->flags |= V4L2_CTRL_FLAG_READ_ONLY;

	vblank = mode->vts - mode->height;
	sensor->vblank = v4l2_ctrl_new_std(ctrl_hdlr, &s5k3j1_ctrl_ops,
					   V4L2_CID_VBLANK, vblank,
					   S5K3J1_VTS_MAX - mode->height, 1,
					   vblank);

	v4l2_ctrl_new_std(ctrl_hdlr, &s5k3j1_ctrl_ops, V4L2_CID_ANALOGUE_GAIN,
			  S5K3J1_AGAIN_MIN, S5K3J1_AGAIN_MAX,
			  S5K3J1_AGAIN_STEP, S5K3J1_AGAIN_DEFAULT);

	exposure_max = mode->vts - S5K3J1_EXPOSURE_MARGIN;
	sensor->exposure = v4l2_ctrl_new_std(ctrl_hdlr, &s5k3j1_ctrl_ops,
					     V4L2_CID_EXPOSURE,
					     S5K3J1_EXPOSURE_MIN,
					     exposure_max,
					     S5K3J1_EXPOSURE_STEP,
					     mode->exposure);

	v4l2_ctrl_new_std_menu_items(ctrl_hdlr, &s5k3j1_ctrl_ops,
				     V4L2_CID_TEST_PATTERN,
				     ARRAY_SIZE(s5k3j1_test_pattern_menu) - 1,
				     0, 0, s5k3j1_test_pattern_menu);

	sensor->hflip = v4l2_ctrl_new_std(ctrl_hdlr, &s5k3j1_ctrl_ops,
					  V4L2_CID_HFLIP, 0, 1, 1, 0);
	if (sensor->hflip)
		sensor->hflip->flags |= V4L2_CTRL_FLAG_MODIFY_LAYOUT;

	sensor->vflip = v4l2_ctrl_new_std(ctrl_hdlr, &s5k3j1_ctrl_ops,
					  V4L2_CID_VFLIP, 0, 1, 1, 0);
	if (sensor->vflip)
		sensor->vflip->flags |= V4L2_CTRL_FLAG_MODIFY_LAYOUT;

	ret = v4l2_fwnode_device_parse(sensor->dev, &props);
	if (ret)
		goto error_free_hdlr;

	ret = v4l2_ctrl_new_fwnode_properties(ctrl_hdlr, &s5k3j1_ctrl_ops, &props);
	if (ret)
		goto error_free_hdlr;

	sensor->sd.ctrl_handler = ctrl_hdlr;

	return 0;

error_free_hdlr:
	v4l2_ctrl_handler_free(ctrl_hdlr);

	return ret;
}

static int s5k3j1_enable_streams(struct v4l2_subdev *sd,
				 struct v4l2_subdev_state *state, u32 pad,
				 u64 streams_mask)
{
	struct s5k3j1 *sensor = to_s5k3j1(sd);
	const struct s5k3j1_reg_list *reg_list = &sensor->mode->reg_list;
	int ret;

	ret = pm_runtime_resume_and_get(sensor->dev);
	if (ret)
		return ret;

	ret = cci_multi_reg_write(sensor->regmap, s5k3j1_init_pre_regs,
				  ARRAY_SIZE(s5k3j1_init_pre_regs), NULL);
	if (ret)
		goto error;

	usleep_range(5 * USEC_PER_MSEC, 6 * USEC_PER_MSEC);

	cci_multi_reg_write(sensor->regmap, s5k3j1_init_post_regs,
			    ARRAY_SIZE(s5k3j1_init_post_regs), &ret);
	cci_multi_reg_write(sensor->regmap, reg_list->regs,
			    reg_list->num_regs, &ret);
	cci_write(sensor->regmap, S5K3J1_REG_PAGE_SEL, S5K3J1_PAGE_MAIN, &ret);
	if (ret)
		goto error;

	ret = __v4l2_ctrl_handler_setup(sensor->sd.ctrl_handler);

	cci_write(sensor->regmap, S5K3J1_REG_CTRL_MODE,
		  S5K3J1_MODE_STREAMING |
		  (sensor->vflip->val ? S5K3J1_VFLIP : 0) |
		  (sensor->hflip->val ? S5K3J1_HFLIP : 0), &ret);
	if (ret)
		goto error;

	return 0;

error:
	dev_err(sensor->dev, "failed to start streaming: %d\n", ret);
	pm_runtime_put_autosuspend(sensor->dev);

	return ret;
}

static int s5k3j1_disable_streams(struct v4l2_subdev *sd,
				  struct v4l2_subdev_state *state, u32 pad,
				  u64 streams_mask)
{
	struct s5k3j1 *sensor = to_s5k3j1(sd);
	int ret = 0;

	cci_write(sensor->regmap, S5K3J1_REG_PAGE_SEL, S5K3J1_PAGE_MAIN, &ret);
	cci_write(sensor->regmap, S5K3J1_REG_CTRL_MODE, 0, &ret);
	if (ret)
		dev_err(sensor->dev, "failed to stop streaming: %d\n", ret);

	pm_runtime_put_autosuspend(sensor->dev);

	return ret;
}

static u32 s5k3j1_get_format_code(struct s5k3j1 *sensor)
{
	unsigned int i;

	i = (sensor->vflip->val ? 2 : 0) | (sensor->hflip->val ? 1 : 0);

	return s5k3j1_mbus_formats[i];
}

static void s5k3j1_update_pad_format(struct s5k3j1 *sensor,
				     const struct s5k3j1_mode *mode,
				     struct v4l2_mbus_framefmt *fmt)
{
	fmt->code = s5k3j1_get_format_code(sensor);
	fmt->width = mode->width;
	fmt->height = mode->height;
	fmt->field = V4L2_FIELD_NONE;
	fmt->colorspace = V4L2_COLORSPACE_SRGB;
	fmt->ycbcr_enc = V4L2_YCBCR_ENC_DEFAULT;
	fmt->quantization = V4L2_QUANTIZATION_FULL_RANGE;
	fmt->xfer_func = V4L2_XFER_FUNC_NONE;
}

static int s5k3j1_set_pad_format(struct v4l2_subdev *sd,
				 struct v4l2_subdev_state *state,
				 struct v4l2_subdev_format *fmt)
{
	struct s5k3j1 *sensor = to_s5k3j1(sd);
	s64 hblank, vblank, exposure_max;
	const struct s5k3j1_mode *mode;

	mode = v4l2_find_nearest_size(s5k3j1_supported_modes,
				      ARRAY_SIZE(s5k3j1_supported_modes),
				      width, height,
				      fmt->format.width, fmt->format.height);

	s5k3j1_update_pad_format(sensor, mode, &fmt->format);

	if (fmt->which == V4L2_SUBDEV_FORMAT_TRY || sensor->mode == mode)
		goto set_format;

	hblank = mode->hts - mode->width;
	__v4l2_ctrl_modify_range(sensor->hblank, hblank, hblank, 1, hblank);

	vblank = mode->vts - mode->height;
	__v4l2_ctrl_modify_range(sensor->vblank, vblank,
				 S5K3J1_VTS_MAX - mode->height, 1, vblank);
	__v4l2_ctrl_s_ctrl(sensor->vblank, vblank);

	exposure_max = mode->vts - S5K3J1_EXPOSURE_MARGIN;
	__v4l2_ctrl_modify_range(sensor->exposure, S5K3J1_EXPOSURE_MIN,
				 exposure_max, S5K3J1_EXPOSURE_STEP,
				 mode->exposure);
	__v4l2_ctrl_s_ctrl(sensor->exposure, mode->exposure);

	if (sensor->sd.ctrl_handler->error) {
		int err = sensor->sd.ctrl_handler->error;

		sensor->sd.ctrl_handler->error = 0;
		return err;
	}

	sensor->mode = mode;

set_format:
	*v4l2_subdev_state_get_format(state, 0) = fmt->format;

	return 0;
}

static int s5k3j1_enum_mbus_code(struct v4l2_subdev *sd,
				 struct v4l2_subdev_state *sd_state,
				 struct v4l2_subdev_mbus_code_enum *code)
{
	struct s5k3j1 *sensor = to_s5k3j1(sd);

	if (code->index > 0)
		return -EINVAL;

	code->code = s5k3j1_get_format_code(sensor);

	return 0;
}

static int s5k3j1_enum_frame_size(struct v4l2_subdev *sd,
				  struct v4l2_subdev_state *sd_state,
				  struct v4l2_subdev_frame_size_enum *fse)
{
	struct s5k3j1 *sensor = to_s5k3j1(sd);

	if (fse->index >= ARRAY_SIZE(s5k3j1_supported_modes))
		return -EINVAL;

	if (fse->code != s5k3j1_get_format_code(sensor))
		return -EINVAL;

	fse->min_width = s5k3j1_supported_modes[fse->index].width;
	fse->max_width = fse->min_width;
	fse->min_height = s5k3j1_supported_modes[fse->index].height;
	fse->max_height = fse->min_height;

	return 0;
}

static int s5k3j1_get_selection(struct v4l2_subdev *sd,
				struct v4l2_subdev_state *sd_state,
				struct v4l2_subdev_selection *sel)
{
	struct s5k3j1 *sensor = to_s5k3j1(sd);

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
		sel->r.width = S5K3J1_NATIVE_WIDTH;
		sel->r.height = S5K3J1_NATIVE_HEIGHT;
		return 0;
	default:
		return -EINVAL;
	}
}

static int s5k3j1_init_state(struct v4l2_subdev *sd,
			     struct v4l2_subdev_state *state)
{
	struct s5k3j1 *sensor = to_s5k3j1(sd);
	struct v4l2_subdev_format fmt = {
		.which = V4L2_SUBDEV_FORMAT_TRY,
		.pad = 0,
		.format = {
			.width = sensor->mode->width,
			.height = sensor->mode->height,
		},
	};

	s5k3j1_set_pad_format(sd, state, &fmt);

	return 0;
}

static const struct v4l2_subdev_video_ops s5k3j1_video_ops = {
	.s_stream = v4l2_subdev_s_stream_helper,
};

static const struct v4l2_subdev_pad_ops s5k3j1_pad_ops = {
	.set_fmt = s5k3j1_set_pad_format,
	.get_fmt = v4l2_subdev_get_fmt,
	.get_selection = s5k3j1_get_selection,
	.enum_mbus_code = s5k3j1_enum_mbus_code,
	.enum_frame_size = s5k3j1_enum_frame_size,
	.enable_streams = s5k3j1_enable_streams,
	.disable_streams = s5k3j1_disable_streams,
};

static const struct v4l2_subdev_ops s5k3j1_subdev_ops = {
	.video = &s5k3j1_video_ops,
	.pad = &s5k3j1_pad_ops,
};

static const struct v4l2_subdev_internal_ops s5k3j1_internal_ops = {
	.init_state = s5k3j1_init_state,
};

static const struct media_entity_operations s5k3j1_subdev_entity_ops = {
	.link_validate = v4l2_subdev_link_validate,
};

static int s5k3j1_identify_sensor(struct s5k3j1 *sensor)
{
	u64 val;
	int ret;

	ret = cci_read(sensor->regmap, S5K3J1_REG_CHIP_ID, &val, NULL);
	if (ret) {
		dev_err(sensor->dev, "failed to read chip id: %d\n", ret);
		return ret;
	}

	if (val != S5K3J1_CHIP_ID) {
		dev_err(sensor->dev, "chip id mismatch: 0x%x != 0x%llx\n",
			S5K3J1_CHIP_ID, val);
		return -ENODEV;
	}

	return 0;
}

static int s5k3j1_check_hwcfg(struct s5k3j1 *sensor)
{
	struct fwnode_handle *fwnode = dev_fwnode(sensor->dev), *ep;
	struct v4l2_fwnode_endpoint bus_cfg = {
		.bus_type = V4L2_MBUS_CSI2_DPHY,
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

	if (bus_cfg.bus.mipi_csi2.num_data_lanes != S5K3J1_DATA_LANES) {
		dev_err(sensor->dev, "Invalid number of data lanes: %u\n",
			bus_cfg.bus.mipi_csi2.num_data_lanes);
		ret = -EINVAL;
		goto endpoint_free;
	}

	ret = v4l2_link_freq_to_bitmap(sensor->dev, bus_cfg.link_frequencies,
				       bus_cfg.nr_of_link_frequencies,
				       s5k3j1_link_freq_menu,
				       ARRAY_SIZE(s5k3j1_link_freq_menu),
				       &freq_bitmap);

endpoint_free:
	v4l2_fwnode_endpoint_free(&bus_cfg);

	return ret;
}

static int s5k3j1_power_on(struct device *dev)
{
	struct v4l2_subdev *sd = dev_get_drvdata(dev);
	struct s5k3j1 *sensor = to_s5k3j1(sd);
	int ret;

	ret = regulator_bulk_enable(S5K3J1_NUM_SUPPLIES, sensor->supplies);
	if (ret)
		return ret;

	if (sensor->vddd) {
		ret = regulator_enable(sensor->vddd);
		if (ret)
			goto disable_supplies;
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
	if (sensor->vddd)
		regulator_disable(sensor->vddd);
disable_supplies:
	regulator_bulk_disable(S5K3J1_NUM_SUPPLIES, sensor->supplies);

	return ret;
}

static int s5k3j1_power_off(struct device *dev)
{
	struct v4l2_subdev *sd = dev_get_drvdata(dev);
	struct s5k3j1 *sensor = to_s5k3j1(sd);

	gpiod_set_value_cansleep(sensor->reset_gpio, 1);
	clk_disable_unprepare(sensor->mclk);
	if (sensor->vddd)
		regulator_disable(sensor->vddd);
	regulator_bulk_disable(S5K3J1_NUM_SUPPLIES, sensor->supplies);

	return 0;
}

static int s5k3j1_probe(struct i2c_client *client)
{
	struct s5k3j1 *sensor;
	unsigned long freq;
	unsigned int i;
	int ret;

	sensor = devm_kzalloc(&client->dev, sizeof(*sensor), GFP_KERNEL);
	if (!sensor)
		return -ENOMEM;

	sensor->dev = &client->dev;
	v4l2_i2c_subdev_init(&sensor->sd, client, &s5k3j1_subdev_ops);

	sensor->regmap = devm_cci_regmap_init_i2c(client, 16);
	if (IS_ERR(sensor->regmap))
		return dev_err_probe(sensor->dev, PTR_ERR(sensor->regmap),
				     "failed to init CCI\n");

	sensor->mclk = devm_v4l2_sensor_clk_get(sensor->dev, NULL);
	if (IS_ERR(sensor->mclk))
		return dev_err_probe(sensor->dev, PTR_ERR(sensor->mclk),
				     "failed to get MCLK clock\n");

	freq = clk_get_rate(sensor->mclk);
	if (freq != S5K3J1_MCLK_FREQ)
		return dev_err_probe(sensor->dev, -EINVAL,
				     "MCLK clock frequency %lu is not supported\n",
				     freq);

	ret = s5k3j1_check_hwcfg(sensor);
	if (ret)
		return dev_err_probe(sensor->dev, ret,
				     "failed to check HW configuration\n");

	sensor->reset_gpio = devm_gpiod_get_optional(sensor->dev, "reset",
						     GPIOD_OUT_HIGH);
	if (IS_ERR(sensor->reset_gpio))
		return dev_err_probe(sensor->dev, PTR_ERR(sensor->reset_gpio),
				     "cannot get reset GPIO\n");

	for (i = 0; i < S5K3J1_NUM_SUPPLIES; i++)
		sensor->supplies[i].supply = s5k3j1_supply_names[i];

	ret = devm_regulator_bulk_get(sensor->dev, S5K3J1_NUM_SUPPLIES,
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

	ret = s5k3j1_power_on(sensor->dev);
	if (ret)
		return ret;

	ret = s5k3j1_identify_sensor(sensor);
	if (ret) {
		dev_err_probe(sensor->dev, ret, "failed to find sensor\n");
		goto power_off;
	}

	sensor->mode = &s5k3j1_supported_modes[0];
	ret = s5k3j1_init_controls(sensor);
	if (ret) {
		dev_err_probe(sensor->dev, ret, "failed to init controls\n");
		goto power_off;
	}

	sensor->sd.state_lock = sensor->ctrl_handler.lock;
	sensor->sd.internal_ops = &s5k3j1_internal_ops;
	sensor->sd.flags |= V4L2_SUBDEV_FL_HAS_DEVNODE;
	sensor->sd.entity.ops = &s5k3j1_subdev_entity_ops;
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
	pm_runtime_mark_last_busy(sensor->dev);
	pm_runtime_use_autosuspend(sensor->dev);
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
	s5k3j1_power_off(sensor->dev);

	return ret;
}

static void s5k3j1_remove(struct i2c_client *client)
{
	struct v4l2_subdev *sd = i2c_get_clientdata(client);
	struct s5k3j1 *sensor = to_s5k3j1(sd);

	v4l2_async_unregister_subdev(sd);
	v4l2_subdev_cleanup(sd);
	media_entity_cleanup(&sd->entity);
	v4l2_ctrl_handler_free(sd->ctrl_handler);
	pm_runtime_disable(sensor->dev);

	if (!pm_runtime_status_suspended(sensor->dev)) {
		s5k3j1_power_off(sensor->dev);
		pm_runtime_set_suspended(sensor->dev);
	}
}

static const struct dev_pm_ops s5k3j1_pm_ops = {
	SET_SYSTEM_SLEEP_PM_OPS(pm_runtime_force_suspend,
				pm_runtime_force_resume)
	SET_RUNTIME_PM_OPS(s5k3j1_power_off, s5k3j1_power_on, NULL)
};

static const struct of_device_id s5k3j1_of_match[] = {
	{ .compatible = "samsung,s5k3j1" },
	{ /* sentinel */ }
};
MODULE_DEVICE_TABLE(of, s5k3j1_of_match);

static struct i2c_driver s5k3j1_i2c_driver = {
	.driver = {
		.name = "s5k3j1",
		.pm = &s5k3j1_pm_ops,
		.of_match_table = s5k3j1_of_match,
	},
	.probe = s5k3j1_probe,
	.remove = s5k3j1_remove,
};

module_i2c_driver(s5k3j1_i2c_driver);

MODULE_DESCRIPTION("Samsung S5K3J1 image sensor driver");
MODULE_LICENSE("GPL");
