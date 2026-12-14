/*
 * wav_read.c - minimal RIFF/WAVE reader (PCM, 16 bit, 1 or 2 channels).
 *
 * The demo clips are 16 kHz mono 16-bit PCM, which is exactly the format the
 * device microphone produces. Stereo input is averaged; anything else is
 * rejected with a message, so the harness never silently tests a different
 * kind of signal.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "wav_read.h"

static uint32_t rd_u32(const unsigned char *p)
{
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8)
         | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static uint16_t rd_u16(const unsigned char *p)
{
    return (uint16_t)((uint32_t)p[0] | ((uint32_t)p[1] << 8));
}

int wav_read_mono16(const char *path, int16_t *out, uint32_t max_len,
                    uint32_t *n_out, uint32_t *fs_out)
{
    FILE *fp = fopen(path, "rb");
    unsigned char header[12];
    unsigned char chunk[8];
    unsigned char *data = NULL;
    uint32_t data_len = 0;
    uint16_t channels = 0, bits = 0, format = 0, block_align = 0;
    uint32_t rate = 0;
    uint32_t i, frames;

    if (fp == NULL) {
        fprintf(stderr, "wav_read: cannot open %s\n", path);
        return 0;
    }
    if (fread(header, 1, 12, fp) != 12 || memcmp(header, "RIFF", 4) != 0
            || memcmp(header + 8, "WAVE", 4) != 0) {
        fprintf(stderr, "wav_read: %s is not a RIFF/WAVE file\n", path);
        fclose(fp);
        return 0;
    }

    /* Walk the chunks until the fmt and data chunks are both seen. */
    while (fread(chunk, 1, 8, fp) == 8) {
        uint32_t id_len = rd_u32(chunk + 4);
        if (memcmp(chunk, "fmt ", 4) == 0) {
            unsigned char fmt[16];
            if (id_len < 16 || fread(fmt, 1, 16, fp) != 16) {
                fprintf(stderr, "wav_read: bad fmt chunk in %s\n", path);
                fclose(fp);
                return 0;
            }
            format = rd_u16(fmt + 0);
            channels = rd_u16(fmt + 2);
            rate = rd_u32(fmt + 4);
            block_align = rd_u16(fmt + 12);
            bits = rd_u16(fmt + 14);
            if (id_len > 16) {
                fseek(fp, (long)(id_len - 16 + (id_len & 1)), SEEK_CUR);
            }
        } else if (memcmp(chunk, "data", 4) == 0) {
            data_len = id_len;
            data = (unsigned char *)malloc(data_len);
            if (data == NULL || fread(data, 1, data_len, fp) != data_len) {
                fprintf(stderr, "wav_read: cannot read data of %s\n", path);
                free(data);
                fclose(fp);
                return 0;
            }
            break;
        } else {
            fseek(fp, (long)(id_len + (id_len & 1)), SEEK_CUR);
        }
    }
    fclose(fp);

    if (data == NULL || data_len == 0) {
        fprintf(stderr, "wav_read: no data chunk in %s\n", path);
        free(data);
        return 0;
    }
    if (format != 1 || bits != 16 || (channels != 1 && channels != 2)) {
        fprintf(stderr, "wav_read: %s is not PCM 16-bit mono or stereo\n", path);
        free(data);
        return 0;
    }
    if (block_align == 0) {
        block_align = (uint16_t)(channels * 2);
    }
    frames = data_len / block_align;
    if (frames > max_len) {
        frames = max_len;
    }

    for (i = 0; i < frames; i++) {
        const unsigned char *p = data + (size_t)i * block_align;
        int v = (int)(int16_t)rd_u16(p);
        if (channels == 2) {
            v += (int)(int16_t)rd_u16(p + 2);
            v /= 2;
        }
        out[i] = (int16_t)v;
    }

    free(data);
    *n_out = frames;
    *fs_out = rate;
    return 1;
}
