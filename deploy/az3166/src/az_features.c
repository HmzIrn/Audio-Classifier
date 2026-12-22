/*
 * az_features.c - streaming 63-feature extraction for the AZ3166.
 *
 * Memory plan (option 1 in the deployment notes): the 3 s capture stays as
 * 48000 int16 samples (96 KB). Frames are converted to float32 on the fly,
 * filtered sample by sample (state carried across frames), and only a
 * 1024-sample ring of filtered samples is kept. Nothing else is stored per
 * frame: every statistic is a running mean and variance (Welford), and the
 * delta-MFCC only needs a 5-frame ring.
 */

#include <math.h>
#include <string.h>

#include "az_dsp.h"
#include "az_features.h"

#define AZ_RING_LEN    1024u                       /* > pitch frame 640 */
#define AZ_BLOCK       AZ_PITCH_FRAME_LEN          /* samples per chunk    */
#define AZ_DELTA_RING  (2 * AZ_DELTA_WINDOW + 1)   /* 5 frames             */
#define AZ_N_HALF      (AZ_PITCH_NFFT / 2)         /* 1024                 */

/* Welford running statistics: numerically stable online mean and variance. */
typedef struct {
    uint32_t n;
    double mean[AZ_N_MFCC];
    double m2[AZ_N_MFCC];
} az_stats13;

typedef struct {
    uint32_t n;
    double mean;
    double m2;
} az_stats1;

typedef struct {
    const int16_t *pcm;
    uint32_t n_samples;
    float mean_counts;      /* mean of the int16 samples                  */
    float inv_scale;        /* 1 / peak (input normalized to [-1, 1])      */

    uint32_t produced;      /* filtered samples written to the ring       */
    az_biquad bp;

    float stage[AZ_BLOCK];  /* int16 -> float conversion buffer           */
    float filt[AZ_BLOCK];   /* filter output for the same block           */
    float ring[AZ_RING_LEN];

    float frame[AZ_FRAME_LEN];
    float fft_in[AZ_NFFT];
    float fft_out[AZ_NFFT];
    float power[AZ_N_BINS];
    float mel[AZ_N_MELS];
    float mfcc[AZ_N_MFCC];
    float delta[AZ_N_MFCC];
    float mfcc_ring[AZ_DELTA_RING][AZ_N_MFCC];
    uint32_t frames_added;

    float pframe[AZ_PITCH_FRAME_LEN];
    float pfft_in[AZ_PITCH_NFFT];    /* also reused as the power buffer   */
    float pfft_out[AZ_PITCH_NFFT];
    float ptime[AZ_PITCH_NFFT];
    float nacf[AZ_PITCH_FRAME_LEN];

    az_stats13 mfcc_st;
    az_stats13 dmfcc_st;
    az_stats1 zcr_st;
    az_stats1 rms_st;
    az_stats1 logE_st;
    az_stats1 cent_st;
    az_stats1 f0_st;
    uint32_t voiced_count;

    /* Second-pass active-frame gate (see deploy_features.m).  The first
     * pass stores per-frame log10 energy; after finding the maximum, frames
     * more than AZ_ACTIVE_GATE_DB below it are marked active. */
    float frame_loge[AZ_N_FRAMES];
    uint8_t active[AZ_N_FRAMES];
    uint32_t active_count;
    uint32_t pitch_active_count;
} az_extractor;

static az_extractor s_ext;
static int s_lag_min;
static int s_lag_max;

/* ------------------------------------------------------------------------ */
/* Welford statistics                                                       */
/* ------------------------------------------------------------------------ */

static void stats1_add(az_stats1 *s, double v)
{
    double d;
    s->n++;
    d = v - s->mean;
    s->mean += d / (double)s->n;
    s->m2 += d * (v - s->mean);
}

static double stats1_mean(const az_stats1 *s)
{
    return (s->n > 0) ? s->mean : 0.0;
}

static double stats1_std(const az_stats1 *s)
{
    return (s->n > 1) ? sqrt(s->m2 / (double)(s->n - 1)) : 0.0;
}

static void stats13_add(az_stats13 *s, const float *v)
{
    int i;
    s->n++;
    for (i = 0; i < AZ_N_MFCC; i++) {
        double d = (double)v[i] - s->mean[i];
        s->mean[i] += d / (double)s->n;
        s->m2[i] += d * ((double)v[i] - s->mean[i]);
    }
}

static double stats13_mean(const az_stats13 *s, int i)
{
    return (s->n > 0) ? s->mean[i] : 0.0;
}

