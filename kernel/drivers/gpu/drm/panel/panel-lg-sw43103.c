// SPDX-License-Identifier: GPL-2.0+
/*
 * Copyright (C) 2026 LG V60 ThinQ (timelm) Mainline Port
 * Based on drivers/gpu/drm/panel/panel-lg-sw43408.c
 */

#include <linux/backlight.h>
#include <linux/delay.h>
#include <linux/gpio/consumer.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/regulator/consumer.h>

#include <video/mipi_display.h>

#include <drm/drm_mipi_dsi.h>
#include <drm/drm_panel.h>
#include <drm/drm_probe_helper.h>
#include <drm/display/drm_dsc.h>
#include <drm/display/drm_dsc_helper.h>

static const struct regulator_bulk_data sw43103_supplies[] = {
	{ .supply = "vddi", /* 1.8 V */
	  .init_load_uA = 62000 },
	{ .supply = "vpnl", /* 3.0 V */
	  .init_load_uA = 857000 },
};

struct sw43103_panel {
	struct drm_panel base;
	struct mipi_dsi_device *link;

	struct regulator_bulk_data *supplies;

	struct gpio_desc *reset_gpio;
	struct gpio_desc *enable_gpio;

	struct drm_dsc_config dsc;
};

static inline struct sw43103_panel *to_panel_info(struct drm_panel *panel)
{
	return container_of(panel, struct sw43103_panel, base);
}

static int sw43103_disable(struct drm_panel *panel)
{
	struct sw43103_panel *sw43103 = to_panel_info(panel);
	struct mipi_dsi_multi_context ctx = { .dsi = sw43103->link };

	mipi_dsi_dcs_write_seq_multi(&ctx, MIPI_DCS_EXIT_IDLE_MODE);
	mipi_dsi_dcs_write_seq_multi(&ctx, MIPI_DCS_EXIT_INVERT_MODE);
	mipi_dsi_msleep(&ctx, 70);
	mipi_dsi_dcs_set_display_off_multi(&ctx);

	return ctx.accum_err;
}

static int sw43103_unprepare(struct drm_panel *panel)
{
	struct sw43103_panel *sw43103 = to_panel_info(panel);
	struct mipi_dsi_multi_context ctx = { .dsi = sw43103->link };
	int ret;

	mipi_dsi_dcs_enter_sleep_mode_multi(&ctx);
	mipi_dsi_msleep(&ctx, 70);

	gpiod_set_value_cansleep(sw43103->reset_gpio, 1);
	if (sw43103->enable_gpio)
		gpiod_set_value_cansleep(sw43103->enable_gpio, 0);

	ret = regulator_bulk_disable(ARRAY_SIZE(sw43103_supplies), sw43103->supplies);

	return ret ? : ctx.accum_err;
}

static int sw43103_program(struct drm_panel *panel)
{
	struct sw43103_panel *sw43103 = to_panel_info(panel);
	struct mipi_dsi_multi_context ctx = { .dsi = sw43103->link };
	struct drm_dsc_picture_parameter_set pps;

	mipi_dsi_dcs_write_seq_multi(&ctx, 0xb0, 0xa1);
	mipi_dsi_dcs_write_seq_multi(&ctx, MIPI_DCS_SET_COLUMN_ADDRESS,
				     0x00, 0x00, 0x04, 0x37);
	mipi_dsi_dcs_write_seq_multi(&ctx, MIPI_DCS_SET_PAGE_ADDRESS,
				     0x00, 0x00, 0x09, 0x9b);
	mipi_dsi_dcs_write_seq_multi(&ctx, MIPI_DCS_WRITE_CONTROL_DISPLAY, 0x00);
	mipi_dsi_dcs_write_seq_multi(&ctx, MIPI_DCS_SET_PARTIAL_ROWS,
				     0x00, 0x00, 0x09, 0x9b);
	mipi_dsi_dcs_write_seq_multi(&ctx, MIPI_DCS_SET_PARTIAL_COLUMNS,
				     0x00, 0x00, 0x04, 0x37);
	mipi_dsi_dcs_set_tear_on_multi(&ctx, MIPI_DSI_DCS_TEAR_MODE_VBLANK);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xb0, 0xca);

	mipi_dsi_dcs_exit_sleep_mode_multi(&ctx);
	mipi_dsi_msleep(&ctx, 100);

	mipi_dsi_dcs_write_seq_multi(&ctx, 0xb0, 0xa5);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xcd,
				     0x10, 0x12, 0x01, 0x5a, 0x90, 0x00, 0x00,
				     0x00, 0x00, 0x00, 0x5d, 0x00, 0x01, 0x01,
				     0x00, 0x01, 0x11, 0x40, 0x00, 0x00, 0x00,
				     0x00, 0x3f, 0xff, 0xff, 0xff, 0x70, 0xff,
				     0x00);

	mipi_dsi_dcs_write_seq_multi(&ctx, 0xb0, 0xa1);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x55,
				     0x08, 0x00, 0x82, 0xa8, 0x1c, 0x61, 0x0a,
				     0x90, 0x04, 0x00);

	mipi_dsi_dcs_write_seq_multi(&ctx, 0xb0, 0xa3);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xb3, 0x1f, 0x63, 0x00, 0x00, 0x06);

	mipi_dsi_dcs_write_seq_multi(&ctx, 0xb0, 0xa1);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xbc, 0x20, 0x05, 0x0a, 0x00);

	mipi_dsi_dcs_write_seq_multi(&ctx, 0xb0, 0xa2);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xb7, 0x30, 0x0f, 0x0f, 0x00, 0x10);

	sw43103->link->mode_flags &= ~MIPI_DSI_MODE_LPM;

	drm_dsc_pps_payload_pack(&pps, sw43103->link->dsc);
	mipi_dsi_picture_parameter_set_multi(&ctx, &pps);

	sw43103->link->mode_flags |= MIPI_DSI_MODE_LPM;

	return ctx.accum_err;
}

