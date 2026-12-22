// SPDX-License-Identifier: GPL-2.0-only
#include <linux/errno.h>
#include <linux/input.h>
#include <linux/kernel.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/platform_device.h>
#include <linux/regmap.h>
#include <linux/workqueue.h>

#define HAP_STATUS_1_REG		0x0a
#define HAP_CFG1_REG			0x4c
#define HAP_CFG2_REG			0x4d
#define HAP_VMAX_CFG_REG		0x51
#define HAP_RATE_CFG1_REG		0x54
#define HAP_RATE_CFG2_REG		0x55
#define HAP_EN_CTL1_REG			0x46
#define HAP_EN_CTL2_REG			0x48
#define HAP_PLAY_REG			0x70

#define HAP_EN_BIT			BIT(7)
#define HAP_PLAY_BIT			BIT(7)
#define HAP_ACT_TYPE_MASK		BIT(0)
#define HAP_LRA_RES_TYPE_MASK		BIT(0)
#define HAP_VMAX_MV_MASK		GENMASK(7, 1)
#define HAP_VMAX_MIN_MV			116
#define HAP_VMAX_MAX_MV			3596
#define HAP_PLAY_RATE_US_MIN		5
#define HAP_PLAY_RATE_US_MAX		20475

struct spmi_haptics {
	struct device *dev;
	struct input_dev *input_dev;
	struct regmap *regmap;
	struct work_struct work;
	u32 base;
	u32 vmax_mv;
	u32 play_rate_us;
	u32 target_vmax_val;
	bool active;
};

static void spmi_haptics_work(struct work_struct *work)
{
	struct spmi_haptics *hap = container_of(work, struct spmi_haptics, work);
	int rc;

	if (READ_ONCE(hap->active)) {
		regmap_update_bits(hap->regmap, hap->base + HAP_VMAX_CFG_REG,
				   HAP_VMAX_MV_MASK, READ_ONCE(hap->target_vmax_val));
		rc = regmap_update_bits(hap->regmap, hap->base + HAP_EN_CTL1_REG,
					HAP_EN_BIT, HAP_EN_BIT);
		if (rc < 0)
			return;
		regmap_update_bits(hap->regmap, hap->base + HAP_PLAY_REG,
				   HAP_PLAY_BIT, HAP_PLAY_BIT);
	} else {
		regmap_update_bits(hap->regmap, hap->base + HAP_PLAY_REG,
				   HAP_PLAY_BIT, 0);
		regmap_update_bits(hap->regmap, hap->base + HAP_EN_CTL1_REG,
				   HAP_EN_BIT, 0);
	}
}

static int spmi_haptics_play(struct input_dev *dev, void *data, struct ff_effect *effect)
{
	struct spmi_haptics *hap = input_get_drvdata(dev);
	u32 magnitude = effect->u.rumble.strong_magnitude ?: effect->u.rumble.weak_magnitude;
	u32 vmax_mv, val;

	if (magnitude) {
		vmax_mv = (hap->vmax_mv * magnitude) / 0xffff;
		vmax_mv = clamp_val(vmax_mv, HAP_VMAX_MIN_MV, HAP_VMAX_MAX_MV);
		val = DIV_ROUND_CLOSEST(vmax_mv, HAP_VMAX_MIN_MV) << 1;
		WRITE_ONCE(hap->target_vmax_val, val);
		WRITE_ONCE(hap->active, true);
	} else {
		WRITE_ONCE(hap->active, false);
	}

	schedule_work(&hap->work);
	return 0;
}

static void spmi_haptics_close(struct input_dev *dev)
{
	struct spmi_haptics *hap = input_get_drvdata(dev);

	cancel_work_sync(&hap->work);
	regmap_update_bits(hap->regmap, hap->base + HAP_PLAY_REG, HAP_PLAY_BIT, 0);
	regmap_update_bits(hap->regmap, hap->base + HAP_EN_CTL1_REG, HAP_EN_BIT, 0);
}