static double stats13_std(const az_stats13 *s, int i)
{
    return (s->n > 1) ? sqrt(s->m2[i] / (double)(s->n - 1)) : 0.0;
}

/* ------------------------------------------------------------------------ */
/* Capture streaming                                                        */
/* ------------------------------------------------------------------------ */

static float ring_get(const az_extractor *e, uint32_t idx)
{
    return e->ring[idx & (AZ_RING_LEN - 1)];
}

/* Convert and filter samples until e->produced reaches target. */
static void stream_samples(az_extractor *e, uint32_t target)
{
    uint32_t i;

    if (target > e->n_samples) {
        target = e->n_samples;
    }
    while (e->produced < target) {
        uint32_t batch = target - e->produced;
        if (batch > AZ_BLOCK) {
            batch = AZ_BLOCK;
        }
        for (i = 0; i < batch; i++) {
            uint32_t idx = e->produced + i;
            e->stage[i] = ((float)e->pcm[idx] - e->mean_counts) * e->inv_scale;
        }
        az_biquad_process_block(&e->bp, e->stage, e->filt, batch);
        for (i = 0; i < batch; i++) {
            uint32_t idx = e->produced + i;
            e->ring[idx & (AZ_RING_LEN - 1)] = e->filt[i];
        }
        e->produced += batch;
    }
}

/* ------------------------------------------------------------------------ */
/* MFCC and frame statistics                                                */
/* ------------------------------------------------------------------------ */

static void delta_for(az_extractor *e, uint32_t j)
{
    uint32_t last = e->frames_added - 1;
    uint32_t i;
    int n;
    const float *f[5];
    const float den = 10.0f;      /* 2 * (1^2 + 2^2), the delta denominator */

    /* Frames j-2 .. j+2, clamped to the first and last frame (MATLAB repeats
     * the edge frame when it pads the cepstra). */
    f[0] = e->mfcc_ring[(j >= 2 ? j - 2 : 0) % AZ_DELTA_RING];
    f[1] = e->mfcc_ring[(j >= 1 ? j - 1 : 0) % AZ_DELTA_RING];
    f[2] = e->mfcc_ring[j % AZ_DELTA_RING];
    f[3] = e->mfcc_ring[(j + 1 > last ? last : j + 1) % AZ_DELTA_RING];
    f[4] = e->mfcc_ring[(j + 2 > last ? last : j + 2) % AZ_DELTA_RING];

    for (i = 0; i < AZ_N_MFCC; i++) {
        float acc = 0.0f;
        for (n = 1; n <= 2; n++) {
            acc += (float)n * (f[2 + n][i] - f[2 - n][i]);
        }
        e->delta[i] = acc / den;
    }
    if (e->active[j]) {
        stats13_add(&e->dmfcc_st, e->delta);
    }
}

static void process_mfcc_frame(az_extractor *e, uint32_t start)
{
    uint32_t i, k;
    int b;
    float zcr = 0.0f;
    float sumsq = 0.0f;
    int prev_sign = 0;
    int crossings = 0;
    float num = 0.0f, den = 0.0f;
    int active = (int)e->active[e->frames_added];
    float logE = e->frame_loge[e->frames_added];

    /* Raw frame: ZCR, RMS and log energy use the un-windowed samples. */
    for (i = 0; i < AZ_FRAME_LEN; i++) {
        float v = ring_get(e, start + i);
        e->frame[i] = v;
        sumsq += v * v;
        if (fabsf(v) >= AZ_ZCR_THRESHOLD) {
            int sgn = (v > 0.0f) ? 1 : -1;
            if (prev_sign != 0 && sgn != prev_sign) {
                crossings++;
            }
            prev_sign = sgn;
        }
    }
    zcr = (float)crossings / (float)AZ_FRAME_LEN;

    /* One 512-point real FFT of the windowed frame, shared by the MFCC path
     * and the spectral centroid. */
    for (i = 0; i < AZ_NFFT; i++) {
        e->fft_in[i] = (i < AZ_FRAME_LEN) ? e->frame[i] * az_hamming[i] : 0.0f;
    }
    az_rfft_f32(e->fft_in, e->fft_out, AZ_NFFT);

    e->power[0] = e->fft_out[0] * e->fft_out[0];
    e->power[AZ_N_BINS - 1] = e->fft_out[1] * e->fft_out[1];
    for (k = 1; k < AZ_N_BINS - 1; k++) {
        float re = e->fft_out[2 * k];
        float im = e->fft_out[2 * k + 1];
        e->power[k] = re * re + im * im;
    }

    for (k = 0; k < AZ_N_BINS; k++) {
        float f_hz = (float)k * (float)AZ_FS / (float)AZ_NFFT;
        num += f_hz * e->power[k];
        den += e->power[k];
    }

    /* Mel energies, natural log, then DCT-II c1..c13. */
    for (b = 0; b < AZ_N_MELS; b++) {
        uint16_t st = az_mel_start[b];
        uint16_t len = az_mel_len[b];
        uint16_t off = az_mel_off[b];
        float acc = 0.0f;
        for (k = 0; k < len; k++) {
            acc += az_mel_weights[off + k] * e->power[st + k];
        }
        e->mel[b] = logf(acc + AZ_EPS);
    }
    for (b = 0; b < AZ_N_MFCC; b++) {
        float acc = 0.0f;
        for (k = 0; k < AZ_N_MELS; k++) {
            acc += az_dct[b][k] * e->mel[k];
        }
        e->mfcc[b] = acc;
    }

    if (active) {
        stats13_add(&e->mfcc_st, e->mfcc);
        stats1_add(&e->zcr_st, (double)zcr);
        stats1_add(&e->rms_st, (double)sqrtf(sumsq / (float)AZ_FRAME_LEN));
        stats1_add(&e->logE_st, (double)logE);
        stats1_add(&e->cent_st, (den > 0.0f) ? (double)(num / den) : 0.0);
    }

    memcpy(e->mfcc_ring[e->frames_added % AZ_DELTA_RING], e->mfcc,
           sizeof(e->mfcc));
    e->frames_added++;

    if (e->frames_added >= 3) {
        delta_for(e, e->frames_added - 3);
    }
}

