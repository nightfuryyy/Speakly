#pragma once
#include <stdint.h>

// Single audio producer. The consumer only reads after sealing the buffer.
typedef struct SpeaklyBuffer SpeaklyBuffer;
SpeaklyBuffer *sp_allocate(uint32_t frames);
void sp_release(SpeaklyBuffer *buffer);
void sp_push(SpeaklyBuffer *buffer, const float *channel, uint32_t frames, uint32_t stride);
uint32_t sp_count(const SpeaklyBuffer *buffer);
const float *sp_samples(const SpeaklyBuffer *buffer);
int sp_is_full(const SpeaklyBuffer *buffer);
