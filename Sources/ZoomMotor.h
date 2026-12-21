#import "SonyHTTP.h"

// Signed Sony speed. A positive command must be renewed with fresh video.
// Only the serial motor queue touches the hardware.
@interface ZoomMotor : NSObject
@property(atomic,copy,readonly) NSString *fault;
- (instancetype)initWithCamera:(SonyHTTP *)camera;
- (void)drive:(int)speed until:(double)deadline;
- (void)shutdown;
@end