/* ------------------------------------------------------------------------ */
/* Pitch                                                                    */
/* ------------------------------------------------------------------------ */

/* Power of bin k from a packed real spectrum of n points. */
static float packed_power(const float *packed, int k, int n)
{
    float re, im;
    if (k == 0) {
        return packed[0] * packed[0];
    }
    if (k == n / 2) {
        return packed[1] * packed[1];
    }
    re = packed[2 * k];
    im = packed[2 * k + 1];
    return re * re + im * im;
}

static void process_pitch_frame(az_extractor *e, uint32_t start)
{
    uint32_t i;
    int k, l;
    float mean = 0.0f, sumsq = 0.0f, lag0;
    float total = 0.0f, near_energy = 0.0f, peak_power = -1.0f;
    float peak_hz = 0.0f;
    float peak_value;
    int peak_bin = 0;
    int above;
    int lag;
    float L;
    int active = (int)e->active[e->frames_added - 1];

    if (active) {
        e->pitch_active_count++;
    }

    for (i = 0; i < AZ_PITCH_FRAME_LEN; i++) {
        e->pframe[i] = ring_get(e, start + i);
        mean += e->pframe[i];
    }
    mean /= (float)AZ_PITCH_FRAME_LEN;
    for (i = 0; i < AZ_PITCH_FRAME_LEN; i++) {
        e->pframe[i] -= mean;
        sumsq += e->pframe[i] * e->pframe[i];
    }

    /* FFT of the 640-sample frame, zero-padded to 2048. */
    for (i = 0; i < AZ_PITCH_NFFT; i++) {
        e->pfft_in[i] = (i < AZ_PITCH_FRAME_LEN) ? e->pframe[i] : 0.0f;
    }
    az_rfft_f32(e->pfft_in, e->pfft_out, AZ_PITCH_NFFT);

    /* Tone-above-range guard: energy around one line above f0_max_hz. */
    for (k = 0; k <= AZ_N_HALF; k++) {
        float p = packed_power(e->pfft_out, k, AZ_PITCH_NFFT);
        total += p;
        if (p > peak_power) {
            peak_power = p;
            peak_bin = k;
        }
    }
    peak_hz = (float)peak_bin * (float)AZ_FS / (float)AZ_PITCH_NFFT;
    for (k = 0; k <= AZ_N_HALF; k++) {
        float f_hz = (float)k * (float)AZ_FS / (float)AZ_PITCH_NFFT;
        if (fabsf(f_hz - peak_hz) <= (float)AZ_PITCH_TONE_BW_HZ) {
            near_energy += packed_power(e->pfft_out, k, AZ_PITCH_NFFT);
        }
    }
    if (total <= 0.0f) {
        total = 1.0f;
    }
    above = (peak_hz > (float)AZ_F0_MAX_HZ)
         && (near_energy / total > AZ_PITCH_TONE_FRACTION);

    /* Autocorrelation by the Wiener-Khinchin theorem: inverse FFT of the
     * power spectrum. Build the packed power spectrum first. */
    e->pfft_in[0] = e->pfft_out[0] * e->pfft_out[0];
    e->pfft_in[1] = e->pfft_out[1] * e->pfft_out[1];
    for (k = 1; k < AZ_N_HALF; k++) {
        float re = e->pfft_out[2 * k];
        float im = e->pfft_out[2 * k + 1];
        e->pfft_in[2 * k] = re * re + im * im;
        e->pfft_in[2 * k + 1] = 0.0f;
    }
    az_irfft_power_f32(e->pfft_in, e->ptime, AZ_PITCH_NFFT);

    lag0 = e->ptime[0];
    if (lag0 == 0.0f) {
        lag0 = 1.0f;
    }
    for (l = 0; l < (int)AZ_PITCH_FRAME_LEN; l++) {
        e->nacf[l] = e->ptime[l] / lag0;
    }

    /* Peak search over the lags that correspond to 60..500 Hz. */
    peak_value = e->nacf[s_lag_min];
    lag = s_lag_min;
    for (l = s_lag_min + 1; l <= s_lag_max; l++) {
        if (e->nacf[l] > peak_value) {
            peak_value = e->nacf[l];
            lag = l;
        }
    }

    if (sqrtf(sumsq / (float)AZ_PITCH_FRAME_LEN) <= AZ_VOICING_RMS_THRESHOLD
            || above || peak_value < AZ_VOICING_ACF_THRESHOLD) {
        return;
    }

    /* A peak at the shortest lag means the true period may be shorter than
     * the search range: reject it when the correlation just below the range
     * is higher (a pure 600 Hz tone, for example). */
    if (lag == s_lag_min && s_lag_min > 1
            && e->nacf[s_lag_min - 1] >= e->nacf[s_lag_min]) {
        return;
    }

    L = (float)lag;

    /* Octave check: take the half lag when it correlates nearly as well. */
    while (L / 2.0f >= (float)s_lag_min) {
        int half = (int)lroundf(L / 2.0f);
        if (e->nacf[half] >= AZ_PITCH_OCTAVE_RATIO * e->nacf[lag]) {
            L = (float)half;
            lag = half;
        } else {
            break;
        }
    }

    /* Parabolic interpolation between the three samples around the peak. */
    if (lag > s_lag_min && lag < s_lag_max) {
        float a = e->nacf[lag - 1];
        float b = e->nacf[lag];
        float c = e->nacf[lag + 1];
        float d = a - 2.0f * b + c;
        if (fabsf(d) > AZ_EPS) {
            float off = 0.5f * (a - c) / d;
            if (fabsf(off) <= 0.5f) {
                L = L + off;
            }
        }
    }

    if (active) {
        stats1_add(&e->f0_st, (double)((float)AZ_FS / L));
        e->voiced_count++;
    }
}

