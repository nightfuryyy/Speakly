#include "CaptureBuffer.h"
#include <stdatomic.h>
#include <stdlib.h>

struct SpeaklyBuffer {
    uint32_t capacity;
    _Atomic uint32_t count;
    float samples[];
};

SpeaklyBuffer *sp_allocate(uint32_t frames) {
    if (!frames || frames > 192000u * 90u) return NULL;
    SpeaklyBuffer *buffer = calloc(1, sizeof(*buffer) + sizeof(float) * frames);
    if (buffer) {
        buffer->capacity = frames;
        atomic_init(&buffer->count, 0);
    }
    return buffer;
}

void sp_release(SpeaklyBuffer *buffer) { free(buffer); }

void sp_push(SpeaklyBuffer *buffer, const float *channel, uint32_t frames, uint32_t stride) {
    if (!buffer || !channel || !stride) return;
    uint32_t start = atomic_load_explicit(&buffer->count, memory_order_relaxed);
    uint32_t room = buffer->capacity - start;
    if (frames > room) frames = room;
    for (uint32_t i = 0; i < frames; ++i) {
        buffer->samples[start + i] = channel[(size_t)i * stride];
    }
    atomic_store_explicit(&buffer->count, start + frames, memory_order_release);
}

uint32_t sp_count(const SpeaklyBuffer *buffer) {
    return atomic_load_explicit(&buffer->count, memory_order_acquire);
}
const float *sp_samples(const SpeaklyBuffer *buffer) { return buffer->samples; }
int sp_is_full(const SpeaklyBuffer *buffer) { return sp_count(buffer) == buffer->capacity; }
