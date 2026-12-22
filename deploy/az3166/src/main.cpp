/*
 * main.cpp - AZ3166 (MXChip IoT DevKit) audio classifier firmware.
 *
 * State machine:
 *   IDLE       OLED shows the start prompt. Button A starts a capture.
 *   RECORDING  3.0 s of 16 kHz mono 16-bit PCM through the NAU88C10 codec
 *              and the I2S DMA callback. Button B cancels, A is ignored.
 *   PREDICTING "Analyzing...", then features + MLP (the same C code the host
 *              harness checks against MATLAB).
 *   RESULT     Label, confidence, the three probabilities and the inference
 *              time. Stays until button B, which clears the buffers and
 *              returns to IDLE.
 *
 * Wi-Fi and the Azure SDK are not initialised, so the 96 KB capture buffer
 * and the feature extractor have the SRAM to themselves.
 */

#include <Arduino.h>
#include <AudioClassV2.h>
#include <OledDisplay.h>
#include <stdio.h>
#include <string.h>

extern "C" {
#include "az_dsp.h"
#include "az_mlp.h"
#include "az_pipeline.h"
}

static AudioClass &Audio = AudioClass::getInstance();

#define DEBOUNCE_MS   30
#define PROGRESS_MS   100
#define CHUNK_BYTES   512          /* bytes per audio callback */

/* AudioClassV2::format() always configures the I2S link as stereo, so every
 * DMA buffer carries interleaved left/right int16 pairs (128 frames per
 * 512-byte chunk), even though the NAU88C10 microphone path is mono.
 * Averaging each pair yields one true 16 kHz mono sample per stereo frame.
 * Leaving this at 0 consumes both channels as if they were consecutive mono
 * samples: a "3 s" capture fills 48000 int16 in ~1.5 s and the audio is
 * time-compressed/sample-and-held, so the features do not match the 16 kHz
 * clips the model was trained on. */
#define RECORD_STEREO_PAIRS 1

enum AzState {
    ST_IDLE,
    ST_RECORDING,
    ST_PREDICTING,
    ST_RESULT
};

static AzState s_state = ST_IDLE;

/* Filled by the I2S DMA callback; read by the main loop. */
static volatile uint32_t s_filled = 0;
static uint8_t s_chunk[CHUNK_BYTES];

/* ------------------------------------------------------------------------ */
/* Audio capture                                                            */
/* ------------------------------------------------------------------------ */

static void record_callback(void)
{
    int16_t *pcm = az_pipeline_buffer();
    int16_t *chunk = (int16_t *)s_chunk;
    int len = Audio.readFromRecordBuffer((char *)s_chunk, CHUNK_BYTES);
    int n, i;

    if (len <= 0) {
        return;
    }
    n = len / 2;
#if RECORD_STEREO_PAIRS
    for (i = 0; i + 1 < n; i += 2) {
        if (s_filled >= AZ_CLIP_SAMPLES) {
            break;
        }
        pcm[s_filled] = (int16_t)(((int32_t)chunk[i] + chunk[i + 1]) / 2);
        s_filled++;
    }
#else
    for (i = 0; i < n; i++) {
        if (s_filled >= AZ_CLIP_SAMPLES) {
            break;
        }
        pcm[s_filled] = chunk[i];
        s_filled++;
    }
#endif
}

/* True when the pin reads pressed, after a short debounce delay. */
static bool button_pressed(uint32_t pin)
{
    if (digitalRead(pin) != LOW) {
        return false;
    }
    delay(DEBOUNCE_MS);
    return digitalRead(pin) == LOW;
}

static void show_idle(void)
{
    char line[24];
    snprintf(line, sizeof(line), "Press A: Record %.0fs",
             (double)AZ_CLIP_SAMPLES / (double)AZ_FS);
    Screen.clean();
    Screen.print(0, "Audio Classifier");
    Screen.print(2, line);
}

static void show_recording(uint32_t filled)
{
    char line[24];
    snprintf(line, sizeof(line), "%.1f / %.1f s",
             (double)filled / (double)AZ_FS,
             (double)AZ_CLIP_SAMPLES / (double)AZ_FS);
    Screen.print(1, line);
    Screen.print(2, "B: cancel          ");
}

