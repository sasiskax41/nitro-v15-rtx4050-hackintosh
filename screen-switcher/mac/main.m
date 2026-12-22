// Переключатель разрешения для macOS: значок в строке меню.
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>

static NSArray *ModesOf(CGDirectDisplayID d) {
    NSDictionary *opt = @{ (__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes : @YES };
    NSArray *all = CFBridgingRelease(CGDisplayCopyAllDisplayModes(d, (__bridge CFDictionaryRef)opt));
    return all ?: @[];
}

static int Hz(CGDisplayModeRef m) { return (int)(CGDisplayModeGetRefreshRate(m) + 0.5); }

static NSString *TitleOf(CGDisplayModeRef m) {
    NSMutableString *s = [NSMutableString stringWithFormat:@"%zu × %zu", CGDisplayModeGetWidth(m), CGDisplayModeGetHeight(m)];
    if (Hz(m) > 1) [s appendFormat:@", %d Гц", Hz(m)];
    if (CGDisplayModeGetPixelWidth(m) > CGDisplayModeGetWidth(m)) [s appendString:@", чёткий текст (HiDPI)"];
    return s;
}

static BOOL IsNative(CGDisplayModeRef m) {
    return (CGDisplayModeGetIOFlags(m) & 0x02000000) != 0   // kDisplayModeNativeFlag
        && CGDisplayModeGetPixelWidth(m) == CGDisplayModeGetWidth(m);
}

@interface App : NSObject <NSApplicationDelegate, NSMenuDelegate>
@property NSStatusItem *item;
@property BOOL busy;
@property int left;
@end

@implementation App

- (void)applicationDidFinishLaunching:(NSNotification *)n {
    self.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    NSImage *img = [NSImage imageWithSystemSymbolName:@"display.2" accessibilityDescription:@"Экраны"];
    if (img) self.item.button.image = img; else self.item.button.title = @"Экраны";
    NSMenu *menu = [NSMenu new];
    menu.autoenablesItems = NO;
    menu.delegate = self;
    self.item.menu = menu;
}

- (NSString *)nameOf:(CGDirectDisplayID)d {
    for (NSScreen *s in NSScreen.screens)
        if ([s.deviceDescription[@"NSScreenNumber"] unsignedIntValue] == d) return s.localizedName;
    return [NSString stringWithFormat:@"Экран %u", d];
}

// Меню собирается заново при каждом открытии, поэтому список всегда свежий.
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    CGDirectDisplayID ids[16]; uint32_t count = 0;
    CGGetOnlineDisplayList(16, ids, &count);

    for (uint32_t i = 0; i < count; i++) {
        CGDirectDisplayID d = ids[i];
        NSMenuItem *head = [menu addItemWithTitle:[self nameOf:d] action:nil keyEquivalent:@""];
        head.enabled = NO;

        CGDisplayModeRef cur = CGDisplayCopyDisplayMode(d);
        NSString *now = cur ? TitleOf(cur) : @"";
        if (cur) CGDisplayModeRelease(cur);

        NSMutableDictionary<NSString *, id> *uniq = [NSMutableDictionary new];
        id native = nil;
        for (id o in ModesOf(d)) {
            CGDisplayModeRef m = (__bridge CGDisplayModeRef)o;
            if (!CGDisplayModeIsUsableForDesktopGUI(m)) continue;
            uniq[TitleOf(m)] = o;
            if (IsNative(m) && (!native || Hz(m) > Hz((__bridge CGDisplayModeRef)native))) native = o;
        }
        NSArray *sorted = [uniq.allValues sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
            CGDisplayModeRef x = (__bridge CGDisplayModeRef)a, y = (__bridge CGDisplayModeRef)b;
            long l[3] = { (long)CGDisplayModeGetWidth(x), (long)CGDisplayModeGetHeight(x), Hz(x) };
            long r[3] = { (long)CGDisplayModeGetWidth(y), (long)CGDisplayModeGetHeight(y), Hz(y) };
            for (int k = 0; k < 3; k++) if (l[k] != r[k]) return l[k] > r[k] ? NSOrderedAscending : NSOrderedDescending;
            return NSOrderedSame;
        }];

        if (native) {
            NSString *t = TitleOf((__bridge CGDisplayModeRef)native);
            [self add:menu title:[@"Родное: " stringByAppendingString:t] display:d mode:native on:[t isEqual:now]];
        }
        NSMenuItem *more = [menu addItemWithTitle:[@"Сейчас: " stringByAppendingString:now] action:nil keyEquivalent:@""];
        more.submenu = [NSMenu new];
        more.submenu.autoenablesItems = NO;
        for (id o in sorted) {
            NSString *t = TitleOf((__bridge CGDisplayModeRef)o);
            [self add:more.submenu title:t display:d mode:o on:[t isEqual:now]];
        }
        [menu addItem:NSMenuItem.separatorItem];
    }

    if (count > 1) {
        BOOL mirrored = NO;
        for (uint32_t i = 0; i < count; i++) if (CGDisplayMirrorsDisplay(ids[i]) != kCGNullDirectDisplay) mirrored = YES;
        NSMenuItem *a = [menu addItemWithTitle:@"Оба экрана" action:@selector(extend:) keyEquivalent:@""];
        NSMenuItem *b = [menu addItemWithTitle:@"Одинаково" action:@selector(mirror:) keyEquivalent:@""];
        a.target = b.target = self;
        a.state = mirrored ? NSControlStateValueOff : NSControlStateValueOn;
        b.state = mirrored ? NSControlStateValueOn : NSControlStateValueOff;
        [menu addItem:NSMenuItem.separatorItem];
    }
    [menu addItemWithTitle:@"Выход" action:@selector(terminate:) keyEquivalent:@"q"].target = NSApp;
}

