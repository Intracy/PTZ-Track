// Exercise the real controller without a window, network session or camera.
#define main appMain
#import "../Sources/Main.m"
#undef main
#include <assert.h>

static int requests;
static Drive sent;
static NSString *result;
static NSMutableArray<NSNumber *> *lens;
static BOOL failStart;
static int failStops;
static NSMutableArray<NSString *> *head;
static int mockZoom;
@implementation SonyHTTP
- (int)zoomPosition{return mockZoom;}
- (NSString *)movePanTilt:(Drive)d{
    @synchronized(head){
        [head addObject:[NSString stringWithFormat:@"%d,%d",d.pan,d.tilt]];
        requests++;sent=d;
        if(!d.pan&&!d.tilt)return @"OK";
        return result;
    }
}
- (NSString *)moveZoom:(int)speed{
    @synchronized(lens){
        [lens addObject:@(speed)];
        if(speed&&failStart)return @"Timeout";
        if(!speed&&failStops>0){failStops--;return @"Timeout";}
        return @"OK";
    }
}
- (NSString *)request:(Drive)d position:(BOOL)query{
    requests++;sent=d;
    return result;
}
@end

static void checkHead(void){
    head=[NSMutableArray new];
    result=@"OK";
    SonyHTTP *client=[SonyHTTP new];
    ContinuousMotor *motor=[[ContinuousMotor alloc] initWithCamera:client group:PanTilt];
    for(int i=0;i<12;i++){
        [motor drive:(Drive){3,0,5} until:clockNow()+.25];
        [NSThread sleepForTimeInterval:.045];
    }
    @synchronized(head){assert(([head isEqual:@[@"1,0",@"2,0",@"3,0"]]));}
    [motor drive:(Drive){-2,2,0} until:clockNow()+.24];
    [NSThread sleepForTimeInterval:.38];
    @synchronized(head){assert(([head isEqual:@[@"1,0",@"2,0",@"3,0",@"0,0",@"-1,1",@"-2,2",@"0,0"]]));}
    [motor drive:(Drive){0,-5,0} until:clockNow()+.25];
    [NSThread sleepForTimeInterval:.065];
    [motor shutdown];
    assert([head.lastObject isEqual:@"0,0"] && head.count==9);
    [head removeAllObjects];requests=0;
    puts("PASS: pan ramp, coalescing, braking before reversal, stale frame and shutdown");
}

static void checkMotor(void){
    lens=[NSMutableArray new];
    SonyHTTP *client=[SonyHTTP new];
    ContinuousMotor *motor=[[ContinuousMotor alloc] initWithCamera:client group:Lens];
    for(int i=0;i<6;i++){
        [motor drive:(Drive){0,0,1} until:clockNow()+.25];
        [NSThread sleepForTimeInterval:.04];
    }
    [motor drive:(Drive){0,0,2} until:clockNow()+.12];
    [NSThread sleepForTimeInterval:.27];
    @synchronized(lens){assert(([lens isEqual:@[@1,@2,@0]]));}
    [motor drive:(Drive){0,0,-1} until:clockNow()+.25];
    [NSThread sleepForTimeInterval:.08];
    [motor shutdown];
    assert(([lens isEqual:@[@1,@2,@0,@(-1),@0]]));
    [lens removeAllObjects];
    failStart=YES;failStops=1;
    motor=[[ContinuousMotor alloc] initWithCamera:client group:Lens];
    [motor drive:(Drive){0,0,1} until:clockNow()+.25];
    [NSThread sleepForTimeInterval:.08];
    [motor shutdown];
    assert(motor.fault && ([lens isEqual:@[@1,@0,@0]]));
    failStart=NO;
    puts("PASS: CGI sends only speed changes, independent timeout, shutdown, lost reply and stop retry");
}

@interface Field:NSObject
@property NSInteger state,selectedSegment;
@property(getter=isEnabled) BOOL enabled;
@property(copy) NSString *title,*stringValue;
@property(strong) id currentEditor;
@end
@implementation Field
@end

