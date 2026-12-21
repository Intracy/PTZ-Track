#import <Foundation/Foundation.h>
#import "Tracking.h"
@interface SonyHTTP:NSObject
- (int)zoomPosition; // -1 when the camera does not report a position
@property(copy) NSString *ip,*user,*password;
- (NSString *)request:(Drive)drive position:(BOOL)position;
- (NSString *)moveZoom:(int)speed;
- (NSString *)movePanTilt:(Drive)drive;
@end
