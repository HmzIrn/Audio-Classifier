/*
 * az_mlp.c - float32 forward pass of the exported MLP.
 *
 * z    = (x - mu) * inv_sigma
 * a1   = tanh(W1 z + b1)
 * a2   = tanh(W2 a1 + b2)
 * s    = W3 a2 + b3
 * prob = softmax(s)          (subtract the maximum first, so exp cannot
 *                             overflow even when the scores are large)
 *
 * This mirrors src/predict_features.m for a patternnet, in float32.
 */

#include <math.h>
#include <string.h>

#include "az_mlp.h"
#include "model_weights.h"

static const char *const s_class_names[AZ_N_CLASSES] = {
    "speech", "music", "noise"
};

int az_mlp_predict(const float features[AZ_N_FEATURES],
                   float prob[AZ_N_CLASSES])
{
    static float z[AZ_N_FEATURES];
    static float a1[AZ_N_HIDDEN1];
    static float a2[AZ_N_HIDDEN2];
    float scores[AZ_N_CLASSES];
    float max_score = 0.0f;
    float sum = 0.0f;
    int i, j;
    int best;

    for (i = 0; i < AZ_N_FEATURES; i++) {
        z[i] = (features[i] - az_mu[i]) * az_inv_sigma[i];
    }

    for (i = 0; i < AZ_N_HIDDEN1; i++) {
        float acc = az_b1[i];
        for (j = 0; j < AZ_N_FEATURES; j++) {
            acc += az_w1[i][j] * z[j];
        }
        a1[i] = tanhf(acc);
    }

    for (i = 0; i < AZ_N_HIDDEN2; i++) {
        float acc = az_b2[i];
        for (j = 0; j < AZ_N_HIDDEN1; j++) {
            acc += az_w2[i][j] * a1[j];
        }
        a2[i] = tanhf(acc);
    }

    for (i = 0; i < AZ_N_CLASSES; i++) {
        float acc = az_b3[i];
        for (j = 0; j < AZ_N_HIDDEN2; j++) {
            acc += az_w3[i][j] * a2[j];
        }
        scores[i] = acc;
        if (i == 0 || acc > max_score) {
            max_score = acc;
        }
    }

    for (i = 0; i < AZ_N_CLASSES; i++) {
        prob[i] = expf(scores[i] - max_score);
        sum += prob[i];
    }
    if (sum > 0.0f) {
        for (i = 0; i < AZ_N_CLASSES; i++) {
            prob[i] /= sum;
        }
    }

    /* argmax on the probabilities, first index on ties, like MATLAB max */
    best = 0;
    for (i = 1; i < AZ_N_CLASSES; i++) {
        if (prob[i] > prob[best]) {
            best = i;
        }
    }
    return best;
}

const char *az_mlp_label_name(int label)
{
    if (label < 0 || label >= AZ_N_CLASSES) {
        return "?";
    }
    return s_class_names[label];
}
