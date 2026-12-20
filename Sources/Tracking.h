#pragma once
#include <stdbool.h>
typedef struct { double x,y,w,h,score; bool partial; } Box; // normalized center; origin top left
typedef struct { int pan,tilt,zoom; } Drive; // positive means right, down, tele
typedef struct {
    Box target;
    double seen, first, vx, vy, zoomSince, moved;
    bool active, locked, found;
    int zoomIntent, hits;
    Drive last;
} Track;

// Keep the identity through short occlusions, but require fresh evidence for motion.
static inline bool reliable(const Track *t){
    return t->found && t->hits>=3 && t->seen-t->first>=.25;
}

Drive follow(Track *t,const Box *boxes,int count,double now,int profile,int speed,double anticipation);
