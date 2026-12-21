#include "Tracking.h"
#include <math.h>
#include <stdlib.h>

static double clip(double x,double m){return fmax(-m,fmin(m,x));}
static int axis(double error,double zone,int speed,int prev){
    if(fabs(error)<zone || error*prev<0)return 0;
    double gain[]={12,21,30};
    int target=(error<0?-1:1)*(1+(int)((fabs(error)-zone)*gain[speed]));
    int step=speed==2?2:1;
    return (int)clip(prev+clip(target-prev,step),speed==0?4:speed==1?7:10);
}
static Drive hold(Track *t){
    t->last=(Drive){0};
    t->zoomIntent=0;t->heightRate=0;
    return t->last;
}

// Start outside a wider band than the one in which we coast to a stop.
// Predict a growing subject slightly ahead to account for the video delay.
static int zoomSpeed(Track *t,Box b,int profile,int speed,double now,double ex,double ey){
    const double goal[]={.45,2./3,.70,.86};
    int prior=t->last.zoom;
    double error=goal[profile]-t->target.h;
    double remaining=fabs(error)-fmin(.060,fmax(0,(error>0?1:-1)*t->heightRate*.22));
    int sign=error>0?1:-1;
    bool running=prior*sign>0;
    bool edge=b.x-b.w/2<.025||b.x+b.w/2>.975||b.y-b.h/2<.015||
              (profile<2 && b.y+b.h/2>.985);
    bool blocked=sign>0 && (edge || fabs(ex)>(running?.18:.12) || fabs(ey)>(running?.19:.14));
    if(b.partial||blocked||remaining<=(running?.026:.067)){
        t->zoomIntent=0;return 0;
    }
    if(t->zoomIntent!=sign){
        t->zoomIntent=sign;t->zoomSince=now;
        return 0;
    }
    if(now-t->zoomSince<.30)return 0;
    int limit=zoomCeiling(t->zoomLimit,speed);
    int rate=abs(prior);
    if(!rate){t->zoomChanged=now;return sign;}
    // Accelerate in discrete camera speeds, brake earlier at higher speeds.
    // Separate thresholds avoid toggling between gears on noisy measurements.
    double elapsed=now-t->zoomChanged;
    if((rate>limit || (rate>1 && remaining<.055+.045*(rate-1))) && elapsed>=.09){
        rate--;t->zoomChanged=now;
    }else if(rate<limit && remaining>.078+.045*rate && elapsed>=.20){
        rate++;t->zoomChanged=now;
    }
    return sign*rate;
}

Drive follow(Track *t,const Box *boxes,int count,double now,int profile,int speed,double anticipation){
    if(t->active && now-t->seen>(t->locked?3.0:0.35))*t=(Track){.zoomLimit=t->zoomLimit};
    double dt=fmax(0.001,now-t->seen);
    int idx=-1;
    double best=1e6,second=1e6;
    for(int i=0;i<count;i++){
        Box b=boxes[i],old=t->target;
        if(b.score<0.42 || b.h<.06 || b.w<.01)continue;
        double cost=fabs(b.x-.5);
        if(t->active){
            double dx=b.x-old.x-t->vx*fmin(.18,dt),dy=b.y-old.y-t->vy*fmin(.18,dt);
            double distance=hypot(dx,dy*.65),size=fabs(log(b.h/old.h));
            if(distance>fmin(.29,.07+.32*old.w+.23*dt)||size>.67)continue;
            cost=distance+.09*size;
        }
        if(cost<best){second=best;best=cost;idx=i;}
        else if(cost<second)second=cost;
    }
    t->found=false;
    if(idx<0 || (t->active && second-best<.027)){
        t->hits=0;
        return hold(t);
    }
    Box b=boxes[idx];
    if(!t->hits || dt>.15){
        t->first=now;t->hits=0;
        t->vx=t->vy=0;
    }
    if(!t->active){
        t->active=true;t->target=b;
    }else{
        double a=1-exp(-dt/.14);
        double vx=clip((b.x-t->target.x)/dt,.7),vy=clip((b.y-t->target.y)/dt,.6);
        if(t->hits){
            t->vx=.75*t->vx+.25*vx;
            t->vy=.75*t->vy+.25*vy;
        }
        double growth=clip((b.h-t->target.h)*a/dt,.45);
        t->heightRate+=(1-exp(-dt/.18))*(growth-t->heightRate);
        t->target=(Box){b.x,b.y,t->target.w+a*(b.w-t->target.w),
                        t->target.h+a*(b.h-t->target.h),b.score,b.partial};
    }
    t->seen=now;t->found=true;
    if(t->hits<3)t->hits++;
    if(!reliable(t))return hold(t);
    t->locked=true;
    if(now-t->moved<.09)return t->last;
    t->moved=now;
    // Vision whole-body mode for 0/1, upper-body coordinates for 2/3.
    double lead=clip(t->vx*.22,.08);
    double ahead=fmin(.20,fmax(0,anticipation));
    double ex=b.x-.5+lead+t->vx*ahead;
    double ey=b.y-(profile==2?.46:.48)+t->vy*ahead;
    double dead[]={.07,.05,.035};
    Drive d={axis(ex,dead[speed],speed,t->last.pan),axis(ey,dead[speed]*.8,speed,t->last.tilt),0};
    d.zoom=zoomSpeed(t,b,profile,speed,now,ex,ey);
    return t->last=d;
}
