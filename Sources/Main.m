#import <Cocoa/Cocoa.h>
#import "Feed.h"
#import "Detect.h"
#import "VISCA.h"
#import "SonyHTTP.h"
#include <libavutil/error.h>

static double clockNow(void){return NSProcessInfo.processInfo.systemUptime;}
static NSColor *mint(void){return [NSColor colorWithRed:.35 green:.9 blue:.74 alpha:1];}
static NSTextField *label(NSString *text,int size,BOOL bold){
    NSTextField *l=[NSTextField labelWithString:text];
    l.font=[NSFont systemFontOfSize:size weight:bold?NSFontWeightSemibold:NSFontWeightRegular];
    l.textColor=bold?NSColor.whiteColor:NSColor.secondaryLabelColor;
    l.lineBreakMode=NSLineBreakByTruncatingTail;
    return l;
}
@interface Monitor:NSView
@property(strong) NSImage *photo;
@property Box box;
@property BOOL found,locked;
@end
@implementation Monitor
- (BOOL)isFlipped{return YES;}
- (void)drawRect:(NSRect)dirty{
    [[NSColor colorWithWhite:.055 alpha:1] setFill];NSRectFill(self.bounds);
    if(!_photo){
        NSString *s=@"Noch kein Signal";
        NSDictionary *style=@{NSFontAttributeName:[NSFont systemFontOfSize:18],NSForegroundColorAttributeName:NSColor.secondaryLabelColor};
        [s drawAtPoint:NSMakePoint((self.bounds.size.width-[s sizeWithAttributes:style].width)/2,self.bounds.size.height/2-12) withAttributes:style];
        return;
    }
    NSSize a=_photo.size;CGFloat scale=MIN(self.bounds.size.width/a.width,self.bounds.size.height/a.height);
    CGFloat w=a.width*scale,h=a.height*scale;
    NSRect rect=NSMakeRect((self.bounds.size.width-w)/2,(self.bounds.size.height-h)/2,w,h);
    [_photo drawInRect:rect fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1 respectFlipped:YES hints:nil];
    if(_found){
        [(_locked?mint():NSColor.systemOrangeColor) setStroke];
        NSBezierPath *path=[NSBezierPath bezierPathWithRect:NSMakeRect(rect.origin.x+(_box.x-_box.w/2)*w,
            rect.origin.y+(_box.y-_box.h/2)*h,_box.w*w,_box.h*h)];
        path.lineWidth=2.5;[path stroke];
    }
}
@end

