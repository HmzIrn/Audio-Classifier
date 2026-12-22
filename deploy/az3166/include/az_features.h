/*
 * az_features.h - the 63-feature extractor, bit for bit the same recipe as
 * src/extract_features.m but with the causal filter the device can run.
 *
 *   int16 PCM (48000 samples)
 *     -> subtract mean, peak normalize
 *     -> causal 4-section band-pass
 *     -> 298 frames: ZCR, RMS, log energy, centroid, MFCC (one 512-point FFT)
 *     -> delta-MFCC over +/-2 frames (5-frame ring, edge clamping)
 *     -> 297 pitch frames: autocorrelation pitch and voicing
 *     -> mean/std over frames (N-1 denominator, like MATLAB std)
 */

#ifndef AZ_FEATURES_H
#define AZ_FEATURES_H

#include <stdint.h>

#include "dsp_tables.h"

/* Load the filter coefficients and prepare the FFT. Call once at start-up. */
void az_features_init(void);

/* Extract the 63 features from one capture.
 *   pcm       n_samples int16 samples, 16000 Hz mono
 *   out       AZ_N_FEATURES values, DECISIONS.md order
 * Returns 1 on success, 0 if the capture is too short. */
int az_features_extract(const int16_t *pcm, uint32_t n_samples,
                        float out[AZ_N_FEATURES]);

#endif /* AZ_FEATURES_H */
