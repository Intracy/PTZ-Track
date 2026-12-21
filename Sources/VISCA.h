#pragma once
#include "Tracking.h"
#include <stdint.h>
typedef struct {
    int fd;
    uint32_t seq;
    Drive last;
    double sent,ack;
    int missing;
    bool moved,confirmed,reset;
    int pan,tilt,rx,err;
    uint32_t firstMotion,zoomQuery;
    bool wide;
} Sony;
int sonyOpen(Sony *s,const char *ipv4,double now);
void sonyQueryZoom(Sony *s);
int sonyUpdate(Sony *s,Drive d,double now);
void sonyClose(Sony *s);
