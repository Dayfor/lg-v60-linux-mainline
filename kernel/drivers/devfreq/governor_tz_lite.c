// SPDX-License-Identifier: GPL-2.0-only
/*
 * tz-lite: Lightweight Adreno GPU devfreq governor with fast ramp-up
 * and hysteresis for Qualcomm SM8250 (LG V60 timelm).
 */
#include <linux/errno.h>
#include <linux/module.h>
#include <linux/slab.h>
#include <linux/devfreq.h>
#include <linux/devfreq-governor.h>
#include <linux/math64.h>


#define TZ_LITE_UP_THRESHOLD		75
#define TZ_LITE_MAX_THRESHOLD		92
#define TZ_LITE_DOWN_THRESHOLD		42
#define TZ_LITE_DOWN_HYSTERESIS		3
#define TZ_LITE_FLOOR_FREQ		150000000UL

struct tz_lite_data {
	unsigned int down_count;
	unsigned int orig_polling_ms;
};

static int devfreq_tz_lite_func(struct devfreq *df, unsigned long *freq)
{
	struct devfreq_dev_status *stat;
	struct tz_lite_data *priv = df->data;
	unsigned long busy_pct;
	int err;

	err = devfreq_update_stats(df);
	if (err)
		return err;

	stat = &df->last_status;
	if (!stat->total_time) {
		*freq = max(stat->current_frequency, TZ_LITE_FLOOR_FREQ);
		return 0;
	}

	busy_pct = div64_u64((u64)stat->busy_time * 100ULL, stat->total_time);

	if (busy_pct >= TZ_LITE_MAX_THRESHOLD) {
		priv->down_count = 0;
		*freq = df->scaling_max_freq ? df->scaling_max_freq : ULONG_MAX;
		return 0;
	}

	if (busy_pct >= TZ_LITE_UP_THRESHOLD) {
		priv->down_count = 0;
		/* Jump ~30% above proportional target to absorb frame spikes */
		*freq = div64_u64((u64)stat->current_frequency * busy_pct * 130ULL, 10000ULL);
		if (*freq <= stat->current_frequency)
			*freq = stat->current_frequency + 80000000UL;
		return 0;
	}

	if (busy_pct < TZ_LITE_DOWN_THRESHOLD) {
		priv->down_count++;
		if (priv->down_count >= TZ_LITE_DOWN_HYSTERESIS) {
			priv->down_count = 0;
			*freq = div64_u64((u64)stat->current_frequency * 85ULL, 100ULL);
			if (*freq < TZ_LITE_FLOOR_FREQ)
				*freq = TZ_LITE_FLOOR_FREQ;
			return 0;
		}
	} else {
		priv->down_count = 0;
	}

	*freq = stat->current_frequency;
	return 0;
}

static int devfreq_tz_lite_handler(struct devfreq *df, unsigned int event, void *data)
{
	struct tz_lite_data *priv;

	switch (event) {
	case DEVFREQ_GOV_START:
		priv = kzalloc(sizeof(*priv), GFP_KERNEL);
		if (!priv)
			return -ENOMEM;
		priv->orig_polling_ms = df->profile->polling_ms;
		df->data = priv;
		if (!df->profile->polling_ms)
			df->profile->polling_ms = 30;
		devfreq_monitor_start(df);
		break;
	case DEVFREQ_GOV_STOP:
		devfreq_monitor_stop(df);
		priv = df->data;
		if (priv)
			df->profile->polling_ms = priv->orig_polling_ms;
		kfree(df->data);
		df->data = NULL;
		break;
	case DEVFREQ_GOV_UPDATE_INTERVAL:
		devfreq_update_interval(df, (unsigned int *)data);
		break;
	case DEVFREQ_GOV_SUSPEND:
		devfreq_monitor_suspend(df);
		break;
	case DEVFREQ_GOV_RESUME:
		devfreq_monitor_resume(df);
		break;
	}
	return 0;
}

static struct devfreq_governor devfreq_tz_lite = {
	.name = "tz-lite",
	.get_target_freq = devfreq_tz_lite_func,
	.event_handler = devfreq_tz_lite_handler,
};

static int __init devfreq_tz_lite_init(void)
{
	return devfreq_add_governor(&devfreq_tz_lite);
}
subsys_initcall(devfreq_tz_lite_init);

static void __exit devfreq_tz_lite_exit(void)
{
	devfreq_remove_governor(&devfreq_tz_lite);
}
module_exit(devfreq_tz_lite_exit);

MODULE_LICENSE("GPL v2");
MODULE_DESCRIPTION("Lightweight fast-ramping devfreq governor for Adreno GPU");
