// SPDX-License-Identifier: GPL-2.0-only
/*
 * IDT P9222 Qi wireless power receiver driver
 *
 * Clean mainline driver for the LG V60 ThinQ (timelm) wireless charging
 * receiver, derived from LG Electronics downstream register definitions.
 */

#include <linux/bits.h>
#include <linux/delay.h>
#include <linux/devm-helpers.h>
#include <linux/gpio/consumer.h>
#include <linux/i2c.h>
#include <linux/interrupt.h>
#include <linux/kernel.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/of.h>
#include <linux/power_supply.h>
#include <linux/property.h>
#include <linux/slab.h>
#include <linux/workqueue.h>

#define IDTP9222_DRV_NAME		"idtp9222-charger"
#define IDTP9222_MAX_FOD_BYTES		32
#define IDTP9222_TXID_LGE_PAD		0x63

/* 16-bit big-endian register map */
#define REG_ADDR_FIRMWARE		0x0006
#define REG_ADDR_INT			0x0036
#define REG_ADDR_VOUT			0x003C
#define REG_ADDR_CHGSTAT		0x003E
#define REG_ADDR_EPT			0x003F
#define REG_ADDR_VRECT_L		0x0040
#define REG_ADDR_VRECT_M		0x0041
#define REG_ADDR_VADC_L			0x0042
#define REG_ADDR_VADC_M			0x0043
#define REG_ADDR_IADC_L			0x0044
#define REG_ADDR_IADC_M			0x0045
#define REG_ADDR_OPMODE			0x004C
#define REG_ADDR_COMMAND		0x004E
#define REG_ADDR_TXID			0x00C2

#define VOUT_V5P5			0x37
#define VOUT_V9P0			0x5A

#define EPT_BY_EOC			1
#define EPT_BY_OVERTEMP			3
#define EPT_BY_NORESPONSE		8

#define OPMODE_MIDPOWER			BIT(4)
#define OPMODE_WPC			BIT(5)
#define OPMODE_PMA			BIT(6)

#define SEND_CHGSTAT			BIT(4)
#define SEND_EPT			BIT(3)

enum idtp9222_opmode {
	IDTP9222_OPMODE_UNKNOWN = 0,
	IDTP9222_OPMODE_WPC,
	IDTP9222_OPMODE_PMA,
};

struct idtp9222_fod_entry {
	u16 reg;
	u8 val;
};

struct idtp9222_chg {
	struct i2c_client *client;
	struct device *dev;
	struct power_supply *psy;

	struct gpio_desc *detached_gpio;
	struct gpio_desc *fault_gpio;
	struct gpio_desc *disable_gpio;
	int detached_irq;
	int fault_irq;

	struct mutex lock;
	struct delayed_work state_work;

	bool onpad;
	bool midpower;
	bool disabled;
	enum idtp9222_opmode opmode;
	u8 fw_rev;
	u8 txid;

	struct idtp9222_fod_entry fod_bpp[IDTP9222_MAX_FOD_BYTES / 2];
	unsigned int fod_bpp_len;
	struct idtp9222_fod_entry fod_epp[IDTP9222_MAX_FOD_BYTES / 2];
	unsigned int fod_epp_len;

	u32 bpp_current_ua;
	u32 epp_current_ua;
	u32 bpp_voltage_uv;
	u32 epp_voltage_uv;
};

static const char *idtp9222_opmode_str(enum idtp9222_opmode mode)
{
	switch (mode) {
	case IDTP9222_OPMODE_WPC:
		return "WPC";
	case IDTP9222_OPMODE_PMA:
		return "PMA";
	default:
		return "UNKNOWN";
	}
}