@interface Controller:NSObject<NSApplicationDelegate,NSWindowDelegate>{
    NSWindow *win;
    Monitor *screen;
    NSTextField *address,*user,*password,*status,*stats,*info,*motorInfo;
    NSSegmentedControl *profile,*speed,*transport;
    NSButton *start,*motors,*trial,*probe;
    Feed *feed;
    NSString *host;
    Track track;
    Drive drive;
    Sony camera;
    SonyHTTP *http;
    NSSegmentedControl *backend;
    BOOL busy;
    NSUInteger generation;
    double nextStep;
    BOOL live,armed,testing,upperMode,probing;
    double trialEnd;
    double latest,lastRate;
    int analyzed,revision;
    dispatch_semaphore_t slot;
    dispatch_queue_t analysis;
}
@end
@implementation Controller
- (void)put:(NSView *)v x:(int)x y:(int)y w:(int)w h:(int)h{
    v.frame=NSMakeRect(x,y,w,h);[win.contentView addSubview:v];
}
- (void)applicationDidFinishLaunching:(NSNotification *)n{
    camera.fd=-1;
    slot=dispatch_semaphore_create(1);
    analysis=dispatch_queue_create("ptz.vision",DISPATCH_QUEUE_SERIAL);
    win=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1000,655)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable
        backing:NSBackingStoreBuffered defer:NO];
    win.title=@"PTZ Track   •   Sony SRG-X400";
    win.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    win.backgroundColor=[NSColor colorWithRed:.075 green:.105 blue:.13 alpha:1];
    win.releasedWhenClosed=NO;win.delegate=self;
    NSTextField *title=label(@"PTZ Track",24,YES);title.textColor=mint();
    [self put:title x:22 y:603 w:160 h:34];
    status=label(@"Verbinde einen RTSP-Stream oder öffne eine Videodatei.",14,YES);
    [self put:status x:192 y:607 w:784 h:24];
    address=[NSTextField textFieldWithString:@""];address.placeholderString=@"rtsp://Kamera:554/media/video1";
    user=[NSTextField textFieldWithString:@""];user.placeholderString=@"Benutzer";
    password=[NSSecureTextField new];password.placeholderString=@"Passwort";
    [self put:address x:22 y:563 w:355 h:26];[self put:user x:386 y:563 w:115 h:26];
    [self put:password x:510 y:563 w:130 h:26];
    transport=[NSSegmentedControl segmentedControlWithLabels:@[@"TCP",@"UDP"] trackingMode:NSSegmentSwitchTrackingSelectOne target:nil action:nil];
    transport.selectedSegment=0;[self put:transport x:650 y:562 w:100 h:30];
    start=[NSButton buttonWithTitle:@"Verbinden" target:self action:@selector(connect:)];
    [self put:start x:760 y:561 w:114 h:31];
    [self put:[NSButton buttonWithTitle:@"Datei …" target:self action:@selector(file:)] x:880 y:561 w:100 h:31];
    screen=[Monitor new];[self put:screen x:22 y:139 w:728 h:410];
    [self put:label(@"BILDAUSSCHNITT",11,NO) x:772 y:523 w:206 h:19];
    profile=[NSSegmentedControl segmentedControlWithLabels:@[@"Weit",@"⅔",@"Halb",@"Nah"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(change:)];
    profile.selectedSegment=1;[self put:profile x:770 y:487 w:212 h:32];
    [self put:label(@"BEWEGUNG",11,NO) x:772 y:445 w:206 h:19];
    speed=[NSSegmentedControl segmentedControlWithLabels:@[@"Ruhig",@"Normal",@"Sport"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(change:)];
    speed.selectedSegment=1;[self put:speed x:770 y:410 w:212 h:32];
    [self put:label(@"ZIELPERSON",11,NO) x:772 y:386 w:204 h:19];
    info=label(@"Suche inaktiv",15,YES);[self put:info x:772 y:360 w:206 h:28];
    backend=[NSSegmentedControl segmentedControlWithLabels:@[@"Sony CGI",@"VISCA"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(protocolChanged:)];
    backend.selectedSegment=0;[self put:backend x:770 y:330 w:212 h:32];
    probe=[NSButton buttonWithTitle:@"Position abfragen" target:self action:@selector(enable:)];
    probe.enabled=NO;
    [self put:probe x:769 y:299 w:213 h:33];
    motors=[NSButton buttonWithTitle:@"PTZ freigeben" target:self action:@selector(enable:)];
    motors.enabled=NO;[self put:motors x:769 y:269 w:213 h:33];
    trial=[NSButton buttonWithTitle:@"Ein Testschritt" target:self action:@selector(enable:)];
    trial.enabled=NO;[self put:trial x:769 y:235 w:213 h:33];
    motorInfo=label(@"Nur Bildanalyse",13,NO);[self put:motorInfo x:772 y:204 w:205 h:25];
    NSButton *stop=[NSButton buttonWithTitle:@"Stopp   ·   Esc" target:self action:@selector(stop:)];
    stop.keyEquivalent=@"\033";stop.hasDestructiveAction=YES;
    [self put:stop x:769 y:142 w:213 h:36];
    stats=label(@"Analyse aus   /   Keine Fahrbefehle",14,YES);[self put:stats x:24 y:94 w:946 h:24];
    [self put:label(@"Orange markiert einen Kandidaten, Grün das verfolgte Ziel. Bei Verlust hält die Kamera die Position.",13,NO) x:24 y:58 w:950 h:22];
    [self put:label(@"1–4   Bildausschnitt       Esc   Motoren stoppen       Passwörter werden nur für diese Sitzung verwendet.",12,NO) x:24 y:27 w:948 h:20];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *e){
        if(e.keyCode==53){[self stop:nil];return nil;}
        if(![self->win.firstResponder isKindOfClass:NSTextView.class] && !(e.modifierFlags&NSEventModifierFlagCommand)){
            int key=e.characters.intValue;
            if(key>=1&&key<=4){self->profile.selectedSegment=key-1;[self change:self->profile];return nil;}
        }
        return e;
    }];
    NSTimer *timer=[NSTimer timerWithTimeInterval:.05 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    [win center];[win makeKeyAndOrderFront:nil];[NSApp activateIgnoringOtherApps:YES];
}
- (void)change:(id)sender{
    revision++;drive=(Drive){0};
    if(sender==profile && track.active){
        // Keep the horizontal target when switching between whole and upper body.
        BOOL upper=profile.selectedSegment>=2;
        if(upper!=upperMode && !track.target.partial){
            double old=track.target.h;
            track.target.h=MIN(1,old*(upper?.53:1/.53));
            track.target.y+=(track.target.h-old)/2;
        }
    }
    upperMode=profile.selectedSegment>=2;
    track.last=drive;track.zoomIntent=0;
}
- (void)protocolChanged:(id)sender{
    [self stop:nil];
}
- (void)stop:(id)sender{
    generation++;http=nil;backend.enabled=YES;
    if(armed)sonyClose(&camera);
    armed=NO;testing=NO;probing=NO;drive=(Drive){0};track.last=drive;track.zoomIntent=0;
    motors.title=@"PTZ freigeben";motorInfo.stringValue=@"Nur Bildanalyse";
}
- (void)disconnect{
    [self stop:nil];feed.cancelled=YES;feed=nil;live=NO;
    latest=0;track=(Track){0};motors.enabled=trial.enabled=probe.enabled=NO;start.title=@"Verbinden";
    screen.photo=nil;screen.found=NO;screen.needsDisplay=YES;
    address.enabled=user.enabled=password.enabled=transport.enabled=YES;
    status.stringValue=@"Getrennt";info.stringValue=@"Suche inaktiv";stats.stringValue=@"Kein Signal";
}
- (void)enable:(id)sender{
    if(armed){[self stop:nil];return;}
    if(!live || (sender!=probe && (!track.found||!track.locked||clockNow()-latest>.25)))return;
    if(backend.selectedSegment==0){
        if(!user.stringValue.length || !password.stringValue.length){
            motorInfo.stringValue=@"Zugangsdaten fehlen";return;
        }
        http=[SonyHTTP new];http.ip=host;http.user=user.stringValue;http.password=password.stringValue;
        generation++;nextStep=0;
        probing=sender==probe;testing=sender==trial;trialEnd=clockNow()+1;
        armed=YES;motors.title=@"PTZ anhalten";backend.enabled=NO;
        motorInfo.stringValue=probing?@"Frage Position ab …":@"Sony CGI aktiv";
        return;
    }
    if(!sonyOpen(&camera,host.UTF8String,clockNow())){motorInfo.stringValue=@"IPv4 / UDP prüfen";return;}
    probing=(sender==probe);testing=(sender==trial);trialEnd=clockNow()+1;
    armed=YES;motors.title=@"PTZ anhalten";motorInfo.stringValue=@"Prüfe VISCA …";
}
- (void)tick:(id)sender{
    trial.title=backend.selectedSegment==0?@"Ein Testschritt":@"Testfahrt · 1 Sekunde";
    if(!feed)return;
    double now=clockNow();
    BOOL stale=now-latest>.25;
    motors.enabled=armed||(live&&track.found&&track.locked&&!stale);
    trial.enabled=motors.enabled&&!armed;probe.enabled=live&&!armed;
    if(stale&&latest){
        if(armed&&!probing)[self stop:nil];
        screen.found=NO;screen.needsDisplay=YES;
        info.stringValue=@"Bild zu alt";
    }
    if(armed && http){
        if(testing && now>=trialEnd){[self stop:nil];motorInfo.stringValue=@"Test beendet";return;}
        if(busy||now<nextStep)return;
        Drive d=drive;
        if(!probing&&!(d.pan||d.tilt||d.zoom))return;
        if(testing){
            d.pan=MAX(-4,MIN(4,d.pan));d.tilt=MAX(-4,MIN(4,d.tilt));
        }
        BOOL query=probing,once=testing;
        SonyHTTP *client=http;
        NSUInteger epoch=generation;
        busy=YES;nextStep=now+.21;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
            NSString *reply=[client request:d position:query];
            dispatch_async(dispatch_get_main_queue(),^{
                self->busy=NO;
                if(epoch!=self->generation)return;
                if(query||once||![reply isEqual:@"OK"]){
                    [self stop:nil];
                    self->motorInfo.stringValue=once&&[reply isEqual:@"OK"]?@"Testschritt beendet":reply;
                }else self->motorInfo.stringValue=@"Sony CGI aktiv";
            });
        });
        return;
    }
    if(armed){
        if(probing){
            BOOL ok=sonyUpdate(&camera,(Drive){0},now);
            if(!ok||camera.missing>=0){
                [self stop:nil];
                motorInfo.stringValue=ok?[NSString stringWithFormat:@"P %d   T %d",camera.pan,camera.tilt]:
                  [NSString stringWithFormat:@"VISCA · %d Pakete · %d",camera.rx,camera.err];
            }
            return;
        }
        if(testing && now>=trialEnd){
            BOOL moved=camera.moved,ack=camera.confirmed;
            [self stop:nil];
            motorInfo.stringValue=ack?@"Test beendet · ACK":moved?@"Stopp · ACK fehlt":@"Stopp · keine Fahrt";
            return;
        }
        Drive d=drive;
        if(testing){
            d.pan=MAX(-4,MIN(4,d.pan));d.tilt=MAX(-4,MIN(4,d.tilt));
            if(d.pan||d.tilt)d.zoom=0;
        }
        if(!sonyUpdate(&camera,d,now)){
            [self stop:nil];motorInfo.stringValue=[NSString stringWithFormat:@"VISCA · %d Pakete · %d",camera.rx,camera.err];return;
        }
        if(camera.missing>=0)motorInfo.stringValue=testing?@"Testfahrt …":@"PTZ aktiv";
    }
}
- (void)connect:(id)sender{
    if(feed){[self disconnect];return;}
    NSString *input=[address.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSURLComponents *parts=[NSURLComponents componentsWithString:input];
    if(![parts.scheme isEqual:@"rtsp"] || !parts.host.length || parts.user || parts.password || parts.fragment){
        status.stringValue=@"RTSP-Adresse ohne Zugangsdaten eingeben.";return;
    }
    host=parts.host;
    if(user.stringValue.length){parts.user=user.stringValue;parts.password=password.stringValue;}
    if(!parts.string.length){status.stringValue=@"Ungültige Adresse";return;}
    [self begin:parts.string isLive:YES];
}
- (void)file:(id)sender{
    [self disconnect];
    NSOpenPanel *panel=NSOpenPanel.openPanel;
    if([panel runModal]==NSModalResponseOK)[self begin:panel.URL.path isLive:NO];
}
- (void)begin:(NSString *)input isLive:(BOOL)isLive{
    [win makeFirstResponder:nil];
    feed=[Feed new];Feed *session=feed;
    live=isLive;BOOL tcp=transport.selectedSegment==0;
    address.enabled=transport.enabled=NO;
    start.title=@"Trennen";status.stringValue=@"Öffne Video …";lastRate=clockNow();analyzed=0;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        int retries=0;
        while(!session.cancelled){
            @autoreleasepool {
                __block int frames=0;
                int error=[session read:input tcp:tcp frame:^(CGImageRef img,double stamp){
                    frames++;
                    if(dispatch_semaphore_wait(self->slot,DISPATCH_TIME_NOW))return;
                    CGImageRetain(img);
                    dispatch_async(dispatch_get_main_queue(),^{
                        if(self->feed!=session){CGImageRelease(img);dispatch_semaphore_signal(self->slot);return;}
                        int rev=self->revision;BOOL upper=self->profile.selectedSegment>=2;
                        dispatch_async(self->analysis,^{
                            @autoreleasepool{
                                Box boxes[64];int n=detect(img,upper,boxes);
                                NSData *raw=[NSData dataWithBytes:boxes length:MAX(n,0)*sizeof(Box)];
                                dispatch_async(dispatch_get_main_queue(),^{
                                    if(self->feed==session && self->revision==rev){
                                        [self show:img boxes:raw count:n stamp:stamp];
                                    }
                                    CGImageRelease(img);dispatch_semaphore_signal(self->slot);
                                });
                            }
                        });
                    });
                }];
                if(session.cancelled)break;
                dispatch_async(self->analysis,^{dispatch_async(dispatch_get_main_queue(),^{
                    if(self->feed!=session)return;
                    [self stop:nil];self->track=(Track){0};self->screen.found=NO;self->screen.needsDisplay=YES;
                    if(!isLive){self->start.title=@"Schließen";self->status.stringValue=frames?@"Dateiende":@"Datei nicht lesbar";return;}
                    self->screen.photo=nil;self->latest=0;self->motors.enabled=self->trial.enabled=NO;self->info.stringValue=@"Kein Signal";
                    self->status.stringValue=[NSString stringWithFormat:@"RTSP nicht verfügbar (%d) · LAN-Zugriff und Adresse prüfen · Neuer Versuch …",error];
                });});
                if(!isLive)break;
                retries=frames?0:MIN(4,retries+1);
                for(int i=0;i<10*(1<<retries)&&!session.cancelled;i++)[NSThread sleepForTimeInterval:.1];
            }
        }
    });
}
- (void)show:(CGImageRef)img boxes:(NSData *)boxes count:(int)n stamp:(double)stamp{
    double now=clockNow(),age=now-stamp;
    screen.photo=[[NSImage alloc] initWithCGImage:img size:NSZeroSize];
    screen.needsDisplay=YES;latest=stamp;
    if(n<0||age>.25){
        [self stop:nil];screen.found=NO;track=(Track){0};info.stringValue=@"Analyse pausiert";
        status.stringValue=n<0?@"Vision nicht verfügbar · keine Fahrbefehle":@"Analysezeit zu hoch · keine Fahrbefehle";return;
    }
    BOOL expired=track.locked && stamp-track.seen>3.;
    if(expired && armed)[self stop:nil];
    drive=follow(&track,boxes.bytes,n,stamp,(int)profile.selectedSegment,(int)speed.selectedSegment,.08);
    screen.found=track.found;screen.locked=track.locked;screen.box=track.target;
    info.stringValue=track.found?[NSString stringWithFormat:@"%@ · %.0f %%",track.locked?(track.target.partial?@"Oberkörper":@"Verfolgt"):@"Erfasse",track.target.h*100]:
                     track.locked?@"Ziel verdeckt":@"Suche …";
    status.stringValue=live?@"RTSP verbunden   /   Lokale Personenerkennung":@"Videodatei   /   Keine Kamerasteuerung";
    analyzed++;
    if(now-lastRate>.45){
        stats.stringValue=[NSString stringWithFormat:@"%d erkannt   ·   %.1f Analyse-FPS   ·   %.0f ms ab Dekodierung   ·   Sollwerte  P %+d   T %+d   Z %+d",n,analyzed/(now-lastRate),age*1000,drive.pan,drive.tilt,drive.zoom];
        analyzed=0;lastRate=now;
    }
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app{return YES;}
- (void)applicationWillTerminate:(NSNotification *)note{[self disconnect];}
@end

int main(void){
    @autoreleasepool{
        NSApplication *app=NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSMenu *menu=[NSMenu new];
        NSMenuItem *root=[menu addItemWithTitle:@"PTZ Track" action:nil keyEquivalent:@""];
        root.submenu=[NSMenu new];
        [root.submenu addItemWithTitle:@"PTZ Track beenden" action:@selector(terminate:) keyEquivalent:@"q"];
        NSMenuItem *edit=[menu addItemWithTitle:@"Bearbeiten" action:nil keyEquivalent:@""];
        edit.submenu=[[NSMenu alloc] initWithTitle:@"Bearbeiten"];
        [edit.submenu addItemWithTitle:@"Kopieren" action:@selector(copy:) keyEquivalent:@"c"];
        [edit.submenu addItemWithTitle:@"Einsetzen" action:@selector(paste:) keyEquivalent:@"v"];
        [edit.submenu addItemWithTitle:@"Alles auswählen" action:@selector(selectAll:) keyEquivalent:@"a"];
        app.mainMenu=menu;
        Controller *delegate=[Controller new];app.delegate=delegate;[app run];
    }
    return 0;
}
