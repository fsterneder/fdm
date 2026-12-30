#include "RealtimeAudio.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <pthread.h>

#define CAPACITY 20000
typedef struct { uint64_t frame; float value; } Click;
typedef struct {
    FDMEngine *engine;
    uint64_t frame;
    FDMBeatEvent events[CAPACITY];
    Click clicks[CAPACITY];
    unsigned eventCount, clickCount;
} Harness;

static FDMConfig config(void) { return (FDMConfig){120, 4, 1, 0, true, 0, 1}; }
static Harness *createAtRate(FDMConfig c, double rate) {
    Harness *h = calloc(1, sizeof(*h));
    assert(h);
    h->engine = FDMEngineCreate(rate, 17);
    assert(h->engine);
    for (unsigned v = 0; v < 5; ++v) for (unsigned k = 0; k < 3; ++k) {
        float impulse = (float)(v * 3 + k + 1);
        assert(FDMEngineSetVoice(h->engine, v, k, &impulse, 1));
    }
    FDMEngineConfigure(h->engine, c);
    FDMEngineStart(h->engine);
    return h;
}
static Harness *create(FDMConfig c) { return createAtRate(c, 48000); }
static void collect(Harness *h) {
    FDMBeatEvent event;
    while (FDMEnginePoll(h->engine, &event)) {
        assert(h->eventCount < CAPACITY);
        h->events[h->eventCount++] = event;
    }
}
static void advance(Harness *h, uint64_t target, bool poll) {
    while (h->frame < target) {
        float output[257];
        unsigned n = target - h->frame > 257 ? 257 : (unsigned)(target - h->frame);
        FDMEngineRender(h->engine, output, n, h->frame, 1);
        for (unsigned i = 0; i < n; ++i) if (output[i] != 0) {
            assert(h->clickCount < CAPACITY);
            h->clicks[h->clickCount++] = (Click){h->frame + i, output[i]};
        }
        h->frame += n;
        if (poll) collect(h);
    }
}
static void destroy(Harness *h) { FDMEngineDestroy(h->engine); free(h); }
static void nextBeatAndBar(void) {
    FDMConfig c = config();
    Harness *h = create(c);
    advance(h, 6000, true);
    c.bpm = 180; c.voice = 2; c.accent = false; c.subdivisions = 3; c.beats = 3;
    FDMEngineConfigure(h->engine, c);
    advance(h, 24000, true);
    assert(h->clickCount == 1 && h->eventCount == 1);
    advance(h, 104001, true);
    const uint64_t expected[] = {0, 24000, 40000, 56000, 72000, 88000, 104000};
    for (unsigned i = 0; i < 7; ++i) {
        FDMBeatEvent e = h->events[i];
        assert(e.hostTime == expected[i] && e.number == i + 1);
        assert(e.beat == (i < 4 ? i : (i - 4) % 3));
        assert(e.config.beats == (i < 4 ? 4 : 3));
        assert(e.config.bpm == (i ? 180 : 120));
        assert(e.config.voice == (i ? 2 : 0));
        assert(e.config.accent == (i == 0));
    }
    assert(h->clicks[1].frame == 24000 && h->clicks[1].value == 8);
    assert(h->clicks[2].frame == 29333 && h->clicks[2].value == 9);
    assert(h->clicks[3].frame == 34667 && h->clicks[3].value == 9);
    destroy(h);
}
static void finishCurrentSubdivision(void) {
    FDMConfig c = config(); c.subdivisions = 2;
    Harness *h = create(c);
    advance(h, 6000, true);
    c.subdivisions = 1; c.voice = 4; c.accent = false;
    FDMEngineConfigure(h->engine, c);
    advance(h, 48001, true);
    assert(h->clickCount == 4);
    assert(h->clicks[1].frame == 12000 && h->clicks[1].value == 3);
    assert(h->clicks[2].frame == 24000 && h->clicks[2].value == 14);
    assert(h->events[1].number == 2 && h->events[1].beat == 1);
    destroy(h);
}
static void gapCountdown(void) {
    FDMConfig c = config(); c.beats = 2; c.gap = 1; c.gapBars = 2;
    Harness *h = create(c);
    advance(h, 150001, true);
    const unsigned remaining[] = {0,0,2,2,1,1,0};
    assert(h->eventCount == 7 && h->clickCount == 3);
    for (unsigned i = 0; i < 7; ++i) {
        assert(h->events[i].gapBarsRemaining == remaining[i]);
        assert(h->events[i].beat == i % 2 && h->events[i].number == i + 1);
    }
    destroy(h);
}
static void editsDuringGap(void) {
    FDMConfig c = config(); c.beats = 2; c.gap = 1; c.gapBars = 2;
    Harness *h = create(c);
    advance(h, 54000, true); // First silent bar, after its first beat.
    c.bpm = 240; c.voice = 3; c.subdivisions = 4;
    FDMEngineConfigure(h->engine, c);
    advance(h, 108001, true);
    assert(h->clickCount == 3); // Two initial clicks and first beat after the gap.
    assert(h->clicks[2].frame == 108000 && h->clicks[2].value == 10);
    assert(h->events[3].hostTime == 72000 && h->events[3].beat == 1);
    assert(h->events[3].config.bpm == 240 && h->events[3].gapBarsRemaining == 2);
    assert(h->events[4].hostTime == 84000 && h->events[4].gapBarsRemaining == 1);
    assert(h->events[6].number == 7 && h->events[6].gapBarsRemaining == 0);
    assert(h->events[3].cycleBar == 1 && h->events[4].cycleBar == 2);
    assert(h->events[6].cycleBar == 0 && h->events[6].cycleAudibleBars == 1);
    destroy(h);
}
static void gapEditAtBar(void) {
    FDMConfig c = config(); c.beats = 2; c.gap = 1; c.gapBars = 2;
    Harness *h = create(c);
    advance(h, 54000, true);
    c.gap = 0; c.beats = 3; c.gapBars = 8;
    FDMEngineConfigure(h->engine, c);
    advance(h, 144001, true);
    assert(h->events[3].beat == 1 && h->events[3].config.beats == 2);
    assert(h->events[3].config.gapBars == 2 && h->events[3].gapBarsRemaining == 2);
    assert(h->events[4].beat == 0 && h->events[4].config.beats == 3);
    assert(h->events[4].gapBarsRemaining == 0 && h->events[4].config.gapBars == 8);
    assert(h->clicks[2].frame == 96000);
    assert(h->events[6].beat == 2 && h->events[6].number == 7);
    destroy(h);
}
static void randomWholeBars(void) {
    for (unsigned length = 1; length <= 8; ++length) {
        FDMConfig c = config(); c.bpm = 240; c.beats = 1; c.gap = -1; c.gapBars = length;
        Harness *h = create(c);
        advance(h, 12000 * 200 + 1, true);
        unsigned audible = 0, cycles = 0;
        for (unsigned i = 0; i < h->eventCount; ++i) {
            FDMBeatEvent e = h->events[i];
            assert(e.number == i + 1 && e.beat == 0);
            assert(e.cycleAudibleBars == 1 || e.cycleAudibleBars == 2 || e.cycleAudibleBars == 4);
            assert(e.cycleBar < e.cycleAudibleBars + length);
            if (e.gapBarsRemaining)
                assert(e.cycleBar == e.cycleAudibleBars + length - e.gapBarsRemaining);
            else
                assert(e.cycleBar == audible);
            if (!e.gapBarsRemaining) { ++audible; continue; }
            if (e.gapBarsRemaining == length) {
                assert(audible == 1 || audible == 2 || audible == 4);
                audible = 0; ++cycles;
            } else {
                assert(i && h->events[i-1].gapBarsRemaining == e.gapBarsRemaining + 1);
            }
        }
        assert(cycles > 10);
        destroy(h);
    }
}
static void fractionalClock(void) {
    FDMConfig c = config(); c.bpm = 137; c.subdivisions = 3;
    Harness *h = create(c);
    double interval = 48000.0 * 60 / 137 / 3;
    advance(h, (uint64_t)llround(interval * 3000) + 1, true);
    assert(h->clickCount == 3001);
    for (unsigned i = 0; i < h->clickCount; ++i)
        assert(h->clicks[i].frame == (uint64_t)llround(interval * i));
    for (unsigned i = 0; i < h->eventCount; ++i)
        assert(h->events[i].number == i + 1 && h->events[i].beat == i % 4);
    destroy(h);
}
static void stalledUIAndRestart(void) {
    FDMConfig c = config(); c.bpm = 240;
    Harness *h = create(c);
    advance(h, 12000 * 600 + 1, false);
    assert(h->clickCount == 601); // Ring full cannot interrupt the clock.
    collect(h);
    assert(h->eventCount == 512);
    h->eventCount = 0;
    advance(h, 12000 * 601 + 1, true);
    assert(h->events[0].number == 602);
    uint64_t oldEpoch = h->events[0].epoch;
    FDMEngineStop(h->engine);
    unsigned clicks = h->clickCount;
    advance(h, h->frame + 20000, true);
    assert(h->clickCount == clicks);
    uint64_t epoch = FDMEngineStart(h->engine);
    h->eventCount = 0;
    uint64_t startFrame = h->frame;
    advance(h, startFrame + 1, true);
    assert(epoch != oldEpoch && h->events[0].epoch == epoch);
    assert(h->events[0].beat == 0 && h->events[0].number == 1);
    assert(h->clicks[h->clickCount-1].frame == startFrame);
    destroy(h);
}
static void barSequencePositions(void) {
    FDMConfig c = config(); c.gap = 2; c.gapBars = 2; c.subdivisions = 3;
    Harness *h = create(c);
    advance(h, 384001, true); // Four 4-beat bars plus the next cycle's downbeat.
    assert(h->eventCount == 17);
    for (unsigned i = 0; i < h->eventCount; ++i) {
        FDMBeatEvent e = h->events[i];
        unsigned bar = (i / 4) % 4;
        assert(e.cycleAudibleBars == 2 && e.cycleBar == bar);
        assert(e.gapBarsRemaining == (bar < 2 ? 0 : 4 - bar));
        assert(e.beat == i % 4);
    }
    // Gap Off commits on the next bar and removes all sequence state.
    c.gap = 0;
    FDMEngineConfigure(h->engine, c);
    advance(h, 480001, true);
    FDMBeatEvent last = h->events[h->eventCount - 1];
    assert(last.beat == 0 && last.config.gap == 0);
    assert(last.cycleAudibleBars == 0 && last.cycleBar == 0);
    destroy(h);
}
static void coalescedEdits(void) {
    FDMConfig c = config();
    Harness *h = create(c);
    advance(h, 6000, true);
    c.bpm = 60; c.subdivisions = 4; c.voice = 1;
    FDMEngineConfigure(h->engine, c);
    advance(h, 12000, true);
    c.bpm = 240; c.subdivisions = 2; c.voice = 4;
    FDMEngineConfigure(h->engine, c);
    advance(h, 36001, true);
    assert(h->events[1].hostTime == 24000 && h->events[1].config.bpm == 240);
    assert(h->events[1].config.voice == 4 && h->events[1].config.subdivisions == 2);
    assert(h->events[2].hostTime == 36000 && h->events[2].number == 3);
    assert(h->clicks[1].frame == 24000 && h->clicks[2].frame == 30000);
    destroy(h);
}
static void *writeControls(void *engine) {
    FDMConfig first = config(), second = config();
    second.bpm = 240; second.voice = 4; second.subdivisions = 3;
    for (unsigned i = 0; i < 200000; ++i)
        FDMEngineConfigure(engine, i % 2 ? first : second);
    return NULL;
}
static void concurrentControls(void) {
    Harness *h = create(config());
    pthread_t writer;
    assert(pthread_create(&writer, NULL, writeControls, h->engine) == 0);
    advance(h, 48000 * 20, true);
    assert(pthread_join(writer, NULL) == 0);
    assert(h->eventCount > 30);
    for (unsigned i = 0; i < h->eventCount; ++i) {
        FDMBeatEvent e = h->events[i];
        assert((e.config.bpm == 120 && e.config.voice == 0 && e.config.subdivisions == 1) ||
               (e.config.bpm == 240 && e.config.voice == 4 && e.config.subdivisions == 3));
        assert(e.number == i + 1 && e.beat == i % 4);
    }
    destroy(h);
}
static void cappedMeter(void) {
    FDMConfig c = config(); c.beats = 9;
    Harness *h = create(c);
    advance(h, 168001, true);
    assert(h->eventCount == 8);
    for (unsigned i = 0; i < h->eventCount; ++i) {
        assert(h->events[i].config.beats == 7);
        assert(h->events[i].beat == i % 7);
        assert(h->events[i].number == i + 1);
    }
    destroy(h);
}
static void sparseNoteModes(void) {
    for (int mode = -2; mode <= -1; ++mode) {
        FDMConfig c = config(); c.subdivisions = mode;
        Harness *h = create(c);
        advance(h, 264001, true); // Twelve quarter-note visual beats.
        unsigned interval = mode == -2 ? 4 : 2;
        assert(h->eventCount == 12 && h->clickCount == 12 / interval);
        for (unsigned i = 0; i < h->eventCount; ++i) {
            assert(h->events[i].beat == i % 4 && h->events[i].number == i + 1);
            assert(h->events[i].hostTime == i * 24000);
            assert(h->events[i].config.subdivisions == mode);
        }
        for (unsigned i = 0; i < h->clickCount; ++i)
            assert(h->clicks[i].frame == i * interval * 24000);
        destroy(h);
    }
}
static void sparseOddMeter(void) {
    FDMConfig c = config(); c.beats = 3; c.subdivisions = -2;
    Harness *h = create(c);
    advance(h, 192001, true);
    assert(h->eventCount == 9 && h->clickCount == 3);
    for (unsigned i = 0; i < h->eventCount; ++i)
        assert(h->events[i].beat == i % 3);
    for (unsigned i = 0; i < h->clickCount; ++i)
        assert(h->clicks[i].frame == i * 96000);
    assert(h->clicks[0].value == 1);
    assert(h->clicks[1].value == 2 && h->clicks[2].value == 2);
    destroy(h);
}
static void sparseLiveChanges(void) {
    FDMConfig c = config(); c.subdivisions = 2;
    Harness *h = create(c);
    advance(h, 6000, true);
    c.subdivisions = -1;
    FDMEngineConfigure(h->engine, c);
    advance(h, 54000, true);
    c.subdivisions = 4;
    FDMEngineConfigure(h->engine, c);
    advance(h, 90001, true);
    const uint64_t expected[] = {0, 12000, 48000, 72000, 78000, 84000, 90000};
    assert(h->clickCount == sizeof(expected) / sizeof(expected[0]));
    for (unsigned i = 0; i < h->clickCount; ++i)
        assert(h->clicks[i].frame == expected[i]);
    assert(h->eventCount == 4);
    for (unsigned i = 0; i < h->eventCount; ++i)
        assert(h->events[i].number == i + 1 && h->events[i].beat == i);
    destroy(h);
}
static void sparseGapBars(void) {
    FDMConfig c = config(); c.subdivisions = -2; c.gap = 1; c.gapBars = 1;
    Harness *h = create(c);
    advance(h, 192001, true);
    assert(h->eventCount == 9 && h->clickCount == 2);
    assert(h->clicks[0].frame == 0 && h->clicks[1].frame == 192000);
    for (unsigned i = 0; i < h->eventCount; ++i) {
        assert(h->events[i].gapBarsRemaining == (i >= 4 && i < 8 ? 1 : 0));
        assert(h->events[i].cycleBar == (i / 4) % 2);
    }
    destroy(h);
}
static void meterEditsPreserveGapCycle(void) {
    FDMConfig c = config(); c.beats = 3; c.gap = 2; c.gapBars = 2;
    Harness *h = create(c);
    // Audible bars of 3 then 2 beats, silent bars of 2 then 4 beats.
    advance(h, 1, true);
    c.beats = 2;
    FDMEngineConfigure(h->engine, c);
    advance(h, 5 * 24000 + 1, true);
    c.beats = 4;
    FDMEngineConfigure(h->engine, c);
    advance(h, 11 * 24000 + 1, true);
    assert(h->eventCount == 12 && h->clickCount == 6);
    assert(h->clicks[5].frame == 11 * 24000 && h->clicks[5].value == 1);
    for (unsigned i = 0; i < 12; ++i) {
        FDMBeatEvent e = h->events[i];
        assert(e.config.beats == (i < 3 ? 3 : i < 7 ? 2 : 4));
        assert(e.cycleBar == (i < 3 ? 0 : i < 5 ? 1 : i < 7 ? 2 : i < 11 ? 3 : 0));
        assert(e.gapBarsRemaining == (i < 5 ? 0 : i < 7 ? 2 : i < 11 ? 1 : 0));
        assert(e.number == i + 1 && e.hostTime == i * 24000);
    }
    destroy(h);
}