static int idtp9222_read_reg(struct idtp9222_chg *wlc, u16 reg, u8 *val)
{
	u8 addr[2] = { reg >> 8, reg & 0xff };
	struct i2c_msg msgs[2] = {
		{
			.addr = wlc->client->addr,
			.flags = 0,
			.len = sizeof(addr),
			.buf = addr,
		},
		{
			.addr = wlc->client->addr,
			.flags = I2C_M_RD,
			.len = 1,
			.buf = val,
		},
	};
	int ret;

	ret = i2c_transfer(wlc->client->adapter, msgs, ARRAY_SIZE(msgs));
	if (ret < 0)
		return ret;
	if (ret != ARRAY_SIZE(msgs))
		return -EIO;

	return 0;
}

static int idtp9222_write_reg(struct idtp9222_chg *wlc, u16 reg, u8 val)
{
	u8 buf[3] = { reg >> 8, reg & 0xff, val };
	struct i2c_msg msg = {
		.addr = wlc->client->addr,
		.flags = 0,
		.len = sizeof(buf),
		.buf = buf,
	};
	int ret;

	ret = i2c_transfer(wlc->client->adapter, &msg, 1);
	if (ret < 0)
		return ret;
	if (ret != 1)
		return -EIO;

	return 0;
}

static int idtp9222_read_reg16(struct idtp9222_chg *wlc, u16 reg_l, u16 reg_m, u16 *val)
{
	u8 lo = 0, hi = 0;
	int ret;

	ret = idtp9222_read_reg(wlc, reg_m, &hi);
	if (ret)
		return ret;

	ret = idtp9222_read_reg(wlc, reg_l, &lo);
	if (ret)
		return ret;

	*val = ((u16)hi << 8) | lo;
	return 0;
}

static void idtp9222_apply_fod(struct idtp9222_chg *wlc)
{
	const struct idtp9222_fod_entry *entries =
		wlc->midpower ? wlc->fod_epp : wlc->fod_bpp;
	unsigned int len = wlc->midpower ? wlc->fod_epp_len : wlc->fod_bpp_len;
	unsigned int i;
	int ret;

	for (i = 0; i < len; i++) {
		ret = idtp9222_write_reg(wlc, entries[i].reg, entries[i].val);
		if (ret)
			dev_dbg(wlc->dev, "FOD write 0x%04x=0x%02x failed: %d\n",
				entries[i].reg, entries[i].val, ret);
	}
}

static void idtp9222_reset_state_locked(struct idtp9222_chg *wlc)
{
	wlc->onpad = false;
	wlc->midpower = false;
	wlc->opmode = IDTP9222_OPMODE_UNKNOWN;
	wlc->fw_rev = 0;
	wlc->txid = 0;
}

static void idtp9222_update_state(struct idtp9222_chg *wlc)
{
	bool prev_onpad, changed;
	u8 fw = 0, opmode_reg = 0, vout = 0, txid = 0;
	int detached = 0;
	int ret;

	mutex_lock(&wlc->lock);
	prev_onpad = wlc->onpad;

	if (wlc->disabled) {
		idtp9222_reset_state_locked(wlc);
		goto out_unlock;
	}

	if (wlc->detached_gpio) {
		detached = gpiod_get_value_cansleep(wlc->detached_gpio);
		if (detached > 0) {
			idtp9222_reset_state_locked(wlc);
			goto out_unlock;
		}
	}

	/* Single-shot probe; off-pad the receiver is unpowered and NACKs I2C */
	ret = idtp9222_read_reg(wlc, REG_ADDR_FIRMWARE, &fw);
	if (ret || fw == 0x00 || fw == 0xff) {
		dev_dbg(wlc->dev, "IDT P9222 off-pad or I2C unavailable (ret=%d, fw=0x%02x)\n",
			ret, fw);
		idtp9222_reset_state_locked(wlc);
		goto out_unlock;
	}

	wlc->onpad = true;
	wlc->fw_rev = fw;

	if (!idtp9222_read_reg(wlc, REG_ADDR_OPMODE, &opmode_reg)) {
		if (opmode_reg & OPMODE_WPC)
			wlc->opmode = IDTP9222_OPMODE_WPC;
		else if (opmode_reg & OPMODE_PMA)
			wlc->opmode = IDTP9222_OPMODE_PMA;
		else
			wlc->opmode = IDTP9222_OPMODE_UNKNOWN;

		wlc->midpower = !!(opmode_reg & OPMODE_MIDPOWER);
	} else {
		wlc->opmode = IDTP9222_OPMODE_UNKNOWN;
		wlc->midpower = false;
	}

	if (wlc->midpower && wlc->epp_voltage_uv > 0) {
		u8 target_vout = wlc->epp_voltage_uv / 100000;

		if (!idtp9222_write_reg(wlc, REG_ADDR_VOUT, target_vout))
			dev_dbg(wlc->dev, "requested EPP VOUT=%u uV (0x%02x)\n",
				wlc->epp_voltage_uv, target_vout);
	}

	if (!idtp9222_read_reg(wlc, REG_ADDR_VOUT, &vout)) {
		if (wlc->midpower && vout < VOUT_V9P0)
			wlc->midpower = false;
	}

	idtp9222_apply_fod(wlc);

	if (!idtp9222_read_reg(wlc, REG_ADDR_TXID, &txid))
		wlc->txid = txid;

	if (!prev_onpad)
		dev_info(wlc->dev, "IDT P9222 on-pad: %s %s (fw=0x%02x, txid=0x%02x)\n",
			 idtp9222_opmode_str(wlc->opmode),
			 wlc->midpower ? "EPP" : "BPP",
			 wlc->fw_rev, wlc->txid);

out_unlock:
	changed = (prev_onpad != wlc->onpad);
	mutex_unlock(&wlc->lock);

	if (changed && wlc->psy)
		power_supply_changed(wlc->psy);
}

