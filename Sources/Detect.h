#import <Vision/Vision.h>
#import "Tracking.h"
static inline int detectBody(CGImageRef image,BOOL upper,Box boxes[64]){
    VNDetectHumanRectanglesRequest *request=[VNDetectHumanRectanglesRequest new];
    request.revision=VNDetectHumanRectanglesRequestRevision2;
    request.upperBodyOnly=upper;
    VNImageRequestHandler *handler=[[VNImageRequestHandler alloc] initWithCGImage:image options:@{}];
    NSError *error=nil;
    if(![handler performRequests:@[request] error:&error])return -1;
    int count=0;
    for(VNHumanObservation *person in request.results){
        if(count==64)break;
        CGRect r=person.boundingBox;
        boxes[count++]=(Box){CGRectGetMidX(r),1-CGRectGetMidY(r),r.size.width,r.size.height,person.confidence,false};
    }
    return count;
}

// A cropped presenter must never trigger zoom-in based on a truncated box.
// Use upper-body hits when the full-body detector has no usable observation.
static inline int detect(CGImageRef image,BOOL upper,Box boxes[64]){
    int n=detectBody(image,upper,boxes);
    if(upper||n<0)return n;
    for(int i=0;i<n;i++)if(boxes[i].score>=.42 && boxes[i].h>.06)return n;
    n=detectBody(image,YES,boxes);
    for(int i=0;i<n;i++)boxes[i].partial=true;
    return n;
}
