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
- (NSString *)request:(Drive)d position:(BOOL)position{
    struct in_addr address;
    if(inet_pton(AF_INET,self.ip.UTF8String,&address)!=1)return @"IPv4 erforderlich";
    NSString *base=[NSString stringWithFormat:@"http://%@/",self.ip];
    NSString *path=@"command/inquiry.cgi?inq=ptzf";
    if(self.recall>=1 && self.recall<=256){
        path=[NSString stringWithFormat:@"command/presetposition.cgi?PresetCall=%d,10",self.recall];
    }else if(!position){
        // Finite steps stop mechanically at the target, even on a lost HTTP reply.
        if(d.pan||d.tilt){
            int x=MAX(-48,MIN(48,6*d.pan)),y=MAX(-36,MIN(36,-6*d.tilt));
            path=[NSString stringWithFormat:@"command/ptzf.cgi?RelativePanTilt=%04x,%04x,10",x&65535,y&65535];
        }else if(d.zoom){
            path=[NSString stringWithFormat:@"command/ptzf.cgi?RelativeZoom=%08x",(unsigned)(d.zoom*128)];
        }else return @"Ruhe";
    }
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
    curl_easy_setopt(curl,CURLOPT_TIMEOUT_MS,900L);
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
    NSRegularExpression *regex=[NSRegularExpression regularExpressionWithPattern:@"AbsolutePTZF=([0-9a-f]{4}),([0-9a-f]{4}),([0-9a-f]{4})," options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *m=[regex firstMatchInString:answer options:0 range:NSMakeRange(0,answer.length)];
    if(!m)return @"Position unbekannt";
    int coords[3];
    for(int i=0;i<3;i++)coords[i]=(int16_t)strtol([answer substringWithRange:[m rangeAtIndex:i+1]].UTF8String,NULL,16);
    return [NSString stringWithFormat:@"P %d T %d Z %d",coords[0],coords[1],coords[2]];
}
@end