static void idtp9222_state_work(struct work_struct *work)
{
	struct idtp9222_chg *wlc = container_of(work, struct idtp9222_chg, state_work.work);

	idtp9222_update_state(wlc);
}

static irqreturn_t idtp9222_detached_irq(int irq, void *data)
{
	struct idtp9222_chg *wlc = data;

	mod_delayed_work(system_dfl_wq, &wlc->state_work, msecs_to_jiffies(150));
	return IRQ_HANDLED;
}

static irqreturn_t idtp9222_fault_irq(int irq, void *data)
{
	struct idtp9222_chg *wlc = data;
	u8 intr = 0;

	mutex_lock(&wlc->lock);
	if (wlc->onpad) {
		if (!idtp9222_read_reg(wlc, REG_ADDR_INT, &intr)) {
			dev_warn(wlc->dev, "IDT P9222 fault interrupt (INT=0x%02x)\n", intr);
			/* Bit 6/7 indicate over-temperature or over-voltage/current fault */
			if (intr & (BIT(6) | BIT(7))) {
				dev_err(wlc->dev, "IDT P9222 critical fault/overtemp (0x%02x), signaling EPT\n", intr);
				idtp9222_write_reg(wlc, REG_ADDR_EPT, EPT_BY_NORESPONSE);
				idtp9222_write_reg(wlc, REG_ADDR_COMMAND, SEND_EPT);
			}
			idtp9222_write_reg(wlc, REG_ADDR_INT, intr);
		}
	}
	mutex_unlock(&wlc->lock);

	power_supply_changed(wlc->psy);
	mod_delayed_work(system_dfl_wq, &wlc->state_work, msecs_to_jiffies(50));
	return IRQ_HANDLED;
}

static int idtp9222_set_disabled(struct idtp9222_chg *wlc, bool disable)
{
	mutex_lock(&wlc->lock);
	if (wlc->disabled == disable) {
		mutex_unlock(&wlc->lock);
		return 0;
	}

	if (disable && wlc->onpad && wlc->txid == IDTP9222_TXID_LGE_PAD) {
		idtp9222_write_reg(wlc, REG_ADDR_EPT, EPT_BY_NORESPONSE);
		idtp9222_write_reg(wlc, REG_ADDR_COMMAND, SEND_EPT);
	}

	if (wlc->disable_gpio)
		gpiod_set_value_cansleep(wlc->disable_gpio, disable ? 1 : 0);

	wlc->disabled = disable;
	mutex_unlock(&wlc->lock);

	idtp9222_update_state(wlc);
	return 0;
}