@interface Broadcast:Regie
@property int reserveCalls;
@end
@implementation Broadcast
- (BOOL)connected{return YES;}
- (void)take:(NSString *)scene live:(BOOL)live{
    if([scene isEqual:@"Reserve"]&&live)self.reserveCalls++;
}
@end

@implementation Controller (AutoTest)
- (void)waitForRequest{
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:1];
    while((busy||headMotor) && deadline.timeIntervalSinceNow>.90)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.005]];
    assert(!busy);
}
- (void)runRecoveryTests{
    camera.fd=-1;live=YES;feed=[Feed new];
    motorInfo=(id)[Field new];profile=(id)[Field new];
    autoPTZ=(id)[Field new];autoPTZ.state=1;
    user=(id)[Field new];password=(id)[Field new];
    user.stringValue=password.stringValue=@"test";
    result=@"OK";[head removeAllObjects];[lens removeAllObjects];
    obs=[Broadcast new];obs.program=YES;obs.reserve=@"Reserve";
    assert(![self trackingDriveAt:clockNow()].zoom);
    for(int shot=0;shot<4;shot++){
        profile.selectedSegment=shot;
        double now=clockNow();
        track=(Track){0};
        Box b={.5,.48,.18,.5,.9,false};
        latest=now;
        for(int i=0;i<7;i++)drive=follow(&track,&b,1,now-.3+i*.05,shot,1,.08);
        assert(reliable(&track));
        [self tick:nil];assert(armed&&lastLock);
        // The track expires, the controller remembers the loss across that reset.
        drive=follow(&track,NULL,0,now+3.01,shot,1,.08);
        assert(!track.active);
        nextZoomRead=now+100;
        latest=lastLock+2.99;
        assert(![self trackingDriveAt:latest].zoom);
        latest=lastLock+3;
        Drive d=[self trackingDriveAt:latest];
        assert(d.zoom==-1&&!d.pan&&!d.tilt);
        assert([self trackingDriveAt:latest+.26].zoom==0);
        latest+=60.1;
        assert(![self trackingDriveAt:latest].zoom&&searchTimeout);
        [self stop:nil];assert(!lastLock&&!searchStart&&!searchTimeout);
    }
    // Real motor worker with simulated CGI, current frames and an expired subject.
    latest=clockNow();armed=YES;http=[SonyHTTP new];mockZoom=0x2000;
    zoomMotor=[[ContinuousMotor alloc] initWithCamera:http group:Lens];
    headMotor=[[ContinuousMotor alloc] initWithCamera:http group:PanTilt];
    [self resetSearch:latest-3.1];lastTarget=latest-3.1;
    for(int i=0;i<5;i++){
        latest=clockNow();[self tick:nil];
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.04]];
    }
    @synchronized(lens){assert(([lens isEqual:@[@(-1)]]));}
    assert([(Broadcast *)obs reserveCalls]==1&&obs.program);
    obs=nil;
    // A single candidate must not cause zoom pumping. A confirmed lock stops it.
    Box b={.5,.48,.25,.86,.92,false};
    latest=clockNow();drive=follow(&track,&b,1,latest,3,1,.08);
    assert([self trackingDriveAt:latest].zoom==-1);
    for(int i=1;i<=6;i++)drive=follow(&track,&b,1,latest+i*.05,3,1,.08);
    assert(reliable(&track));[self resetSearch:track.seen];
    assert(!searchStart&&armed&&profile.selectedSegment==3);
    [NSThread sleepForTimeInterval:.06];
    @synchronized(lens){assert(([lens isEqual:@[@(-1),@0]]));}
    track=(Track){0};latest=clockNow();[self resetSearch:latest-3.1];
    [self tick:nil];
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.08]];
    mockZoom=0;nextZoomRead=0;latest=clockNow();[self tick:nil];
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.1]];
    latest=clockNow();[self tick:nil];
    assert(wideEnd&&armed);
    [self resetSearch:latest-2.7];[self tick:nil];
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.08]];
    assert(wideEnd&&!searchStart);
    latest=clockNow();lastLock=latest-4;[self tick:nil];
    [NSThread sleepForTimeInterval:.05];
    @synchronized(lens){assert(([lens isEqual:@[@(-1),@0,@(-1),@0]]));}
    [self resetSearch:clockNow()-4];mockZoom=-1;latest=clockNow();[self tick:nil];
    [NSThread sleepForTimeInterval:.055];
    latest=clockNow()-.31;[self tick:nil];
    assert(!armed&&!lastLock&&!searchStart&&!head.count);
    assert(([lens isEqual:@[@(-1),@0,@(-1),@0,@(-1),@0]]));
    puts("PASS: all shots, on-air recovery, 3 s delay, stable lock, wide end, no pan/tilt, timeout and stale feed");
}
- (void)runTests{
    camera.fd=-1;
    autoPTZ=(id)[Field new];motors=(id)[Field new];probe=(id)[Field new];trial=(id)[Field new];
    motorInfo=(id)[Field new];user=(id)[Field new];password=(id)[Field new];
    backend=(id)[Field new];feed=[Feed new];
    autoPTZ.state=NSControlStateValueOn;
    double now=clockNow();
    latest=now;
    Box b={.76,.48,.18,.5,.9,false};
    user.stringValue=@"test";password.stringValue=@"test";
    live=YES;
    for(int i=0;i<5;i++){
        drive=follow(&track,&b,1,now-.25+i*.05,1,1,.08);
        [self tick:nil];assert(!armed);
    }
    drive=follow(&track,&b,1,now,1,1,.08);
    assert(reliable(&track)&&drive.pan>0);
    live=NO;[self tick:nil];assert(!armed);
    live=YES;
    [self autoArmAt:now+.3];assert(!armed);
    password.stringValue=@"";
    [self tick:nil];assert(!armed && [motorInfo.stringValue containsString:@"Zugangsdaten"]);
    password.stringValue=@"test";
    [(Field *)(id)password setCurrentEditor:@1];
    [self tick:nil];assert(!armed);
    [(Field *)(id)password setCurrentEditor:nil];
    result=@"OK";
    [self tick:nil];[self waitForRequest];
    @synchronized(head){assert(armed && requests==1 && sent.pan>0 && autoPTZ.state);}
    [self stop:autoPTZ];[self tick:nil];assert(!armed && !autoPTZ.state);
    autoPTZ.state=NSControlStateValueOn;
    drive=follow(&track,&b,1,now+.04,1,1,.08);
    [self tick:nil];assert(armed);
    [self waitForRequest];
    latest=clockNow()-1;
    [self tick:nil];assert(!armed && !track.active && autoPTZ.state);
    latest=clockNow();
    for(int i=0;i<=5;i++)drive=follow(&track,&b,1,latest-.25+i*.05,1,1,.08);
    result=@"Sony HTTP 401";
    [self tick:nil];[self waitForRequest];
    [self tick:nil];assert(!armed && !autoPTZ.state && [motorInfo.stringValue isEqual:result]);
    [self tick:nil];assert(!armed);
    autoPTZ.state=NSControlStateValueOn;
    [self enable:probe];assert(probing && !autoPTZ.state);
    [self stop:nil];[self tick:nil];assert(!armed);
    autoPTZ.state=NSControlStateValueOn;
    [self enable:trial];assert(testing && !autoPTZ.state);
    [self stop:nil];[self tick:nil];assert(!armed);
    puts("PASS: automatic CGI motion, no file/stale/partial login, stop, recovery, 401, probe and single-step isolation");
}
@end
static void checkDiscovery(void){
    NSString *packet=@"\002MAC:02-00-00-00-00-01\u00ffINFO:network\u00ffMODEL:SRG-X400\u00ffIPADR:192.0.2.10\u00ffNAME:Stage\u00ffWRITE:off\u00ff\003";
    NSDictionary *(^parse)(NSString *)=^NSDictionary *(NSString *s){
        return [Discovery cameraFromData:[s dataUsingEncoding:NSISOLatin1StringEncoding]];
    };
    NSDictionary *cam=parse(packet);
    assert([cam[@"mac"] isEqual:@"020000000001"]&&[cam[@"ip"] isEqual:@"192.0.2.10"]);
    assert([cam[@"model"] isEqual:@"SRG-X400"]&&[cam[@"name"] isEqual:@"Stage"]);
    for(NSString *bad in @[@"CONTROLLER",@"RM-IP500"])
        assert(!parse([packet stringByReplacingOccurrencesOfString:@"SRG-X400" withString:bad]));
    assert(!parse([packet stringByReplacingOccurrencesOfString:@"192.0.2.10" withString:@"bad"]));
    assert(!parse([packet stringByReplacingOccurrencesOfString:@"MAC:" withString:@"MAC:x"]));
    assert(!parse(@"\002ENQ:network\u00ff\003"));
    puts("PASS: Sony discovery response, controller filtering and invalid data");
}

