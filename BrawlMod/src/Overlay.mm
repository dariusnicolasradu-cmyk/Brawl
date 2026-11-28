// Overlay.mm — transparent ESP layer + draggable UIKit cheat menu.
// Runs on the main thread. ESP is redrawn on a CADisplayLink; touches pass
// through to the game except on the menu.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <vector>
#include "Game.h"
#include "Config.h"
#include "Math.h"

// ---------------------------------------------------------------- ESP view ---
@interface ESPView : UIView
@property(nonatomic) WorldSnap snap;
@end

@implementation ESPView
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;       // never eats touches
        self.opaque = NO;
    }
    return self;
}
- (void)refresh { self.snap = game::snapshot(); [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    auto& cfg = CheatConfig::get();
    if (!cfg.espEnabled.load()) return;
    WorldSnap w = self.snap;
    if (!w.valid) return;

    CGContextRef ctx = UIGraphicsGetCurrentContext();
    float W = self.bounds.size.width, H = self.bounds.size.height;
    CGPoint feetAnchor = CGPointMake(W * 0.5f, H); // tracer origin

    for (const auto& e : w.ents) {
        bool enemy = game::isEnemyPlayer(e, w.localTeam);
        if (!enemy) continue;
        if (!e.visible && !cfg.bushReveal.load()) continue; // hidden in bush

        Vec2 sp;
        if (!worldToScreen(w.vp, {e.pos.x, e.pos.y, 0}, W, H, sp)) continue;

        // Box scales loosely with vertical screen position (near = bigger).
        float boxH = 46.f, boxW = 30.f;
        CGRect box = CGRectMake(sp.x - boxW / 2, sp.y - boxH, boxW, boxH);

        UIColor* col = e.visible ? UIColor.redColor
                                 : UIColor.yellowColor; // bushed = yellow
        CGContextSetStrokeColorWithColor(ctx, col.CGColor);
        CGContextSetLineWidth(ctx, 1.5f);

        if (cfg.espBoxes.load()) CGContextStrokeRect(ctx, box);

        if (cfg.espTracers.load()) {
            CGContextMoveToPoint(ctx, feetAnchor.x, feetAnchor.y);
            CGContextAddLineToPoint(ctx, sp.x, sp.y);
            CGContextStrokePath(ctx);
        }

        if (cfg.espHealth.load() && e.maxHealth > 0) {
            float pct = fminf(1.f, fmaxf(0.f, (float)e.health / e.maxHealth));
            CGRect bg = CGRectMake(box.origin.x - 5, box.origin.y, 3, boxH);
            CGContextSetFillColorWithColor(ctx, UIColor.darkGrayColor.CGColor);
            CGContextFillRect(ctx, bg);
            CGRect hp = CGRectMake(bg.origin.x, bg.origin.y + boxH * (1 - pct),
                                   3, boxH * pct);
            UIColor* hc = [UIColor colorWithRed:1 - pct green:pct blue:0 alpha:1];
            CGContextSetFillColorWithColor(ctx, hc.CGColor);
            CGContextFillRect(ctx, hp);
        }

        if (cfg.espNames.load() || cfg.espDistance.load()) {
            float dist = (e.pos - w.localPos).len();
            NSMutableString* label = [NSMutableString string];
            if (cfg.espNames.load()) [label appendString:@"ENEMY"];
            if (cfg.espDistance.load())
                [label appendFormat:@" %.0fm", dist];
            NSDictionary* attrs = @{
                NSFontAttributeName: [UIFont boldSystemFontOfSize:10],
                NSForegroundColorAttributeName: col
            };
            [label drawAtPoint:CGPointMake(box.origin.x, box.origin.y - 12)
                withAttributes:attrs];
        }
    }
}
@end

// --------------------------------------------------------------- Menu panel --
@interface BrawlMenu : NSObject
@property(nonatomic, strong) UIWindow* window;
@property(nonatomic, strong) ESPView*  esp;
@property(nonatomic, strong) UIButton*  toggle;
@property(nonatomic, strong) UIScrollView* panel;
@property(nonatomic) CGPoint dragOffset;
@end

static BrawlMenu* gMenu = nil;

@implementation BrawlMenu

- (UIWindow*)activeWindow {
    if (@available(iOS 13.0, *)) {
        for (UIScene* s in UIApplication.sharedApplication.connectedScenes)
            if ([s isKindOfClass:UIWindowScene.class])
                return [(UIWindowScene*)s windows].firstObject;
    }
    return UIApplication.sharedApplication.keyWindow;
}

- (void)build {
    CGRect bounds = UIScreen.mainScreen.bounds;

    // Overlay window above the game, non-interactive except menu subviews.
    self.window = [[UIWindow alloc] initWithFrame:bounds];
    self.window.windowLevel = UIWindowLevelAlert + 100;
    self.window.backgroundColor = UIColor.clearColor;
    self.window.hidden = NO;
    self.window.userInteractionEnabled = YES;

    UIViewController* vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.clearColor;
    self.window.rootViewController = vc;

    self.esp = [[ESPView alloc] initWithFrame:bounds];
    [vc.view addSubview:self.esp];

    // Draggable toggle button.
    self.toggle = [UIButton buttonWithType:UIButtonTypeCustom];
    self.toggle.frame = CGRectMake(20, 90, 54, 54);
    self.toggle.backgroundColor = [UIColor colorWithRed:0.10 green:0.55 blue:0.95 alpha:0.92];
    self.toggle.layer.cornerRadius = 27;
    self.toggle.layer.borderWidth = 2;
    self.toggle.layer.borderColor = UIColor.whiteColor.CGColor;
    [self.toggle setTitle:@"V" forState:UIControlStateNormal];
    self.toggle.titleLabel.font = [UIFont boldSystemFontOfSize:22];
    [self.toggle addTarget:self action:@selector(onToggle)
          forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer* pan =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onDrag:)];
    [self.toggle addGestureRecognizer:pan];
    [vc.view addSubview:self.toggle];

    // Panel (hidden until toggled).
    self.panel = [[UIScrollView alloc] initWithFrame:CGRectMake(20, 150, 230, 420)];
    self.panel.backgroundColor = [UIColor colorWithWhite:0.07 alpha:0.94];
    self.panel.layer.cornerRadius = 12;
    self.panel.layer.borderColor = [UIColor colorWithRed:0.10 green:0.55 blue:0.95 alpha:1].CGColor;
    self.panel.layer.borderWidth = 1.5;
    self.panel.hidden = YES;
    [vc.view addSubview:self.panel];
    [self populatePanel];

    // CADisplayLink: refresh ESP + drive feature tick cadence.
    CADisplayLink* link = [CADisplayLink displayLinkWithTarget:self
                                                      selector:@selector(onFrame)];
    [link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)onFrame { [self.esp refresh]; }

- (void)onToggle { self.panel.hidden = !self.panel.hidden; }

- (void)onDrag:(UIPanGestureRecognizer*)g {
    CGPoint t = [g translationInView:self.window];
    CGPoint c = self.toggle.center;
    self.toggle.center = CGPointMake(c.x + t.x, c.y + t.y);
    [g setTranslation:CGPointZero inView:self.window];
    self.panel.frame = CGRectMake(self.toggle.center.x - 27,
                                  self.toggle.center.y + 34, 230, 420);
}

// Build the switch rows from a table bound to CheatConfig atomics.
- (void)populatePanel {
    auto& cfg = CheatConfig::get();
    __block CGFloat y = 12;

    void (^section)(NSString*) = ^(NSString* name) {
        UILabel* l = [[UILabel alloc] initWithFrame:CGRectMake(12, y, 206, 20)];
        l.text = name; l.textColor = [UIColor colorWithRed:0.4 green:0.8 blue:1 alpha:1];
        l.font = [UIFont boldSystemFontOfSize:13];
        [self.panel addSubview:l]; y += 26;
    };
    // row(title, getter, setter)
    void (^row)(NSString*, BOOL, void(^)(BOOL)) =
        ^(NSString* title, BOOL on, void(^set)(BOOL)) {
        UILabel* l = [[UILabel alloc] initWithFrame:CGRectMake(12, y, 150, 28)];
        l.text = title; l.textColor = UIColor.whiteColor;
        l.font = [UIFont systemFontOfSize:13];
        [self.panel addSubview:l];
        UISwitch* sw = [[UISwitch alloc] initWithFrame:CGRectMake(160, y - 3, 50, 28)];
        sw.transform = CGAffineTransformMakeScale(0.75, 0.75);
        sw.on = on;
        objc_setAssociatedObject(sw, "cb", set, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [sw addTarget:self action:@selector(onSwitch:)
             forControlEvents:UIControlEventValueChanged];
        [self.panel addSubview:sw]; y += 34;
    };

    section(@"ESP / VISION");
    row(@"ESP Enabled",  cfg.espEnabled.load(), ^(BOOL v){ CheatConfig::get().espEnabled = v; });
    row(@"Boxes",        cfg.espBoxes.load(),   ^(BOOL v){ CheatConfig::get().espBoxes = v; });
    row(@"Names",        cfg.espNames.load(),   ^(BOOL v){ CheatConfig::get().espNames = v; });
    row(@"Health Bar",   cfg.espHealth.load(),  ^(BOOL v){ CheatConfig::get().espHealth = v; });
    row(@"Distance",     cfg.espDistance.load(),^(BOOL v){ CheatConfig::get().espDistance = v; });
    row(@"Tracers",      cfg.espTracers.load(), ^(BOOL v){ CheatConfig::get().espTracers = v; });
    row(@"Bush Reveal",  cfg.bushReveal.load(), ^(BOOL v){ CheatConfig::get().bushReveal = v; });

    section(@"COMBAT");
    row(@"Aimbot",       cfg.aimbot.load(),     ^(BOOL v){ CheatConfig::get().aimbot = v; });
    row(@"Aim: Lead",    cfg.aimLead.load(),    ^(BOOL v){ CheatConfig::get().aimLead = v; });
    row(@"Aim: On Fire", cfg.aimOnlyFire.load(),^(BOOL v){ CheatConfig::get().aimOnlyFire = v; });
    row(@"Kill Aura",    cfg.killAura.load(),   ^(BOOL v){ CheatConfig::get().killAura = v; });
    row(@"Auto Dodge",   cfg.autoDodge.load(),  ^(BOOL v){ CheatConfig::get().autoDodge = v; });

    section(@"AUTOMATION");
    row(@"Auto Play",    cfg.autoPlay.load(),   ^(BOOL v){ CheatConfig::get().autoPlay = v; });
    row(@"Auto Collect", cfg.autoCollect.load(),^(BOOL v){ CheatConfig::get().autoCollect = v; });

    section(@"COSMETIC (local only)");
    row(@"Skin Swap",    cfg.skinSwap.load(),   ^(BOOL v){ CheatConfig::get().skinSwap = v; });

    self.panel.contentSize = CGSizeMake(230, y + 10);
}

- (void)onSwitch:(UISwitch*)sw {
    void (^cb)(BOOL) = (void (^)(BOOL))objc_getAssociatedObject(sw, "cb");
    if (cb) cb(sw.on);
}
@end

// Entry: call once on the main thread after UIApplication is up.
void startOverlay() {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gMenu) return;
        gMenu = [BrawlMenu new];
        [gMenu build];
    });
}
