#include "Tracking.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>

static int frame(Track *t,int i,double height,int speed){
    Box b={.5,.48,.32,height,.96,false};
    return follow(t,&b,1,i*.025,3,speed,.08).zoom;
}
int main(void){
    for(int setting=0;setting<=7;setting++)for(int profile=0;profile<3;profile++){
        Track t={.zoomLimit=setting};
        int prev=0,limit=setting?setting:2+2*profile;
        for(int i=0;i<180;i++){
            int z=frame(&t,i,.36,profile);
            assert(z>=prev && z<=prev+1 && z<=limit);
            prev=z;
        }
        assert(prev==limit);
        t.zoomLimit=1;
        for(int i=180;i<230;i++){
            int z=frame(&t,i,.36,profile);
            assert(z>=1 && z<=prev && z>=prev-1);
            prev=z;
        }
        assert(prev==1);
        assert(follow(&t,NULL,0,5.75,3,profile,.08).zoom==0);
    }
    puts("PASS: all zoom limits, motion profiles, on-air speed reduction, loss");
    // Simulate a delayed lens and a noisy upper-body box at 40 FPS.
    for(int limit=1;limit<=7;limit++){
        Track t={.zoomLimit=limit};
        int delay[6]={0},last=0,starts=0,peak=0,slow=0;
        double height=.38;
        for(int i=0;i<1100;i++){
            int z=frame(&t,i,height+.003*sin(i*.27),1);
            assert(z>=0&&z<=limit);
            if(!last&&z)starts++;
            if(z>peak)peak=z;
            if(z && z<peak)slow++;
            if(!z&&last)assert(last==1);
            height+=delay[i%6]*.035*.025;
            delay[i%6]=z;last=z;
        }
        printf("Near, limit %d: peak %d, starts %d, height %.1f%%\n",limit,peak,starts,height*100);
        assert(starts==1&&last==0&&height>.81&&height<.90);
        if(limit>1)assert(slow>0);
    }
    // Faster multiplicative lens model. Sweep 100 to 250 ms of feedback delay.
    for(int lag=4;lag<=10;lag+=3)for(int limit=1;limit<=7;limit++){
        Track run={.zoomLimit=limit};
        int queue[10]={0},last=0,starts=0;
        double height=.38;
        for(int i=0;i<800;i++){
            int z=frame(&run,i,height+.003*sin(i*.27),1);
            assert(z>=0&&z<=limit&&abs(z-last)<=1);
            if(!last&&z)starts++;
            height*=exp(queue[i%lag]*.12*.025);
            assert(height<.91);
            queue[i%lag]=z;last=z;
        }
        assert(starts==1&&last==0&&height>.81&&height<.90);
    }
    puts("PASS: 21 faster lens scenarios, one continuous approach and no reversal");
    Track t={0};
    for(int i=0;i<120;i++)assert(frame(&t,i,.86+.035*sin(i*.12),1)==0);
    for(int i=120;i<180;i++)frame(&t,i,.95,1);
    assert(t.last.zoom<0);
    puts("PASS: quiet near target and wide correction");
}
