/*
 * az_pipeline.c - the 96 KB capture buffer and the capture-to-result call.
 *
 * Buffer choice (deployment notes, option 1): the whole 3 s capture is kept
 * as int16 (96 KB), so the DC mean and the peak are known before the frames
 * are converted to float32. This matches deploy/matlab/deploy_features.m
 * exactly, which is what makes the host parity check meaningful.
 */

#include <string.h>

#include "az_pipeline.h"
#include "az_features.h"
#include "az_mlp.h"

static int16_t s_pcm[AZ_CLIP_SAMPLES];

void az_pipeline_init(void)
{
    az_features_init();
}

int16_t *az_pipeline_buffer(void)
{
    return s_pcm;
}

int az_pipeline_run(az_result *out)
{
    int label;

    if (out == NULL) {
        return 0;
    }
    if (!az_features_extract(s_pcm, AZ_CLIP_SAMPLES, out->features)) {
        return 0;
    }
    label = az_mlp_predict(out->features, out->prob);
    out->label = label;
    out->confidence = out->prob[label];
    return 1;
}
