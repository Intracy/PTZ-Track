#import "Discovery.h"
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <poll.h>
#include <unistd.h>

// Based on Intracy/Sony-PTZ-IP-Setup-Tool, docs/PROTOKOLL.md.
// Only ENQ:network is implemented. No network configuration writes.
@implementation Discovery
+ (NSDictionary *)cameraFromData:(NSData *)data{
    if(!data.length||data.length>8192)return nil;
    NSString *raw=[[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    NSMutableDictionary *fields=[NSMutableDictionary dictionary];
    NSCharacterSet *trim=[NSCharacterSet.controlCharacterSet mutableCopy];
    for(NSString *part in [raw componentsSeparatedByString:@"\u00ff"]){
        NSString *s=[part stringByTrimmingCharactersInSet:trim];
        NSRange colon=[s rangeOfString:@":"];
        if(colon.location==NSNotFound||!colon.location)continue;
        NSString *key=[[s substringToIndex:colon.location] uppercaseString];
        NSString *value=[[s substringFromIndex:NSMaxRange(colon)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if(!fields[key])fields[key]=value;
    }
    NSString *model=[fields[@"MODEL"] uppercaseString],*ip=fields[@"IPADR"],*mac=fields[@"MAC"];
    if(![[fields[@"INFO"] lowercaseString] isEqual:@"network"]||!model.length||
       [model containsString:@"CONTROLLER"]||[model hasPrefix:@"RM-IP"]||!ip.length||!mac.length)return nil;
    struct in_addr addr;
    if(inet_pton(AF_INET,ip.UTF8String,&addr)!=1)return nil;
    uint32_t first=ntohl(addr.s_addr)>>24;
    if(!first||first==127||first>=224)return nil;
    NSString *idString=[[[mac uppercaseString] stringByReplacingOccurrencesOfString:@":" withString:@""] stringByReplacingOccurrencesOfString:@"-" withString:@""];
    if(idString.length!=12 || [idString rangeOfCharacterFromSet:
        [NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEF"].invertedSet].location!=NSNotFound)return nil;
    NSString *name=fields[@"NAME"]?:@"";
    if(name.length>48||model.length>48||[[name stringByAppendingString:model] rangeOfCharacterFromSet:trim].location!=NSNotFound)return nil;
    return @{@"ip":ip,@"mac":idString,@"model":model,@"name":name};
}

static int openSocket(unsigned index,struct sockaddr_in source){
    int fd=socket(AF_INET,SOCK_DGRAM,IPPROTO_UDP);
    if(fd<0)return -1;
    int yes=1;
    setsockopt(fd,SOL_SOCKET,SO_REUSEADDR,&yes,sizeof yes);
    setsockopt(fd,SOL_SOCKET,SO_REUSEPORT,&yes,sizeof yes);
    setsockopt(fd,SOL_SOCKET,SO_BROADCAST,&yes,sizeof yes);
    if(!index || setsockopt(fd,IPPROTO_IP,IP_BOUND_IF,&index,sizeof index) ||
       bind(fd,(struct sockaddr *)&source,sizeof source)){
        close(fd);return -1;
    }
    return fd;
}

+ (NSArray<NSDictionary *> *)search:(NSString **)error{
    struct ifaddrs *interfaces=NULL;
    if(getifaddrs(&interfaces)){if(error)*error=@"Netzwerkanschlüsse nicht verfügbar";return @[];}
    struct pollfd sockets[64]={0};
    struct sockaddr_in targets[64]={0};
    int count=0;
    for(struct ifaddrs *p=interfaces;p&&count<63;p=p->ifa_next){
        if(!p->ifa_addr||p->ifa_addr->sa_family!=AF_INET||!p->ifa_broadaddr||
           !(p->ifa_flags&IFF_UP)||!(p->ifa_flags&IFF_BROADCAST)||(p->ifa_flags&IFF_LOOPBACK))continue;
        unsigned index=if_nametoindex(p->ifa_name);
        struct sockaddr_in src=*(struct sockaddr_in *)p->ifa_addr;
        src.sin_port=0;
        int fd=openSocket(index,src);
        if(fd<0)continue;
        targets[count]=*(struct sockaddr_in *)p->ifa_broadaddr;
        targets[count].sin_port=htons(52380);
        sockets[count++]=(struct pollfd){fd,POLLIN,0};
        socklen_t len=sizeof src;
        if(!getsockname(fd,(struct sockaddr *)&src,&len)){
            src.sin_addr.s_addr=htonl(INADDR_ANY);
            int receiver=openSocket(index,src);
            if(receiver>=0)sockets[count++]=(struct pollfd){receiver,POLLIN,0};
        }
    }
    freeifaddrs(interfaces);
    NSMutableDictionary *found=[NSMutableDictionary dictionary];
    const char request[]="\x02" "ENQ:network" "\xff\x03";
    BOOL sent=NO;
    for(int round=0;round<2;round++){
        for(int i=0;i<count;i++){
            if(!targets[i].sin_port)continue;
            struct sockaddr_in dest=targets[i];
            for(int j=0;j<2;j++){
                if(sendto(sockets[i].fd,request,sizeof request-1,0,(struct sockaddr *)&dest,sizeof dest)>0)sent=YES;
                if(dest.sin_addr.s_addr==INADDR_BROADCAST)break;
                dest.sin_addr.s_addr=INADDR_BROADCAST;
            }
        }
        if(!sent)break;
        double end=NSProcessInfo.processInfo.systemUptime+2.5;
        while(NSProcessInfo.processInfo.systemUptime<end && found.count<256){
            if(poll(sockets,count,80)<0)break;
            for(int i=0;i<count;i++)if(sockets[i].revents&POLLIN){
                @autoreleasepool{
                    unsigned char buf[8193];
                    ssize_t n=recv(sockets[i].fd,buf,sizeof buf,MSG_DONTWAIT);
                    if(n<=0)continue;
                    NSDictionary *device=[self cameraFromData:[NSData dataWithBytes:buf length:n]];
                    if(device)found[device[@"mac"]]=device;
                }
            }
        }
    }
    for(int i=0;i<count;i++)close(sockets[i].fd);
    if(!sent&&error)*error=@"Kein Broadcast möglich · LAN-Zugriff und Anschluss prüfen";
    return [found.allValues sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){
        return [a[@"ip"] compare:b[@"ip"] options:NSNumericSearch];
    }];
}
@end
