// entry.mm — dylib bootstrap. Runs at load via __attribute__((constructor)).
// Resolves base, installs hooks, starts the overlay, spins the feature loop.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <pthread.h>
#include <unistd.h>
#include "Offsets.h"
#include "Memory.h"
#include "Config.h"

void installHooks();
void startOverlay();
void featureTick(bool attacking);

static void* featureLoop(void*) {
    pthread_setname_np("bm.tick");
    const useconds_t period = 8333; // ~120 Hz
    for (;;) {
        @autoreleasepool {
            auto& cfg = CheatConfig::get();
            bool anyCombat = cfg.aimbot.load() || cfg.killAura.load()
                          || cfg.autoDodge.load() || cfg.autoPlay.load();
            if (anyCombat) featureTick(/*attacking=*/true);
        }
        usleep(period);
    }
    return nullptr;
}

static void boot() {
    static bool booted = false;
    if (booted) return;
    booted = true;
    mem::gBase = mem::moduleBase(off::kModuleName);
    NSLog(@"[BrawlMod] base = 0x%lx", (unsigned long)mem::gBase);

    installHooks();

    // Overlay needs UIApplication alive; start it after launch settles.
    startOverlay();

    pthread_t th;
    pthread_create(&th, nullptr, featureLoop, nullptr);
    pthread_detach(th);
}

__attribute__((constructor))
static void init() {
    // Defer until the app has finished launching so UIScreen/scenes exist.
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidFinishLaunchingNotification
                    object:nil queue:nil
                usingBlock:^(NSNotification* _) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ boot(); });
    }];

    // Fallback if we loaded after launch already happened.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        static bool once = false;
        if (!once) { once = true; boot(); }
    });
}
