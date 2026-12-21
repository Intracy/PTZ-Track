#import <Cocoa/Cocoa.h>
#import "Feed.h"
#import "Discovery.h"
#import "Detect.h"
#import "VISCA.h"
#import "SonyHTTP.h"
#import "ContinuousMotor.h"
#import "Regie.h"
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
@property Composition framing;
@property BOOL found,locked,primary,running;
@property NSInteger number;
@property(copy) NSString *badge,*emptyText;
@property(copy) void (^selectCamera)(void);
@end
@implementation Monitor
- (BOOL)isFlipped{return YES;}
- (void)resetCursorRects{
    if(!_primary)[self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor];
}
- (void)mouseDown:(NSEvent *)event{if(!_primary && _selectCamera)_selectCamera();}
- (BOOL)accessibilityPerformPress{
    if(!_primary&&_selectCamera)_selectCamera();
    return YES;
}
- (void)drawBadge{
    NSString *name=[NSString stringWithFormat:@"CAM %ld   ·   %@",(long)_number,_badge?:@"Frei"];
    NSColor *color=_running?mint():NSColor.whiteColor;
    NSDictionary *attrs=@{NSFontAttributeName:[NSFont systemFontOfSize:12 weight:NSFontWeightSemibold],NSForegroundColorAttributeName:color};
    NSSize size=[name sizeWithAttributes:attrs];
    [[NSColor colorWithWhite:.035 alpha:.84] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(10,10,size.width+20,25) xRadius:6 yRadius:6] fill];
    [name drawAtPoint:NSMakePoint(20,15) withAttributes:attrs];
    if(_primary){
        [[mint() colorWithAlphaComponent:.85] setStroke];
        [NSBezierPath strokeRect:NSInsetRect(self.bounds,.5,.5)];
    }
}
- (void)drawRect:(NSRect)dirty{
    [[NSColor colorWithWhite:.055 alpha:1] setFill];NSRectFill(self.bounds);
    if(!_photo){
        NSString *s=_emptyText?:@"Noch kein Signal";
        NSDictionary *style=@{NSFontAttributeName:[NSFont systemFontOfSize:_primary?17:13],NSForegroundColorAttributeName:NSColor.secondaryLabelColor};
        [s drawAtPoint:NSMakePoint((self.bounds.size.width-[s sizeWithAttributes:style].width)/2,self.bounds.size.height/2-12) withAttributes:style];
        [self drawBadge];return;
    }
    NSSize a=_photo.size;CGFloat scale=MIN(self.bounds.size.width/a.width,self.bounds.size.height/a.height);
    CGFloat w=a.width*scale,h=a.height*scale;
    NSRect rect=NSMakeRect((self.bounds.size.width-w)/2,(self.bounds.size.height-h)/2,w,h);
    [_photo drawInRect:rect fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1 respectFlipped:YES hints:nil];
    if(_found&&_locked){
        CGFloat x=rect.origin.x+w*_framing.anchor;
        NSBezierPath *guide=[NSBezierPath bezierPath];
        CGFloat dash[]={5,6};
        [guide setLineDash:dash count:2 phase:0];
        [guide moveToPoint:NSMakePoint(x,NSMinY(rect))];
        [guide lineToPoint:NSMakePoint(x,NSMaxY(rect))];
        [[NSColor.whiteColor colorWithAlphaComponent:.62] setStroke];[guide stroke];
        [mint() setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(rect.origin.x+w*_framing.aimX-3,
             rect.origin.y+h*_framing.aimY-3,6,6)] fill];
    }
    if(_found){
        [(_locked?mint():NSColor.systemOrangeColor) setStroke];
        NSBezierPath *path=[NSBezierPath bezierPathWithRect:NSMakeRect(rect.origin.x+(_box.x-_box.w/2)*w,
            rect.origin.y+(_box.y-_box.h/2)*h,_box.w*w,_box.h*h)];
        path.lineWidth=_primary?2.5:1.5;[path stroke];
    }
    [self drawBadge];
}
@end

// Keep the window controls clear of the macOS screen-sharing indicator.
// The accessory lives in the title bar and uses the system's window buttons.
static void installWindowControls(NSWindow *window){
    NSTitlebarAccessoryViewController *accessory=[NSTitlebarAccessoryViewController new];
    NSView *strip=[[NSView alloc] initWithFrame:NSMakeRect(0,0,66,28)];
    accessory.view=strip;
    accessory.layoutAttribute=NSLayoutAttributeLeft;
    NSWindowButton kinds[]={NSWindowCloseButton,NSWindowMiniaturizeButton,NSWindowZoomButton};
    SEL actions[]={@selector(performClose:),@selector(performMiniaturize:),@selector(toggleFullScreen:)};
    NSArray *names=@[@"Schließen",@"Minimieren",@"Vollbild"];
    for(int i=0;i<3;i++){
        NSButton *button=[NSWindow standardWindowButton:kinds[i] forStyleMask:window.styleMask];
        button.target=window;
        button.action=actions[i];
        button.toolTip=names[i];
        button.accessibilityLabel=names[i];
        button.enabled=YES;
        [button setFrameOrigin:NSMakePoint(5+20*i,round((NSHeight(strip.bounds)-NSHeight(button.frame))/2))];
        button.autoresizingMask=NSViewMinYMargin|NSViewMaxYMargin;
        [strip addSubview:button];
        [window standardWindowButton:kinds[i]].hidden=YES;
    }
    [window addTitlebarAccessoryViewController:accessory];
}

