#include "Background.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static Drive sample(Track *t,int tick,Box b,FrameHints h,bool thirds,int shot){
    return followFrame(t,&b,1,tick*.05,shot,1,.08,&h,thirds);
}
int main(void){
    // Background moves left 4px and up 2px as the lens pans right.
    uint8_t a[BW*BH],b[BW*BH];
    srand(42);
    for(int i=0;i<BW*BH;i++)a[i]=rand()%256;
    memset(b,0,sizeof b);
    for(int y=0;y<BH-2;y++)for(int x=0;x<BW-4;x++)b[y*BW+x]=a[(y+2)*BW+x+4];
    double shift=0;
    assert(sceneShift(a,b,NULL,0,&shift) && fabs(shift+4./BW)<.00001);
    memset(b,0,sizeof b);assert(!sceneShift(a,b,NULL,0,&shift));
    puts("PASS: pan compensation and textureless background");
    for(int dir=-1;dir<=1;dir+=2){
        Track t={0};Drive d={0};
        Box body={.5,.48,.2,.67,.95,false};
        FrameHints h={.sampled=true,.count=1,.faces={{.5,.22,.07,.10,dir}}};
        for(int i=0;i<30;i++)d=sample(&t,i,body,h,true,1);
        assert(t.composition.direction==dir && d.pan*dir>0);
        assert(fabs(t.composition.anchor-(.5-dir/6.))<.001);
        for(int i=30;i<45;i++)d=sample(&t,i,body,h,false,1);
        assert(t.composition.anchor==.5 && !d.pan);
        // Conflicting head turn must lose to sustained movement.
        h.faces[0].look=-dir;
        for(int i=45;i<65;i++){
            body.x+=.006*dir;h.faces[0].x=body.x;
            d=sample(&t,i,body,h,true,1);
        }
        assert(t.composition.direction==dir && d.pan*dir>0);
        h.backgroundKnown=true;h.backgroundDx=-.012*dir;
        for(int i=65;i<84;i++){
            body.x+=h.backgroundDx;h.faces[0].x=body.x;
            sample(&t,i,body,h,true,1);
            assert(t.composition.direction*dir>=0 || t.composition.walkingUntil<i*.05);
            assert(t.composition.walking==dir);
        }
        h.backgroundDx=0;
        for(int i=84;i<106;i++)sample(&t,i,body,h,true,1);
        assert(t.composition.direction==-dir);
        for(int i=106;i<130;i++){
            body.x-=.006*dir;
            sample(&t,i,body,(FrameHints){0},true,1);
        }
        assert(t.composition.walking==-dir);
        for(int i=130;i<175;i++)sample(&t,i,body,(FrameHints){0},true,1);
        assert(!t.composition.direction && t.composition.anchor==.5);
    }
    puts("PASS: both thirds, centre, walk over look, reversal, no self-pan flip and neutral fallback");
    Track t={0};
    Box upper={.5,.48,.4,.86,.96,false};
    FrameHints h={.sampled=true,.count=1,.faces={{.59,.29,.12,.19,1}}};
    Drive d={0};
    for(int i=0;i<25;i++)d=sample(&t,i,upper,h,false,3);
    assert(d.pan>0 && fabs(t.composition.aimX-.59)<.002 && !d.zoom);
    for(int i=25;i<55;i++)d=sample(&t,i,upper,h,false,1);
    assert(!d.pan && fabs(t.composition.aimX-.5)<.002);
    t=(Track){0};h.count=2;h.faces[1]=(Face){.38,.29,.12,.19,-1};
    for(int i=0;i<25;i++)d=sample(&t,i,upper,h,true,3);
    assert(!t.composition.hasFace && !t.composition.direction && !d.pan);
    h.count=1;upper.w=.81;
    for(int i=25;i<60;i++)sample(&t,i,upper,h,true,3);
    assert(t.composition.anchor>.43);
    d=followFrame(&t,NULL,0,3.1,3,1,.08,&h,true);
    assert(!d.pan&&!d.tilt&&!d.zoom);
    puts("PASS: close face vs whole body, ambiguous faces, shoulder margin and loss");
}
