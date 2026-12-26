// «Пропорции экрана»: переключает, как PrimeBridge показывает картинку на экране ноутбука.
#import <AppKit/AppKit.h>
#import <IOKit/IOKitLib.h>

static NSString *const kProp = @"PanelScaleMode";
static NSString *const kSaved = @"mode";

typedef struct { int mode; const char *title; const char *note; } Choice;
#define ASPECT(w, h) (((w) << 8) | (h))
static const Choice kChoices[] = {
    { 1,              "Вписать",           "без искажений, по краям могут быть полосы" },
    { 2,              "Растянуть",         "на весь экран, картинка может сплющиться" },
    { 3,              "Заполнить",         "на весь экран без искажений, края обрежутся" },
    { 4,              "Точка в точку",     "без масштабирования, по центру" },
    { ASPECT(16, 9),  "16:9",              "обычный широкий экран" },
    { ASPECT(16, 10), "16:10",             "чуть выше обычного" },
    { ASPECT(4, 3),   "4:3",               "как в старых играх" },
    { ASPECT(21, 9),  "21:9",              "кино, полосы сверху и снизу" },
};
static const int kCount = sizeof(kChoices) / sizeof(kChoices[0]);

static BOOL Known(int mode) {
    for (int i = 0; i < kCount; i++) if (kChoices[i].mode == mode) return YES;
    return NO;
}

static io_service_t Driver(void) {
    return IOServiceGetMatchingService(0, IOServiceMatching("PrimeBridge"));   // 0: главный порт IOKit
}

// -1: драйвера нет, -2: драйвер без переключателя пропорций.
static int CurrentMode(void) {
    io_service_t s = Driver();
    if (!s) return -1;
    CFTypeRef v = IORegistryEntryCreateCFProperty(s, (__bridge CFStringRef)kProp, kCFAllocatorDefault, 0);
    IOObjectRelease(s);
    if (!v) return -2;
    int mode = -2;
    if (CFGetTypeID(v) == CFNumberGetTypeID()) CFNumberGetValue((CFNumberRef)v, kCFNumberIntType, &mode);
    CFRelease(v);
    return mode;
}

static kern_return_t SetMode(int mode) {
    io_service_t s = Driver();
    if (!s) return KERN_FAILURE;
    NSDictionary *d = [NSDictionary dictionaryWithObject:[NSNumber numberWithInt:mode] forKey:kProp];
    kern_return_t r = IORegistryEntrySetCFProperties(s, (__bridge CFTypeRef)d);
    IOObjectRelease(s);
    return r;
}

// Агент входа: после перезагрузки запускает эту же программу с --apply. Ставится, только если она лежит в «Программах».
static void InstallAgent(void) {
    NSString *exe = [[NSBundle mainBundle] executablePath];
    if (![exe hasPrefix:@"/Applications/"]) return;
    NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/LaunchAgents"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    NSDictionary *d = [NSDictionary dictionaryWithObjectsAndKeys:@"local.screenaspect", @"Label",
                       [NSArray arrayWithObjects:exe, @"--apply", nil], @"ProgramArguments",
                       [NSNumber numberWithBool:YES], @"RunAtLoad", nil];
    [d writeToFile:[dir stringByAppendingPathComponent:@"local.screenaspect.plist"] atomically:YES];
}

@interface App : NSObject <NSApplicationDelegate>
@property (strong) NSWindow *window;
@property (strong) NSMutableArray *buttons;
@property (strong) NSTextField *status;
@end

@implementation App
@synthesize window, buttons, status;

- (NSTextField *)label:(NSString *)text frame:(NSRect)f size:(CGFloat)size gray:(BOOL)gray {
    NSTextField *l = [[NSTextField alloc] initWithFrame:f];
    l.stringValue = text;
    [l setBezeled:NO]; [l setDrawsBackground:NO]; [l setEditable:NO]; [l setSelectable:NO];
    l.font = [NSFont systemFontOfSize:size];
    if (gray) l.textColor = [NSColor secondaryLabelColor];
    [self.window.contentView addSubview:l];
    return l;
}