static int idtp9222_get_property(struct power_supply *psy,
				 enum power_supply_property psp,
				 union power_supply_propval *val)
{
	struct idtp9222_chg *wlc = power_supply_get_drvdata(psy);
	u16 raw = 0;
	int ret = 0;

	switch (psp) {
	case POWER_SUPPLY_PROP_ONLINE:
	case POWER_SUPPLY_PROP_PRESENT:
		mutex_lock(&wlc->lock);
		val->intval = wlc->onpad ? 1 : 0;
		mutex_unlock(&wlc->lock);
		break;
	case POWER_SUPPLY_PROP_STATUS:
		mutex_lock(&wlc->lock);
		val->intval = wlc->onpad ?
			POWER_SUPPLY_STATUS_CHARGING :
			POWER_SUPPLY_STATUS_NOT_CHARGING;
		mutex_unlock(&wlc->lock);
		break;
	case POWER_SUPPLY_PROP_VOLTAGE_NOW:
		mutex_lock(&wlc->lock);
		if (wlc->onpad && !idtp9222_read_reg16(wlc, REG_ADDR_VADC_L, REG_ADDR_VADC_M, &raw))
			val->intval = (int)raw * 1000;
		else
			val->intval = 0;
		mutex_unlock(&wlc->lock);
		break;
	case POWER_SUPPLY_PROP_CURRENT_NOW:
		mutex_lock(&wlc->lock);
		if (wlc->onpad && !idtp9222_read_reg16(wlc, REG_ADDR_IADC_L, REG_ADDR_IADC_M, &raw))
			val->intval = (int)raw * 1000;
		else
			val->intval = 0;
		mutex_unlock(&wlc->lock);
		break;
	case POWER_SUPPLY_PROP_VOLTAGE_MAX:
		mutex_lock(&wlc->lock);
		if (wlc->onpad)
			val->intval = wlc->midpower ? wlc->epp_voltage_uv : wlc->bpp_voltage_uv;
		else
			val->intval = 0;
		mutex_unlock(&wlc->lock);
		break;
	case POWER_SUPPLY_PROP_CURRENT_MAX:
		mutex_lock(&wlc->lock);
		if (wlc->onpad)
			val->intval = wlc->midpower ? wlc->epp_current_ua : wlc->bpp_current_ua;
		else
			val->intval = 0;
		mutex_unlock(&wlc->lock);
		break;
	case POWER_SUPPLY_PROP_CHARGING_ENABLED:
		mutex_lock(&wlc->lock);
		val->intval = wlc->disabled ? 0 : 1;
		mutex_unlock(&wlc->lock);
		break;
	case POWER_SUPPLY_PROP_MANUFACTURER:
		val->strval = "IDT";
		break;
	case POWER_SUPPLY_PROP_MODEL_NAME:
		val->strval = "P9222";
		break;
	default:
		ret = -EINVAL;
		break;
	}

	return ret;
}

static int idtp9222_set_property(struct power_supply *psy,
				 enum power_supply_property psp,
				 const union power_supply_propval *val)
{
	struct idtp9222_chg *wlc = power_supply_get_drvdata(psy);

	switch (psp) {
	case POWER_SUPPLY_PROP_CHARGING_ENABLED:
		return idtp9222_set_disabled(wlc, !val->intval);
	default:
		return -EINVAL;
	}
}

static int idtp9222_property_is_writeable(struct power_supply *psy,
					 enum power_supply_property psp)
{
	return psp == POWER_SUPPLY_PROP_CHARGING_ENABLED;
}