static void gapAndAccentGrid(void) {
    // At 480 Hz, 120 BPM gives 240 frames per beat, divisible by every subdivision.
    const int gaps[] = {0, 1, 2, 4};
    for (unsigned beats = 1; beats <= 7; ++beats)
    for (int division = 1; division <= 4; ++division)
    for (unsigned g = 0; g < 4; ++g)
    for (unsigned length = 1; length <= 8; ++length) {
        FDMConfig c = config();
        c.beats = beats; c.subdivisions = division; c.gap = gaps[g]; c.gapBars = length;
        c.accent = length % 2 == 0;
        Harness *h = createAtRate(c, 480);
        unsigned bars = c.gap ? (unsigned)c.gap + length : 1;
        unsigned total = beats * bars * 2;
        advance(h, total * 240, true);
        assert(h->eventCount == total);
        unsigned click = 0;
        for (unsigned i = 0; i < total; ++i) {
            unsigned bar = (i / beats) % bars;
            bool silent = c.gap && bar >= (unsigned)c.gap;
            assert(h->events[i].gapBarsRemaining == (silent ? bars - bar : 0));
            assert(h->events[i].beat == i % beats);
            if (silent) continue;
            for (int sub = 0; sub < division; ++sub) {
                assert(click < h->clickCount);
                assert(h->clicks[click].frame == i * 240 + sub * 240 / division);
                assert(h->clicks[click].value == (sub ? 3 : c.accent && i % beats == 0 ? 1 : 2));
                ++click;
            }
        }
        assert(click == h->clickCount);
        destroy(h);
    }
}

