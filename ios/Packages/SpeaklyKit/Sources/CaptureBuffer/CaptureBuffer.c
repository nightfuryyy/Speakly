#include "CaptureBuffer.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

struct SpeaklyBuffer {
    uint32_t capacity;
    _Atomic uint32_t count;
    _Atomic uint32_t level_bits;
    float samples[];
};

SpeaklyBuffer *sp_allocate(uint32_t frames) {
    if (!frames || frames > 192000u * 90u) return NULL;
    SpeaklyBuffer *buffer = calloc(1, sizeof(*buffer) + sizeof(float) * frames);
    if (buffer) {
        buffer->capacity = frames;
        atomic_init(&buffer->count, 0);
        atomic_init(&buffer->level_bits, 0);
    }
    return buffer;
}

void sp_release(SpeaklyBuffer *buffer) { free(buffer); }

void sp_push(SpeaklyBuffer *buffer, const float *channel, uint32_t frames, uint32_t stride) {
    if (!buffer || !channel || !stride) return;
    uint32_t start = atomic_load_explicit(&buffer->count, memory_order_relaxed);
    uint32_t room = buffer->capacity - start;
    if (frames > room) frames = room;
    float energy = 0.0f;
    for (uint32_t i = 0; i < frames; ++i) {
        float s = channel[(size_t)i * stride];
        buffer->samples[start + i] = s;
        if (isfinite(s)) energy += s * s;
    }
    if (frames > 0) {
        float rms = sqrtf(energy / (float)frames);
        if (rms > 1.0f) rms = 1.0f;
        uint32_t bits = 0;
        memcpy(&bits, &rms, sizeof(bits));
        atomic_store_explicit(&buffer->level_bits, bits, memory_order_relaxed);
    }
    atomic_store_explicit(&buffer->count, start + frames, memory_order_release);
}

uint32_t sp_count(const SpeaklyBuffer *buffer) {
    return atomic_load_explicit(&buffer->count, memory_order_acquire);
}
const float *sp_samples(const SpeaklyBuffer *buffer) { return buffer->samples; }
int sp_is_full(const SpeaklyBuffer *buffer) { return sp_count(buffer) == buffer->capacity; }
float sp_level(const SpeaklyBuffer *buffer) {
    if (!buffer) return 0.0f;
    uint32_t bits = atomic_load_explicit(&buffer->level_bits, memory_order_relaxed);
    float level = 0.0f;
    memcpy(&level, &bits, sizeof(level));
    return isfinite(level) ? level : 0.0f;
}
