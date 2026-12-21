#import "SonyHTTP.h"
#include <assert.h>

// Intercept the request before libcurl. This test never opens a socket.
@interface Recorder : SonyHTTP
@property(copy) NSString *path;
@end
@implementation Recorder
- (NSString *)sendPath:(NSString *)path position:(BOOL)position timeout:(long)timeout{
    self.path=path;
    return @"OK";
}
@end
int main(void){
    @autoreleasepool {
        Recorder *r=[Recorder new];
        NSArray *directions=@[@"up-left",@"up",@"up-right",@"left",@"stop",@"right",
                               @"down-left",@"down",@"down-right"];
        int idx=0;
        for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
            NSString *expected=[NSString stringWithFormat:@"command/ptzf.cgi?Move=%@,%@",
                                directions[idx++],x||y?@"2":@"pantilt"];
            [r movePanTilt:(Drive){x*2,y*2,0}];
            assert([r.path isEqual:expected]);
        }
        [r request:(Drive){1,0,0} position:NO];
        assert([r.path hasPrefix:@"command/ptzf.cgi?RelativePanTilt="]);
        puts("PASS: eight Sony CGI directions, stop and finite manual step");
    }
}
