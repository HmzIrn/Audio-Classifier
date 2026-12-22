/*
 * az_pipeline.h - capture to result in one call.
 *
 * Owns the 96 KB int16 capture buffer (option 1 in the deployment notes) and
 * the feature extractor state. The firmware only fills the buffer and calls
 * az_pipeline_run(); the host parity harness calls exactly the same function,
 * so the numbers it reports are the numbers the device produces.
 */

#ifndef AZ_PIPELINE_H
#define AZ_PIPELINE_H

#include <stdint.h>

#include "dsp_tables.h"

typedef struct {
    float features[AZ_N_FEATURES];   /* 63 values, for the serial log */
    float prob[AZ_N_CLASSES];
    int label;
    float confidence;                /* max probability, 0..1 */
} az_result;

void az_pipeline_init(void);

/* The static capture buffer, AZ_CLIP_SAMPLES int16 samples. */
int16_t *az_pipeline_buffer(void);

/* Run features + standardization + MLP on the capture buffer.
 * Returns 1 on success, 0 if the buffer is too short. */
int az_pipeline_run(az_result *out);

#endif /* AZ_PIPELINE_H */
