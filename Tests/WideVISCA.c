// Exercise VISCA over a local socket pair. No network interface or camera involved.
#include "VISCA.h"
#include <assert.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static void reply(int fd,int zoom){
    uint8_t query[16],response[]={1,0x11,0,7,0,0,0,0,0x90,0x50,0,0,0,0,0xff};
    const uint8_t inquiry[]={0x81,9,4,0x47,0xff};
    assert(recv(fd,query,sizeof query,MSG_DONTWAIT)==13);
    assert(query[1]==0x10&&!memcmp(query+8,inquiry,sizeof inquiry));
    memcpy(response+4,query+4,4);
    response[10]=zoom;
    assert(send(fd,response,sizeof response,0)==sizeof response);
}
int main(void){
    int fds[2];
    assert(!socketpair(AF_UNIX,SOCK_DGRAM,0,fds));
    assert(fcntl(fds[0],F_SETFL,O_NONBLOCK)==0);
    Sony s={.fd=fds[0],.seq=7,.ack=1};
    sonyQueryZoom(&s);reply(fds[1],4);
    assert(sonyUpdate(&s,(Drive){0},1.01)&&!s.wide);
    sonyQueryZoom(&s);reply(fds[1],0);
    s.zoomQuery=0; // Reacquired before the reply.
    assert(sonyUpdate(&s,(Drive){0},1.02)&&!s.wide);
    sonyQueryZoom(&s);reply(fds[1],0);
    assert(sonyUpdate(&s,(Drive){0},1.03)&&s.wide&&s.ack==1&&!s.confirmed);
    sonyClose(&s);close(fds[1]);
    puts("PASS: VISCA wide position, late reply, no false motion ACK");
}
