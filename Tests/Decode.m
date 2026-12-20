#import "Feed.h"
#include <assert.h>
int main(int argc,char **argv){
    @autoreleasepool {
        if(argc!=2)return 2;
        Feed *feed=[Feed new];
        __block int count=0;
        [feed read:[NSString stringWithUTF8String:argv[1]] tcp:YES frame:^(CGImageRef img,double stamp){
            assert(CGImageGetWidth(img)==640 && CGImageGetHeight(img)==360);
            count++;
        }];
        printf("Decoded frames: %d\n",count);
        return count==15?0:1;
    }
}
