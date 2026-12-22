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
float sp_level(const SpeaklyBuffer *buffer);

// Replay-only mono PCM16, at min(inputRate, 16 kHz). The single producer
// publishes complete little-endian frames; consumers never modify them.
typedef struct SpeaklyRetellBuffer SpeaklyRetellBuffer;
SpeaklyRetellBuffer *sp_retell_allocate(uint32_t inputRate, uint32_t seconds);
SpeaklyRetellBuffer *sp_live_allocate(uint32_t inputRate);
void sp_retell_release(SpeaklyRetellBuffer *buffer);
void sp_retell_push(SpeaklyRetellBuffer *buffer, const float *channel, uint32_t frames, uint32_t stride);
uint32_t sp_retell_count(const SpeaklyRetellBuffer *buffer);
const uint8_t *sp_retell_pcm(const SpeaklyRetellBuffer *buffer);
int sp_retell_full(const SpeaklyRetellBuffer *buffer);
