#include <assert.h>
#include <stdio.h>
#include "Tracking.h"
static Drive step(Track *t,Box b,double time){return follow(t,&b,1,time,1,1,.08);}
int main(void){
    Track t={0};
    Box a={.5,.48,.16,2./3,.9,false};
    Drive d=step(&t,a,0);
    assert(!t.locked && !d.pan && !d.tilt && !d.zoom);
    for(int i=1;i<=20;i++)d=step(&t,a,i*.05);
    assert(t.locked&&t.found&&!d.pan&&!d.tilt&&!d.zoom);
    Box two[]={a,a};two[0].x=.8;two[1].x=.48;
    follow(&t,two,2,1.1,1,1,.08);
    assert(t.found&&t.target.x==.48);
    two[0].x=.47;
    d=follow(&t,two,2,1.2,1,1,.08);
    assert(!t.found && !d.zoom && !d.pan);
    d=follow(&t,NULL,0,2.0,1,1,.08);
    assert(t.locked&&!t.found&&!d.pan&&!d.tilt&&!d.zoom);
    follow(&t,NULL,0,5.0,1,1,.08);
    assert(!t.active&&!t.locked);
    a.h=.34;
    for(int i=0;i<20;i++)d=step(&t,a,6+i*.05);
    assert(d.zoom>0);
    a.partial=true;
    for(int i=0;i<20;i++)d=step(&t,a,7+i*.05);
    assert(!d.zoom);
    t=(Track){0};a.h=.84;a.partial=false;
    for(int i=0;i<20;i++)d=step(&t,a,8+i*.05);
    assert(d.zoom<0);
    for(int i=0;i<20;i++){
        a.x+=.01;a.y-=.01;
        d=step(&t,a,9+i*.05);
    }
    assert(d.pan>0&&d.tilt<0&&d.pan<=7);
    Box small=a;small.score=.1;
    d=step(&t,small,10.1);
    assert(!t.found&&!d.pan&&!d.tilt&&!d.zoom);
    puts("PASS: lock, neutral, target retention, ambiguity, loss, release, zoom, crop, reverse, axes, low confidence");
    t=(Track){0};a=(Box){.75,.48,.16,.5,.9,false};
    step(&t,a,0);
    d=step(&t,a,.26);
    assert(!reliable(&t) && !d.pan);
    step(&t,a,.36);
    follow(&t,NULL,0,.4,1,1,.08);
    step(&t,a,.45);
    assert(!reliable(&t));
    step(&t,a,.575);
    d=step(&t,a,.71);
    assert(reliable(&t) && d.pan>0);
    Box overlap[]={a,a};
    d=follow(&t,overlap,2,.75,1,1,.08);
    assert(!reliable(&t) && !d.pan);
    d=step(&t,a,.8);
    assert(!reliable(&t) && !d.pan);
    step(&t,a,.93);
    d=step(&t,a,1.06);
    assert(reliable(&t) && d.pan>0);
    puts("PASS: sparse hits, interrupted acquisition, overlap, fresh confirmation");
}
