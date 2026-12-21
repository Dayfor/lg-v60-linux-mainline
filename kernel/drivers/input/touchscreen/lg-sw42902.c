// SPDX-License-Identifier: GPL-2.0-only
/*
 * LG Silicon Works SW42902 I2C touchscreen driver
 */

#include <linux/build_bug.h>
#include <linux/delay.h>
#include <linux/gpio/consumer.h>
#include <linux/i2c.h>
#include <linux/input.h>
#include <linux/input/mt.h>
#include <linux/input/touchscreen.h>
#include <linux/interrupt.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/of.h>
#include <linux/pm.h>
#include <linux/types.h>

#define SW42902_TC_IC_STATUS		0x0600
#define SW42902_CHIP_INFO_VER		0x0642
#define SW42902_CHIP_INFO_PID		0x0644
#define SW42902_TC_DEVICE_CTL		0x0C00
#define SW42902_TC_INTERRUPT_CTL	0x0C01
#define SW42902_TC_DRIVING_CTL		0x0C03
#define SW42902_SERIAL_SPI_EN		0x0FE4

#define INTR_TYPE_REPORT_PACKET		0x05
#define ABS_MODE			0
#define TOUCHSTS_DOWN			1
#define TOUCHSTS_MOVE			2
#define PALM_ID				15
#define MAX_FINGERS			10

#define LCD_MODE_STOP			0x04
#define LCD_MODE_U3			0x8303

#define SW42902_MAX_X			1080
#define SW42902_MAX_Y			2460
#define SW42902_MAX_PRESSURE		255

struct sw42902_touch_data {
	u32 track_id:5;
	u32 tool_type:3;
	u32 angle:8;
	u32 event:2;
	u32 x:14;
	u32 y:14;
	u32 pressure:8;
	u32 reserve1:10;
	u32 reserve2:4;
	u32 width_major:14;
	u32 width_minor:14;
} __packed;

struct sw42902_pen_data {
	u16 in_range:1;
	u16 contact:1;
	u16 swit1:1;
	u16 swit2:1;
	u16 pressure:12;
	u16 batt:2;
	u16 rsvd0:14;
	u32 id_upper:24;
	u32 rsvd1:8;
	u32 id_lower:28;
	u32 rsvd2:4;
	__le16 x;
	__le16 y;
	__le16 tilt;
	__le16 azimuth;
	__le32 rsvd4;
} __packed;

struct sw42902_touch_info {
	__le32 ic_status;
	__le32 tc_status;
	u32 wakeup_type:8;
	u32 touch_cnt:5;
	u32 button_cnt:3;
	u32 pen_cnt:1;
	u32 abnormal_sts:7;
	u32 curr_mode:3;
	u32 rsvd2:4;
	u32 palm_bit:1;
	struct sw42902_pen_data pen;
	struct sw42902_touch_data data[MAX_FINGERS];
} __packed;

static_assert(sizeof(struct sw42902_touch_data) == 12);
static_assert(sizeof(struct sw42902_pen_data) == 24);
static_assert(sizeof(struct sw42902_touch_info) == 156);

struct sw42902_ts {
	struct i2c_client *client;
	struct input_dev *input;
	struct input_dev *pen_input;
	struct touchscreen_properties prop;
	struct gpio_desc *reset_gpio;
	struct gpio_desc *vcl_gpio;
	struct gpio_desc *vdd_gpio;
	struct mutex lock;
	u16 pen_prev_pressure;
	u8 tx_buf[2 + 16];
	u8 rx_buf[sizeof(struct sw42902_touch_info)];
};

static int sw42902_reg_read(struct sw42902_ts *ts, u16 addr, void *buf,
			    size_t len)
{
	struct i2c_msg msgs[2];
	u8 hdr[2];
	int ret;

	if (!len || len > sizeof(ts->rx_buf))
		return -EINVAL;

	hdr[0] = ((len > 4) ? 0x20 : 0x00) | ((addr >> 8) & 0x0f);
	hdr[1] = addr & 0xff;

	mutex_lock(&ts->lock);

	ts->tx_buf[0] = hdr[0];
	ts->tx_buf[1] = hdr[1];

	msgs[0].addr = ts->client->addr;
	msgs[0].flags = 0;
	msgs[0].len = 2;
	msgs[0].buf = ts->tx_buf;

	msgs[1].addr = ts->client->addr;
	msgs[1].flags = I2C_M_RD;
	msgs[1].len = len;
	msgs[1].buf = ts->rx_buf;

	ret = i2c_transfer(ts->client->adapter, msgs, ARRAY_SIZE(msgs));
	if (ret == ARRAY_SIZE(msgs)) {
		memcpy(buf, ts->rx_buf, len);
		ret = 0;
	} else if (ret >= 0) {
		ret = -EIO;
	}

	mutex_unlock(&ts->lock);
	return ret;
}

