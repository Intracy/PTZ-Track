#include "Tracking.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

// Approximate normal-mode angular speeds (Sony CGI manual, p. 84).
static double rate(int i){
    const double values[]={0,1.1,1.3,1.6,2.2,2.9,6.7,11};
    assert(abs(i)<=7);
    return copysign(values[abs(i)],i);
}

// Delayed image feedback at 40 Hz, stationary subject with slight detector noise.
static void settle(int speed,int lag,int fov,int offset){
    Track t={0};
    Drive last={0},q[10]={0};
    double x=.56+offset*.012,y=.41-offset*.012;
    int starts=0,flip=0,px=0,py=0;
    for(int i=0;i<600;i++){
        Box b={x+.003*sin(i*.7),y+.004*cos(i*.5),.22,.86,.95,false};
        Drive m=sonyVector(follow(&t,&b,1,i*.025,3,speed,.08),last);
        if((m.pan||m.tilt)&& !last.pan&&!last.tilt)starts++;
        if(m.pan*px<0||m.tilt*py<0)flip++;
        if(m.pan)px=m.pan;
        if(m.tilt)py=m.tilt;
        last=m;
        x-=rate(q[i%lag].pan)*.025/fov;
        y-=rate(q[i%lag].tilt)*.025/(fov*.5625);
        q[i%lag]=m;
    }
    assert(!last.pan&&!last.tilt&&starts<=3&&flip<=2);
    assert(fabs(x-.50)<=.08&&fabs(y-.48)<=.08);
}

int main(void){
    for(int speed=0;speed<3;speed++){
        Track t={0};
        int prev=0;
        for(int i=0;i<100;i++){
            Box b={.84,.48,.12,.65,.95,false};
            Drive d=follow(&t,&b,1,i*.025,1,speed,.08);
            assert(d.pan>=prev&&d.pan<=prev+1&&!d.tilt);
            prev=d.pan;
        }
        assert(prev==(speed==0?3:speed==1?5:7));
        Drive lost=follow(&t,NULL,0,2.50,1,speed,.08);
        assert(!lost.pan&&!lost.tilt);
        for(int lag=4;lag<=10;lag+=3)
            for(int fov=4;fov<=32;fov*=2)
                for(int offset=0;offset<20;offset++)settle(speed,lag,fov,offset);
    }
    puts("PASS: speed ramps, immediate loss stop, 720 close-up cases with 100-250 ms image delay");
}
