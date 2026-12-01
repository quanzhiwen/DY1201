#ifndef DY1201_LIVE_LIKE_POLICY_H
#define DY1201_LIVE_LIKE_POLICY_H
#include <stdbool.h>
#include <math.h>
#include <stddef.h>
#include <string.h>

enum { DY1201LiveLikeDefaultTarget = 100, DY1201LiveLikeMaximumTarget = 9999,
       DY1201LiveLikeMaximumPending = 20 };

static inline unsigned DY1201LiveLikeTarget(double value) {
    if (!isfinite(value) || value < 1) return DY1201LiveLikeDefaultTarget;
    return value > DY1201LiveLikeMaximumTarget ? DY1201LiveLikeMaximumTarget : (unsigned)value;
}
static inline double DY1201LiveLikeInterval(double value) {
    if (!isfinite(value) || value <= 0) return 1.0;
    return round(fmin(2.0, fmax(.1, value)) * 10.0) / 10.0;
}
static inline double DY1201LiveLikePause(double value) {
    if (!isfinite(value) || value <= 0) return 1.5;
    return round(fmin(3.0, fmax(1.0, value)) * 10.0) / 10.0;
}

static inline double DY1201LiveLikeNativeGap(double interval) {
    return fmin(.7, DY1201LiveLikeInterval(interval) - .15);
}
static inline double DY1201LiveLikeInitialDelay(double interval, double nativeGap) {
    double reset = isfinite(nativeGap) && nativeGap > 0 ? nativeGap + .15 : 0;
    return fmax(DY1201LiveLikeInterval(interval), reset);
}
static inline const char *DY1201LiveLikeResolveRoom(const char *const *rooms, size_t count) {
    const char *room = NULL;
    for (size_t i = 0; i < count; i++) {
        const char *candidate = rooms[i];
        if (!candidate || !*candidate || !strcmp(candidate, "0")) continue;
        if (room && strcmp(room, candidate)) return NULL;
        room = candidate;
    }
    return room;
}
static inline bool DY1201LiveLikeSameAccount(const char *initial, const char *current) {
    return !strcmp(initial ? initial : "", current ? current : "");
}

typedef struct {
    unsigned target, emitted, assigned, confirmed;
    double nextAction, pendingSince, interval, pause;
    bool failed;
} DY1201LiveLikeProgress;

static inline bool DY1201LiveLikeComplete(const DY1201LiveLikeProgress *p) {
    return !p->failed && p->target > 0 && p->emitted == p->target && p->confirmed == p->target;
}
static inline bool DY1201LiveLikeTimedOut(const DY1201LiveLikeProgress *p, double now) {
    return p->emitted > p->confirmed && now - p->pendingSince >= 30.0;
}
static inline bool DY1201LiveLikeCanEmit(const DY1201LiveLikeProgress *p, double now) {
    return !p->failed && p->emitted < p->target && now >= p->nextAction &&
        p->emitted - p->confirmed < DY1201LiveLikeMaximumPending && !DY1201LiveLikeTimedOut(p, now);
}
static inline bool DY1201LiveLikeAccept(DY1201LiveLikeProgress *p, double now) {
    if (!DY1201LiveLikeCanEmit(p, now)) return false;
    if (p->emitted == p->confirmed) p->pendingSince = now;
    p->emitted++;
    double delay = DY1201LiveLikeInterval(p->interval);
    if (p->emitted % 20 == 0) delay = fmax(delay, DY1201LiveLikePause(p->pause));
    p->nextAction = now + delay;
    return true;
}
static inline unsigned DY1201LiveLikeAssign(DY1201LiveLikeProgress *p, unsigned batch) {
    unsigned available = p->emitted - p->assigned;
    unsigned credited = batch < available ? batch : available;
    p->assigned += credited;
    return credited;
}
static inline bool DY1201LiveLikeConfirm(DY1201LiveLikeProgress *p, unsigned credit, bool success, double now) {
    if (p->failed || !credit || credit > p->assigned - p->confirmed) return false;
    if (!success) { p->failed = true; return false; }
    p->confirmed += credit;
    p->pendingSince = p->emitted > p->confirmed ? now : 0;
    return true;
}
#endif
