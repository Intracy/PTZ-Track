#import "Feed.h"
#include <libavformat/avformat.h>
#include <libavcodec/avcodec.h>
#include <libswscale/swscale.h>

static int interrupt(void *opaque){
    Feed *feed=(__bridge Feed *)opaque;
    return feed.cancelled || NSProcessInfo.processInfo.systemUptime>feed.deadline;
}
static void releasePixels(void *info,const void *data,size_t size){free((void *)data);}

@implementation Feed
- (int)read:(NSString *)url tcp:(BOOL)tcp frame:(void (^)(CGImageRef,double))handler {
    AVFormatContext *f=avformat_alloc_context();
    AVCodecContext *decoder=NULL;
    AVPacket *packet=av_packet_alloc();
    AVFrame *frame=av_frame_alloc();
    struct SwsContext *scale=NULL;
    AVDictionary *opts=NULL;
    const AVCodec *codec=NULL;
    BOOL live=[url hasPrefix:@"rtsp://"];
    int status=AVERROR(ENOMEM),video=-1;
    if(!f||!packet||!frame)goto done;
    // Do not leak credentials via FFmpeg diagnostics or process arguments.
    av_log_set_level(AV_LOG_QUIET);
    self.deadline=NSProcessInfo.processInfo.systemUptime+7;
    f->interrupt_callback=(AVIOInterruptCB){interrupt,(__bridge void *)self};
    if(live){
        av_dict_set(&opts,"rtsp_transport",tcp?"tcp":"udp",0);
        av_dict_set(&opts,"allowed_media_types","video",0);
        av_dict_set(&opts,"timeout","4000000",0);
        av_dict_set(&opts,"max_delay","40000",0);
        av_dict_set(&opts,"analyzeduration","300000",0);
        av_dict_set(&opts,"probesize","800000",0);
    }
    status=avformat_open_input(&f,url.UTF8String,NULL,&opts);
    if(status<0)goto done;
    status=avformat_find_stream_info(f,NULL);
    if(status<0)goto done;
    video=av_find_best_stream(f,AVMEDIA_TYPE_VIDEO,-1,-1,&codec,0);
    if(video<0){status=video;goto done;}
    decoder=avcodec_alloc_context3(codec);
    if(!decoder){status=AVERROR(ENOMEM);goto done;}
    status=avcodec_parameters_to_context(decoder,f->streams[video]->codecpar);
    if(status<0)goto done;
    decoder->thread_count=2;
    decoder->thread_type=FF_THREAD_SLICE;
    status=avcodec_open2(decoder,codec,NULL);
    if(status<0)goto done;
    double next=0,interval=av_q2d(f->streams[video]->avg_frame_rate);
    interval=interval>=1&&interval<=120?1/interval:1./25;
    while(!self.cancelled){
        self.deadline=NSProcessInfo.processInfo.systemUptime+4;
        status=av_read_frame(f,packet);
        if(status<0 && status!=AVERROR_EOF)break;
        bool eof=status==AVERROR_EOF;
        if(!eof && packet->stream_index!=video){av_packet_unref(packet);continue;}
        int sent=avcodec_send_packet(decoder,eof?NULL:packet);
        av_packet_unref(packet);
        if(sent<0 && !eof)continue;
        while(!self.cancelled && avcodec_receive_frame(decoder,frame)==0){
            @autoreleasepool {
                double now=NSProcessInfo.processInfo.systemUptime;
                if(!live && next>now)[NSThread sleepForTimeInterval:next-now];
                now=NSProcessInfo.processInfo.systemUptime;
                if(live&&now<next)continue;
                next=now+(live?.012:interval);
                int w=MIN(frame->width,960);
                int h=(int)llround((double)frame->height*w/MAX(1,frame->width));
                if(w<1||h<1||h>4096)continue;
                scale=sws_getCachedContext(scale,frame->width,frame->height,frame->format,
                    w,h,AV_PIX_FMT_BGRA,SWS_FAST_BILINEAR,NULL,NULL,NULL);
                if(!scale){status=AVERROR(ENOMEM);goto done;}
                uint8_t *pixels=malloc((size_t)w*h*4);
                if(!pixels){status=AVERROR(ENOMEM);goto done;}
                uint8_t *planes[]={pixels,NULL,NULL,NULL};int strides[]={w*4,0,0,0};
                if(sws_scale(scale,(const uint8_t *const *)frame->data,frame->linesize,0,frame->height,planes,strides)!=h){
                    free(pixels);continue;
                }
                CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
                CGDataProviderRef data=CGDataProviderCreateWithData(NULL,pixels,(size_t)w*h*4,releasePixels);
                CGImageRef img=CGImageCreate(w,h,8,32,w*4,rgb,kCGImageAlphaNoneSkipFirst|kCGBitmapByteOrder32Little,
                    data,NULL,false,kCGRenderingIntentDefault);
                if(img){handler(img,now);CGImageRelease(img);}
                CGDataProviderRelease(data);CGColorSpaceRelease(rgb);
            }
        }
        if(eof)break;
    }
done:
    av_dict_free(&opts);
    sws_freeContext(scale);
    avcodec_free_context(&decoder);
    av_packet_free(&packet);
    av_frame_free(&frame);
    avformat_close_input(&f);
    return status;
}
@end