static int sw43103_enable(struct drm_panel *panel)
{
	struct sw43103_panel *sw43103 = to_panel_info(panel);
	struct mipi_dsi_multi_context ctx = { .dsi = sw43103->link };
	u16 br = sw43103->base.backlight ?
		 sw43103->base.backlight->props.brightness : 1200;
	u8 br_cmd[3] = { MIPI_DCS_SET_DISPLAY_BRIGHTNESS, br >> 8, br & 0xff };

	mipi_dsi_dcs_set_display_on_multi(&ctx);
	mipi_dsi_msleep(&ctx, 20);
	mipi_dsi_dcs_write_buffer_multi(&ctx, br_cmd, sizeof(br_cmd));

	return ctx.accum_err;
}

static void sw43103_reset(struct sw43103_panel *ctx)
{
	gpiod_set_value_cansleep(ctx->reset_gpio, 0);
	usleep_range(10000, 11000);
	gpiod_set_value_cansleep(ctx->reset_gpio, 1);
	usleep_range(2000, 3000);
	gpiod_set_value_cansleep(ctx->reset_gpio, 0);
	usleep_range(10000, 11000);
}

static int sw43103_prepare(struct drm_panel *panel)
{
	struct sw43103_panel *ctx = to_panel_info(panel);
	int ret;

	ret = regulator_bulk_enable(ARRAY_SIZE(sw43103_supplies), ctx->supplies);
	if (ret < 0)
		return ret;

	if (ctx->enable_gpio)
		gpiod_set_value_cansleep(ctx->enable_gpio, 1);

	usleep_range(5000, 6000);

	sw43103_reset(ctx);

	ret = sw43103_program(panel);
	if (ret)
		goto poweroff;

	return 0;

poweroff:
	gpiod_set_value_cansleep(ctx->reset_gpio, 1);
	if (ctx->enable_gpio)
		gpiod_set_value_cansleep(ctx->enable_gpio, 0);
	regulator_bulk_disable(ARRAY_SIZE(sw43103_supplies), ctx->supplies);
	return ret;
}

static const struct drm_display_mode sw43103_mode = {
	.clock = (1080 + 50 + 30 + 50) * (2460 + 4 + 2 + 2) * 60 / 1000,

	.hdisplay = 1080,
	.hsync_start = 1080 + 50,
	.hsync_end = 1080 + 50 + 30,
	.htotal = 1080 + 50 + 30 + 50,

	.vdisplay = 2460,
	.vsync_start = 2460 + 4,
	.vsync_end = 2460 + 4 + 2,
	.vtotal = 2460 + 4 + 2 + 2,

	.width_mm = 69,
	.height_mm = 158,

	.type = DRM_MODE_TYPE_DRIVER | DRM_MODE_TYPE_PREFERRED,
};

static int sw43103_get_modes(struct drm_panel *panel,
			     struct drm_connector *connector)
{
	return drm_connector_helper_get_modes_fixed(connector, &sw43103_mode);
}

static int sw43103_backlight_update_status(struct backlight_device *bl)
{
	struct mipi_dsi_device *dsi = bl_get_data(bl);
	u16 brightness = backlight_get_brightness(bl);
	u8 payload[2] = { brightness >> 8, brightness & 0xff };
	int ret;

	if (bl->props.state & BL_CORE_SUSPENDED)
		return 0;

	if (backlight_is_blank(bl) || (bl->props.state & BL_CORE_FBBLANK))
		brightness = 0;
	payload[0] = brightness >> 8;
	payload[1] = brightness & 0xff;

	ret = mipi_dsi_dcs_write(dsi, MIPI_DCS_SET_DISPLAY_BRIGHTNESS,
				 payload, sizeof(payload));
	return ret < 0 ? ret : 0;
}

