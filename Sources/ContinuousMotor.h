#import "SonyHTTP.h"

typedef NS_ENUM(NSInteger, MotorGroup) { Lens, PanTilt };

// Each motor group owns a serial worker and a deadline based on the last frame.
@interface ContinuousMotor : NSObject
@property(atomic,copy,readonly) NSString *fault;
- (instancetype)initWithCamera:(SonyHTTP *)camera group:(MotorGroup)group;
- (void)drive:(Drive)drive until:(double)deadline;
- (void)shutdown;
@end
