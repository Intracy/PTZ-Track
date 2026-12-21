#pragma once
#include <stdbool.h>
typedef struct { double x,y,w,h,score; bool partial; } Box; // normalized center; origin top left
typedef struct { int pan,tilt,zoom; } Drive; // positive means right, down, tele
typedef struct { double x,y,w,h; int look; } Face;
typedef struct {
    Face faces[16];
    int count;
    bool sampled,backgroundKnown;
    double backgroundDx;
} FrameHints;
typedef struct {
    double faceX,faceY,faceTime,offsetX,offsetY,aimX,aimY,anchor;
    double motion,walkSince,walkingUntil,lookSince,lookUntil,panUntil;
    int walking,pendingWalk,look,pendingLook,direction;
    bool hasFace,thirds;
} Composition;
typedef struct {
    double error,changed,started,response,trimTime;
    int direction;
    bool initialized;
} AxisFilter;
typedef struct {
    Box target;
    double seen, first, vx, vy, zoomSince, moved, heightRate, zoomChanged;
    bool active, locked, found;
    int zoomIntent, hits, zoomLimit;
    Drive last;
    Composition composition;
    AxisFilter horizontal,vertical;
} Track;

// CGI has one shared speed and eight directions. Suppress small cross-axis
// corrections and retain the current diagonal through quantization noise.
Drive sonyVector(Drive desired,Drive previous);

// 0 follows the motion profile. A manual setting overrides zoom alone.
static inline int zoomCeiling(int setting,int speed){
    return setting>=1&&setting<=7?setting:(speed==0?2:speed==1?4:6);
}

// Keep the identity through short occlusions, but require fresh evidence for motion.
static inline bool reliable(const Track *t){
    return t->found && t->hits>=3 && t->seen-t->first>=.25;
}

Drive follow(Track *t,const Box *boxes,int count,double now,int profile,int speed,double anticipation);
Drive followFrame(Track *t,const Box *boxes,int count,double now,int profile,int speed,double anticipation,
                  const FrameHints *hints,bool thirds);