static enum power_supply_property idtp9222_props[] = {
	POWER_SUPPLY_PROP_ONLINE,
	POWER_SUPPLY_PROP_PRESENT,
	POWER_SUPPLY_PROP_STATUS,
	POWER_SUPPLY_PROP_VOLTAGE_NOW,
	POWER_SUPPLY_PROP_CURRENT_NOW,
	POWER_SUPPLY_PROP_VOLTAGE_MAX,
	POWER_SUPPLY_PROP_CURRENT_MAX,
	POWER_SUPPLY_PROP_CHARGING_ENABLED,
	POWER_SUPPLY_PROP_MANUFACTURER,
	POWER_SUPPLY_PROP_MODEL_NAME,
};

static const struct power_supply_desc idtp9222_psy_desc = {
	.name = "wireless",
	.type = POWER_SUPPLY_TYPE_WIRELESS,
	.properties = idtp9222_props,
	.num_properties = ARRAY_SIZE(idtp9222_props),
	.get_property = idtp9222_get_property,
	.set_property = idtp9222_set_property,
	.property_is_writeable = idtp9222_property_is_writeable,
};

static void idtp9222_parse_fod(struct idtp9222_chg *wlc, const char *propname,
			       struct idtp9222_fod_entry *entries,
			       unsigned int *out_len)
{
	u8 raw[IDTP9222_MAX_FOD_BYTES];
	int count, i;

	count = device_property_count_u8(wlc->dev, propname);
	if (count <= 0)
		return;

	if (count > IDTP9222_MAX_FOD_BYTES)
		count = IDTP9222_MAX_FOD_BYTES;
	count &= ~1;

	if (device_property_read_u8_array(wlc->dev, propname, raw, count))
		return;

	for (i = 0; i < count / 2; i++) {
		entries[i].reg = raw[i * 2];
		entries[i].val = raw[i * 2 + 1];
	}
	*out_len = count / 2;
}

static int idtp9222_parse_dt(struct idtp9222_chg *wlc)
{
	wlc->bpp_current_ua = 750000;
	wlc->epp_current_ua = 800000;
	wlc->bpp_voltage_uv = 6000000;
	wlc->epp_voltage_uv = 9000000;

	device_property_read_u32(wlc->dev, "idt,bpp-current-ua", &wlc->bpp_current_ua);
	device_property_read_u32(wlc->dev, "idt,epp-current-ua", &wlc->epp_current_ua);
	device_property_read_u32(wlc->dev, "idt,bpp-voltage-uv", &wlc->bpp_voltage_uv);
	device_property_read_u32(wlc->dev, "idt,epp-voltage-uv", &wlc->epp_voltage_uv);

	idtp9222_parse_fod(wlc, "idt,fod-bpp", wlc->fod_bpp, &wlc->fod_bpp_len);
	idtp9222_parse_fod(wlc, "idt,fod-epp", wlc->fod_epp, &wlc->fod_epp_len);

	return 0;
}