- (void)applicationDidFinishLaunching:(NSNotification *)n {
    const CGFloat W = 500, rowH = 34, H = 100 + kCount * rowH;
    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, W, H)
                                              styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable
                                                backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"Пропорции экрана";
    [self.window setReleasedWhenClosed:NO];
    self.buttons = [NSMutableArray array];
    for (int i = 0; i < kCount; i++) {
        const CGFloat y = H - 48 - i * rowH;
        NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(20, y, 130, 24)];
        [b setButtonType:NSButtonTypeRadio];
        b.title = [NSString stringWithUTF8String:kChoices[i].title];
        b.tag = kChoices[i].mode;
        b.target = self;
        b.action = @selector(pick:);
        [self.window.contentView addSubview:b];
        [self.buttons addObject:b];
        [self label:[NSString stringWithUTF8String:kChoices[i].note] frame:NSMakeRect(155, y + 1, W - 170, 20) size:12 gray:YES];
    }
    self.status = [self label:@"" frame:NSMakeRect(20, 12, W - 40, 40) size:12 gray:NO];
    [self refresh];
    [self.window center];
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)refresh {
    const int mode = CurrentMode();
    for (NSButton *b in self.buttons) {
        b.state = b.tag == mode ? NSControlStateValueOn : NSControlStateValueOff;
        b.enabled = mode >= 0;
    }
    if (mode == -1) self.status.stringValue = @"PrimeBridge не запущен. Установите его через install.sh и перезагрузитесь.";
    else if (mode == -2) self.status.stringValue = @"Стоит старый PrimeBridge без пропорций. Запустите install.sh и перезагрузитесь.";
    else self.status.stringValue = [[[NSBundle mainBundle] bundlePath] hasPrefix:@"/Applications/"]
        ? @"Меняется только экран ноутбука. Выбор сохранится после перезагрузки."
        : @"Меняется только экран ноутбука. Чтобы выбор сохранялся после перезагрузки, перенесите программу в «Программы».";
}

- (void)pick:(NSButton *)sender {
    const int mode = (int)sender.tag;
    const kern_return_t r = SetMode(mode);
    if (r != KERN_SUCCESS) {
        [self refresh];
        self.status.stringValue = [NSString stringWithFormat:@"Драйвер не принял настройку (ошибка 0x%x).", (unsigned)r];
        return;
    }
    [[NSUserDefaults standardUserDefaults] setInteger:mode forKey:kSaved];
    [[NSUserDefaults standardUserDefaults] synchronize];
    InstallAgent();
    for (NSButton *b in self.buttons) b.state = b == sender ? NSControlStateValueOn : NSControlStateValueOff;
    // Драйвер применяет настройку на своём таймере, поэтому результат читается чуть позже.
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self performSelector:@selector(refresh) withObject:nil afterDelay:1.0];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)a { return YES; }
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        // Запускается при входе в систему: возвращает сохранённый выбор.
        if (argc > 1 && strcmp(argv[1], "--apply") == 0) {
            const int mode = (int)[[NSUserDefaults standardUserDefaults] integerForKey:kSaved];
            if (!Known(mode)) return 0;
            for (int i = 0; i < 60; i++) {
                if (CurrentMode() >= 0) return SetMode(mode) == KERN_SUCCESS ? 0 : 1;
                sleep(2);
            }
            return 1;
        }
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSMenu *bar = [[NSMenu alloc] initWithTitle:@""], *sub = [[NSMenu alloc] initWithTitle:@""];
        [sub addItemWithTitle:@"Завершить" action:@selector(terminate:) keyEquivalent:@"q"];
        [[bar addItemWithTitle:@"" action:NULL keyEquivalent:@""] setSubmenu:sub];
        app.mainMenu = bar;
        App *delegate = [App new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