static int sw42902_reg_write(struct sw42902_ts *ts, u16 addr, const void *buf,
			     size_t len)
{
	struct i2c_msg msg;
	int ret;

	if (!len || len > sizeof(ts->tx_buf) - 2)
		return -EINVAL;

	mutex_lock(&ts->lock);

	ts->tx_buf[0] = ((len > 4) ? 0x60 : 0x40) | ((addr >> 8) & 0x0f);
	ts->tx_buf[1] = addr & 0xff;
	memcpy(&ts->tx_buf[2], buf, len);

	msg.addr = ts->client->addr;
	msg.flags = 0;
	msg.len = 2 + len;
	msg.buf = ts->tx_buf;

	ret = i2c_transfer(ts->client->adapter, &msg, 1);
	if (ret == 1)
		ret = 0;
	else if (ret >= 0)
		ret = -EIO;

	mutex_unlock(&ts->lock);
	return ret;
}

static int sw42902_write_u32(struct sw42902_ts *ts, u16 addr, u32 val)
{
	__le32 le = cpu_to_le32(val);

	return sw42902_reg_write(ts, addr, &le, sizeof(le));
}

static void sw42902_power_off(void *data)
{
	struct sw42902_ts *ts = data;

	gpiod_set_value_cansleep(ts->reset_gpio, 1);
	usleep_range(1000, 2000);
	gpiod_set_value_cansleep(ts->vdd_gpio, 0);
	usleep_range(1000, 2000);
	gpiod_set_value_cansleep(ts->vcl_gpio, 0);
}

static int sw42902_init_ic(struct sw42902_ts *ts)
{
	struct device *dev = &ts->client->dev;
	__le32 ver_le;
	u8 prod_id[8];
	__le32 status_le[2];
	int ret;

	ret = sw42902_reg_read(ts, SW42902_CHIP_INFO_VER, &ver_le,
			       sizeof(ver_le));
	if (ret) {
		dev_warn(dev, "initial ID read failed (%d), pulsing reset\n",
			 ret);
		gpiod_set_value_cansleep(ts->reset_gpio, 1);
		usleep_range(2000, 3000);
		gpiod_set_value_cansleep(ts->reset_gpio, 0);
		msleep(90);

		ret = sw42902_reg_read(ts, SW42902_CHIP_INFO_VER, &ver_le,
				       sizeof(ver_le));
		if (ret) {
			dev_err(dev, "failed to read chip version: %d\n", ret);
			return ret;
		}
	}

	ret = sw42902_reg_read(ts, SW42902_CHIP_INFO_PID, prod_id,
			       sizeof(prod_id));
	if (ret) {
		dev_err(dev, "failed to read product ID: %d\n", ret);
		return ret;
	}

	dev_info(dev, "SW42902 ver=0x%08x pid=%.8s\n", le32_to_cpu(ver_le),
		 prod_id);

	ret = sw42902_write_u32(ts, SW42902_SERIAL_SPI_EN, 0);
	if (ret)
		return ret;

	ret = sw42902_write_u32(ts, SW42902_TC_DEVICE_CTL, 1);
	if (ret)
		return ret;

	ret = sw42902_write_u32(ts, SW42902_TC_INTERRUPT_CTL, 1);
	if (ret)
		return ret;

	ret = sw42902_write_u32(ts, SW42902_TC_DRIVING_CTL, LCD_MODE_STOP);
	if (ret)
		return ret;

	msleep(30);

	ret = sw42902_write_u32(ts, SW42902_TC_DRIVING_CTL, LCD_MODE_U3);
	if (ret)
		return ret;

	ret = sw42902_reg_read(ts, SW42902_TC_IC_STATUS, status_le,
			       sizeof(status_le));
	if (ret)
		dev_warn(dev, "failed to read initial status: %d\n", ret);
	else
		dev_info(dev, "initial ic_status=0x%08x tc_status=0x%08x\n",
			 le32_to_cpu(status_le[0]), le32_to_cpu(status_le[1]));

	return 0;
}

