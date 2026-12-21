#import "ZoomMotor.h"

@implementation ZoomMotor {
    SonyHTTP *camera;
    dispatch_queue_t queue;
    dispatch_source_t timer;
    int requested, sent;
    double expires;
    BOOL closed;
}
@synthesize fault=_fault;
- (instancetype)initWithCamera:(SonyHTTP *)client{
    if((self=[super init])){
        camera=client;
        queue=dispatch_queue_create("ptz.zoom",DISPATCH_QUEUE_SERIAL);
        timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,queue);
        // Keep the timeout independent of the UI, decoder and pan/tilt requests.
        dispatch_source_set_timer(timer,DISPATCH_TIME_NOW,20*NSEC_PER_MSEC,2*NSEC_PER_MSEC);
        __weak ZoomMotor *weak=self;
        dispatch_source_set_event_handler(timer,^{[weak refresh];});
        dispatch_resume(timer);
    }
    return self;
}
- (NSString *)fault{
    @synchronized(self){return _fault;}
}
- (void)drive:(int)speed until:(double)deadline{
    @synchronized(self){
        requested=speed;expires=deadline;
    }
}
- (void)brake{
    if(!sent)return;
    for(int attempt=0;attempt<3;attempt++){
        if([[camera moveZoom:0] isEqual:@"OK"]){sent=0;return;}
    }
    @synchronized(self){_fault=@"Zoom-Stopp unbestätigt!";}
}
- (void)refresh{
    int next;
    @synchronized(self){
        if(closed||_fault)return;
        next=NSProcessInfo.processInfo.systemUptime<expires?requested:0;
    }
    if(next==sent)return;
    if(!next||next*sent<0){[self brake];return;}
    // An unanswered request may already have reached the camera.
    sent=next;
    NSString *reply=[camera moveZoom:sent];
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
