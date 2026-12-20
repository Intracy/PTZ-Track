#import "Regie.h"
#import <CommonCrypto/CommonDigest.h>

static NSString *base64Digest(NSString *value){
    NSData *bytes=[value dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(bytes.bytes,(CC_LONG)bytes.length,hash);
    return [[NSData dataWithBytes:hash length:sizeof(hash)] base64EncodedStringWithOptions:0];
}

@implementation Regie {
    NSURLSessionWebSocketTask *socket;
    NSString *secret,*pollID;
    double sent,lastOff,firstOff;
    BOOL transition;
}
@synthesize connected=_connected;
- (void)close{
    [socket cancelWithCloseCode:NSURLSessionWebSocketCloseCodeNormalClosure reason:nil];
    socket=nil;secret=nil;pollID=nil;
    _program=_connected=transition=NO;
    firstOff=lastOff=sent=0;
}
- (void)failure:(NSURLSessionWebSocketTask *)task{
    if(socket!=task)return;
    [self close];
    if(_notice)_notice(@"OBS getrennt · WebSocket und Passwort prüfen");
}
- (void)send:(NSDictionary *)packet{
    NSData *bytes=[NSJSONSerialization dataWithJSONObject:packet options:0 error:nil];
    NSString *text=[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
    NSURLSessionWebSocketTask *task=socket;
    [task sendMessage:[[NSURLSessionWebSocketMessage alloc] initWithString:text] completionHandler:^(NSError *err){
        if(err)dispatch_async(dispatch_get_main_queue(),^{[self failure:task];});
    }];
}
- (NSString *)request:(NSString *)type data:(NSDictionary *)data{
    NSString *key=NSUUID.UUID.UUIDString;
    [self send:@{@"op":@6,@"d":@{@"requestType":type,@"requestId":key,@"requestData":data}}];
    return key;
}
- (void)take:(NSString *)scene live:(BOOL)live{
    if(!_connected || !scene.length)return;
    if(live){lastOff=firstOff=0;pollID=nil;}
    [self request:live?@"SetCurrentProgramScene":@"SetCurrentPreviewScene" data:@{@"sceneName":scene}];
}
- (void)poll:(double)now{
    if(!_connected||!_source.length||now-sent<.35)return;
    if(pollID && now-sent<1)return;
    sent=now;
    pollID=[self request:@"GetSourceActive" data:@{@"sourceName":_source}];
}
- (BOOL)offAirAt:(double)now{
    return _connected&&!transition&&firstOff>0&&lastOff-firstOff>=.6&&now-lastOff<.5;
}
- (void)handle:(NSDictionary *)message time:(double)now{
    if(![message isKindOfClass:NSDictionary.class])return;
    NSDictionary *d=message[@"d"];
    if(![d isKindOfClass:NSDictionary.class])return;
    switch([message[@"op"] intValue]){
        case 0:{
            NSMutableDictionary *identify=[@{@"rpcVersion":@1,@"eventSubscriptions":@((1<<2)|(1<<4)|(1<<17))} mutableCopy];
            NSDictionary *auth=d[@"authentication"];
            if([auth isKindOfClass:NSDictionary.class]){
                NSString *inner=base64Digest([secret stringByAppendingString:auth[@"salt"]?:@""]);
                identify[@"authentication"]=base64Digest([inner stringByAppendingString:auth[@"challenge"]?:@""]);
            }
            secret=nil;[self send:@{@"op":@1,@"d":identify}];break;
        }
        case 2:
            _connected=YES;
            if(_notice)_notice(@"OBS verbunden · Vorschau");
            break;
        case 5:{
            NSString *event=d[@"eventType"];
            if([event isEqual:@"SceneTransitionStarted"])transition=YES;
            if([event isEqual:@"SceneTransitionEnded"])transition=NO;
            if([event isEqual:@"InputActiveStateChanged"] &&
               ![d[@"eventData"][@"inputName"] isEqual:_source])break;
            if([event isEqual:@"InputActiveStateChanged"] || [event isEqual:@"CurrentProgramSceneChanged"]
               || [event hasPrefix:@"SceneTransition"]){
                lastOff=firstOff=0;pollID=nil;
            }
            break;
        }
        case 7:{
            BOOL ok=[d[@"requestStatus"][@"result"] boolValue];
            if([d[@"requestType"] isEqual:@"GetSourceActive"]){
                if(![pollID isEqual:d[@"requestId"]])break;
                pollID=nil;
                NSNumber *active=d[@"responseData"][@"videoActive"];
                if(!ok||![active isKindOfClass:NSNumber.class]||active.boolValue||transition||now-sent>.5){
                    lastOff=firstOff=0;
                    if(!ok&&_notice)_notice(@"OBS · Quelle unbekannt, Rückfahrt gesperrt");
                }else{
                    if(!firstOff||now-lastOff>.65)firstOff=now;
                    lastOff=now;
                }
            }else if(_notice){
                _notice(!ok?@"OBS · Szene oder Studio-Modus prüfen":
                    [d[@"requestType"] isEqual:@"SetCurrentProgramScene"]?@"OBS · Programmschnitt bestätigt":@"OBS · Vorschau bestätigt");
            }
            break;
        }
    }
}
- (void)receive{
    NSURLSessionWebSocketTask *task=socket;
    [task receiveMessageWithCompletionHandler:^(NSURLSessionWebSocketMessage *msg,NSError *error){
        dispatch_async(dispatch_get_main_queue(),^{
            if(self->socket!=task)return;
            if(error||!msg.string){[self failure:task];return;}
            NSDictionary *data=[NSJSONSerialization JSONObjectWithData:[msg.string dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
            [self handle:data time:NSProcessInfo.processInfo.systemUptime];
            if(self->socket==task)[self receive];
        });
    }];
}
- (void)openWithPassword:(NSString *)password{
    [self close];secret=password;
    socket=[NSURLSession.sharedSession webSocketTaskWithURL:[NSURL URLWithString:@"ws://127.0.0.1:4455"]];
    [socket resume];[self receive];
}
@end