static void sw42902_report_pen(struct sw42902_ts *ts,
			       const struct sw42902_pen_data *pen)
{
	u16 x, y, tilt, azimuth, pressure;

	if (!ts->pen_input)
		return;

	if (!pen->in_range && !pen->contact) {
		input_report_key(ts->pen_input, BTN_STYLUS, 0);
		input_report_key(ts->pen_input, BTN_STYLUS2, 0);
		input_report_key(ts->pen_input, BTN_TOUCH, 0);
		input_report_key(ts->pen_input, BTN_TOOL_PEN, 0);
		input_report_abs(ts->pen_input, ABS_PRESSURE, 0);
		input_report_abs(ts->pen_input, ABS_DISTANCE, 0);
		input_report_abs(ts->pen_input, ABS_TILT_X, 0);
		input_report_abs(ts->pen_input, ABS_TILT_Y, 0);
		ts->pen_prev_pressure = 0;
		input_sync(ts->pen_input);
		return;
	}

	if (!pen->in_range && pen->contact)
		return;

	x = clamp_t(u16, le16_to_cpu(pen->x), 0, SW42902_MAX_X - 1);
	y = clamp_t(u16, le16_to_cpu(pen->y), 0, SW42902_MAX_Y - 1);
<<<<<<< HEAD
	tilt = clamp_t(u16, le16_to_cpu(pen->tilt), 0, 90);
	azimuth = clamp_t(u16, le16_to_cpu(pen->azimuth), 0, 360);
=======
	tilt = clamp_t(u16, le16_to_cpu(pen->tilt), 0, 180);
	azimuth = clamp_t(u16, le16_to_cpu(pen->azimuth), 0, 180);
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
	pressure = pen->pressure;
	if (pen->contact && pressure == 0)
		pressure = ts->pen_prev_pressure ? ts->pen_prev_pressure : 1;

	input_report_key(ts->pen_input, BTN_TOOL_PEN, 1);
	input_report_key(ts->pen_input, BTN_TOUCH, pen->contact ? 1 : 0);
	input_report_key(ts->pen_input, BTN_STYLUS, pen->swit1 ? 1 : 0);
	input_report_key(ts->pen_input, BTN_STYLUS2, pen->swit2 ? 1 : 0);
	input_report_abs(ts->pen_input, ABS_X, x);
	input_report_abs(ts->pen_input, ABS_Y, y);
	input_report_abs(ts->pen_input, ABS_PRESSURE, pressure);
	input_report_abs(ts->pen_input, ABS_DISTANCE, 1);
<<<<<<< HEAD
	input_report_abs(ts->pen_input, ABS_TILT_X,
			 (azimuth >= 180) ? -(int)tilt : (int)tilt);
	input_report_abs(ts->pen_input, ABS_TILT_Y,
			 (azimuth >= 90 && azimuth <= 270) ? -(int)tilt : (int)tilt);
=======
	input_report_abs(ts->pen_input, ABS_TILT_X, tilt);
	input_report_abs(ts->pen_input, ABS_TILT_Y, azimuth);
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6

	ts->pen_prev_pressure = pressure;
	input_sync(ts->pen_input);
}