static int spmi_haptics_probe(struct platform_device *pdev)
{
	struct spmi_haptics *hap;
	u32 rate_code;
	int rc;

	hap = devm_kzalloc(&pdev->dev, sizeof(*hap), GFP_KERNEL);
	if (!hap)
		return -ENOMEM;

	hap->dev = &pdev->dev;
	hap->regmap = dev_get_regmap(pdev->dev.parent, NULL);
	if (!hap->regmap)
		return -ENODEV;

	rc = of_property_read_u32(pdev->dev.of_node, "reg", &hap->base);
	if (rc < 0)
		return rc;

	hap->vmax_mv = 3600;
	of_property_read_u32(pdev->dev.of_node, "qcom,vmax-mv", &hap->vmax_mv);
	hap->vmax_mv = clamp_val(hap->vmax_mv, HAP_VMAX_MIN_MV, HAP_VMAX_MAX_MV);

	hap->play_rate_us = 6667;
	of_property_read_u32(pdev->dev.of_node, "qcom,play-rate-us", &hap->play_rate_us);
	hap->play_rate_us = clamp_val(hap->play_rate_us, HAP_PLAY_RATE_US_MIN, HAP_PLAY_RATE_US_MAX);

	INIT_WORK(&hap->work, spmi_haptics_work);

	/* Configure LRA actuator, sine wave, play rate */
	regmap_update_bits(hap->regmap, hap->base + HAP_CFG1_REG, HAP_ACT_TYPE_MASK, 0);
	regmap_update_bits(hap->regmap, hap->base + HAP_CFG2_REG, HAP_LRA_RES_TYPE_MASK, HAP_LRA_RES_TYPE_MASK);
	rate_code = DIV_ROUND_CLOSEST(hap->play_rate_us, 5);
	regmap_write(hap->regmap, hap->base + HAP_RATE_CFG1_REG, rate_code & 0xff);
	regmap_write(hap->regmap, hap->base + HAP_RATE_CFG2_REG, (rate_code >> 8) & 0x0f);

	hap->input_dev = devm_input_allocate_device(&pdev->dev);
	if (!hap->input_dev)
		return -ENOMEM;

	hap->input_dev->name = "qcom-spmi-haptics";
	hap->input_dev->id.bustype = BUS_HOST;
	input_set_drvdata(hap->input_dev, hap);
	input_set_capability(hap->input_dev, EV_FF, FF_RUMBLE);

	rc = input_ff_create_memless(hap->input_dev, NULL, spmi_haptics_play);
	if (rc < 0)
		return rc;

	hap->input_dev->close = spmi_haptics_close;

	rc = input_register_device(hap->input_dev);
	if (rc < 0)
		return rc;

	platform_set_drvdata(pdev, hap);
	dev_info(&pdev->dev, "QCOM SPMI haptics registered at 0x%x (vmax=%umV, rate=%uus)\n",
		 hap->base, hap->vmax_mv, hap->play_rate_us);
	return 0;
}

static void spmi_haptics_remove(struct platform_device *pdev)
{
	struct spmi_haptics *hap = platform_get_drvdata(pdev);

	if (hap) {
		WRITE_ONCE(hap->active, false);
		cancel_work_sync(&hap->work);
		regmap_update_bits(hap->regmap, hap->base + HAP_PLAY_REG, HAP_PLAY_BIT, 0);
		regmap_update_bits(hap->regmap, hap->base + HAP_EN_CTL1_REG, HAP_EN_BIT, 0);
	}
}

static const struct of_device_id spmi_haptics_match_table[] = {
	{ .compatible = "qcom,pm8150b-haptics" },
	{ .compatible = "qcom,spmi-haptics" },
	{ }
};
MODULE_DEVICE_TABLE(of, spmi_haptics_match_table);

static struct platform_driver spmi_haptics_driver = {
	.driver = {
		.name = "qcom-spmi-haptics",
		.of_match_table = spmi_haptics_match_table,
	},
	.probe = spmi_haptics_probe,
	.remove = spmi_haptics_remove,
};
module_platform_driver(spmi_haptics_driver);

MODULE_DESCRIPTION("Qualcomm SPMI Haptics driver");
MODULE_LICENSE("GPL");
