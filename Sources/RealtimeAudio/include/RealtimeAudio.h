#ifndef FDM_REALTIME_AUDIO_H
#define FDM_REALTIME_AUDIO_H
#include <stdbool.h>
#include <stdint.h>

typedef struct FDMEngine FDMEngine;
typedef struct {
    uint32_t bpm, beats;
    int32_t subdivisions; /* -2 whole, -1 half, 1 quarter, 2 eighth, 3 triplet, 4 sixteenth */
    uint32_t voice;
    bool accent;
    int32_t gap;
    uint32_t gapBars;
} FDMConfig;
typedef struct {
    uint64_t epoch, hostTime, number;
    uint32_t beat, gapBarsRemaining;
    uint32_t cycleAudibleBars, cycleBar;
    FDMConfig config;
} FDMBeatEvent;

/* Create/load/destroy on the control thread, before/after audio rendering.
 * Creation returns NULL for an invalid rate or allocation failure. SetVoice
 * copies count floats from samples and returns false on invalid input.
 * Destroy accepts NULL. Never use an engine after destruction. */
FDMEngine *FDMEngineCreate(double sampleRate, uint32_t randomSeed);
void FDMEngineDestroy(FDMEngine *engine);
bool FDMEngineSetVoice(FDMEngine *engine, uint32_t voice, uint32_t kind,
                       const float *samples, uint32_t count);

/* Lock-free control updates. Start/Stop are the only transport resets.
 * A NULL engine is ignored. Start returns zero in that case. */
void FDMEngineConfigure(FDMEngine *engine, FDMConfig config);
uint64_t FDMEngineStart(FDMEngine *engine);
void FDMEngineStop(FDMEngine *engine);

/* Audio thread only: no allocation, locking, Objective-C, or UI work.
 * Supply a writable buffer of at least frames floats. A missing engine
 * produces silence. A NULL buffer or zero frames does not advance time. */
void FDMEngineRender(FDMEngine *engine, float *output, uint32_t frames,
                     uint64_t hostTime, double hostTicksPerFrame);

/* Single consumer on the UI/control thread. Returns false without consuming
 * an event if either pointer is NULL or the queue is empty. */
bool FDMEnginePoll(FDMEngine *engine, FDMBeatEvent *event);
#endif