@interface ClipController:Controller
@property int frames;
@end
@implementation ClipController
- (void)show:(CGImageRef)img boxes:(NSData *)boxes count:(int)n stamp:(double)stamp hints:(FrameHints)hints{
    assert(img && CGImageGetWidth(img)==640 && !armed);
    self.frames++;
}
@end

@implementation Studio (MultiTest)
- (void)runMultiple{
    cameras=@[[ClipController new],[ClipController new],[ClipController new]];
    Feed *sessions[3];
    for(int i=0;i<3;i++){
        Controller *c=cameras[i];
        c->number=i+1;c->studio=self;c->camera.fd=-1;
        c->autoPTZ=(id)[Field new];c->autoPTZ.state=1;
        c->analysis=dispatch_queue_create("ptz.vision.test",DISPATCH_QUEUE_SERIAL);
        c->slot=dispatch_semaphore_create(1);
        c->status=(id)[Field new];
        [c begin:i==1?@".build/libx265.mp4":@".build/libx264.mp4" isLive:NO];
        sessions[i]=c->feed;
    }
    double timeout=clockNow()+8;
    for(int turns=0;clockNow()<timeout;turns++){
        [self selectCamera:turns%3];
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.05]];
        int finished=0;
        for(Controller *c in cameras)finished+=[c->status.stringValue isEqual:@"Dateiende"];
        if(finished==3)break;
    }
    for(int i=0;i<3;i++){
        Controller *c=cameras[i];
        assert(c->feed==sessions[i] && [(ClipController *)c frames]>0 && [c->status.stringValue isEqual:@"Dateiende"]);
        c->host=[NSString stringWithFormat:@"192.0.2.%d",i+1];c->live=YES;
    }
    assert([self inUse:@"192.0.2.1" except:cameras[1]] && ![self inUse:@"192.0.2.1" except:cameras[0]]);
    // Synthetic detections make tracking independent of the test clips and Vision model.
    for(int step=0;step<12;step++){
        [self selectCamera:step%3];
        for(Controller *c in cameras){
            Box target={.5+.28*(c->number-2),.48,.18,.5,.9,false};
            c->drive=follow(&c->track,&target,1,1+step*.05,1,1,.08);
        }
    }
    for(Controller *c in cameras)assert(reliable(&c->track));
    assert(cameras[0]->drive.pan<0 && cameras[1]->drive.pan==0 && cameras[2]->drive.pan>0);
    [cameras[1] stop:self];
    assert(cameras[0]->autoPTZ.state && !cameras[1]->autoPTZ.state && cameras[2]->autoPTZ.state);
    [self stopAll:nil];
    for(Controller *c in cameras){
        assert(!c->autoPTZ.state && !c->armed && !c->drive.pan && reliable(&c->track));
        [c disconnect];
    }
    puts("PASS: three concurrent video pipelines, independent tracks, switching, duplicate host and stop scope");
}
@end

int main(void){
    @autoreleasepool {
        checkMotor();checkHead();[[Controller new] runTests];
        [[Controller new] runRecoveryTests];checkDiscovery();[[Studio new] runMultiple];
    }
    return 0;
}