- (void)add:(NSMenu *)menu title:(NSString *)t display:(CGDirectDisplayID)d mode:(id)m on:(BOOL)on {
    NSMenuItem *i = [menu addItemWithTitle:t action:@selector(pick:) keyEquivalent:@""];
    i.target = self;
    i.representedObject = @[ @(d), m ];
    i.state = on ? NSControlStateValueOn : NSControlStateValueOff;
}

- (void)pick:(NSMenuItem *)i {
    if (i.state == NSControlStateValueOn) return;
    CGDirectDisplayID d = [i.representedObject[0] unsignedIntValue];
    id mode = i.representedObject[1];
    [self change:^CGError(CGDisplayConfigRef c) {
        return CGConfigureDisplayWithDisplayMode(c, d, (__bridge CGDisplayModeRef)mode, NULL);
    }];
}

- (void)extend:(id)sender { [self setMirror:NO]; }
- (void)mirror:(id)sender { [self setMirror:YES]; }

- (void)setMirror:(BOOL)on {
    [self change:^CGError(CGDisplayConfigRef c) {
        CGDirectDisplayID ids[16]; uint32_t count = 0;
        CGGetOnlineDisplayList(16, ids, &count);
        CGDirectDisplayID master = CGMainDisplayID();
        for (uint32_t k = 0; k < count; k++) {
            if (ids[k] == master) continue;
            CGError e = CGConfigureDisplayMirrorOfDisplay(c, ids[k], on ? master : kCGNullDirectDisplay);
            if (e != kCGErrorSuccess) return e;
        }
        return kCGErrorSuccess;
    }];
}

- (CGError)apply:(CGError (^)(CGDisplayConfigRef))block option:(CGConfigureOption)option {
    CGDisplayConfigRef c;
    CGError e = CGBeginDisplayConfiguration(&c);
    if (e != kCGErrorSuccess) return e;
    e = block(c);
    if (e != kCGErrorSuccess) { CGCancelDisplayConfiguration(c); return e; }
    return CGCompleteDisplayConfiguration(c, option);
}

// Сначала ставим режим временно: если программа упадёт, macOS сама вернёт прежний.
// Насовсем он сохраняется только после «Оставить».
- (void)change:(CGError (^)(CGDisplayConfigRef))block {
    if (self.busy) return;
    self.busy = YES;
    CGError e = [self apply:block option:kCGConfigureForAppOnly];
    if (e == kCGErrorSuccess) {
        if ([self confirm]) {
            e = [self apply:block option:kCGConfigurePermanently];
        } else {
            CGRestorePermanentDisplayConfiguration();
        }
    }
    if (e != kCGErrorSuccess) {
        CGRestorePermanentDisplayConfiguration();
        NSAlert *a = [NSAlert new];
        a.messageText = @"Не получилось переключить";
        a.informativeText = [NSString stringWithFormat:@"Экран не принял этот режим (код %d).", e];
        [NSApp activateIgnoringOtherApps:YES];
        [a runModal];
    }
    self.busy = NO;
}

- (BOOL)confirm {
    NSAlert *a = [NSAlert new];
    a.messageText = @"Оставить так?";
    self.left = 15;
    a.informativeText = @"Если ничего не нажать, верну как было через 15 с.";
    [a addButtonWithTitle:@"Оставить"];
    [a addButtonWithTitle:@"Вернуть"];
    a.window.level = NSStatusWindowLevel;
    NSTimer *t = [NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
        self.left--;
        if (self.left <= 0) [NSApp abortModal];
        else a.informativeText = [NSString stringWithFormat:@"Если ничего не нажать, верну как было через %d с.", self.left];
    }];
    [NSRunLoop.mainRunLoop addTimer:t forMode:NSRunLoopCommonModes];
    [NSApp activateIgnoringOtherApps:YES];
    NSModalResponse r = [a runModal];
    [t invalidate];
    [a.window orderOut:nil];
    return r == NSAlertFirstButtonReturn;
}
@end

int main(void) {
    @autoreleasepool {
        static App *app;
        app = [App new];
        NSApplication.sharedApplication.delegate = app;
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp run];
    }
    return 0;
}
