#import "SonyHTTP.h"
#include <assert.h>

// Intercept the request before libcurl. This test never opens a socket.
@interface Recorder : SonyHTTP
@property(copy) NSString *path,*reply;
@end
@implementation Recorder
- (NSString *)sendPath:(NSString *)path position:(BOOL)position timeout:(long)timeout{
    self.path=path;
    return self.reply?:@"OK";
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
        [r moveZoom:-1];assert([r.path isEqual:@"command/ptzf.cgi?Move=wide,1"]);
        [r moveZoom:0];assert([r.path isEqual:@"command/ptzf.cgi?Move=stop,zoom"]);
        r.reply=@"AbsolutePTZF=fff0,0020,0000,0000";
        assert([r zoomPosition]==0 && [r.path isEqual:@"command/inquiry.cgi?inq=ptzf"]);
        assert([[r request:(Drive){0} position:YES] isEqual:@"P -16 T 32 Z 0"]);
        r.reply=@"AbsolutePTZF=0000,0000,4000,8000";
        assert([r zoomPosition]==16384);
        r.reply=@"Sony HTTP 401";assert([r zoomPosition]==-1);
        r.reply=@"AbsolutePTZF=0000,0000,000,0000";assert([r zoomPosition]==-1);
        puts("PASS: CGI slow wide, zoom stop, position feedback and malformed response");
        puts("PASS: eight Sony CGI directions, stop and finite manual step");
    }
}
