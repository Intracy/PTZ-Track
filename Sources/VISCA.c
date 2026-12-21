#include "VISCA.h"
#include <arpa/inet.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/socket.h>

static int packet(Sony *s,const uint8_t *payload,size_t n){
    uint8_t b[32]={1,payload[1]==9?0x10:0,0,(uint8_t)n};
    uint32_t seq=htonl(s->seq++);
    memcpy(b+4,&seq,4);
    memcpy(b+8,payload,n);
    return send(s->fd,b,n+8,0)==(ssize_t)(n+8);
}
static int panTilt(Sony *s,Drive d){
    uint8_t b[]={0x81,1,6,1,d.pan?abs(d.pan):1,d.tilt?abs(d.tilt):1,
        d.pan==0?3:d.pan<0?1:2,d.tilt==0?3:d.tilt<0?1:2,0xff};
    return packet(s,b,sizeof b);
}
static int zoom(Sony *s,int value){
    uint8_t b[]={0x81,1,4,7,value>0?0x20+value:value<0?0x30-value:0,0xff};
    return packet(s,b,sizeof b);
}
void sonyClose(Sony *s){
    if(s->fd<0)return;
    if(s->moved)for(int i=0;i<2;i++){panTilt(s,(Drive){0});zoom(s,0);}
    close(s->fd);
    s->fd=-1;
}
static int inquire(Sony *s){
    uint8_t b[]={0x81,9,6,0x12,0xff};
    return packet(s,b,sizeof b);
}
void sonyQueryZoom(Sony *s){
    if(s->fd<0||s->missing!=0)return;
    const uint8_t b[]={0x81,9,4,0x47,0xff};
    s->zoomQuery=s->seq;
    if(!packet(s,b,sizeof b))s->zoomQuery=0;
}
static int position(const uint8_t *b){
    return (int16_t)((b[0]<<12)|(b[1]<<8)|(b[2]<<4)|b[3]);
}
int sonyOpen(Sony *s,const char *ipv4,double now){
    *s=(Sony){.fd=-1,.ack=now};
    struct sockaddr_in dest={.sin_family=AF_INET,.sin_port=htons(52381)};
    if(inet_pton(AF_INET,ipv4,&dest.sin_addr)!=1)return 0;
    int fd=socket(AF_INET,SOCK_DGRAM,0);
    if(fd<0)return 0;
    if(fcntl(fd,F_SETFL,O_NONBLOCK)<0||connect(fd,(struct sockaddr *)&dest,sizeof dest)<0){close(fd);return 0;}
    s->fd=fd;
    s->seq=arc4random_uniform(0x7ffffff0)+1;
    if(!inquire(s)){close(fd);s->fd=-1;return 0;}
    s->missing=-1;s->sent=now;
    return 1;
}
int sonyUpdate(Sony *s,Drive d,double now){
    if(s->fd<0)return 0;
    uint8_t b[256];ssize_t n;
    for(int limit=0;limit<24 && (n=recv(s->fd,b,sizeof b,0))>0;limit++){
        s->rx++;
        if(n>=9&&b[0]==2){
            if(b[1]==1 && b[8]==1 && s->reset && s->missing<0){
                s->seq=1;
                if(!inquire(s))return 0;
            }else if(n>=10&&b[8]==0xf&&b[9]==1&&!s->reset&&s->missing<0){
                uint8_t reset[]={2,0,0,1,0,0,0,0,1};
                s->reset=true;
                if(send(s->fd,reset,sizeof reset,0)!=sizeof reset)return 0;
            }else {s->err=100+b[n-1];return 0;}
            continue;
        }
        if(n<11||b[0]!=1||b[1]!=0x11||b[8]!=0x90||b[n-1]!=0xff)continue;
        uint32_t reply;
        memcpy(&reply,b+4,4);
        reply=ntohl(reply);
        // Inquiry replies are not motion acknowledgements, including late replies.
        if(b[9]==0x50&&n==15){
            if(s->zoomQuery&&reply==s->zoomQuery){
                s->wide=position(b+10)==0;
                s->zoomQuery=0;
            }
            continue;
        }
        if(reply>=s->seq || s->seq-reply>2)continue;
        if(s->missing<0 && (b[9]!=0x50||n<19))continue;
        if(s->missing<0){s->pan=position(b+n-9);s->tilt=position(b+n-5);}
        if((b[9]&0xf0)==0x60){s->err=b[10];return 0;}
        if(s->moved && reply>=s->firstMotion && ((b[9]&0xf0)==0x40||(b[9]&0xf0)==0x50))s->confirmed=true;

        s->missing=0;s->ack=now;
    }
    if(s->missing<0)return now-s->sent<1.5;
    if(s->missing && now-s->sent>.50)return 0;
    if(s->missing && (d.pan||d.tilt||d.zoom))return 1;
    if(!s->moved)s->firstMotion=s->seq;
    int changed=0;
    bool refresh=now-s->ack>.30;
    if(d.pan!=s->last.pan||d.tilt!=s->last.tilt||(refresh&&(d.pan||d.tilt))){
        if(!panTilt(s,d))return 0;
        s->moved=true;
        changed++;
    }
    if(d.zoom!=s->last.zoom||(refresh&&d.zoom)){
        if(!zoom(s,d.zoom))return 0;
        s->moved=true;
        changed++;
    }
    if(changed){s->sent=now;s->missing=changed;}
    s->last=d;
    return 1;
}
