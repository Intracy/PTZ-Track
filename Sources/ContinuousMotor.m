#import "ContinuousMotor.h"

@implementation ContinuousMotor {
    SonyHTTP *camera;
    MotorGroup group;
    dispatch_queue_t queue;
    dispatch_source_t timer;
    Drive requested, sent;
    double expires,changed;
    BOOL closed;
}
@synthesize fault=_fault;
- (instancetype)initWithCamera:(SonyHTTP *)client group:(MotorGroup)kind{
    if((self=[super init])){
        camera=client;group=kind;
        queue=dispatch_queue_create(kind==Lens?"ptz.zoom":"ptz.pantilt",DISPATCH_QUEUE_SERIAL);
        timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,queue);
        dispatch_source_set_timer(timer,DISPATCH_TIME_NOW,20*NSEC_PER_MSEC,2*NSEC_PER_MSEC);
        __weak ContinuousMotor *weak=self;
        dispatch_source_set_event_handler(timer,^{[weak refresh];});
        dispatch_resume(timer);
    }
    return self;
}
- (NSString *)fault{
    @synchronized(self){return _fault;}
}
- (void)drive:(Drive)drive until:(double)deadline{
    // Coalesce updates while awaiting a reply. Never queue a backlog of positions.
    @synchronized(self){
        requested=drive;expires=deadline;
    }
}
- (NSString *)send:(Drive)d{
    return group==Lens?[camera moveZoom:d.zoom]:[camera movePanTilt:d];
}
- (void)brake{
    if(!sent.pan&&!sent.tilt&&!sent.zoom)return;
    for(int attempt=0;attempt<3;attempt++){
        if([[self send:(Drive){0}] isEqual:@"OK"]){
            sent=(Drive){0};changed=NSProcessInfo.processInfo.systemUptime;
            return;
        }
    }
    @synchronized(self){_fault=group==Lens?@"Zoom-Stopp unbestätigt!":@"PT-Stopp unbestätigt!";}
}
- (void)refresh{
    Drive next;
    double now=NSProcessInfo.processInfo.systemUptime;
    @synchronized(self){
        if(closed||_fault)return;
        next=now<expires?requested:(Drive){0};
    }
    if(group==Lens)next=(Drive){0,0,next.zoom};
    else next=sonyVector(next,sent);
    if(next.pan==sent.pan && next.tilt==sent.tilt && next.zoom==sent.zoom)return;
    if((!next.pan&&!next.tilt&&!next.zoom) || next.pan*sent.pan<0 ||
       next.tilt*sent.tilt<0 || next.zoom*sent.zoom<0){
        [self brake];return;
    }
    if(group==PanTilt){
        // Rate-limit real camera changes even after a late network response,
        // arming at full preview speed, or switching between diagonals.
        if(now-changed<.085)return;
        int previous=MAX(abs(sent.pan),abs(sent.tilt));
        int rate=MAX(abs(next.pan),abs(next.tilt));
        int ramp=MIN(previous+1,MAX(previous-1,rate));
        next.pan=(next.pan>0?1:next.pan<0?-1:0)*ramp;
        next.tilt=(next.tilt>0?1:next.tilt<0?-1:0)*ramp;
    }
    // A timed-out motion command may already have reached the camera.
    sent=next;changed=now;
    NSString *reply=[self send:sent];
    if(![reply isEqual:@"OK"]){
        @synchronized(self){_fault=reply;}
        [self brake];
    }
}
- (void)shutdown{
    @synchronized(self){closed=YES;}
    dispatch_source_cancel(timer);
    // Drain any in-flight start before the final stop, also on application exit.
    dispatch_sync(queue,^{[self brake];});
}
@end
