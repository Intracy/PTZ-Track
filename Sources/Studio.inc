// The studio owns layout and operator commands. Each camera keeps its own
// decoder, Vision queue, tracking state, credentials and motor watchdogs.
@implementation Studio
- (BOOL)inUse:(NSString *)host except:(Controller *)camera{
    for(Controller *c in cameras)if(c!=camera && c->live &&
        [host.lowercaseString isEqual:c->host.lowercaseString])return YES;
    return NO;
}
- (BOOL)hasOtherOBS:(Controller *)sender{
    for(Controller *c in cameras)if(c!=sender&&(c->obs.connected||[c->obsConnect.title isEqual:@"Trennen"]))return YES;
    return NO;
}
- (void)layoutMonitors{
    CGFloat width=NSWidth(win.contentView.bounds)-274;
    CGFloat height=NSHeight(win.contentView.bounds)-245;
    CGFloat small=round((width-14)/3);
    CGFloat large=width-14-small;
    CGFloat lower=floor((height-12)/2);
    int thumb=0;
    for(Controller *c in cameras){
        Monitor *m=c->screen;
        m.primary=c==cameras[selected];
        if(m.primary)m.frame=NSMakeRect(22,139,large,height);
        else{
            BOOL top=thumb++==0;
            m.frame=NSMakeRect(22+large+14,139+(top?lower+12:0),small,top?height-lower-12:lower);
        }
        m.needsDisplay=YES;
        [win invalidateCursorRectsForView:m];
        [c refreshBadge];
    }
}
- (void)windowDidResize:(NSNotification *)n{
    if(cameras.count==3)[self layoutMonitors];
}
- (void)selectCamera:(NSInteger)index{
    if(index<0||index>=(NSInteger)cameras.count)return;
    [win makeFirstResponder:nil];
    selected=index;
    switcher.selectedSegment=index;
    for(Controller *c in cameras){
        c->panel.hidden=c!=cameras[index];
        if(c->panel.hidden)[c->obsPanel orderOut:nil];
    }
    win.title=[NSString stringWithFormat:@"PTZ Track   •   Multiview   /   CAM %ld",(long)index+1];
    [self layoutMonitors];
}
- (void)switchCamera:(NSSegmentedControl *)sender{[self selectCamera:sender.selectedSegment];}
- (void)stopAll:(id)sender{
    // Revoke all leases before waiting for any device's HTTP response.
    for(Controller *c in cameras){
        [c->headMotor drive:(Drive){0} until:0];
        [c->zoomMotor drive:(Drive){0} until:0];
        if(c->armed && !c->http)sonyClose(&c->camera);
    }
    for(Controller *c in cameras)[c stop:self];
}
- (void)applicationDidFinishLaunching:(NSNotification *)note{
    win=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1352,655)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    win.contentMinSize=NSMakeSize(1120,655);
    win.collectionBehavior=NSWindowCollectionBehaviorFullScreenPrimary;
    win.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    win.backgroundColor=[NSColor colorWithRed:.075 green:.105 blue:.13 alpha:1];
    win.releasedWhenClosed=NO;win.delegate=self;
    installWindowControls(win);
    cameras=@[[Controller new],[Controller new],[Controller new]];
    __weak Studio *weak=self;
    for(NSInteger i=0;i<3;i++){
        Controller *c=cameras[i];
        [c attach:win studio:self number:i+1];
        c->screen.selectCamera=^{[weak selectCamera:i];};
        c->screen.toolTip=[NSString stringWithFormat:@"Kamera %ld groß anzeigen",(long)i+1];
    }
    for(Controller *c in cameras)[win.contentView addSubview:c->screen];
    NSTextField *title=label(@"PTZ Track",24,YES);title.textColor=mint();
    title.frame=NSMakeRect(22,603,155,34);
    title.autoresizingMask=NSViewMinYMargin;[win.contentView addSubview:title];
    switcher=[NSSegmentedControl segmentedControlWithLabels:@[@"CAM 1",@"CAM 2",@"CAM 3"]
        trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(switchCamera:)];
    switcher.frame=NSMakeRect(179,603,218,33);switcher.autoresizingMask=NSViewMinYMargin;
    [win.contentView addSubview:switcher];
    NSButton *preferences=[NSButton buttonWithTitle:@"Einstellungen …" target:self action:@selector(settings:)];
    preferences.frame=NSMakeRect(1019,604,155,32);
    preferences.autoresizingMask=NSViewMinXMargin|NSViewMinYMargin;
    [win.contentView addSubview:preferences];
    NSButton *stop=[NSButton buttonWithTitle:@"Alle stoppen · Esc" target:self action:@selector(stopAll:)];
    stop.frame=NSMakeRect(862,604,155,32);stop.hasDestructiveAction=YES;
    stop.autoresizingMask=NSViewMinXMargin|NSViewMinYMargin;[win.contentView addSubview:stop];
    [self selectCamera:0];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *e){
        Studio *app=weak;if(!app)return e;
        if(e.keyCode==53){[app stopAll:e];return nil;}
        if(!app->win.isKeyWindow||[app->win.firstResponder isKindOfClass:NSTextView.class])return e;
        int key=e.characters.intValue;
        if(e.modifierFlags&NSEventModifierFlagCommand){
            if(key>=1&&key<=3){[app selectCamera:key-1];return nil;}
        }else if(key>=1&&key<=4){
            Controller *c=app->cameras[app->selected];
            c->profile.selectedSegment=key-1;[c change:c->profile];return nil;
        }
        return e;
    }];
    CGFloat available=NSWidth(NSScreen.mainScreen.visibleFrame)-24;
    if(available<1352)[win setContentSize:NSMakeSize(MAX(1120,available),655)];
    [win center];[win makeKeyAndOrderFront:nil];[NSApp activateIgnoringOtherApps:YES];
}
- (void)showAssignments{
    for(NSInteger i=0;i<3;i++){
        Controller *c=cameras[i];
        NSString *host=[NSURLComponents componentsWithString:c->address.stringValue].host;
        assignments[i].stringValue=[NSString stringWithFormat:@"CAM %ld   %@",(long)i+1,
            c->live?c->host:host.length?host:@"Frei"];
    }
}
- (void)assignCamera:(NSButton *)button{
    NSInteger slot=button.tag%3,row=button.tag/3;
    if(row<0||row>=(NSInteger)devices.count)return;
    Controller *c=cameras[slot];
    NSString *ip=devices[row][@"ip"];
    if(c->feed){scanState.stringValue=@"Diesen Platz vor dem Wechsel im Hauptfenster trennen.";return;}
    for(Controller *other in cameras){
        if(other==c)continue;
        NSString *configured=[NSURLComponents componentsWithString:other->address.stringValue].host;
        if([configured isEqual:ip]||(other->live&&[other->host isEqual:ip])){
            scanState.stringValue=[NSString stringWithFormat:@"Diese Kamera gehört bereits zu CAM %ld.",(long)other->number];
            return;
        }
    }
    NSString *url=[NSString stringWithFormat:@"rtsp://%@:554/media/video1",ip];
    c->loginRequired=NO;c->address.stringValue=url;
    c->user.stringValue=c->password.stringValue=@"";
    [NSUserDefaults.standardUserDefaults setObject:url forKey:[c key:@"lastEndpoint"]];
    [self selectCamera:slot];[self showAssignments];
    scanState.stringValue=[NSString stringWithFormat:@"CAM %ld zugewiesen. Im Hauptfenster mit „Verbinden“ starten.",(long)slot+1];
}
- (void)showDevices{
    CGFloat height=MAX(276,devices.count*58);
    NSView *list=[[NSView alloc] initWithFrame:NSMakeRect(0,0,650,height)];
    for(NSInteger i=0;i<(NSInteger)devices.count;i++){
        CGFloat y=height-(i+1)*58;
        NSDictionary *d=devices[i];
        NSString *name=[d[@"name"] length]?d[@"name"]:@"Sony PTZ";
        NSTextField *title=label([NSString stringWithFormat:@"%@   ·   %@",name,d[@"ip"]],14,YES);
        title.frame=NSMakeRect(12,y+28,344,22);[list addSubview:title];
        NSTextField *detail=label([NSString stringWithFormat:@"%@   /   MAC %@",d[@"model"],d[@"mac"]],12,NO);
        detail.frame=NSMakeRect(12,y+7,344,20);[list addSubview:detail];
        for(int j=0;j<3;j++){
            NSButton *b=[NSButton buttonWithTitle:[NSString stringWithFormat:@"CAM %d",j+1] target:self action:@selector(assignCamera:)];
            b.frame=NSMakeRect(365+j*90,y+11,88,34);b.tag=3*i+j;
            b.toolTip=[NSString stringWithFormat:@"%@ für Kamera %d übernehmen",d[@"ip"],j+1];
            [list addSubview:b];
        }
    }
    if(!devices.count){
        NSTextField *hint=label(@"Alternativ die RTSP-Adresse direkt im jeweiligen Kamerafeld eingeben.",13,NO);
        hint.frame=NSMakeRect(26,120,610,25);hint.alignment=NSTextAlignmentCenter;[list addSubview:hint];
    }
    results.documentView=list;[list scrollPoint:NSMakePoint(0,height-NSHeight(results.contentView.bounds))];
}
- (void)search:(id)sender{
    if(!searchButton.enabled)return;
    searchButton.enabled=NO;scanState.stringValue=@"Suche Sony-Kameras auf aktiven LAN- und WLAN-Anschlüssen …";
    devices=@[];[self showDevices];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSString *error=nil;
        NSArray *matches=[Discovery search:&error];
        dispatch_async(dispatch_get_main_queue(),^{
            self->devices=matches;[self showDevices];self->searchButton.enabled=YES;
            self->scanState.stringValue=error?:(!matches.count?@"Keine Antwort · Kamera-Netz und lokalen Netzwerkzugriff prüfen.":
                [NSString stringWithFormat:@"%ld gefunden · Rechts den gewünschten Kameraplatz wählen.",(long)matches.count]);
        });
    });
}
- (void)settings:(id)sender{
    if(!settings){
        settings=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,710,502)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        settings.appearance=win.appearance;settings.releasedWhenClosed=NO;
        settings.title=@"Einstellungen   •   Sony PTZ IP-Setup";
        NSView *v=settings.contentView;
        NSTextField *title=label(@"Kameras im Netzwerk",21,YES);
        title.frame=NSMakeRect(24,438,420,34);[v addSubview:title];
        searchButton=[NSButton buttonWithTitle:@"Erneut suchen" target:self action:@selector(search:)];
        searchButton.frame=NSMakeRect(536,439,150,34);[v addSubview:searchButton];
        scanState=label(@"",13,NO);scanState.frame=NSMakeRect(24,403,665,25);[v addSubview:scanState];
        results=[[NSScrollView alloc] initWithFrame:NSMakeRect(24,116,662,276)];
        results.hasVerticalScroller=YES;results.drawsBackground=YES;
        results.backgroundColor=[NSColor colorWithWhite:.075 alpha:1];[v addSubview:results];
        NSMutableArray *labels=[NSMutableArray array];
        for(int i=0;i<3;i++){
            NSTextField *field=label(@"",13,YES);field.textColor=mint();
            field.frame=NSMakeRect(24+i*222,76,216,23);[v addSubview:field];[labels addObject:field];
        }
        assignments=labels;
        NSTextField *detail=label(@"Die Suche liest nur Geräteinformationen. Sie ändert keine Netzwerkadressen.",12,NO);
        detail.frame=NSMakeRect(24,26,536,24);[v addSubview:detail];
        NSButton *done=[NSButton buttonWithTitle:@"Fertig" target:settings action:@selector(performClose:)];
        done.frame=NSMakeRect(573,23,113,32);[v addSubview:done];
        [settings center];
    }
    [self showAssignments];[settings makeKeyAndOrderFront:nil];[self search:nil];
}
- (void)closeStudio{
    [self stopAll:nil];
    for(Controller *c in cameras)[c closeCamera];
    [settings close];
}
- (void)windowWillClose:(NSNotification *)note{if(note.object==win)[self closeStudio];}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app{return YES;}
- (void)applicationWillTerminate:(NSNotification *)note{[self closeStudio];}
@end
