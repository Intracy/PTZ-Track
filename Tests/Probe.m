#import "Feed.h"
#import "Detect.h"
int main(int argc,char **argv){
    @autoreleasepool {
        if(argc!=2)return 2;
        NSString *input=[NSString stringWithUTF8String:argv[1]];
        if([input containsString:@"@"])return 2;
        Feed *feed=[Feed new];
        __block int frames=0,errors=0,people=0,locked=0;
        __block Track t={0};
        int result=[feed read:input tcp:YES frame:^(CGImageRef img,double time){
            Box boxes[64];
            int n=detect(img,NO,boxes);
            if(n<0)errors++;
            people+=MAX(n,0);
            follow(&t,boxes,MAX(n,0),time,1,1,.08);
            locked+=t.locked&&t.found;
            if(++frames>=60 || errors>=3)feed.cancelled=YES;
        }];
        printf("Frames %d, Vision errors %d, detections %d, locked frames %d, decoder status %d\n",frames,errors,people,locked,result);
        return (frames>0 && errors==0)?0:1;
    }
}
