/*
 * az_dsp_portable.c - plain C biquad and FFT, used on the host.
 *
 * The biquad is direct form I with the same difference equation as MATLAB
 * sosfilt (y[n] = b0 x[n] + b1 x[n-1] + b2 x[n-2] - a1 y[n-1] - a2 y[n-2]),
 * so the exported coefficients are used unchanged.
 *
 * The FFT is an iterative radix-2 decimation-in-time transform with bit
 * reversal. Only 512 and 2048 points are used, both powers of two.
 */

#include <math.h>
#include <string.h>

#include "az_dsp.h"

/* ------------------------------------------------------------------------ */
/* Biquad                                                                   */
/* ------------------------------------------------------------------------ */

void az_biquad_init(az_biquad *bq, const float (*sos)[5], uint8_t nsections,
                    float gain)
{
    uint8_t s;
    int k;

    if (nsections > AZ_MAX_SECTIONS) {
        nsections = AZ_MAX_SECTIONS;
    }
    bq->nsections = nsections;
    bq->gain = gain;
    for (s = 0; s < nsections; s++) {
        for (k = 0; k < 5; k++) {
            bq->sos[s][k] = sos[s][k];
        }
    }
    az_biquad_reset(bq);
}

void az_biquad_reset(az_biquad *bq)
{
    memset(bq->state, 0, sizeof(bq->state));
#ifdef AZ_HAVE_CMSIS_DSP
    memset(bq->cmsis_state, 0, sizeof(bq->cmsis_state));
#endif
}

void az_biquad_process_block(az_biquad *bq, const float *in, float *out,
                             uint32_t n)
{
    uint32_t i;
    uint8_t s;

    for (i = 0; i < n; i++) {
        float x = in[i];
        for (s = 0; s < bq->nsections; s++) {
            const float *c = bq->sos[s];
            float *st = bq->state[s];
            float y = c[0] * x + c[1] * st[0] + c[2] * st[1]
                    - c[3] * st[2] - c[4] * st[3];
            st[1] = st[0];
            st[0] = x;
            st[3] = st[2];
            st[2] = y;
            x = y;
        }
        out[i] = x * bq->gain;
    }
}

/* ------------------------------------------------------------------------ */
/* FFT                                                                      */
/* ------------------------------------------------------------------------ */

static void bit_reverse(float *re, float *im, uint32_t n)
{
    uint32_t i, j = 0, bit;
    for (i = 1; i < n; i++) {
        bit = n >> 1;
        while (j & bit) {
            j ^= bit;
            bit >>= 1;
        }
        j ^= bit;
        if (i < j) {
            float t = re[i];
            re[i] = re[j];
            re[j] = t;
            t = im[i];
            im[i] = im[j];
            im[j] = t;
        }
    }
}

static void fft_complex(float *re, float *im, uint32_t n, int inverse)
{
    uint32_t len, i, j, half;
    float sign = inverse ? 1.0f : -1.0f;

    bit_reverse(re, im, n);

    for (len = 2; len <= n; len <<= 1) {
        double ang = sign * 2.0 * 3.14159265358979323846 / (double)len;
        float wr = (float)cos(ang);
        float wi = (float)sin(ang);
        half = len >> 1;
        for (i = 0; i < n; i += len) {
            float cr = 1.0f, ci = 0.0f;
            for (j = 0; j < half; j++) {
                uint32_t a = i + j;
                uint32_t b = a + half;
                float tr = re[b] * cr - im[b] * ci;
                float ti = re[b] * ci + im[b] * cr;
                float nr, ni, ncr;
                re[b] = re[a] - tr;
                im[b] = im[a] - ti;
                nr = re[a] + tr;
                ni = im[a] + ti;
                re[a] = nr;
                im[a] = ni;
                /* advance the twiddle factor */
                ncr = cr * wr - ci * wi;
                ci = cr * wi + ci * wr;
                cr = ncr;
            }
        }
    }
}

void az_fft_init(void)
{
    /* nothing to prepare for the portable implementation */
}

void az_rfft_f32(const float *in, float *out, uint32_t n)
{
    static float re[2048];
    static float im[2048];
    uint32_t k;

    for (k = 0; k < n; k++) {
        re[k] = in[k];
        im[k] = 0.0f;
    }
    fft_complex(re, im, n, 0);

    out[0] = re[0];
    out[1] = re[n / 2];
    for (k = 1; k < n / 2; k++) {
        out[2 * k] = re[k];
        out[2 * k + 1] = im[k];
    }
}

void az_irfft_power_f32(const float *in_packed, float *out, uint32_t n)
{
    static float re[2048];
    static float im[2048];
    uint32_t k;
    float scale = 1.0f / (float)n;

    re[0] = in_packed[0];
    im[0] = 0.0f;
    re[n / 2] = in_packed[1];
    im[n / 2] = 0.0f;
    for (k = 1; k < n / 2; k++) {
        re[k] = in_packed[2 * k];
        im[k] = in_packed[2 * k + 1];
        re[n - k] = in_packed[2 * k];
        im[n - k] = -in_packed[2 * k + 1];
    }

    fft_complex(re, im, n, 1);
    for (k = 0; k < n; k++) {
        out[k] = re[k] * scale;
    }
}

/* ------------------------------------------------------------------------ */
/* Start-up check                                                           */
/* ------------------------------------------------------------------------ */

int az_dsp_selftest(void)
{
    /* One section, chosen so that y[1] depends on the a coefficients. */
    static const float sos[1][5] = {
        {1.0f, 0.5f, 0.25f, -0.4f, 0.10f}
    };
    az_biquad bq;
    float in[6] = {1.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f};
    float out[6];
    float ref[6];
    float x1 = 0.0f, x2 = 0.0f, y1 = 0.0f, y2 = 0.0f;
    int i;

    /* y[n] = x[n] + 0.5 x[n-1] + 0.25 x[n-2] + 0.4 y[n-1] - 0.1 y[n-2] */
    for (i = 0; i < 6; i++) {
        float y = in[i] + 0.5f * x1 + 0.25f * x2 + 0.4f * y1 - 0.1f * y2;
        x2 = x1;
        x1 = in[i];
        y2 = y1;
        y1 = y;
        ref[i] = y;
    }

    az_biquad_init(&bq, sos, 1, 1.0f);
    az_biquad_process_block(&bq, in, out, 6);

    for (i = 0; i < 6; i++) {
        if (fabsf(out[i] - ref[i]) > 1e-5f) {
            return 0;
        }
    }
    return 1;
}
