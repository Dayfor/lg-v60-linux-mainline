// SPDX-License-Identifier: GPL-2.0-only
/*
 * Adreno TZ GPU devfreq governor for Qualcomm SM8250 (LG V60 timelm)
 * Uses TrustZone DCVS SCM calls when accepted by firmware, with automatic
 * fallback to TZ-Lite Plus (asymmetric hysteresis, adrenoboost & safe module_param tunables).
 */

#include <linux/errno.h>
#include <linux/module.h>
#include <linux/moduleparam.h>
#include <linux/devfreq.h>
#include <linux/devfreq-governor.h>
#include <linux/math64.h>
#include <linux/slab.h>
#include <linux/pm_opp.h>
#include <linux/firmware/qcom/qcom_scm.h>

#define TZ_INIT_ID		0x01
#define TZ_UPDATE_ID		0x02
#define TZ_RESET_ID		0x03

/* Safe runtime tunables exposed under /sys/module/governor_msm_adreno_tz/parameters/ */
static unsigned int up_threshold = 78;
module_param(up_threshold, uint, 0644);
MODULE_PARM_DESC(up_threshold, "GPU busy % to step frequency up (default 78)");

static unsigned int up_max_threshold = 92;
module_param(up_max_threshold, uint, 0644);
MODULE_PARM_DESC(up_max_threshold, "GPU busy % to jump to max_freq (default 92)");

static unsigned int down_threshold = 48;
module_param(down_threshold, uint, 0644);
MODULE_PARM_DESC(down_threshold, "GPU busy % below which hysteresis counts down (default 48)");

static unsigned int down_hysteresis = 3;
module_param(down_hysteresis, uint, 0644);
MODULE_PARM_DESC(down_hysteresis, "Consecutive idle samples before stepping down (default 3)");

static unsigned int adrenoboost = 1;
module_param(adrenoboost, uint, 0644);
MODULE_PARM_DESC(adrenoboost, "Boost aggressiveness 0..3 (0=off, 1=+1 OPP, 2=+2 OPPs, 3=max)");

struct msm_adreno_tz_data {
	bool tz_supported;
	unsigned int down_count;
	unsigned int freq_table_khz[16];
	unsigned int num_freqs;
};

static void tz_build_opp_table(struct devfreq *df, struct msm_adreno_tz_data *priv)
{
	unsigned long freq = 0;
	struct dev_pm_opp *opp;
	unsigned int count = 0;

	while (count < ARRAY_SIZE(priv->freq_table_khz)) {
		opp = dev_pm_opp_find_freq_ceil(df->dev.parent, &freq);
		if (IS_ERR(opp))
			break;
		dev_pm_opp_put(opp);
		/* Store descending in kHz as expected by TZ DCVS */
		priv->freq_table_khz[count++] = (unsigned int)(freq / 1000UL);
		freq++;
	}
	/* Reverse to descending order */
	for (unsigned int i = 0; i < count / 2; i++) {
		unsigned int tmp = priv->freq_table_khz[i];
		priv->freq_table_khz[i] = priv->freq_table_khz[count - 1 - i];
		priv->freq_table_khz[count - 1 - i] = tmp;
	}
	priv->num_freqs = count;
}