static irqreturn_t sw42902_irq_handler(int irq, void *dev_id)
{
	struct sw42902_ts *ts = dev_id;
	struct device *dev = &ts->client->dev;
	struct sw42902_touch_info info;
	bool active[MAX_FINGERS] = {};
	u32 intr_type;
	u32 count;
	u32 i;
	int ret;

	ret = sw42902_reg_read(ts, SW42902_TC_IC_STATUS, &info, sizeof(info));
	if (ret) {
		dev_err_ratelimited(dev, "failed to read touch info: %d\n", ret);
		return IRQ_HANDLED;
	}

	intr_type = (le32_to_cpu(info.tc_status) >> 16) & 0x0f;
	if (intr_type != INTR_TYPE_REPORT_PACKET || info.wakeup_type != ABS_MODE)
		return IRQ_HANDLED;

<<<<<<< HEAD
	if (info.pen_cnt) {
		sw42902_report_pen(ts, &info.pen);
	} else if (ts->pen_prev_pressure) {
		input_report_key(ts->pen_input, BTN_TOUCH, 0);
		input_report_key(ts->pen_input, BTN_TOOL_PEN, 0);
		input_report_key(ts->pen_input, BTN_STYLUS, 0);
		input_report_key(ts->pen_input, BTN_STYLUS2, 0);
		input_report_abs(ts->pen_input, ABS_PRESSURE, 0);
		input_report_abs(ts->pen_input, ABS_DISTANCE, 0);
		input_sync(ts->pen_input);
		ts->pen_prev_pressure = 0;
	}
=======
	if (info.pen_cnt)
		sw42902_report_pen(ts, &info.pen);
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6

	count = min_t(u32, info.touch_cnt, MAX_FINGERS);
	if (!(count > 0 && info.data[0].track_id == PALM_ID)) {
		for (i = 0; i < count; i++) {
			const struct sw42902_touch_data *td = &info.data[i];
			u32 slot = td->track_id;

			if (slot >= MAX_FINGERS)
				continue;

			if (td->event != TOUCHSTS_DOWN &&
			    td->event != TOUCHSTS_MOVE)
				continue;

			active[slot] = true;
			input_mt_slot(ts->input, slot);
			input_mt_report_slot_state(ts->input, MT_TOOL_FINGER,
						   true);
			touchscreen_report_pos(ts->input, &ts->prop, td->x,
					       td->y, true);
			input_report_abs(ts->input, ABS_MT_PRESSURE,
					 td->pressure);
			input_report_abs(ts->input, ABS_MT_TOUCH_MAJOR,
					 td->width_major);
			input_report_abs(ts->input, ABS_MT_TOUCH_MINOR,
					 td->width_minor);
		}
	}

	for (i = 0; i < MAX_FINGERS; i++) {
		if (!active[i]) {
			input_mt_slot(ts->input, i);
			input_mt_report_slot_state(ts->input, MT_TOOL_FINGER,
						   false);
		}
	}

	input_mt_sync_frame(ts->input);
	input_sync(ts->input);

	return IRQ_HANDLED;
}

