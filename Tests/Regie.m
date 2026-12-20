#import "Regie.h"
#include <assert.h>

@interface Regie (Test)
- (void)handle:(NSDictionary *)message time:(double)now;
@end
@interface Stub:Regie
@property(strong) NSDictionary *last;
@end
@implementation Stub
- (void)send:(NSDictionary *)packet{self.last=packet;}
@end
static void sample(Stub *s,double now,BOOL active){
    [s poll:now];
    NSDictionary *d=s.last[@"d"];
    assert([d[@"requestType"] isEqual:@"GetSourceActive"]);
    [s handle:@{@"op":@7,@"d":@{@"requestType":d[@"requestType"],@"requestId":d[@"requestId"],
        @"requestStatus":@{@"result":@YES},@"responseData":@{@"videoActive":@(active)}}} time:now+.01];
}
int main(void){
    @autoreleasepool {
        Stub *s=[Stub new];s.source=@"Camera";
        assert(![s offAirAt:10]);
        [s handle:@{@"op":@2,@"d":@{}} time:10];
        assert(s.connected&&!s.program);
        [s take:@"Demo" live:s.program];
        assert([s.last[@"d"][@"requestType"] isEqual:@"SetCurrentPreviewScene"]);
        sample(s,10,NO);
        assert(![s offAirAt:10.1]);
        sample(s,10.4,NO);sample(s,10.8,NO);
        assert([s offAirAt:10.9]);
        assert(![s offAirAt:11.5]);
        sample(s,11.6,YES);assert(![s offAirAt:11.7]);
        [s handle:@{@"op":@5,@"d":@{@"eventType":@"SceneTransitionStarted"}} time:12];
        for(int i=0;i<5;i++)sample(s,12+i*.4,NO);
        assert(![s offAirAt:13.7]);
        [s handle:@{@"op":@5,@"d":@{@"eventType":@"SceneTransitionEnded"}} time:14];
        sample(s,14,NO);sample(s,14.4,NO);sample(s,14.8,NO);
        assert([s offAirAt:14.9]);
        s.program=YES;[s take:@"Demo" live:s.program];
        assert([s.last[@"d"][@"requestType"] isEqual:@"SetCurrentProgramScene"]);
        assert(![s offAirAt:14.95]);
        [s close];assert(!s.connected&&!s.program&&![s offAirAt:15]);
        puts("PASS: OBS preview, active, unknown, stale, transition, explicit live, disconnect");
    }
}