/* Capture AZ_CLIP_SAMPLES mono samples. Returns false when cancelled. */
static bool record_clip(void)
{
    int16_t *pcm = az_pipeline_buffer();
    unsigned long last_redraw;
    bool cancelled = false;

    s_filled = 0;
    Screen.clean();
    Screen.print(0, "Recording...");
    show_recording(0);

    Audio.format(AZ_FS, 16);
    if (Audio.startRecord(record_callback) != 0) {
        Screen.print(3, "Audio start failed");
        return false;
    }

    last_redraw = millis();
    while (s_filled < AZ_CLIP_SAMPLES) {
        if (millis() - last_redraw >= PROGRESS_MS) {
            show_recording(s_filled);
            last_redraw = millis();
        }
        if (button_pressed(USER_BUTTON_B)) {
            cancelled = true;
            break;
        }
        delay(5);
    }
    Audio.stop();

    /* A short capture (button released early, DMA glitch) is zero-padded so
     * the pipeline always gets the full clip buffer. */
    if (!cancelled && s_filled < AZ_CLIP_SAMPLES) {
        memset(pcm + s_filled, 0,
               (AZ_CLIP_SAMPLES - s_filled) * sizeof(int16_t));
        s_filled = AZ_CLIP_SAMPLES;
    }
    return !cancelled;
}

/* ------------------------------------------------------------------------ */
/* Inference and screens                                                    */
/* ------------------------------------------------------------------------ */

static void show_result(const az_result *res, unsigned long ms)
{
    char line[24];

    Screen.clean();
    Screen.print(0, "Result:");
    Screen.print(1, az_mlp_label_name(res->label));
    snprintf(line, sizeof(line), "Confidence %.1f%%", res->confidence * 100.0f);
    Screen.print(2, line);
    snprintf(line, sizeof(line), "sp %.2f mu %.2f",
             (double)res->prob[0], (double)res->prob[1]);
    Screen.print(4, line);
    snprintf(line, sizeof(line), "no %.2f  %lu ms",
             (double)res->prob[2], ms);
    Screen.print(5, line);
    Screen.print(7, "Press B to reset");
}

static void run_prediction(void)
{
    static az_result res;
    unsigned long t0, dt;
    int i;
    bool ok;

    Screen.clean();
    Screen.print(0, "Analyzing...");

    t0 = millis();
    ok = az_pipeline_run(&res) != 0;
    dt = millis() - t0;
    if (!ok) {
        Screen.print(1, "Inference failed");
        return;
    }

    /* Serial log: the same numbers the host harness prints, useful when
     * bench-testing the microphone. */
    Serial.print("label=");
    Serial.print(az_mlp_label_name(res.label));
    Serial.print(" conf=");
    Serial.print(res.confidence);
    Serial.print(" ms=");
    Serial.println((unsigned long)dt);
    Serial.print("features:");
    for (i = 0; i < AZ_N_FEATURES; i++) {
        Serial.print(' ');
        Serial.print(res.features[i], 6);
    }
    Serial.println();

    show_result(&res, dt);
}

static void reset_pipeline(void)
{
    memset(az_pipeline_buffer(), 0, AZ_CLIP_SAMPLES * sizeof(int16_t));
    s_filled = 0;
}

/* ------------------------------------------------------------------------ */
/* Arduino entry points                                                     */
/* ------------------------------------------------------------------------ */

void setup(void)
{
    pinMode(USER_BUTTON_A, INPUT);
    pinMode(USER_BUTTON_B, INPUT);

    Screen.init();
    Screen.clean();
    Serial.begin(115200);

    az_pipeline_init();
    if (!az_dsp_selftest()) {
        Screen.print(0, "DSP self-test FAILED");
        return;
    }
#ifdef AZ_HAVE_CMSIS_DSP
    Serial.println("dsp: CMSIS-DSP");
#else
    Serial.println("dsp: portable C");
#endif
    Serial.println("AZ3166 audio classifier ready");
    reset_pipeline();
    show_idle();
    s_state = ST_IDLE;
}

void loop(void)
{
    switch (s_state) {
    case ST_IDLE:
        if (button_pressed(USER_BUTTON_A)) {
            s_state = ST_RECORDING;
        } else {
            delay(20);
        }
        break;

    case ST_RECORDING:
        if (record_clip()) {
            s_state = ST_PREDICTING;
        } else {
            reset_pipeline();
            show_idle();
            s_state = ST_IDLE;
        }
        break;

    case ST_PREDICTING:
        run_prediction();
        s_state = ST_RESULT;
        break;

    case ST_RESULT:
        if (button_pressed(USER_BUTTON_B)) {
            reset_pipeline();
            show_idle();
            s_state = ST_IDLE;
        } else {
            delay(20);
        }
        break;
    }
}