@class Controller;
@interface Studio:NSObject<NSApplicationDelegate,NSWindowDelegate>{
    NSWindow *win;
    NSArray<Controller *> *cameras;
    NSInteger selected;
    NSSegmentedControl *switcher;
    NSPanel *settings;
    NSTextField *scanState;
    NSScrollView *results;
    NSButton *searchButton;
    NSArray<NSDictionary *> *devices;
    NSArray<NSTextField *> *assignments;
}
- (BOOL)inUse:(NSString *)host except:(Controller *)camera;
- (BOOL)hasOtherOBS:(Controller *)sender;
- (void)settings:(id)sender;
- (void)stopAll:(id)sender;
@end

@interface Controller:NSObject{
    @package
    __weak Studio *studio;
    NSView *panel;
    NSInteger number;
    NSTimer *timer;
    NSWindow *win;
    Regie *obs;
    NSPanel *obsPanel;
    NSTextField *speaker,*reserve,*obsPassword,*obsStatus;
    NSButton *onAir,*obsConnect;
    double stableSince,lastTarget;
    BOOL suggested,lostEvent;
    // Survives expiry of the geometric track, never a stop or a new connection.
    double lastLock,searchStart,nextZoomRead;
    BOOL readingZoom,wideEnd,searchTimeout;
    Monitor *screen;
    NSTextField *address,*user,*password,*status,*stats,*info,*motorInfo;
    NSSegmentedControl *profile,*speed,*transport,*placement;
    NSTextField *framingInfo;
    NSPopUpButton *zoomMenu;
    NSButton *zoomTest;
    ContinuousMotor *zoomMotor,*headMotor;
    BOOL testingZoom;
    NSButton *start,*motors,*trial,*probe,*autoPTZ;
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
    BOOL live,armed,testing,upperMode,probing,loginRequired;
    double trialEnd;
    double latest,lastRate;
    int analyzed,revision;
    dispatch_semaphore_t slot;
    dispatch_queue_t analysis;
}
@end
@implementation Controller
- (void)put:(NSView *)v x:(int)x y:(int)y w:(int)w h:(int)h{
    // The control strip stays on the right, with a second video column to its left.
    if(x>=386 && v!=status)x+=352;
    if(v==address||v==framingInfo||v==stats)w+=352;
    v.frame=NSMakeRect(x,y,w,h);
    if(v==screen)v.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    else if(y>=139){
        v.autoresizingMask=NSViewMinYMargin;
        if(v==status||v==address)v.autoresizingMask|=NSViewWidthSizable;
        else if(x>=386)v.autoresizingMask|=NSViewMinXMargin;
    }else{
        v.autoresizingMask=(v==obsStatus)?NSViewMinXMargin:NSViewWidthSizable;
    }
    [panel addSubview:v];
}
- (NSString *)key:(NSString *)base{
    return number<=1?base:[base stringByAppendingFormat:@".%ld",(long)number];
}
- (void)attach:(NSWindow *)window studio:(Studio *)owner number:(NSInteger)index{
    win=window;studio=owner;number=index;
    panel=[[NSView alloc] initWithFrame:win.contentView.bounds];
    panel.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    [win.contentView addSubview:panel];
    camera.fd=-1;
    obs=[Regie new];
    slot=dispatch_semaphore_create(1);
    analysis=dispatch_queue_create("ptz.vision",DISPATCH_QUEUE_SERIAL);
    status=label(@"Verbinde einen RTSP-Stream oder öffne eine Videodatei.",14,YES);
    [self put:status x:416 y:607 w:438 h:24];
    [self put:[NSButton buttonWithTitle:@"OBS-Regie …" target:self action:@selector(openOBS:)] x:826 y:604 w:152 h:32];
    obsStatus=label(@"OBS aus",12,NO);
    [self put:obsStatus x:600 y:95 w:380 h:22];
    __weak Controller *weak=self;
    obs.notice=^(NSString *notice){
        Controller *app=weak;
        if(!app)return;
        app->obsStatus.stringValue=notice;
        app->obsConnect.title=app->obs.connected?@"Trennen":@"Verbinden";
        app->onAir.enabled=app->obs.connected;
        if(!app->obs.connected)app->onAir.state=NSControlStateValueOff;
    };
    address=[NSTextField textFieldWithString:[NSUserDefaults.standardUserDefaults stringForKey:[self key:@"lastEndpoint"]]?:@""];address.placeholderString=@"rtsp://Kamera:554/media/video1";
    user=[NSTextField textFieldWithString:@""];user.placeholderString=@"Benutzer";
    password=[NSSecureTextField new];password.placeholderString=@"Passwort";
    for(NSTextField *field in @[user,password]){
        field.target=self;field.action=@selector(finishLogin:);
    }
    [self put:address x:22 y:563 w:355 h:26];[self put:user x:386 y:563 w:115 h:26];
    [self put:password x:510 y:563 w:130 h:26];
    transport=[NSSegmentedControl segmentedControlWithLabels:@[@"TCP",@"UDP"] trackingMode:NSSegmentSwitchTrackingSelectOne target:nil action:nil];
    transport.selectedSegment=0;[self put:transport x:650 y:562 w:100 h:30];
    start=[NSButton buttonWithTitle:@"Verbinden" target:self action:@selector(connect:)];
    [self put:start x:760 y:561 w:114 h:31];
    [self put:[NSButton buttonWithTitle:@"Datei …" target:self action:@selector(file:)] x:880 y:561 w:100 h:31];
    screen=[Monitor new];screen.number=number;
    screen.accessibilityElement=YES;screen.accessibilityRole=NSAccessibilityButtonRole;
    screen.wantsLayer=YES;screen.layer.cornerRadius=9;screen.layer.masksToBounds=YES;
    [self put:label(@"BILDAUSSCHNITT",11,NO) x:772 y:523 w:206 h:19];
    profile=[NSSegmentedControl segmentedControlWithLabels:@[@"Weit",@"⅔",@"Halb",@"Nah"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(change:)];
    profile.selectedSegment=1;[self put:profile x:770 y:487 w:212 h:32];
    zoomMenu=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [zoomMenu addItemsWithTitles:@[@"Zoom · wie Bewegung",@"Zoom 1 · sehr langsam",@"Zoom 2 · langsam",@"Zoom 3",@"Zoom 4 · mittel",@"Zoom 5",@"Zoom 6 · schnell",@"Zoom 7 · sehr schnell"]];
    zoomMenu.toolTip=@"Maximales Zoomtempo. Ruhig, Normal und Sport verwenden Stufe 2, 4 und 6.";
    NSInteger saved=[NSUserDefaults.standardUserDefaults integerForKey:[self key:@"zoomSpeedLimit"]];
    [zoomMenu selectItemAtIndex:saved>=0&&saved<=7?saved:0];
    zoomMenu.target=self;zoomMenu.action=@selector(change:);
    [self put:zoomMenu x:770 y:450 w:212 h:32];
    speed=[NSSegmentedControl segmentedControlWithLabels:@[@"Ruhig",@"Normal",@"Sport"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(change:)];
    speed.selectedSegment=1;[self put:speed x:770 y:410 w:212 h:32];
    [self put:label(@"ZIELPERSON",11,NO) x:772 y:386 w:204 h:19];
    info=label(@"Suche inaktiv",15,YES);[self put:info x:772 y:360 w:206 h:28];
    backend=[NSSegmentedControl segmentedControlWithLabels:@[@"Sony CGI",@"VISCA"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(protocolChanged:)];
    backend.selectedSegment=0;[self put:backend x:770 y:330 w:212 h:32];
    probe=[NSButton buttonWithTitle:@"Position" target:self action:@selector(enable:)];
    probe.toolTip=@"Position abfragen";
    probe.enabled=NO;
    [self put:probe x:769 y:299 w:103 h:33];
    motors=[NSButton buttonWithTitle:@"PTZ freigeben" target:self action:@selector(enable:)];
    motors.enabled=NO;[self put:motors x:769 y:269 w:213 h:33];
    trial=[NSButton buttonWithTitle:@"Testschritt" target:self action:@selector(enable:)];
    trial.enabled=NO;[self put:trial x:872 y:299 w:110 h:33];
    zoomTest=[NSButton buttonWithTitle:@"Zoom testen · 1,2 s" target:self action:@selector(enable:)];
    zoomTest.toolTip=@"Fährt mit Sony CGI kurz in Richtung Tele, auch ohne Person. Stoppt automatisch.";
    zoomTest.enabled=NO;[self put:zoomTest x:769 y:235 w:213 h:33];
    autoPTZ=[NSButton checkboxWithTitle:@"PTZ automatisch" target:self action:@selector(toggleAuto:)];
    autoPTZ.state=NSControlStateValueOn;
    autoPTZ.toolTip=@"Nach 3 s Zielverlust langsam auszoomen, auch auf Sendung. Esc stoppt alle Kameras.";
    [self put:autoPTZ x:772 y:209 w:205 h:24];
    motorInfo=label(@"Auto · Warte auf Livebild",13,NO);[self put:motorInfo x:772 y:181 w:205 h:25];
    NSButton *stop=[NSButton buttonWithTitle:@"Kamera stoppen" target:self action:@selector(stop:)];
    stop.hasDestructiveAction=YES;
    [self put:stop x:769 y:142 w:213 h:36];
    stats=label(@"Analyse aus   /   Keine Fahrbefehle",14,YES);[self put:stats x:24 y:94 w:565 h:24];
    NSTextField *heading=label(@"POSITION",11,YES);
    [self put:heading x:24 y:57 w:77 h:20];heading.autoresizingMask=NSViewNotSizable;
    placement=[NSSegmentedControl segmentedControlWithLabels:@[@"Mitte",@"Drittel"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(change:)];
    placement.selectedSegment=[NSUserDefaults.standardUserDefaults boolForKey:[self key:@"automaticThirds"]]?1:0;
    placement.toolTip=@"Drittel lässt Platz in Laufrichtung, im Stand in Blickrichtung.";
    [self put:placement x:104 y:52 w:185 h:32];placement.autoresizingMask=NSViewNotSizable;
    framingInfo=label(@"",13,NO);[self put:framingInfo x:305 y:56 w:670 h:22];
    [self updateFraming];
    [self put:label(@"1–4   Bildausschnitt       Esc   Alle Kameras stoppen       Orange = Kandidat       Grün = bestätigt       Gestrichelte Linie = Zielposition",12,NO) x:24 y:22 w:948 h:20];
    timer=[NSTimer timerWithTimeInterval:.05 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    [self refreshBadge];
}
- (void)refreshBadge{
    NSString *text=loginRequired?@"Anmeldung":!feed?(address.stringValue.length?@"Bereit":@"Frei"):!latest?@"Kein Signal":
        wideEnd?@"Weitwinkel":searchTimeout?@"Zoom gestoppt":searchStart?@"Rückzoom":
        armed&&!probing?@"PTZ aktiv":reliable(&track)?@"Verfolgt":track.locked?@"Verdeckt":@"Sucht";
    NSString *empty=feed?@"Warte auf Bild …":address.stringValue.length?@"Zum Verbinden auswählen":@"Kamera einrichten";
    if(screen.primary&&!feed)empty=address.stringValue.length?@"Mit „Verbinden“ starten":@"Adresse eingeben oder Einstellungen öffnen";
    if(loginRequired)empty=@"RTSP-Anmeldung prüfen";
    if(![screen.badge isEqual:text]||![screen.emptyText isEqual:empty]||screen.running!=(armed&&!probing)){
        screen.badge=text;screen.emptyText=empty;screen.running=armed&&!probing;
        screen.accessibilityLabel=[NSString stringWithFormat:@"Kamera %ld · %@",(long)number,text];
        screen.needsDisplay=YES;
    }
}
- (void)openOBS:(id)sender{
    if(!obsPanel){
        obsPanel=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,442,302) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        obsPanel.title=[NSString stringWithFormat:@"CAM %ld · OBS WebSocket 5",(long)number];
        obsPanel.appearance=win.appearance;
        obsPanel.releasedWhenClosed=NO;obsPanel.floatingPanel=YES;
        obsPassword=[NSSecureTextField new];
        speaker=[NSTextField textFieldWithString:@"Sprecher"];
        reserve=[NSTextField textFieldWithString:@"Reserve"];
        NSArray *names=@[@"WebSocket-Passwort",@"Zielszene",@"Reserve ohne Sony"];
        NSArray *fields=@[obsPassword,speaker,reserve];
        for(int i=0;i<3;i++){
            NSTextField *l=label(names[i],13,YES);
            l.frame=NSMakeRect(18,257-i*40,181,22);
            [obsPanel.contentView addSubview:l];
            NSTextField *field=fields[i];field.frame=NSMakeRect(204,256-i*40,220,25);
            [obsPanel.contentView addSubview:field];
        }
        NSTextField *desc=label(@"Bei Zielverlust nach 3 s langsam auszoomen, auch auf Sendung.",12,NO);
        desc.frame=NSMakeRect(18,135,411,24);[obsPanel.contentView addSubview:desc];
        onAir=[NSButton checkboxWithTitle:@"Live-Automatik für Programmschnitte freigeben" target:self action:@selector(liveMode:)];
        onAir.enabled=NO;onAir.frame=NSMakeRect(18,95,404,28);[obsPanel.contentView addSubview:onAir];
        obsConnect=[NSButton buttonWithTitle:@"Verbinden" target:self action:@selector(linkOBS:)];
        obsConnect.frame=NSMakeRect(12,38,116,33);[obsPanel.contentView addSubview:obsConnect];
        for(int i=0;i<2;i++){
            NSButton *b=[NSButton buttonWithTitle:i?@"Reserve zeigen":@"Ziel zeigen" target:self action:@selector(manual:)];
            b.tag=i;b.frame=NSMakeRect(138+143*i,38,138,33);[obsPanel.contentView addSubview:b];
        }
        [obsPanel center];
    }
    [obsPanel makeKeyAndOrderFront:nil];
}
- (void)manual:(NSButton *)button{
    if(obs.connected)[obs take:button.tag?obs.reserve:obs.speaker live:obs.program];
}
- (void)liveMode:(id)sender{
    obs.program=obs.connected&&onAir.state==NSControlStateValueOn;
    obsStatus.stringValue=obs.program?@"OBS · Live-Automatik freigegeben":@"OBS · Nur Vorschau";
}
- (void)linkOBS:(id)sender{
    [obs close];onAir.enabled=NO;onAir.state=NSControlStateValueOff;
    stableSince=lastTarget=0;suggested=lostEvent=NO;
    if([obsConnect.title isEqual:@"Trennen"]){
        obsConnect.title=@"Verbinden";obsStatus.stringValue=@"OBS aus";return;
    }
    if([studio hasOtherOBS:self]){
        obsStatus.stringValue=@"OBS ist bereits mit einer anderen Kamera verbunden";return;
    }
    if(!speaker.stringValue.length||!reserve.stringValue.length||[speaker.stringValue isEqual:reserve.stringValue]){
        obsStatus.stringValue=@"Zwei verschiedene Szenen angeben";return;
    }
    obs.speaker=speaker.stringValue;obs.reserve=reserve.stringValue;
    obsStatus.stringValue=@"Verbinde OBS …";
    obsConnect.title=@"Trennen";
    [obs openWithPassword:obsPassword.stringValue];
}
- (void)regieAt:(double)now{
    if(!live||!obs.connected||!latest||now-latest>.25)return;
    if(reliable(&track)){
        lastTarget=now;lostEvent=NO;
        if(drive.pan||drive.tilt||drive.zoom||track.target.partial){stableSince=0;return;}
        if(!stableSince)stableSince=now;
        if(!suggested&&now-stableSince>.8){
            [obs take:obs.speaker live:obs.program];suggested=YES;
        }
    }else{
        stableSince=0;
        if(!lastTarget||now-lastTarget<3)return;
        if(!lostEvent){
            lostEvent=YES;suggested=NO;
            [obs take:obs.reserve live:obs.program];
        }
    }
}
- (void)updateFraming{
    Composition c=track.composition;
    if(!reliable(&track)){
        framingInfo.stringValue=placement.selectedSegment?@"Platz in Lauf- oder Blickrichtung":@"Person in der Bildmitte halten";
        return;
    }
    NSString *subject=upperMode&&c.hasFace?@"Gesicht":upperMode||track.target.partial?@"Oberkörper":@"Person";
    NSString *mode=@"Mitte";
    if(placement.selectedSegment){
        if(!c.direction)mode=@"Mitte · Richtung noch offen";
        else mode=[NSString stringWithFormat:@"%@ · %@ nach %@",
            c.direction>0?@"Linkes Drittel":@"Rechtes Drittel",
            track.seen<c.walkingUntil?@"Bewegung":@"Kopf",
            c.direction>0?@"rechts":@"links"];
    }
    framingInfo.stringValue=[NSString stringWithFormat:@"%@ · %@ · Ziel %.0f %%",subject,mode,100*c.anchor];
}
- (void)change:(id)sender{
    if(sender==placement){
        [NSUserDefaults.standardUserDefaults setBool:placement.selectedSegment==1 forKey:[self key:@"automaticThirds"]];
        [self updateFraming];
        return;
    }
    if(sender==zoomMenu){
        [NSUserDefaults.standardUserDefaults setInteger:zoomMenu.indexOfSelectedItem forKey:[self key:@"zoomSpeedLimit"]];
        return;
    }
    if(sender==speed)return;
    [headMotor drive:(Drive){0} until:0];
    [zoomMotor drive:(Drive){0} until:0];
    track.horizontal=track.vertical=(AxisFilter){0};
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
    track.composition.hasFace=false;
    track.composition.offsetX=track.composition.offsetY=0;
    track.last=drive;track.zoomIntent=0;
}
- (void)protocolChanged:(id)sender{
    autoPTZ.state=NSControlStateValueOff;
    [self stop:nil];
}
- (void)finishLogin:(id)sender{
    [win makeFirstResponder:nil];
}
- (void)toggleAuto:(id)sender{
    if(autoPTZ.state==NSControlStateValueOff){
        [self stop:nil];
    }else if(!armed){
        [win makeFirstResponder:nil];
        motorInfo.stringValue=live?@"Auto · Warte auf Ziel":@"Auto · Warte auf Livebild";
    }
}
- (void)autoArmAt:(double)now{
    if(!live||armed||busy||autoPTZ.state!=NSControlStateValueOn)return;
    NSString *reason=nil;
    if(!latest||now-latest>.25)reason=@"Auto · Warte auf Livebild";
    else if(backend.selectedSegment==0){
        if(!user.stringValue.length||!password.stringValue.length)reason=@"Auto · Zugangsdaten fehlen";
        else if(user.currentEditor||password.currentEditor)reason=@"Auto · Eingabe mit ↵ beenden";
    }
    if(!reason&&!reliable(&track))reason=@"Auto · Warte auf Ziel";
    if(reason){
        motorInfo.stringValue=reason;
        return;
    }
    [self enable:autoPTZ];
}
- (void)resetSearch:(double)stamp{
    if(searchStart){
        [zoomMotor drive:(Drive){0} until:0];
        motorInfo.stringValue=http?@"Sony CGI aktiv":@"PTZ aktiv";
    }
    lastLock=stamp;searchStart=nextZoomRead=0;
    readingZoom=wideEnd=searchTimeout=NO;
    camera.zoomQuery=0;camera.wide=false;
}
- (void)readWideEndAt:(double)now{
    if(readingZoom||now<nextZoomRead)return;
    nextZoomRead=now+.45;
    if(!http){sonyQueryZoom(&camera);return;}
    // A read must never hold up a motor stop. Ignore old sessions and old losses.
    readingZoom=YES;
    SonyHTTP *client=http;
    double lock=lastLock;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        int position=[client zoomPosition];
        dispatch_async(dispatch_get_main_queue(),^{
            if(self->http!=client||self->lastLock!=lock)return;
            self->readingZoom=NO;
            if(position==0){
                self->wideEnd=YES;
                [self->zoomMotor drive:(Drive){0} until:0];
            }
        });
    });
}
- (Drive)trackingDriveAt:(double)now{
    if(!armed||testing||probing||!live||!latest||now-latest>.25)return (Drive){0};
    if(reliable(&track))return drive;
    if(!lastLock||latest-lastLock<2.5)return (Drive){0};
    // Check during the last half-second of the hold to avoid starting at wide.
    if(!http&&camera.wide)wideEnd=YES;
    if(!wideEnd&&!searchTimeout)[self readWideEndAt:now];
    if(latest-lastLock<3.)return (Drive){0};
    if(!searchStart)searchStart=now;
    if(!wideEnd&&now-searchStart>=60.)searchTimeout=YES;
    if(wideEnd||searchTimeout){
        motorInfo.stringValue=wideEnd?@"Weitwinkel · Suche läuft":@"Zoom gestoppt · Zeitlimit";
        return (Drive){0};
    }
    motorInfo.stringValue=@"Rückzoom · Stufe 1";
    return (Drive){0,0,-1};
}
- (void)stop:(id)sender{
    [headMotor drive:(Drive){0} until:0];
    [zoomMotor drive:(Drive){0} until:0];
    [headMotor shutdown];
    [zoomMotor shutdown];
    NSString *fault=headMotor.fault?:zoomMotor.fault;
    headMotor=nil;
    zoomMotor=nil;testingZoom=NO;
    if(fault)autoPTZ.state=NSControlStateValueOff;
    [self resetSearch:0];generation++;http=nil;backend.enabled=YES;
    if(armed)sonyClose(&camera);
    if(sender!=nil){
        autoPTZ.state=NSControlStateValueOff;
        obs.program=NO;onAir.state=NSControlStateValueOff;
        if(obs.connected)obsStatus.stringValue=@"OBS · Nur Vorschau";
    }
    armed=NO;testing=NO;probing=NO;drive=(Drive){0};track.last=drive;track.zoomIntent=0;
    track.horizontal=track.vertical=(AxisFilter){0};
    user.enabled=password.enabled=YES;
    motors.title=@"PTZ freigeben";motorInfo.stringValue=autoPTZ.state?@"Auto · Warte auf Ziel":@"Nur Bildanalyse";
    if(fault)motorInfo.stringValue=fault;
}
- (void)disconnect{
    [obs close];obsStatus.stringValue=@"OBS aus";
    onAir.state=NSControlStateValueOff;onAir.enabled=NO;obsConnect.title=@"Verbinden";
    suggested=lostEvent=NO;stableSince=lastTarget=0;
    [self stop:nil];feed.cancelled=YES;feed=nil;live=NO;loginRequired=NO;
    autoPTZ.enabled=YES;
    if(autoPTZ.state)motorInfo.stringValue=@"Auto · Warte auf Livebild";
    latest=0;track=(Track){0};motors.enabled=trial.enabled=probe.enabled=zoomTest.enabled=NO;start.title=@"Verbinden";
    screen.photo=nil;screen.found=NO;screen.needsDisplay=YES;
    password.stringValue=@"";obsPassword.stringValue=@"";
    address.enabled=user.enabled=password.enabled=transport.enabled=YES;
    status.stringValue=@"Getrennt";info.stringValue=@"Suche inaktiv";stats.stringValue=@"Kein Signal";
    [self updateFraming];
}
- (void)enable:(id)sender{
    if(armed){[self stop:sender];return;}
    if(busy||!live || (sender!=probe && (!latest||clockNow()-latest>.25)))return;
    if(sender==zoomTest&&backend.selectedSegment!=0)return;
    if(sender!=probe&&sender!=zoomTest&&!reliable(&track))return;
    if(sender!=probe&&sender!=trial&&sender!=zoomTest)[self resetSearch:track.seen];
    // A diagnostic action must never turn into continuous motion on completion.
    if(sender==probe||sender==trial||sender==zoomTest)autoPTZ.state=NSControlStateValueOff;
    // The preview may already be at full speed. Arm each axis from rest.
    if(sender!=trial){
        drive.pan=track.last.pan=(drive.pan>0)-(drive.pan<0);
        drive.tilt=track.last.tilt=(drive.tilt>0)-(drive.tilt<0);
        track.horizontal.changed=track.vertical.changed=clockNow();
        track.last.zoom=drive.zoom=0;
        track.zoomIntent=0;
    }
    if(backend.selectedSegment==0){
        if(!user.stringValue.length || !password.stringValue.length){
            motorInfo.stringValue=@"Zugangsdaten fehlen";return;
        }
        http=[SonyHTTP new];http.ip=host;http.user=user.stringValue;http.password=password.stringValue;
        generation++;nextStep=0;
        testingZoom=sender==zoomTest;
        probing=sender==probe;testing=sender==trial||testingZoom;trialEnd=clockNow()+(testingZoom?1.2:1);
        if(!probing)zoomMotor=[[ContinuousMotor alloc] initWithCamera:http group:Lens];
        if(!probing&&!testing)headMotor=[[ContinuousMotor alloc] initWithCamera:http group:PanTilt];
        armed=YES;motors.title=@"PTZ anhalten";backend.enabled=NO;
        user.enabled=password.enabled=NO;
        motorInfo.stringValue=probing?@"Frage Position ab …":@"Sony CGI aktiv";
        return;
    }
    if(!sonyOpen(&camera,host.UTF8String,clockNow())){
        autoPTZ.state=NSControlStateValueOff;motorInfo.stringValue=@"IPv4 / UDP prüfen";return;
    }
    probing=(sender==probe);testing=(sender==trial);trialEnd=clockNow()+1;
    armed=YES;motors.title=@"PTZ anhalten";motorInfo.stringValue=@"Prüfe VISCA …";
}
- (void)tick:(id)sender{
    [self refreshBadge];
    trial.title=backend.selectedSegment==0?@"Testschritt":@"Test · 1 s";
    if(!feed)return;
    double now=clockNow();
    BOOL stale=now-latest>.25;
    [self autoArmAt:now];
    motors.enabled=armed||(!autoPTZ.state&&live&&reliable(&track)&&!stale);
    if(!armed)motors.title=autoPTZ.state?@"Automatik wartet":@"PTZ freigeben";
    autoPTZ.enabled=live&&!testing&&!probing;
    trial.enabled=live&&reliable(&track)&&!stale&&!armed;probe.enabled=live&&!armed;
    zoomTest.enabled=live&&latest&&!stale&&!armed&&!busy&&backend.selectedSegment==0;
    if(stale&&latest){
        stableSince=0;
        if(obs.program){obs.program=NO;onAir.state=NSControlStateValueOff;obsStatus.stringValue=@"Bild zu alt · Live aus";}
        if(armed&&!probing)[self stop:nil];
        screen.found=NO;track=(Track){0};drive=(Drive){0};screen.needsDisplay=YES;
        info.stringValue=@"Bild zu alt";[self updateFraming];
    }
    [self regieAt:now];
    Drive automatic={0};
    if(armed&&!testing&&!probing)automatic=[self trackingDriveAt:now];
    if(armed && http){
        if(headMotor.fault||zoomMotor.fault){[self stop:nil];return;}
        if(testing && now>=trialEnd){
            ContinuousMotor *motor=zoomMotor;
            [self stop:nil];
            if(!motor.fault)motorInfo.stringValue=@"Test beendet";
            return;
        }
        if(testingZoom){
            int limit=zoomCeiling((int)zoomMenu.indexOfSelectedItem,(int)speed.selectedSegment);
            int level=MIN(limit,1+(int)(MIN(1.2-(trialEnd-now),trialEnd-now)/.18));
            [zoomMotor drive:(Drive){0,0,level} until:MIN(trialEnd,latest+.25)];
            motorInfo.stringValue=[NSString stringWithFormat:@"Zoomtest · Stufe %d",level];
            return;
        }
        if(!testing&&!probing){
            Drive correction=automatic;
            if(correction.pan)track.composition.panUntil=now+.45;
            [headMotor drive:correction until:latest+.25];
            [zoomMotor drive:correction until:latest+.25];
            return;
        }
        if(busy||now<nextStep)return;
        Drive d=drive;
        if(!probing&&!d.pan&&!d.tilt){
            if(testing&&d.zoom){
                [zoomMotor drive:(Drive){0,0,d.zoom>0?1:-1} until:now+.18];
                trialEnd=now+.18;nextStep=trialEnd;
            }
            return;
        }
        d.zoom=0;
        if(testing){
            d.pan=MAX(-4,MIN(4,d.pan));d.tilt=MAX(-4,MIN(4,d.tilt));
        }
        BOOL query=probing,once=testing;
        if(!query&&d.pan)track.composition.panUntil=now+.45;
        SonyHTTP *client=http;
        NSUInteger epoch=generation;
        busy=YES;nextStep=now+.21;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
            NSString *reply=[client request:d position:query];
            dispatch_async(dispatch_get_main_queue(),^{
                self->busy=NO;
                if(epoch!=self->generation)return;
                if(query||once||![reply isEqual:@"OK"]){
                    self->autoPTZ.state=NSControlStateValueOff;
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
        Drive d=testing?drive:automatic;
        if(testing){
            d.pan=MAX(-4,MIN(4,d.pan));d.tilt=MAX(-4,MIN(4,d.tilt));
            if(d.pan||d.tilt)d.zoom=0;
        }
        if(d.pan)track.composition.panUntil=now+.45;
        if(!sonyUpdate(&camera,d,now)){
            autoPTZ.state=NSControlStateValueOff;
            [self stop:nil];motorInfo.stringValue=[NSString stringWithFormat:@"VISCA · %d Pakete · %d",camera.rx,camera.err];return;
        }
        if(camera.missing>=0&&!searchStart)motorInfo.stringValue=testing?@"Testfahrt …":@"PTZ aktiv";
    }
}
- (void)connect:(id)sender{
    if(feed){[self disconnect];return;}
    NSString *input=[address.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSURLComponents *parts=[NSURLComponents componentsWithString:input];
    if(![parts.scheme isEqual:@"rtsp"] || !parts.host.length || parts.user || parts.password || parts.fragment){
        status.stringValue=@"RTSP-Adresse ohne Zugangsdaten eingeben.";return;
    }
    if([studio inUse:parts.host except:self]){
        status.stringValue=@"Diese Kamera ist bereits verbunden.";return;
    }
    host=parts.host;
    if(!parts.query.length)[NSUserDefaults.standardUserDefaults setObject:input forKey:[self key:@"lastEndpoint"]];
    if(user.stringValue.length){parts.user=user.stringValue;parts.password=password.stringValue;}
    if(!parts.string.length){status.stringValue=@"Ungültige Adresse";return;}
    [self begin:parts.string isLive:YES];
}
- (void)file:(id)sender{
    [self disconnect];
    NSOpenPanel *chooser=NSOpenPanel.openPanel;
    if([chooser runModal]==NSModalResponseOK)[self begin:chooser.URL.path isLive:NO];
}
- (void)begin:(NSString *)input isLive:(BOOL)isLive{
    [win makeFirstResponder:nil];
    loginRequired=NO;feed=[Feed new];Feed *session=feed;
    live=isLive;BOOL tcp=transport.selectedSegment==0;
    autoPTZ.enabled=live;
    motorInfo.stringValue=live&&autoPTZ.state?@"Auto · Warte auf Livebild":@"Nur Bildanalyse";
    address.enabled=transport.enabled=NO;
    start.title=@"Trennen";status.stringValue=@"Öffne Video …";lastRate=clockNow();analyzed=0;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        int retries=0;
        while(!session.cancelled){
            @autoreleasepool {
                __block int frames=0;
                __block Background background={0};
                __block double faceStamp=0;
                int error=[session read:input tcp:tcp frame:^(CGImageRef img,double stamp){
                    frames++;
                    if(dispatch_semaphore_wait(self->slot,DISPATCH_TIME_NOW))return;
                    CGImageRetain(img);
                    dispatch_async(dispatch_get_main_queue(),^{
                        if(self->feed!=session){CGImageRelease(img);dispatch_semaphore_signal(self->slot);return;}
                        int rev=self->revision;NSInteger shot=self->profile.selectedSegment;
                        BOOL upper=shot>=2, thirds=self->placement.selectedSegment==1;
                        dispatch_async(self->analysis,^{
                            @autoreleasepool{
                                Box boxes[64];int n=detect(img,upper,boxes);
                                FrameHints hints={0};
                                if(thirds&&n>0)measureBackground(img,&background,boxes,n,stamp,&hints);
                                else background.stamp=0;
                                if((n>0&&(thirds||upper)&&stamp-faceStamp>=.105)||(n==0&&shot==3)){
                                    measureFaces(img,&hints);faceStamp=stamp;
                                }
                                if(shot==3&&n==0&&hints.count==1&&hints.faces[0].h>.12){
                                    // A close face can steer pan/tilt alone. Never infer zoom from it.
                                    Face f=hints.faces[0];
                                    boxes[n++]=(Box){f.x,f.y+.19,MIN(.96,f.w*2),.86,.8,true};
                                }
                                NSData *raw=[NSData dataWithBytes:boxes length:MAX(n,0)*sizeof(Box)];
                                dispatch_async(dispatch_get_main_queue(),^{
                                    if(self->feed==session && self->revision==rev){
                                        [self show:img boxes:raw count:n stamp:stamp hints:hints];
                                    }
                                    CGImageRelease(img);dispatch_semaphore_signal(self->slot);
                                });
                            }
                        });
                    });
                }];
                if(session.cancelled)break;
                BOOL denied=isLive&&(error==AVERROR_HTTP_UNAUTHORIZED||error==AVERROR_HTTP_FORBIDDEN);
                dispatch_async(self->analysis,^{dispatch_async(dispatch_get_main_queue(),^{
                    if(self->feed!=session)return;
                    if(denied){
                        // Never retry rejected credentials in the background.
                        [self disconnect];self->loginRequired=YES;
                        self->status.stringValue=error==AVERROR_HTTP_UNAUTHORIZED?
                            @"RTSP 401 · Benutzer und Passwort prüfen, dann verbinden.":
                            @"RTSP 403 · Zugriffsrechte der Kamera prüfen.";
                        [self refreshBadge];return;
                    }
                    self->obs.program=NO;self->onAir.state=NSControlStateValueOff;
                    self->stableSince=self->lastTarget=0;self->suggested=self->lostEvent=NO;
                    if(self->obs.connected)self->obsStatus.stringValue=@"OBS · Nur Vorschau";
                    [self stop:nil];self->track=(Track){0};self->screen.found=NO;self->screen.needsDisplay=YES;
                    [self updateFraming];
                    if(!isLive){self->start.title=@"Schließen";self->status.stringValue=frames?@"Dateiende":@"Datei nicht lesbar";return;}
                    self->screen.photo=nil;self->latest=0;self->motors.enabled=self->trial.enabled=NO;self->info.stringValue=@"Kein Signal";
                    self->status.stringValue=[NSString stringWithFormat:@"RTSP nicht verfügbar (%d) · LAN-Zugriff und Adresse prüfen · Neuer Versuch …",error];
                });});
                if(!isLive||denied)break;
                retries=frames?0:MIN(4,retries+1);
                for(int i=0;i<10*(1<<retries)&&!session.cancelled;i++)[NSThread sleepForTimeInterval:.1];
            }
        }
    });
}
- (void)show:(CGImageRef)img boxes:(NSData *)boxes count:(int)n stamp:(double)stamp hints:(FrameHints)hints{
    double now=clockNow(),age=now-stamp;
    screen.photo=[[NSImage alloc] initWithCGImage:img size:NSZeroSize];
    screen.needsDisplay=YES;latest=stamp;
    if(n<0||age>.25){
        latest=0;stableSince=lastTarget=0;
        obs.program=NO;onAir.state=NSControlStateValueOff;
        if(obs.connected)obsStatus.stringValue=@"OBS · Nur Vorschau";
        [self stop:nil];screen.found=NO;track=(Track){0};info.stringValue=@"Analyse pausiert";[self updateFraming];
        status.stringValue=n<0?@"Vision nicht verfügbar · keine Fahrbefehle":@"Analysezeit zu hoch · keine Fahrbefehle";return;
    }
    track.zoomLimit=(int)zoomMenu.indexOfSelectedItem;
    drive=followFrame(&track,boxes.bytes,n,stamp,(int)profile.selectedSegment,(int)speed.selectedSegment,.08,
                      &hints,placement.selectedSegment==1);
    if(armed&&!testing&&!probing&&reliable(&track))[self resetSearch:stamp];
    screen.framing=track.composition;
    [self updateFraming];
    screen.found=track.found;screen.locked=reliable(&track);screen.box=track.target;
    info.stringValue=track.found?[NSString stringWithFormat:@"%@ · %.0f %%",screen.locked?(track.target.partial?@"Oberkörper":@"Verfolgt"):@"Erfasse",track.target.h*100]:
                     track.locked?@"Ziel verdeckt":@"Suche …";
    status.stringValue=live?@"RTSP verbunden   /   Lokale Personenerkennung":@"Videodatei   /   Keine Kamerasteuerung";
    analyzed++;
    if(now-lastRate>.45){
        stats.stringValue=[NSString stringWithFormat:@"%d erkannt   ·   %.1f Analyse-FPS   ·   %.0f ms ab Dekodierung   ·   Sollwerte  P %+d   T %+d   Z %+d",n,analyzed/(now-lastRate),age*1000,drive.pan,drive.tilt,searchStart&&!wideEnd&&!searchTimeout?-1:drive.zoom];
        analyzed=0;lastRate=now;
    }
}
- (void)closeCamera{
    [timer invalidate];timer=nil;
    [self disconnect];[obsPanel close];
}
@end

#import "Studio.inc"

int main(void){
    @autoreleasepool{
        NSApplication *app=NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSMenu *menu=[NSMenu new];
        NSMenuItem *root=[menu addItemWithTitle:@"PTZ Track" action:nil keyEquivalent:@""];
        root.submenu=[NSMenu new];
        NSMenuItem *preferences=[root.submenu addItemWithTitle:@"Einstellungen …" action:@selector(settings:) keyEquivalent:@","];
        [root.submenu addItem:NSMenuItem.separatorItem];
        [root.submenu addItemWithTitle:@"PTZ Track beenden" action:@selector(terminate:) keyEquivalent:@"q"];
        NSMenuItem *edit=[menu addItemWithTitle:@"Bearbeiten" action:nil keyEquivalent:@""];
        edit.submenu=[[NSMenu alloc] initWithTitle:@"Bearbeiten"];
        [edit.submenu addItemWithTitle:@"Kopieren" action:@selector(copy:) keyEquivalent:@"c"];
        [edit.submenu addItemWithTitle:@"Einsetzen" action:@selector(paste:) keyEquivalent:@"v"];
        [edit.submenu addItemWithTitle:@"Alles auswählen" action:@selector(selectAll:) keyEquivalent:@"a"];
        NSMenuItem *windows=[menu addItemWithTitle:@"Fenster" action:nil keyEquivalent:@""];
        windows.submenu=[[NSMenu alloc] initWithTitle:@"Fenster"];
        [windows.submenu addItemWithTitle:@"Schließen" action:@selector(performClose:) keyEquivalent:@"w"];
        [windows.submenu addItemWithTitle:@"Minimieren" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
        [windows.submenu addItemWithTitle:@"Zoomen" action:@selector(performZoom:) keyEquivalent:@""];
        NSMenuItem *fullscreen=[windows.submenu addItemWithTitle:@"Vollbild" action:@selector(toggleFullScreen:) keyEquivalent:@"f"];
        fullscreen.keyEquivalentModifierMask=NSEventModifierFlagControl|NSEventModifierFlagCommand;
        app.windowsMenu=windows.submenu;
        app.mainMenu=menu;
        Studio *delegate=[Studio new];app.delegate=delegate;preferences.target=delegate;[app run];
    }
    return 0;
}
