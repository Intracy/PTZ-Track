#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
@interface Feed : NSObject
@property(atomic) BOOL cancelled;
@property(atomic) double deadline;
- (int)read:(NSString *)url tcp:(BOOL)tcp frame:(void (^)(CGImageRef image,double stamp))handler;
@end