static int sw42902_probe(struct i2c_client *client)
{
	struct device *dev = &client->dev;
	struct sw42902_ts *ts;
	struct input_dev *input;
	int ret;

	if (!i2c_check_functionality(client->adapter, I2C_FUNC_I2C))
		return -EOPNOTSUPP;

	ts = devm_kzalloc(dev, sizeof(*ts), GFP_KERNEL);
	if (!ts)
		return -ENOMEM;

	ts->client = client;
	mutex_init(&ts->lock);

	ts->vcl_gpio = devm_gpiod_get_optional(dev, "vcl", GPIOD_OUT_LOW);
	if (IS_ERR(ts->vcl_gpio))
		return dev_err_probe(dev, PTR_ERR(ts->vcl_gpio),
				     "failed to get vcl gpio\n");

	ts->vdd_gpio = devm_gpiod_get_optional(dev, "vdd", GPIOD_OUT_LOW);
	if (IS_ERR(ts->vdd_gpio))
		return dev_err_probe(dev, PTR_ERR(ts->vdd_gpio),
				     "failed to get vdd gpio\n");

	ts->reset_gpio = devm_gpiod_get_optional(dev, "reset", GPIOD_OUT_HIGH);
	if (IS_ERR(ts->reset_gpio))
		return dev_err_probe(dev, PTR_ERR(ts->reset_gpio),
				     "failed to get reset gpio\n");

	/* Power-on and reset sequence */
	gpiod_set_value_cansleep(ts->reset_gpio, 1);
	usleep_range(2000, 3000);
	gpiod_set_value_cansleep(ts->vcl_gpio, 1);
	usleep_range(1000, 2000);
	gpiod_set_value_cansleep(ts->vdd_gpio, 1);
	usleep_range(10000, 12000);
	gpiod_set_value_cansleep(ts->reset_gpio, 0);
	msleep(90);

	ret = devm_add_action_or_reset(dev, sw42902_power_off, ts);
	if (ret)
		return ret;

	ret = sw42902_init_ic(ts);
	if (ret)
		return ret;

	input = devm_input_allocate_device(dev);
	if (!input)
		return -ENOMEM;

	ts->input = input;
	input->name = "LG SW42902 Touchscreen";
	input->id.bustype = BUS_I2C;

	input_set_abs_params(input, ABS_MT_POSITION_X, 0, SW42902_MAX_X - 1,
			     0, 0);
	input_set_abs_params(input, ABS_MT_POSITION_Y, 0, SW42902_MAX_Y - 1,
			     0, 0);
	touchscreen_parse_properties(input, true, &ts->prop);
	input_set_abs_params(input, ABS_MT_PRESSURE, 0, SW42902_MAX_PRESSURE,
			     0, 0);
	input_set_abs_params(input, ABS_MT_TOUCH_MAJOR, 0, SW42902_MAX_Y, 0, 0);
	input_set_abs_params(input, ABS_MT_TOUCH_MINOR, 0, SW42902_MAX_Y, 0, 0);

	ret = input_mt_init_slots(input, MAX_FINGERS,
				  INPUT_MT_DIRECT | INPUT_MT_DROP_UNUSED);
	if (ret)
		return ret;

	ret = input_register_device(input);
	if (ret)
		return ret;

	ts->pen_input = devm_input_allocate_device(dev);
	if (!ts->pen_input)
		return -ENOMEM;

	ts->pen_input->name = "LG SW42902 Stylus";
	ts->pen_input->id.bustype = BUS_I2C;
	__set_bit(INPUT_PROP_DIRECT, ts->pen_input->propbit);
	input_set_capability(ts->pen_input, EV_KEY, BTN_TOOL_PEN);
	input_set_capability(ts->pen_input, EV_KEY, BTN_TOUCH);
	input_set_capability(ts->pen_input, EV_KEY, BTN_STYLUS);
	input_set_capability(ts->pen_input, EV_KEY, BTN_STYLUS2);
	input_set_abs_params(ts->pen_input, ABS_X, 0, SW42902_MAX_X - 1, 0, 0);
	input_set_abs_params(ts->pen_input, ABS_Y, 0, SW42902_MAX_Y - 1, 0, 0);
	input_set_abs_params(ts->pen_input, ABS_PRESSURE, 0, 4095, 0, 0);
	input_set_abs_params(ts->pen_input, ABS_DISTANCE, 0, 1, 0, 0);
<<<<<<< HEAD
	input_set_abs_params(ts->pen_input, ABS_TILT_X, -90, 90, 0, 0);
	input_set_abs_params(ts->pen_input, ABS_TILT_Y, -90, 90, 0, 0);
=======
	input_set_abs_params(ts->pen_input, ABS_TILT_X, 0, 180, 0, 0);
	input_set_abs_params(ts->pen_input, ABS_TILT_Y, 0, 180, 0, 0);
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6

	ret = input_register_device(ts->pen_input);
	if (ret)
		return ret;

	ret = devm_request_threaded_irq(dev, client->irq, NULL,
					sw42902_irq_handler, IRQF_ONESHOT,
					dev_name(dev), ts);
	if (ret)
		return dev_err_probe(dev, ret, "failed to request IRQ\n");

	device_init_wakeup(dev, true);

	return 0;
}

static int sw42902_suspend(struct device *dev)
{
	struct i2c_client *client = to_i2c_client(dev);

	if (device_may_wakeup(dev))
		enable_irq_wake(client->irq);
	else
		disable_irq(client->irq);

	return 0;
}

static int sw42902_resume(struct device *dev)
{
	struct i2c_client *client = to_i2c_client(dev);
<<<<<<< HEAD
	struct sw42902_ts *ts = i2c_get_clientdata(client);

	if (device_may_wakeup(dev)) {
		disable_irq_wake(client->irq);
	} else {
		/* Drain any pending edge-falling IRQ latched while suspended */
		if (ts) {
			struct sw42902_touch_info info;

			sw42902_reg_read(ts, SW42902_TC_IC_STATUS, &info,
					 sizeof(info));
		}
		enable_irq(client->irq);
	}
=======

	if (device_may_wakeup(dev))
		disable_irq_wake(client->irq);
	else
		enable_irq(client->irq);
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6

	return 0;
}

static DEFINE_SIMPLE_DEV_PM_OPS(sw42902_pm_ops, sw42902_suspend, sw42902_resume);

static const struct of_device_id sw42902_of_match[] = {
	{ .compatible = "lg,sw42902" },
	{ }
};
MODULE_DEVICE_TABLE(of, sw42902_of_match);

static struct i2c_driver sw42902_driver = {
	.driver = {
		.name = "lg-sw42902",
		.of_match_table = sw42902_of_match,
		.pm = pm_sleep_ptr(&sw42902_pm_ops),
	},
	.probe = sw42902_probe,
};
module_i2c_driver(sw42902_driver);

MODULE_DESCRIPTION("LG Silicon Works SW42902 I2C touchscreen driver");
MODULE_LICENSE("GPL");
