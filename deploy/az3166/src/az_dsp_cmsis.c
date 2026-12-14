/*
 * az_dsp_cmsis.c - CMSIS-DSP version of the biquad and FFT.
 *
 * Built only when AZ_USE_CMSIS_DSP is defined, which the PlatformIO
 * environment does for the AZ3166 target. The Cortex-M4F floating point unit
 * runs these kernels at full speed.
 *
 * Two CMSIS conventions matter:
 *
 * 1. arm_biquad_cascade_df1_f32 stores the denominator coefficients with the
 *    opposite sign of MATLAB. The kernel computes
 *        y[n] = b0 x[n] + b1 x[n-1] + b2 x[n-2] + c3 y[n-1] + c4 y[n-2]
 *    so the exported {a1, a2} from tf2sos must be stored as {-a1, -a2}.
 *    az_dsp_selftest() checks this once at start-up on the real device.
 *
 * 2. arm_rfft_fast_f32 writes the packed spectrum
 *        out[0] = Re[0], out[1] = Re[N/2], out[2k] = Re[k], out[2k+1] = Im[k]
 *    which is exactly the layout az_dsp.h promises.
 */

#ifdef AZ_HAVE_CMSIS_DSP

#include <math.h>
#include <string.h>

#include "az_dsp.h"

static arm_rfft_fast_instance_f32 s_inst512;
static arm_rfft_fast_instance_f32 s_inst2048;
static int s_ready = 0;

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
        /* CMSIS order: b0, b1, b2, -a1, -a2 */
        bq->cmsis_coeffs[5 * s + 0] = sos[s][0];
        bq->cmsis_coeffs[5 * s + 1] = sos[s][1];
        bq->cmsis_coeffs[5 * s + 2] = sos[s][2];
        bq->cmsis_coeffs[5 * s + 3] = -sos[s][3];
        bq->cmsis_coeffs[5 * s + 4] = -sos[s][4];
    }

    bq->inst.numStages = nsections;
    bq->inst.pState = bq->cmsis_state;
    bq->inst.pCoeffs = bq->cmsis_coeffs;
    az_biquad_reset(bq);
}

void az_biquad_reset(az_biquad *bq)
{
    memset(bq->state, 0, sizeof(bq->state));
    memset(bq->cmsis_state, 0, sizeof(bq->cmsis_state));
}

void az_biquad_process_block(az_biquad *bq, const float *in, float *out,
                             uint32_t n)
{
    uint32_t i;

    /* CMSIS filters one block; in == out is allowed by the kernel, but the
     * caller always passes separate buffers, so just run it. */
    arm_biquad_cascade_df1_f32(&bq->inst, in, out, n);

    for (i = 0; i < n; i++) {
        out[i] *= bq->gain;
    }
}

/* ------------------------------------------------------------------------ */
/* FFT                                                                      */
/* ------------------------------------------------------------------------ */

void az_fft_init(void)
{
    if (!s_ready) {
        arm_rfft_fast_init_f32(&s_inst512, 512);
        arm_rfft_fast_init_f32(&s_inst2048, 2048);
        s_ready = 1;
    }
}

void az_rfft_f32(const float *in, float *out, uint32_t n)
{
    arm_rfft_fast_instance_f32 *inst = (n == 2048) ? &s_inst2048 : &s_inst512;
    arm_rfft_fast_f32(inst, (float *)in, out, 0);
}

void az_irfft_power_f32(const float *in_packed, float *out, uint32_t n)
{
    arm_rfft_fast_instance_f32 *inst = (n == 2048) ? &s_inst2048 : &s_inst512;
    /* The CMSIS inverse uses the packed spectrum as scratch, which the caller
     * allows (see az_dsp.h). */
    arm_rfft_fast_f32(inst, (float *)in_packed, out, 1);
}

/* ------------------------------------------------------------------------ */
/* Start-up check of the coefficient sign convention                        */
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

#endif /* AZ_USE_CMSIS_DSP */