static void invalidPointers(void) {
    assert(!FDMEngineCreate(0, 0) && !FDMEngineCreate(NAN, 0));
    FDMEngineConfigure(NULL, config());
    assert(!FDMEngineStart(NULL));
    FDMEngineStop(NULL);
    FDMEngineDestroy(NULL);
    FDMBeatEvent event;
    assert(!FDMEnginePoll(NULL, &event));
    float output[] = {1, 2};
    FDMEngineRender(NULL, output, 2, 0, 1);
    assert(output[0] == 0 && output[1] == 0);
    FDMEngine *engine = FDMEngineCreate(48000, 1);
    assert(engine);
    assert(!FDMEngineSetVoice(engine, 0, 0, NULL, 1));
    assert(!FDMEngineSetVoice(engine, 5, 0, output, 2));
    FDMEngineStart(engine);
    FDMEngineRender(engine, NULL, 2, 0, 1);
    FDMEngineRender(engine, output, 0, 0, 1);
    assert(!FDMEnginePoll(engine, &event));
    FDMEngineRender(engine, output, 2, 42, 1);
    assert(!FDMEnginePoll(engine, NULL));
    assert(FDMEnginePoll(engine, &event) && event.hostTime == 42);
    FDMEngineDestroy(engine);
}

int main(void) {
    invalidPointers();
    meterEditsPreserveGapCycle(); gapAndAccentGrid();
    nextBeatAndBar(); finishCurrentSubdivision(); gapCountdown();
    editsDuringGap(); gapEditAtBar(); randomWholeBars();
    fractionalClock(); stalledUIAndRestart(); coalescedEdits(); concurrentControls(); barSequencePositions();
    cappedMeter();
    sparseNoteModes(); sparseOddMeter(); sparseLiveChanges(); sparseGapBars();
    puts("Transport: 19 regression scenarios passed.");
    return 0;
}