static int tz_get_target_freq(struct devfreq *df, unsigned long *freq)
{
	struct devfreq_dev_status *stat;
	struct msm_adreno_tz_data *priv = df->data;
	unsigned long max_freq = df->scaling_max_freq ? df->scaling_max_freq : ULONG_MAX;
	unsigned long min_freq = df->scaling_min_freq;
	unsigned long cur_freq;
	unsigned int up_fast = clamp(up_threshold, 30U, 99U);
	unsigned int up_max = clamp(up_max_threshold, 50U, 100U);
	unsigned int down_thres = clamp(down_threshold, 5U, 85U);
	unsigned int down_hyst = clamp(down_hysteresis, 1U, 15U);
	unsigned int boost = clamp(adrenoboost, 0U, 3U);
	u64 busy_pct = 0;
	int err;

	err = devfreq_update_stats(df);
	if (err)
		return err;

	stat = &df->last_status;
	cur_freq = stat->current_frequency ? stat->current_frequency : min_freq;

	if (stat->total_time == 0) {
		*freq = clamp(cur_freq, min_freq, max_freq);
		return 0;
	}

	if (priv && priv->tz_supported && priv->num_freqs > 0) {
		int level = 0;
		u64 next_level = 0;

		for (unsigned int i = 0; i < priv->num_freqs; i++) {
			if (priv->freq_table_khz[i] * 1000UL <= cur_freq) {
				level = i;
				break;
			}
		}
		err = qcom_scm_dcvs_call(TZ_UPDATE_ID, level,
					 (u32)(stat->total_time / 1000),
					 (u32)(stat->busy_time / 1000),
					 &next_level, NULL);
		if (!err && next_level < priv->num_freqs) {
			unsigned long target = priv->freq_table_khz[next_level] * 1000UL;
			*freq = clamp(target, min_freq, max_freq);
			return 0;
		}
		priv->tz_supported = false;
		pr_info("msm-adreno-tz: TrustZone DCVS unavailable (%d), switching to TZ-Lite Plus\n", err);
	}

	busy_pct = div64_u64(stat->busy_time * 100ULL, stat->total_time);

	unsigned int cur_idx = 0;
	if (priv && priv->num_freqs > 0) {
		cur_idx = priv->num_freqs - 1;
		for (unsigned int i = 0; i < priv->num_freqs; i++) {
			if (priv->freq_table_khz[i] * 1000UL <= cur_freq) {
				cur_idx = i;
				break;
			}
		}
	}

	if (busy_pct >= up_max || (boost >= 3 && busy_pct >= up_fast)) {
		if (priv)
			priv->down_count = 0;
		*freq = max_freq;
	} else if (busy_pct >= up_fast) {
		unsigned int step = (boost >= 2) ? 2 : 1;
		unsigned long target = cur_freq + (85000000UL * step);

		if (priv) {
			priv->down_count = 0;
			if (priv->num_freqs > 0) {
				unsigned int next_idx = (cur_idx >= step) ? (cur_idx - step) : 0;
				target = priv->freq_table_khz[next_idx] * 1000UL;
			}
		}
		*freq = clamp(target, min_freq, max_freq);
	} else if (busy_pct < down_thres) {
		if (priv) {
			priv->down_count++;
			if (priv->down_count >= down_hyst) {
				unsigned long target = min_freq;

				priv->down_count = 0;
				if (priv->num_freqs > 0) {
					unsigned int next_idx = (cur_idx + 1 < priv->num_freqs) ? (cur_idx + 1) : (priv->num_freqs - 1);
					target = priv->freq_table_khz[next_idx] * 1000UL;
				}
				*freq = clamp(target, min_freq, max_freq);
			} else {
				*freq = clamp(cur_freq, min_freq, max_freq);
			}
		} else {
			*freq = clamp(cur_freq, min_freq, max_freq);
		}
	} else {
		if (priv)
			priv->down_count = 0;
		*freq = clamp(cur_freq, min_freq, max_freq);
	}

	return 0;
}

static int tz_event_handler(struct devfreq *df, unsigned int event, void *data)
{
	struct msm_adreno_tz_data *priv = df->data;

	switch (event) {
	case DEVFREQ_GOV_START:
		priv = kzalloc(sizeof(*priv), GFP_KERNEL);
		if (!priv)
			return -ENOMEM;
		tz_build_opp_table(df, priv);
		if (priv->num_freqs > 0) {
			int ret = qcom_scm_dcvs_call(TZ_INIT_ID, priv->num_freqs, 0, 0, NULL, NULL);
			priv->tz_supported = (ret == 0);
			dev_info(df->dev.parent, "msm-adreno-tz: %s mode active (%u OPPs, boost=%u)\n",
				 priv->tz_supported ? "TrustZone SCM" : "TZ-Lite Plus",
				 priv->num_freqs, adrenoboost);
		}
		df->data = priv;
		if (df->profile->polling_ms == 0)
			df->profile->polling_ms = 30;
		devfreq_monitor_start(df);
		break;
	case DEVFREQ_GOV_STOP:
		devfreq_monitor_stop(df);
		kfree(df->data);
		df->data = NULL;
		break;
	case DEVFREQ_GOV_UPDATE_INTERVAL:
		devfreq_update_interval(df, (unsigned int *)data);
		break;
	case DEVFREQ_GOV_SUSPEND:
		if (priv && priv->tz_supported)
			qcom_scm_dcvs_call(TZ_RESET_ID, 0, 0, 0, NULL, NULL);
		devfreq_monitor_suspend(df);
		break;
	case DEVFREQ_GOV_RESUME:
		devfreq_monitor_resume(df);
		break;
	}
	return 0;
}

static struct devfreq_governor msm_adreno_tz_gov = {
	.name = "msm-adreno-tz",
	.get_target_freq = tz_get_target_freq,
	.event_handler = tz_event_handler,
};

static int __init msm_adreno_tz_init(void)
{
	return devfreq_add_governor(&msm_adreno_tz_gov);
}
subsys_initcall(msm_adreno_tz_init);

static void __exit msm_adreno_tz_exit(void)
{
	devfreq_remove_governor(&msm_adreno_tz_gov);
}
module_exit(msm_adreno_tz_exit);

MODULE_LICENSE("GPL v2");
MODULE_DESCRIPTION("Qualcomm Adreno TZ GPU devfreq governor with adrenoboost and safe module_param tunables");
