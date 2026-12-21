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

#import "Background.h"

static inline void measureBackground(CGImageRef image,Background *prev,const Box *boxes,
                                     int count,double stamp,FrameHints *hints){
    uint8_t pixels[BW*BH];
    CGColorSpaceRef space=CGColorSpaceCreateDeviceGray();
    CGContextRef ctx=CGBitmapContextCreate(pixels,BW,BH,8,BW,space,kCGImageAlphaNone);
    CGColorSpaceRelease(space);
    if(!ctx)return;
    CGContextSetInterpolationQuality(ctx,kCGInterpolationLow);
    CGContextDrawImage(ctx,CGRectMake(0,0,BW,BH),image);
    CGContextRelease(ctx);
    if(prev->stamp>0 && stamp-prev->stamp<=.15)
        hints->backgroundKnown=sceneShift(prev->gray,pixels,boxes,count,&hints->backgroundDx);
    memcpy(prev->gray,pixels,sizeof(pixels));
    prev->stamp=stamp;
}

static inline CGPoint landmarkCenter(VNFaceLandmarkRegion2D *region){
    CGPoint p=CGPointZero;
    for(NSUInteger i=0;i<region.pointCount;i++){
        p.x+=region.normalizedPoints[i].x;p.y+=region.normalizedPoints[i].y;
    }
    return CGPointMake(p.x/region.pointCount,p.y/region.pointCount);
}

// Estimate head turn from the nose's horizontal displacement along the eye line.
// Face landmarks stay in memory for this frame only.
static inline int headTurn(VNFaceObservation *face){
    VNFaceLandmarks2D *m=face.landmarks;
    if(!m.leftEye.pointCount||!m.rightEye.pointCount||!m.nose.pointCount)return 0;
    CGPoint l=landmarkCenter(m.leftEye),r=landmarkCenter(m.rightEye),nose=landmarkCenter(m.nose);
    double x=r.x-l.x,y=r.y-l.y;
    if(fabs(x)<.16 || fabs(y)>fabs(x)*.8)return 0;
    double shift=((nose.x-.5*(l.x+r.x))*x+(nose.y-.5*(l.y+r.y))*y)/(x*x+y*y);
    if(x<0)shift=-shift;
    return shift>.14?1:shift<-.14?-1:0;
}

static inline void measureFaces(CGImageRef image,FrameHints *hints){
    VNDetectFaceLandmarksRequest *request=[VNDetectFaceLandmarksRequest new];
    VNImageRequestHandler *handler=[[VNImageRequestHandler alloc] initWithCGImage:image options:@{}];
    if(![handler performRequests:@[request] error:nil])return;
    hints->sampled=true;
    for(VNFaceObservation *f in request.results){
        CGRect r=f.boundingBox;
        if(f.confidence<.60 || r.size.width*CGImageGetWidth(image)<22)continue;
        hints->faces[hints->count++]=(Face){CGRectGetMidX(r),1-CGRectGetMidY(r),r.size.width,r.size.height,headTurn(f)};
        if(hints->count==16)break;
    }
}
