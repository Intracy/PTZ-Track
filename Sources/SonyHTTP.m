#import "SonyHTTP.h"
#include <arpa/inet.h>
#include <curl/curl.h>

static size_t appendChunk(char *ptr,size_t size,size_t n,void *buffer){
    NSMutableData *data=(__bridge NSMutableData *)buffer;
    if(data.length+size*n>262144)return 0;
    [data appendBytes:ptr length:size*n];
    return size*n;
}
@implementation SonyHTTP
- (NSString *)movePanTilt:(Drive)d{
    if(d.pan < -7 || d.pan > 7 || d.tilt < -7 || d.tilt > 7)return @"PT-Tempo ungültig";
    NSString *path=@"command/ptzf.cgi?Move=stop,pantilt";
    if(d.pan||d.tilt){
        NSString *horizontal=d.pan>0?@"right":@"left";
        NSString *vertical=d.tilt>0?@"down":@"up";
        NSString *direction=!d.pan?vertical:!d.tilt?horizontal:
            [NSString stringWithFormat:@"%@-%@",vertical,horizontal];
        path=[NSString stringWithFormat:@"command/ptzf.cgi?Move=%@,%d",
              direction,MAX(abs(d.pan),abs(d.tilt))];
    }
    return [self sendPath:path position:NO timeout:300];
}
- (NSString *)moveZoom:(int)speed{
    if(speed < -7 || speed > 7)return @"Zoomtempo ungültig";
    NSString *path=speed==0?@"command/ptzf.cgi?Move=stop,zoom":
        [NSString stringWithFormat:@"command/ptzf.cgi?Move=%@,%d",speed>0?@"tele":@"wide",abs(speed)];
    return [self sendPath:path position:NO timeout:300];
}
- (NSString *)request:(Drive)d position:(BOOL)position{
    NSString *path=@"command/inquiry.cgi?inq=ptzf";
    if(!position){
        // A manual test step must remain finite even if the network fails.
        if(d.pan||d.tilt){
            int x=MAX(-48,MIN(48,6*d.pan)),y=MAX(-36,MIN(36,-6*d.tilt));
            path=[NSString stringWithFormat:@"command/ptzf.cgi?RelativePanTilt=%04x,%04x,3",x&65535,y&65535];
        }else return @"Ruhe";
    }
    NSString *reply=[self sendPath:path position:position timeout:900];
    int coords[3];
    if(!position)return reply;
    if(![self parsePosition:reply into:coords])return [reply containsString:@"="]?@"Position unbekannt":reply;
    return [NSString stringWithFormat:@"P %d T %d Z %d",coords[0],coords[1],coords[2]];
}
- (int)zoomPosition{
    NSString *reply=[self sendPath:@"command/inquiry.cgi?inq=ptzf" position:YES timeout:300];
    int coords[3];
    return [self parsePosition:reply into:coords]&&coords[2]>=0?coords[2]:-1;
}
- (NSString *)sendPath:(NSString *)path position:(BOOL)position timeout:(long)timeout{
    struct in_addr address;
    if(inet_pton(AF_INET,self.ip.UTF8String,&address)!=1)return @"IPv4 erforderlich";
    NSString *base=[NSString stringWithFormat:@"http://%@/",self.ip];
    CURL *curl=curl_easy_init();
    if(!curl)return @"HTTP nicht verfügbar";
    NSMutableData *data=[NSMutableData data];
    curl_easy_setopt(curl,CURLOPT_URL,[base stringByAppendingString:path].UTF8String);
    curl_easy_setopt(curl,CURLOPT_REFERER,base.UTF8String);
    curl_easy_setopt(curl,CURLOPT_PROXY,"");
    curl_easy_setopt(curl,CURLOPT_FOLLOWLOCATION,0L);
    curl_easy_setopt(curl,CURLOPT_HTTPAUTH,(long)CURLAUTH_DIGEST);
    curl_easy_setopt(curl,CURLOPT_USERNAME,self.user.UTF8String);
    curl_easy_setopt(curl,CURLOPT_PASSWORD,self.password.UTF8String);
    curl_easy_setopt(curl,CURLOPT_TIMEOUT_MS,timeout);
    curl_easy_setopt(curl,CURLOPT_NOSIGNAL,1L);
    curl_easy_setopt(curl,CURLOPT_WRITEFUNCTION,appendChunk);
    curl_easy_setopt(curl,CURLOPT_WRITEDATA,(__bridge void *)data);
    CURLcode result=curl_easy_perform(curl);
    long status=0;
    curl_easy_getinfo(curl,CURLINFO_RESPONSE_CODE,&status);
    curl_easy_cleanup(curl);
    if(result!=CURLE_OK)return [NSString stringWithFormat:@"Netzwerkfehler %d",result];
    if(status<200||status>=300)return [NSString stringWithFormat:@"Sony HTTP %ld",status];
    if(!position)return @"OK";
    NSString *answer=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    answer=answer.stringByRemovingPercentEncoding?:answer;
    if(!answer.length)return @"Keine Positionsdaten";
    return [answer rangeOfString:@"AbsolutePTZF=" options:NSCaseInsensitiveSearch].location==NSNotFound?
        @"Position unbekannt":answer;
}
- (BOOL)parsePosition:(NSString *)answer into:(int *)coords{
    if(!answer.length)return NO;
    NSRegularExpression *regex=[NSRegularExpression regularExpressionWithPattern:@"AbsolutePTZF=([0-9a-f]{4}),([0-9a-f]{4}),([0-9a-f]{4})," options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *m=[regex firstMatchInString:answer options:0 range:NSMakeRange(0,answer.length)];
    if(!m)return NO;
    for(int i=0;i<3;i++)coords[i]=(int16_t)strtol([answer substringWithRange:[m rangeAtIndex:i+1]].UTF8String,NULL,16);
    return YES;
}
@end
