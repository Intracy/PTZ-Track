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
@implementation SonyHTTP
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

@implementation Controller (AutoTest)
- (void)waitForRequest{
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:1];
    while((busy||headMotor) && deadline.timeIntervalSinceNow>.90)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.005]];
    assert(!busy);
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
int main(void){
    @autoreleasepool {checkMotor();checkHead();[[Controller new] runTests];}
    return 0;
}
