#include "CaptureBuffer.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>

// One listener, not ASR input. Integrate the input over each output frame,
// carrying fractional windows across taps (including 44.1 kHz and odd rates).
// No allocation, locks, I/O or Swift work per sample in the input callback.
struct SpeaklyRetellBuffer {
    uint32_t inputRate, outputRate, capacity, phase;
    _Atomic uint32_t count;
    double sum;
    uint8_t pcm[];
};

static SpeaklyRetellBuffer *allocate(uint32_t inputRate, uint32_t seconds) {
    if (inputRate < 8000 || inputRate > 192000) return NULL;
    const uint32_t outputRate = inputRate < 16000 ? inputRate : 16000;
    const uint32_t frames = outputRate * seconds;
    SpeaklyRetellBuffer *buffer = calloc(1, sizeof(*buffer) + 2u * frames);
    if (!buffer) return NULL;
    buffer->inputRate = inputRate;
    buffer->outputRate = outputRate;
    buffer->capacity = frames;
    atomic_init(&buffer->count, 0);
    return buffer;
}

SpeaklyRetellBuffer *sp_retell_allocate(uint32_t inputRate, uint32_t seconds) {
    if (!(seconds == 30 || seconds == 120 || seconds == 180 || seconds == 240)) return NULL;
    return allocate(inputRate, seconds);
}

// Live uses its own allocation. No bytes from a prior recording can enter the stream.
SpeaklyRetellBuffer *sp_live_allocate(uint32_t inputRate) {
    return allocate(inputRate, 45);
}

void sp_retell_release(SpeaklyRetellBuffer *b) { free(b); }

void sp_retell_push(SpeaklyRetellBuffer *b, const float *data, uint32_t frames, uint32_t stride) {
    if (!b || !data || !stride) return;
    uint32_t n = atomic_load_explicit(&b->count, memory_order_relaxed);
    uint32_t phase = b->phase;
    double sum = b->sum;
    for (uint32_t i = 0; i < frames && n < b->capacity; ++i) {
        float x = data[(size_t)i * stride];
        if (!isfinite(x)) x = 0;
        else if (x > 1) x = 1;
        else if (x < -1) x = -1;
        uint32_t next = phase + b->outputRate;
        if (next < b->inputRate) {
            sum += (double)x * b->outputRate;
            phase = next;
        } else {
            uint32_t used = b->inputRate - phase;
            uint16_t v = (uint16_t)(int16_t)(((sum + (double)x * used) / b->inputRate) * 32767.0);
            b->pcm[2u*n] = (uint8_t)v;
            b->pcm[2u*n + 1] = (uint8_t)(v >> 8);
            ++n;
            phase = next - b->inputRate;
            sum = (double)x * phase;
        }
    }
    b->phase = phase; b->sum = sum;
    atomic_store_explicit(&b->count, n, memory_order_release);
}

uint32_t sp_retell_count(const SpeaklyRetellBuffer *b) {
    return atomic_load_explicit(&b->count, memory_order_acquire);
}
const uint8_t *sp_retell_pcm(const SpeaklyRetellBuffer *b) { return b->pcm; }
int sp_retell_full(const SpeaklyRetellBuffer *b) { return sp_retell_count(b) == b->capacity; }
