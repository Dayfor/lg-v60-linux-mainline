// SPDX-License-Identifier: GPL-2.0-only
/*
 * Dongwoon DW7800 Haptic Driver (Mainline input_ff_memless)
 */

#include <linux/delay.h>
#include <linux/i2c.h>
#include <linux/input.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/workqueue.h>

#define DW7800_REG_INFO		0x00
#define DW7800_REG_VERSION	0x01
#define DW7800_REG_STATUS	0x02
#define DW7800_REG_FIFOFULL	0x03
#define DW7800_REG_DATA		0x04
#define DW7800_REG_SWRESET	0x05
#define DW7800_REG_TIMING	0x06
#define DW7800_REG_LDO		0x07

struct dw7800_haptics {
	struct i2c_client *client;
	struct input_dev *input;
	struct work_struct work;
	bool active;
	u8 magnitude;
};

static const u8 dw7800_sine_wave[] = {
	0x04,
	0x00, 0x0e, 0x1d, 0x2b, 0x39, 0x46, 0x52, 0x5d,
	0x66, 0x6e, 0x75, 0x7a, 0x7d, 0x7e, 0x7e, 0x7c,
	0x78, 0x73, 0x6c, 0x63, 0x59, 0x4e, 0x42, 0x35,
	0x27, 0x18, 0x09, 0xfc, 0xed, 0xde, 0xd0, 0xc3,
};

static void dw7800_work(struct work_struct *work)
{
	struct dw7800_haptics *hap = container_of(work, struct dw7800_haptics, work);
	u8 wave[sizeof(dw7800_sine_wave)];
	u8 mag = hap->magnitude ? hap->magnitude : 128;
	int i, j;

	if (!hap->active)
		return;

	wave[0] = dw7800_sine_wave[0];
	for (j = 1; j < sizeof(dw7800_sine_wave); j++) {
		s8 sample = (s8)dw7800_sine_wave[j];
		wave[j] = (u8)((sample * (int)mag) / 255);
	}

	i2c_smbus_write_byte_data(hap->client, DW7800_REG_LDO, 0x03);
	for (i = 0; i < 6 && hap->active; i++) {
		i2c_master_send(hap->client, wave, sizeof(wave));
		usleep_range(4000, 5000);
	}
	i2c_smbus_write_byte_data(hap->client, DW7800_REG_LDO, 0x00);
}

static int dw7800_play_effect(struct input_dev *dev, void *data,
			      struct ff_effect *effect)
{
	struct dw7800_haptics *hap = input_get_drvdata(dev);
	u32 mag;

	if (effect->type != FF_RUMBLE)
		return 0;

	mag = max(effect->u.rumble.strong_magnitude,
		  effect->u.rumble.weak_magnitude);
	hap->active = (mag > 0);
	hap->magnitude = mag >> 8;

	if (hap->active)
		schedule_work(&hap->work);

	return 0;
}

static int dw7800_probe(struct i2c_client *client)
{
	struct dw7800_haptics *hap;
	int info, ver, ret;

	info = i2c_smbus_read_byte_data(client, DW7800_REG_INFO);
	ver = i2c_smbus_read_byte_data(client, DW7800_REG_VERSION);
	if (info < 0)
		return dev_err_probe(&client->dev, info, "DW7800 I2C read failed\n");

	dev_info(&client->dev, "DW7800 haptic IC detected (info=0x%02x ver=0x%02x)\n",
		 info, ver);

	hap = devm_kzalloc(&client->dev, sizeof(*hap), GFP_KERNEL);
	if (!hap)
		return -ENOMEM;

	hap->client = client;
	i2c_set_clientdata(client, hap);
	INIT_WORK(&hap->work, dw7800_work);

	hap->input = devm_input_allocate_device(&client->dev);
	if (!hap->input)
		return -ENOMEM;

	hap->input->name = "dw7800-haptics";
	hap->input->id.bustype = BUS_I2C;
	input_set_drvdata(hap->input, hap);
	input_set_capability(hap->input, EV_FF, FF_RUMBLE);

	ret = input_ff_create_memless(hap->input, NULL, dw7800_play_effect);
	if (ret)
		return ret;

	return input_register_device(hap->input);
}

static void dw7800_remove(struct i2c_client *client)
{
	struct dw7800_haptics *hap = i2c_get_clientdata(client);

	if (hap) {
		hap->active = false;
		cancel_work_sync(&hap->work);
	}
}

static const struct of_device_id dw7800_of_match[] = {
	{ .compatible = "dongwoon,dw7800" },
	{ }
};
MODULE_DEVICE_TABLE(of, dw7800_of_match);

static struct i2c_driver dw7800_driver = {
	.driver = {
		.name = "dw7800-haptics",
		.of_match_table = dw7800_of_match,
	},
	.probe = dw7800_probe,
	.remove = dw7800_remove,
};
module_i2c_driver(dw7800_driver);

MODULE_DESCRIPTION("Dongwoon DW7800 Haptics Driver");
MODULE_LICENSE("GPL");
