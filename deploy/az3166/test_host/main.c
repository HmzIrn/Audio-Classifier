/*
 * main.c - host parity harness: the firmware's C pipeline vs MATLAB.
 *
 * Reads the reference CSV written by
 * deploy/matlab/make_parity_fixtures.m, runs the same C code the firmware
 * runs on each clip, and compares
 *
 *   - all 63 features      |c - m| <= ATOL + RTOL * |m|
 *   - all 3 probabilities  same rule
 *   - predicted label      must match exactly
 *
 * with ATOL = 1e-3, RTOL = 1e-4. The absolute floor covers float32 FFT
 * rounding on features whose value happens to be near zero (for example a
 * delta-MFCC mean that cancels to ~0.4 out of terms of size ~100).
 *
 * Usage:
 *   az3166_parity <parity_reference.csv> <clip directory>
 * Exit code 0 when every clip passes.
 */

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "az_dsp.h"
#include "az_mlp.h"
#include "az_pipeline.h"
#include "wav_read.h"

#define ATOL 1e-3
#define RTOL 1e-4
#define MAX_ROW 2048
#define MAX_FIELDS 96

static int split_csv(char *line, char **fields, int max_fields)
{
    int n = 0;
    char *p = line;
    fields[n++] = p;
    while (*p != '\0' && n < max_fields) {
        if (*p == ',') {
            *p = '\0';
            fields[n++] = p + 1;
        }
        p++;
    }
    return n;
}

static void trim(char *s)
{
    size_t n = strlen(s);
    while (n > 0 && (s[n - 1] == '\n' || s[n - 1] == '\r' || s[n - 1] == ' ')) {
        s[--n] = '\0';
    }
}

int main(int argc, char **argv)
{
    int16_t *pcm;
    FILE *fp;
    char line[MAX_ROW];
    int failures = 0;
    int clips = 0;
    int row = 0;

    if (argc < 3) {
        fprintf(stderr, "usage: %s <parity_reference.csv> <clip dir>\n", argv[0]);
        return 2;
    }
    fp = fopen(argv[1], "r");
    if (fp == NULL) {
        fprintf(stderr, "cannot open %s\n", argv[1]);
        return 2;
    }

    az_pipeline_init();
    pcm = az_pipeline_buffer();      /* the buffer az_pipeline_run reads */
    if (!az_dsp_selftest()) {
        fprintf(stderr, "DSP self-test failed\n");
        return 2;
    }

    printf("%-22s %-6s %-6s %-10s %-10s %-4s\n", "clip", "label", "expect",
           "max|df|", "max|dP|", "verdict");

    while (fgets(line, sizeof(line), fp) != NULL) {
        char *f[MAX_FIELDS];
        int n;
        const char *name, *expect, *matlab_label;
        char path[1024];
        uint32_t n_samples = 0, fs = 0;
        az_result res;
        float ref_f[AZ_N_FEATURES];
        float ref_p[AZ_N_CLASSES];
        float max_df = 0.0f, max_dp = 0.0f;
        int worst_f = 0;
        int i;
        int ok = 1;

        trim(line);
        row++;
        if (line[0] == '\0' || line[0] == '#') {
            continue;
        }
        if (row == 1 && strncmp(line, "clip", 4) == 0) {
            continue;                      /* header line */
        }

        n = split_csv(line, f, MAX_FIELDS);
        if (n < 3 + AZ_N_FEATURES + AZ_N_CLASSES) {
            fprintf(stderr, "row %d: expected %d fields, got %d\n", row,
                    3 + AZ_N_FEATURES + AZ_N_CLASSES, n);
            failures++;
            continue;
        }
        name = f[0];
        expect = f[1];
        matlab_label = f[2];
        for (i = 0; i < AZ_N_FEATURES; i++) {
            ref_f[i] = (float)atof(f[3 + i]);
        }
        for (i = 0; i < AZ_N_CLASSES; i++) {
            ref_p[i] = (float)atof(f[3 + AZ_N_FEATURES + i]);
        }

        snprintf(path, sizeof(path), "%s/%s", argv[2], name);
        if (!wav_read_mono16(path, pcm, AZ_CLIP_SAMPLES, &n_samples, &fs)) {
            failures++;
            continue;
        }
        if (fs != AZ_FS || n_samples != AZ_CLIP_SAMPLES) {
            fprintf(stderr, "%s: expected %d samples at %d Hz, got %u at %u Hz\n",
                    name, AZ_CLIP_SAMPLES, AZ_FS, n_samples, fs);
            failures++;
            continue;
        }

        if (!az_pipeline_run(&res)) {
            fprintf(stderr, "%s: pipeline failed\n", name);
            failures++;
            continue;
        }

        for (i = 0; i < AZ_N_FEATURES; i++) {
            float err = fabsf(res.features[i] - ref_f[i]);
            float lim = ATOL + RTOL * fabsf(ref_f[i]);
            if (err > max_df) {
                max_df = err;
                worst_f = i;
            }
            if (!(err <= lim)) {
                ok = 0;
            }
        }
        for (i = 0; i < AZ_N_CLASSES; i++) {
            float err = fabsf(res.prob[i] - ref_p[i]);
            float lim = ATOL + RTOL * fabsf(ref_p[i]);
            if (err > max_dp) {
                max_dp = err;
            }
            if (!(err <= lim)) {
                ok = 0;
            }
        }
        /* The parity check is C against MATLAB with the same weights, so
         * the label must equal the MATLAB label. The expected class is shown
         * only to make the table readable. */
        if (strcmp(az_mlp_label_name(res.label), matlab_label) != 0) {
            ok = 0;
        }

        printf("%-22s %-6s %-6s %-10.3g %-10.3g %-4s", name,
               az_mlp_label_name(res.label), matlab_label, (double)max_df,
               (double)max_dp, ok ? "PASS" : "FAIL");
        if (ok) {
            printf("\n");
        } else {
            printf("  (expected %s, worst feature %d)\n", expect, worst_f + 1);
            for (i = 0; i < AZ_N_FEATURES; i++) {
                printf("    f%-2d %14.7g %14.7g\n", i + 1,
                       (double)res.features[i], (double)ref_f[i]);
            }
            for (i = 0; i < AZ_N_CLASSES; i++) {
                printf("    p%d  %14.7g %14.7g\n", i,
                       (double)res.prob[i], (double)ref_p[i]);
            }
            failures++;
        }
        clips++;
    }
    fclose(fp);

    printf("\n%d clip(s), %d failure(s)\n", clips, failures);
    if (clips == 0) {
        return 2;
    }
    return (failures == 0) ? 0 : 1;
}
