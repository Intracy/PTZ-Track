#include "Tracking.h"
#include <math.h>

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
    t->zoomIntent=0;
    return t->last;
}

Drive follow(Track *t,const Box *boxes,int count,double now,int profile,int speed,double anticipation){
    if(t->active && now-t->seen>(t->locked?3.0:0.35))*t=(Track){0};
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
        double a=1-exp(-dt/.07);
        double vx=clip((b.x-t->target.x)/dt,.7),vy=clip((b.y-t->target.y)/dt,.6);
        if(t->hits){
            t->vx=.75*t->vx+.25*vx;
            t->vy=.75*t->vy+.25*vy;
        }
        // Filter size separately so steps or arm movements cannot pump the zoom.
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
    double goal[]={.45,2./3,.70,.86};
    double lead=clip(t->vx*.22,.08);
    double ahead=fmin(.20,fmax(0,anticipation));
    double ex=b.x-.5+lead+t->vx*ahead;
    double ey=b.y-(profile>=2?.46:.48)+t->vy*ahead;
    double dead[]={.07,.05,.035};
    Drive d={axis(ex,dead[speed],speed,t->last.pan),axis(ey,dead[speed]*.8,speed,t->last.tilt),0};
    double error=goal[profile]-t->target.h;
    int intent=error>.05?1:error<-.05?-1:0;
    bool edge=b.x-b.w/2<.025||b.x+b.w/2>.975||b.y-b.h/2<.015||
              (profile<2 && b.y+b.h/2>.985);
    if(intent>0 && (fabs(ex)>.12 || fabs(ey)>.14 || edge))intent=0;
    if(edge && (b.h>.7 || b.w>.65))intent=-1;
    if(b.partial)intent=0;
    if(intent!=t->zoomIntent){t->zoomIntent=intent;t->zoomSince=now;}
    if(intent && now-t->zoomSince>=.30)d.zoom=intent;
    return t->last=d;
}