static int idtp9222_probe(struct i2c_client *client)
{
	struct power_supply_config psy_cfg = {};
	struct idtp9222_chg *wlc;
	int irq, ret;

	if (!i2c_check_functionality(client->adapter, I2C_FUNC_I2C))
		return -EOPNOTSUPP;

	wlc = devm_kzalloc(&client->dev, sizeof(*wlc), GFP_KERNEL);
	if (!wlc)
		return -ENOMEM;

	wlc->client = client;
	wlc->dev = &client->dev;
	mutex_init(&wlc->lock);
	i2c_set_clientdata(client, wlc);

	ret = devm_delayed_work_autocancel(wlc->dev, &wlc->state_work, idtp9222_state_work);
	if (ret)
		return ret;

	idtp9222_parse_dt(wlc);

	wlc->detached_gpio = devm_gpiod_get_optional(wlc->dev, "detached", GPIOD_IN);
	if (IS_ERR(wlc->detached_gpio))
		return dev_err_probe(wlc->dev, PTR_ERR(wlc->detached_gpio),
				     "failed to get detached GPIO\n");

	wlc->fault_gpio = devm_gpiod_get_optional(wlc->dev, "fault", GPIOD_IN);
	if (IS_ERR(wlc->fault_gpio))
		return dev_err_probe(wlc->dev, PTR_ERR(wlc->fault_gpio),
				     "failed to get fault GPIO\n");

	wlc->disable_gpio = devm_gpiod_get_optional(wlc->dev, "disable", GPIOD_OUT_LOW);
	if (IS_ERR(wlc->disable_gpio))
		return dev_err_probe(wlc->dev, PTR_ERR(wlc->disable_gpio),
				     "failed to get disable GPIO\n");

	psy_cfg.drv_data = wlc;
	psy_cfg.fwnode = dev_fwnode(wlc->dev);

	wlc->psy = devm_power_supply_register(wlc->dev, &idtp9222_psy_desc, &psy_cfg);
	if (IS_ERR(wlc->psy))
		return dev_err_probe(wlc->dev, PTR_ERR(wlc->psy),
				     "failed to register wireless power supply\n");

	if (wlc->detached_gpio) {
		irq = gpiod_to_irq(wlc->detached_gpio);
		if (irq >= 0) {
			wlc->detached_irq = irq;
			ret = devm_request_threaded_irq(wlc->dev, irq, NULL,
							idtp9222_detached_irq,
							IRQF_TRIGGER_RISING |
							IRQF_TRIGGER_FALLING |
							IRQF_ONESHOT,
							"idtp9222-detached", wlc);
			if (ret)
				return dev_err_probe(wlc->dev, ret,
						     "failed to request detached IRQ\n");
		}
	}

	if (wlc->fault_gpio) {
		irq = gpiod_to_irq(wlc->fault_gpio);
		if (irq >= 0) {
			wlc->fault_irq = irq;
			ret = devm_request_threaded_irq(wlc->dev, irq, NULL,
							idtp9222_fault_irq,
							IRQF_TRIGGER_FALLING |
							IRQF_ONESHOT,
							"idtp9222-fault", wlc);
			if (ret)
				return dev_err_probe(wlc->dev, ret,
						     "failed to request fault IRQ\n");
		}
	}

	device_init_wakeup(wlc->dev, true);
	idtp9222_update_state(wlc);
	return 0;
}

static int __maybe_unused idtp9222_suspend(struct device *dev)
{
	struct idtp9222_chg *wlc = dev_get_drvdata(dev);

	if (device_may_wakeup(dev)) {
		if (wlc->detached_irq > 0)
			enable_irq_wake(wlc->detached_irq);
		if (wlc->fault_irq > 0)
			enable_irq_wake(wlc->fault_irq);
	}
	return 0;
}

static int __maybe_unused idtp9222_resume(struct device *dev)
{
	struct idtp9222_chg *wlc = dev_get_drvdata(dev);

	if (device_may_wakeup(dev)) {
		if (wlc->detached_irq > 0)
			disable_irq_wake(wlc->detached_irq);
		if (wlc->fault_irq > 0)
			disable_irq_wake(wlc->fault_irq);
	}
	mod_delayed_work(system_dfl_wq, &wlc->state_work, msecs_to_jiffies(100));
	return 0;
}

static SIMPLE_DEV_PM_OPS(idtp9222_pm_ops, idtp9222_suspend, idtp9222_resume);

static const struct of_device_id idtp9222_of_match[] = {
	{ .compatible = "idt,p9222-charger" },
	{ }
};
MODULE_DEVICE_TABLE(of, idtp9222_of_match);

static const struct i2c_device_id idtp9222_id_table[] = {
	{ IDTP9222_DRV_NAME, 0 },
	{ }
};
MODULE_DEVICE_TABLE(i2c, idtp9222_id_table);

static struct i2c_driver idtp9222_driver = {
	.driver = {
		.name = IDTP9222_DRV_NAME,
		.of_match_table = idtp9222_of_match,
		.pm = &idtp9222_pm_ops,
	},
	.probe = idtp9222_probe,
	.id_table = idtp9222_id_table,
};
module_i2c_driver(idtp9222_driver);

MODULE_DESCRIPTION("IDT P9222 Qi wireless power receiver driver");
MODULE_LICENSE("GPL");