static const struct backlight_ops sw43103_backlight_ops = {
	.update_status = sw43103_backlight_update_status,
};

static int sw43103_backlight_init(struct sw43103_panel *ctx)
{
	struct device *dev = &ctx->link->dev;
	const struct backlight_properties props = {
		.type = BACKLIGHT_RAW,
		.brightness = 1200,
		.max_brightness = 2047,
	};

	ctx->base.backlight = devm_backlight_device_register(dev, dev_name(dev), dev,
							     ctx->link,
							     &sw43103_backlight_ops,
							     &props);

	if (IS_ERR(ctx->base.backlight))
		return dev_err_probe(dev, PTR_ERR(ctx->base.backlight),
				     "Failed to create backlight\n");

	return 0;
}

static const struct drm_panel_funcs sw43103_funcs = {
	.disable = sw43103_disable,
	.unprepare = sw43103_unprepare,
	.prepare = sw43103_prepare,
	.enable = sw43103_enable,
	.get_modes = sw43103_get_modes,
};

static const struct of_device_id sw43103_of_match[] = {
	{ .compatible = "lg,sw43103", },
	{ /* sentinel */ }
};
MODULE_DEVICE_TABLE(of, sw43103_of_match);

static int sw43103_add(struct sw43103_panel *ctx)
{
	struct device *dev = &ctx->link->dev;
	int ret;

	ret = devm_regulator_bulk_get_const(dev,
					    ARRAY_SIZE(sw43103_supplies),
					    sw43103_supplies,
					    &ctx->supplies);
	if (ret < 0)
		return ret;

	ctx->reset_gpio = devm_gpiod_get(dev, "reset", GPIOD_OUT_LOW);
	if (IS_ERR(ctx->reset_gpio))
		return dev_err_probe(dev, PTR_ERR(ctx->reset_gpio),
				     "Failed to get reset-gpios\n");

	ctx->enable_gpio = devm_gpiod_get_optional(dev, "enable", GPIOD_OUT_HIGH);
	if (IS_ERR(ctx->enable_gpio))
		return dev_err_probe(dev, PTR_ERR(ctx->enable_gpio),
				     "Failed to get enable-gpios\n");

	ret = sw43103_backlight_init(ctx);
	if (ret < 0)
		return ret;

	ctx->base.prepare_prev_first = true;

	drm_panel_add(&ctx->base);
	return 0;
}

static int sw43103_probe(struct mipi_dsi_device *dsi)
{
	struct sw43103_panel *ctx;
	int ret;

	ctx = devm_drm_panel_alloc(&dsi->dev, __typeof(*ctx), base,
				   &sw43103_funcs, DRM_MODE_CONNECTOR_DSI);
	if (IS_ERR(ctx))
		return PTR_ERR(ctx);

	dsi->mode_flags = MIPI_DSI_MODE_LPM;
	dsi->format = MIPI_DSI_FMT_RGB888;
	dsi->lanes = 4;

	ctx->link = dsi;
	mipi_dsi_set_drvdata(dsi, ctx);

	ret = sw43103_add(ctx);
	if (ret < 0)
		return ret;

	ctx->dsc.dsc_version_major = 0x1;
	ctx->dsc.dsc_version_minor = 0x1;

	ctx->dsc.slice_height = 60;
	ctx->dsc.slice_width = 540;
	ctx->dsc.slice_count = 2;
	ctx->dsc.bits_per_component = 8;
	ctx->dsc.bits_per_pixel = 8 << 4;
	ctx->dsc.block_pred_enable = true;

	dsi->dsc = &ctx->dsc;

	ret = mipi_dsi_attach(dsi);
	if (ret < 0)
		drm_panel_remove(&ctx->base);

	return ret;
}

static void sw43103_remove(struct mipi_dsi_device *dsi)
{
	struct sw43103_panel *ctx = mipi_dsi_get_drvdata(dsi);
	int ret;

	ret = mipi_dsi_detach(dsi);
	if (ret < 0)
		dev_err(&dsi->dev, "failed to detach from DSI host: %d\n", ret);

	drm_panel_remove(&ctx->base);
}

static struct mipi_dsi_driver sw43103_driver = {
	.driver = {
		.name = "panel-lg-sw43103",
		.of_match_table = sw43103_of_match,
	},
	.probe = sw43103_probe,
	.remove = sw43103_remove,
};
module_mipi_dsi_driver(sw43103_driver);

MODULE_DESCRIPTION("LG SW43103 MIPI-DSI DSC OLED panel");
MODULE_LICENSE("GPL");
