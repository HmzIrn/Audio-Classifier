/*
 * az_dsp.h - the two DSP primitives the feature extractor needs.
 *
 *   az_biquad   : fourth-order band-pass as a cascade of second-order
 *                 sections (direct form I)
 *   az_rfft     : real FFT (used for 512 points) and the inverse of a real
 *                 power spectrum (used for 2048 points in the pitch stage)
 *
 * Two implementations exist behind this interface:
 *   az_dsp_portable.c : plain C, used by the host parity harness
 *   az_dsp_cmsis.c    : CMSIS-DSP, used on the device when AZ_USE_CMSIS_DSP
 *                       is defined (arm_biquad_cascade_df1_f32 and
 *                       arm_rfft_fast_f32)
 *
 * Both produce the same numbers to float32 rounding. The host harness cannot
 * load CMSIS, so the parity check exercises the portable path; the CMSIS path
 * is the same arithmetic and is the one the firmware links.
 */

#ifndef AZ_DSP_H
#define AZ_DSP_H

#include <stdint.h>

#define AZ_MAX_SECTIONS 8

/* AZ_USE_CMSIS_DSP asks for the CMSIS-DSP kernels. They are used only
 * when the toolchain really provides arm_math.h, so a core without CMSIS
 * still builds and silently falls back to the portable kernels. */
#if defined(AZ_USE_CMSIS_DSP)
#  if defined(__has_include)
#    if __has_include(<arm_math.h>)
#      define AZ_HAVE_CMSIS_DSP 1
#    endif
#  else
#    define AZ_HAVE_CMSIS_DSP 1
#  endif
#endif

#if defined(AZ_HAVE_CMSIS_DSP)
#include "arm_math.h"
#endif

typedef struct {
    uint8_t nsections;
    float gain;
    float sos[AZ_MAX_SECTIONS][5];     /* b0, b1, b2, a1, a2 (a0 = 1) */
    float state[AZ_MAX_SECTIONS][4];   /* x1, x2, y1, y2 per section */
#ifdef AZ_HAVE_CMSIS_DSP
    arm_biquad_casd_df1_inst_f32 inst;
    float cmsis_coeffs[AZ_MAX_SECTIONS * 5];
    float cmsis_state[AZ_MAX_SECTIONS * 4];
#endif
} az_biquad;

/* Load coefficients, clear the state. The gain is applied per sample after
 * the cascade, like "sosfilt(sos, x) * g" in MATLAB. */
void az_biquad_init(az_biquad *bq, const float (*sos)[5], uint8_t nsections,
                    float gain);

/* Clear the delay line only (used between captures). */
void az_biquad_reset(az_biquad *bq);

/* Filter n samples. in and out may not overlap. */
void az_biquad_process_block(az_biquad *bq, const float *in, float *out,
                             uint32_t n);

/* Prepare whatever the FFT implementation needs. Call once at start-up. */
void az_fft_init(void);

/* Real FFT of n samples (n = 512 or 2048), packed like CMSIS:
 *   out[0] = Re[0], out[1] = Re[n/2],
 *   out[2k] = Re[k], out[2k+1] = Im[k]   for k = 1 .. n/2-1     */
void az_rfft_f32(const float *in, float *out, uint32_t n);

/* Inverse FFT of a packed real power spectrum (same packed layout, all
 * imaginary parts zero). The scale is arbitrary; the pitch stage only uses
 * ratios of the output. The CMSIS kernel writes scratch into in_packed, so
 * the caller must not reuse that buffer afterwards.                        */
void az_irfft_power_f32(const float *in_packed, float *out, uint32_t n);

/* Check the DSP kernels against a hand-computed reference. Returns 1 when
 * they agree. Called once at start-up (the CMSIS biquad stores the
 * denominator coefficients with the opposite sign of MATLAB, so this guards
 * against a wrong sign convention on the device).                          */
int az_dsp_selftest(void);

#endif /* AZ_DSP_H */