/* ------------------------------------------------------------------------ */
/* Active-frame gate (first, energy-only pass)                              */
/* ------------------------------------------------------------------------ */

static void compute_active_frames(az_extractor *e)
{
    uint32_t f, i;
    uint32_t max_idx = 0;
    uint32_t count = 0;
    float max_loge = 0.0f;
    float thr;

    e->produced = 0;
    e->frames_added = 0;
    az_biquad_reset(&e->bp);

    for (f = 0; f < AZ_N_FRAMES; f++) {
        uint32_t start = f * AZ_HOP_LEN;
        float sumsq = 0.0f;
        float loge;
        stream_samples(e, start + AZ_FRAME_LEN);
        for (i = 0; i < AZ_FRAME_LEN; i++) {
            float v = ring_get(e, start + i);
            sumsq += v * v;
        }
        loge = log10f(sumsq + AZ_EPS);
        e->frame_loge[f] = loge;
        if (f == 0 || loge > max_loge) {
            max_loge = loge;
            max_idx = f;
        }
    }

    thr = max_loge - (float)AZ_ACTIVE_GATE_DB / 10.0f;
    for (f = 0; f < AZ_N_FRAMES; f++) {
        e->active[f] = (e->frame_loge[f] > thr) ? 1u : 0u;
        count += e->active[f];
    }
    if (count < (uint32_t)AZ_ACTIVE_MIN_FRAMES) {
        memset(e->active, 0, sizeof(e->active));
        e->active[max_idx] = 1u;
        count = 1;
    }
    e->active_count = count;
}

