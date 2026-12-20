#import <Foundation/Foundation.h>

@interface Regie : NSObject
@property(copy) NSString *source,*speaker,*reserve;
@property(copy) void (^notice)(NSString *);
@property(nonatomic) BOOL program;
@property(nonatomic,readonly) BOOL connected;
- (void)openWithPassword:(NSString *)password;
- (void)close;
- (void)take:(NSString *)scene live:(BOOL)live;
- (BOOL)offAirAt:(double)now;
- (void)poll:(double)now;
@end
