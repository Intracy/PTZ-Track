#include "Tracking.h"
#include <math.h>
#include <stdlib.h>

static double clip(double x,double m){return fmax(-m,fmin(m,x));}
static void filterAxis(AxisFilter *a,double error,double dt,int speed){
    const double tau[]={.145,.100,.065};
    if(!a->initialized){a->error=error;a->initialized=true;}
    else a->error+=(1-exp(-dt/tau[speed]))*(error-a->error);
}

static int axis(AxisFilter *a,double raw,double velocity,double zone,int speed,int profile,int prev,double now){
    // Distinct start and stop thresholds prevent tiny changes from pulsing the motor.
    const double acceleration[]={.22,.15,.09};
    const double gain[]={11,17,22};
    const int limits[]={3,5,7};
    int limit=limits[speed]-(profile==3?(speed==0?1:2):profile==2?1:0);
    int sign=a->error<0?-1:1;
    double distance=fabs(a->error),elapsed=now-a->changed;
    int rate=abs(prev);
    if(a->direction && now-a->changed<.32){
        double approach=-a->direction*velocity;
        if(approach>a->response)a->response=approach;
    }
    if(!prev){
        if(distance<zone || raw*sign<zone*.70 || (a->changed && elapsed<.32 && distance<.17))return 0;
        // At long focal lengths, even the lowest speed can carry the subject
        // across the entire dead band before the next image arrives. Bound a
        // small return correction by the observed response to the last move.
        a->trimTime=(sign!=a->direction && elapsed<1.2 && distance<.16 && a->response>.20)
            ?fmax(.09,(distance-zone*.28)/a->response-.04):0;
        a->direction=sign;a->response=0;
        a->started=a->changed=now;return sign;
    }
    // Stop immediately on crossing the subject. When approaching, use the
    // leading measurement to brake before the slower filter settles.
    double ahead=raw*(prev<0?-1:1);
    if(a->trimTime && now-a->started>=a->trimTime && ahead<.16){a->changed=now;return 0;}
    if(ahead<=0 || sign*prev<0){a->changed=now;return 0;}
    double closing=fmax(0,velocity*(prev<0?1:-1));
    double remaining=fmin(distance,ahead+.012)-fmin(.11,.15*closing);
    if(remaining<zone*.51){a->changed=now;return 0;}
    double demand=1+(remaining-zone)*gain[speed];
    if(rate>1 && (rate>limit || demand<rate-.28) && elapsed>=.085){
        rate--;a->changed=now;
    }else if(rate<limit && demand>rate+.75 && elapsed>=acceleration[speed] &&
             (!a->trimTime || ahead>=.16) && (profile<2 || now-a->started>=.20 || ahead>.22)){
        rate++;a->changed=now;
    }
    return sign*rate;
}