/* ------------------------------------------------------------------------ */
/* Public API                                                               */
/* ------------------------------------------------------------------------ */

void az_features_init(void)
{
    az_fft_init();
    s_lag_min = (int)ceilf((float)AZ_FS / (float)AZ_F0_MAX_HZ);   /* 32  */
    s_lag_max = (int)floorf((float)AZ_FS / (float)AZ_F0_MIN_HZ);  /* 266 */
    az_biquad_init(&s_ext.bp, az_sos, AZ_BQ_SECTIONS, az_sos_gain);
}

int az_features_extract(const int16_t *pcm, uint32_t n_samples,
                        float out[AZ_N_FEATURES])
{
    az_extractor *e = &s_ext;
    uint32_t f;
    int64_t sum = 0;
    double peak = 0.0;
    uint32_t i;

    if (pcm == NULL || out == NULL || n_samples < AZ_PITCH_FRAME_LEN) {
        return 0;
    }

    memset(&e->mfcc_st, 0, sizeof(e->mfcc_st));
    memset(&e->dmfcc_st, 0, sizeof(e->dmfcc_st));
    memset(&e->zcr_st, 0, sizeof(e->zcr_st));
    memset(&e->rms_st, 0, sizeof(e->rms_st));
    memset(&e->logE_st, 0, sizeof(e->logE_st));
    memset(&e->cent_st, 0, sizeof(e->cent_st));
    memset(&e->f0_st, 0, sizeof(e->f0_st));
    e->voiced_count = 0;
    e->pitch_active_count = 0;
    e->frames_added = 0;
    e->produced = 0;
    e->pcm = pcm;
    e->n_samples = n_samples;

    /* DC removal and peak normalization, in the same order as
     * deploy/matlab/deploy_features.m: work on int16 counts, scale once to
     * [-1, 1]. Dividing by 32768 as well would put the frame RMS below
     * AZ_VOICING_RMS_THRESHOLD and zero out the pitch features. */
    for (i = 0; i < n_samples; i++) {
        sum += (int64_t)pcm[i];
    }
    e->mean_counts = (float)((double)sum / (double)n_samples);
    for (i = 0; i < n_samples; i++) {
        double d = (double)pcm[i] - (double)e->mean_counts;
        if (fabs(d) > peak) {
            peak = fabs(d);
        }
    }
    e->inv_scale = (peak > 0.0) ? (float)(1.0 / peak) : 0.0f;

    /* First pass: frame energies and active mask. */
    compute_active_frames(e);

    /* Second pass: full feature extraction on the active frames. */
    e->produced = 0;
    e->frames_added = 0;
    az_biquad_reset(&e->bp);

    for (f = 0; f < AZ_N_FRAMES; f++) {
        uint32_t start = f * AZ_HOP_LEN;
        stream_samples(e, start + AZ_PITCH_FRAME_LEN);
        process_mfcc_frame(e, start);
        if (f < AZ_N_PITCH_FRAMES) {
            process_pitch_frame(e, start);
        }
    }
    stream_samples(e, n_samples);

    /* Tail of the delta-MFCC: the last two frames still need their slope. */
    delta_for(e, AZ_N_FRAMES - 2);
    delta_for(e, AZ_N_FRAMES - 1);

    /* Assemble the 63 features in the fixed DECISIONS.md order. */
    for (i = 0; i < AZ_N_MFCC; i++) {
        out[0 + i] = (float)stats13_mean(&e->mfcc_st, (int)i);
        out[13 + i] = (float)stats13_std(&e->mfcc_st, (int)i);
        out[26 + i] = (float)stats13_mean(&e->dmfcc_st, (int)i);
        out[39 + i] = (float)stats13_std(&e->dmfcc_st, (int)i);
    }
    out[52] = (float)stats1_mean(&e->zcr_st);
    out[53] = (float)stats1_std(&e->zcr_st);
    out[54] = (float)stats1_mean(&e->rms_st);
    out[55] = (float)stats1_std(&e->rms_st);
    out[56] = (float)stats1_mean(&e->logE_st);
    out[57] = (float)stats1_std(&e->logE_st);
    out[58] = (float)stats1_mean(&e->cent_st);
    out[59] = (float)stats1_std(&e->cent_st);
    out[60] = (float)stats1_mean(&e->f0_st);
    out[61] = (float)stats1_std(&e->f0_st);
    out[62] = (e->pitch_active_count > 0)
            ? (float)e->voiced_count / (float)e->pitch_active_count
            : 0.0f;
    return 1;
}
