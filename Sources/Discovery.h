#import <Foundation/Foundation.h>

// Read-only camera lookup, independent of the RTSP and motor queues.
@interface Discovery : NSObject
+ (NSDictionary *)cameraFromData:(NSData *)data;
+ (NSArray<NSDictionary *> *)search:(NSString **)error;
@end
