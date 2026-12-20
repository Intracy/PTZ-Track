#import <Foundation/Foundation.h>
#import "Tracking.h"
@interface SonyHTTP:NSObject
@property int recall;
@property(copy) NSString *ip,*user,*password;
- (NSString *)request:(Drive)drive position:(BOOL)position;
@end