Drive sonyVector(Drive desired,Drive previous){
    int x=abs(desired.pan),y=abs(desired.tilt);
    int signX=(desired.pan>0)-(desired.pan<0),signY=(desired.tilt>0)-(desired.tilt<0);
    bool diagonal=previous.pan && previous.tilt;
    double ratio=diagonal?.52:.76;
    if(x<y*ratio)return (Drive){0,desired.tilt,0};
    if(y<x*ratio)return (Drive){desired.pan,0,0};
    int rate=x<y?x:y;
    return (Drive){signX*rate,signY*rate,0};
}
static Drive hold(Track *t){
    t->horizontal=t->vertical=(AxisFilter){0};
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

static bool fits(Face f,Box b,bool upper){
    if(b.h<.06 || b.w<.01)return false;
    double fromTop=(f.y-b.y)/b.h+.5;
    return fabs(f.x-b.x)<b.w*.52 && fromTop>-.06 && fromTop<(upper?.52:.32)
        && f.h<b.h*(upper?.85:.50);
}

// Only the face belonging unambiguously to the locked subject may steer framing.
static void compose(Track *t,const Box *boxes,int count,int idx,const FrameHints *h,
                    bool thirds,int profile,double now,double dt,double dx){
    Composition *c=&t->composition;
    Box b=boxes[idx];
    bool upper=profile>=2 || b.partial;
    if(h && h->sampled){
        const Face *match=NULL;
        for(int i=0;i<h->count;i++){
            Face f=h->faces[i];
            if(!fits(f,b,upper))continue;
            if(match){match=NULL;break;}
            match=&h->faces[i];
            for(int j=0;j<count;j++){
                if(j!=idx && boxes[j].score>=.42 && fits(f,boxes[j],upper)){
                    match=NULL;break;
                }
            }
            if(!match)break;
        }
        int look=match?match->look:0;
        if(match){
            c->faceX=match->x-b.x;c->faceY=match->y-b.y;
            c->faceTime=now;c->hasFace=true;
        }
        if(look!=c->pendingLook || !match){
            c->pendingLook=look;c->lookSince=now;
        }else if(look && now-c->lookSince>=.30){
            c->look=look;c->lookUntil=now+.65;
        }
    }
    if(now-c->faceTime>.32){c->hasFace=false;c->pendingLook=0;}
    bool useFace=upper&&c->hasFace;
    double alpha=1-exp(-dt/.16);
    c->offsetX+=alpha*((useFace?clip(c->faceX,.16):0)-c->offsetX);
    c->offsetY+=alpha*((useFace?clip(c->faceY+.19,.09):0)-c->offsetY);
    c->aimX=b.x+c->offsetX;c->aimY=b.y+c->offsetY;

    // Subtract the measured motion of the background. When texture is missing,
    // avoid treating a corrective camera pan as a change of walking direction.
    bool known=h&&h->backgroundKnown;
    double velocity=known?(dx-h->backgroundDx)/dt:(now<c->panUntil?0:dx/dt);
    c->motion+=(1-exp(-dt/.19))*(clip(velocity,.80)-c->motion);
    int walk=c->motion>.065?1:c->motion<-.065?-1:0;
    if(walk!=c->pendingWalk){c->pendingWalk=walk;c->walkSince=now;}
    if(walk && now-c->walkSince>=.17){
        c->walking=walk;c->walkingUntil=now+.78;
    }
    c->thirds=thirds;
    c->direction=!thirds?0:now<c->walkingUntil?c->walking:now<c->lookUntil?c->look:0;
    // A rightward subject belongs on the left third. Reduce the shift if a
    // wide close-up would otherwise lose the back of the head or shoulders.
    double margin=fmin(.5,t->target.w*.5+.035);
    double desired=.5-c->direction/6.;
    if(c->direction>0)desired=fmin(.5,fmax(desired,margin+c->offsetX));
    if(c->direction<0)desired=fmax(.5,fmin(desired,1-margin+c->offsetX));
    if(!c->anchor)c->anchor=.5;
    c->anchor+=clip(desired-c->anchor,.32*dt);
}

Drive followFrame(Track *t,const Box *boxes,int count,double now,int profile,int speed,double anticipation,
                  const FrameHints *hints,bool thirds){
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
        // Keep the side across a blink, never transfer it to a new target.
        if(!t->locked || dt>.4)t->composition=(Composition){.panUntil=t->composition.panUntil};
        else{
            t->composition.motion=0;
            t->composition.pendingWalk=t->composition.pendingLook=0;
        }
    }
    double dx=t->hits?b.x-t->target.x:0;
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
    compose(t,boxes,count,idx,hints,thirds,profile,now,dt,dx);
    if(t->hits<3)t->hits++;
    if(!reliable(t))return hold(t);
    t->locked=true;
    if(b.partial){t->last.zoom=0;t->zoomIntent=0;}
    // Vision whole-body mode for 0/1, upper-body coordinates for 2/3.
    Composition *c=&t->composition;
    double ahead=fmin(.20,fmax(0,anticipation));
    double ex=c->aimX-c->anchor+t->vx*ahead;
    double ey=c->aimY-(profile==2?.46:.48)+t->vy*ahead;
    filterAxis(&t->horizontal,ex,dt,speed);
    filterAxis(&t->vertical,ey,dt,speed);
    if(now-t->moved<.09)return t->last;
    t->moved=now;
    double dead[]={.07,.05,.035};
    double floor=profile==3?.052:profile==2?.042:0;
    Drive d={axis(&t->horizontal,ex,t->vx,fmax(dead[speed],floor),speed,profile,t->last.pan,now),
             axis(&t->vertical,ey,t->vy,fmax(dead[speed]*.8,floor),speed,profile,t->last.tilt,now),0};
    d.zoom=zoomSpeed(t,b,profile,speed,now,ex,ey);
    return t->last=d;
}

Drive follow(Track *t,const Box *boxes,int count,double now,int profile,int speed,double anticipation){
    return followFrame(t,boxes,count,now,profile,speed,anticipation,NULL,false);
}
