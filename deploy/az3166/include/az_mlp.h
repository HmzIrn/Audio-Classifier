/*
 * az_mlp.h - float32 forward pass of the exported two-layer MLP.
 *
 *   63 -> 64 (tanh) -> 32 (tanh) -> 3 (softmax)
 *
 * The weights are the static arrays in model_weights.h, generated from the
 * trained patternnet.
 */

#ifndef AZ_MLP_H
#define AZ_MLP_H

#include <stdint.h>

#include "dsp_tables.h"

/* Standardize and run the network.
 *   features  AZ_N_FEATURES values, raw (not standardized)
 *   prob      AZ_N_CLASSES posterior probabilities, order speech/music/noise
 * Returns the index of the largest probability. */
int az_mlp_predict(const float features[AZ_N_FEATURES],
                   float prob[AZ_N_CLASSES]);

/* Class name for a label index, for the OLED. */
const char *az_mlp_label_name(int label);

#endif /* AZ_MLP_H */
