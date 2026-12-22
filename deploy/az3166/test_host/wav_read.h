/*
 * wav_read.h - minimal RIFF/WAVE reader for the host parity harness.
 *
 * Handles uncompressed PCM with 16 bits per sample, 1 or 2 channels. The
 * harness needs one thing only: the int16 samples at 16 kHz, which is what
 * the device microphone delivers.
 */

#ifndef AZ_WAV_READ_H
#define AZ_WAV_READ_H

#include <stdint.h>

/* Read a WAV file into a mono int16 buffer.
 *   path      file to read
 *   out       caller-provided buffer
 *   max_len   capacity of out, in samples
 *   n_out     number of samples written
 *   fs_out    sample rate from the header
 * Returns 1 on success, 0 on failure (message printed to stderr). */
int wav_read_mono16(const char *path, int16_t *out, uint32_t max_len,
                    uint32_t *n_out, uint32_t *fs_out);

#endif /* AZ_WAV_READ_H */
