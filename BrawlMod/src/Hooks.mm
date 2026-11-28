// Hooks.mm — Dobby inline hooks: aim override, skin swap, integrity bypass,
// plus a resolved pointer to the attack function for kill aura / aimbot-fire.
#import <Foundation/Foundation.h>
#include "dobby.h"
#include "Offsets.h"
#include "Memory.h"
#include "Game.h"
#include "Config.h"

// Aimbot shares its computed target with the aim hook via these globals,
// written by Features each tick.
std::atomic<uintptr_t> gAimSelf{0};
std::atomic<float>     gAimX{0}, gAimY{0};
std::atomic<bool>      gAimActive{false};

// ---- Attack function (called, not hooked) -----------------------------------
typedef void (*AttackFn)(void* self, float ax, float ay);
static AttackFn pAttack = nullptr;

void callAttack(uintptr_t self, float ax, float ay) {
    if (pAttack && self) pAttack((void*)self, ax, ay);
}

// ---- ReadAimInput hook: stamp our aim over the joystick result --------------
typedef void (*ReadAimFn)(void* self);
static ReadAimFn origReadAim = nullptr;

static void hkReadAim(void* self) {
    if (origReadAim) origReadAim(self);           // let the game read the stick
    auto& cfg = CheatConfig::get();
    if (cfg.aimbot.load() && gAimActive.load()
        && (uintptr_t)self == gAimSelf.load()) {
        // Overwrite the freshly-read aim with the aimbot vector.
        mem::write<float>((uintptr_t)self + off::kEnt_AimX, gAimX.load());
        mem::write<float>((uintptr_t)self + off::kEnt_AimY, gAimY.load());
    }
}

// ---- Skin id getter hook: local-visual skin swap ----------------------------
typedef int32_t (*GetSkinFn)(void* self);
static GetSkinFn origGetSkin = nullptr;

static int32_t hkGetSkin(void* self) {
    int32_t real = origGetSkin ? origGetSkin(self) : 0;
    auto& cfg = CheatConfig::get();
    if (!cfg.skinSwap.load()) return real;
    // Only swap the LOCAL player's model; others stay authentic (they'd desync).
    WorldSnap w = game::snapshot();
    if (w.valid && (uintptr_t)self == w.localAddr)
        return cfg.skinId.load();
    return real;
}

// ---- Integrity / jailbreak check hook ---------------------------------------
typedef int64_t (*IntegrityFn)(void* self);
static IntegrityFn origIntegrity = nullptr;

static int64_t hkIntegrity(void* self) {
    if (CheatConfig::get().bypassIntegrity.load())
        return 0; // 0 == "clean / not tampered". Confirm the clean value!
    return origIntegrity ? origIntegrity(self) : 0;
}

void installHooks() {
    if (off::kFn_AttackCmd)
        pAttack = (AttackFn)mem::fn(off::kFn_AttackCmd);

    if (off::kFn_ReadAimInput)
        DobbyHook(mem::fn(off::kFn_ReadAimInput),
                  (void*)hkReadAim, (void**)&origReadAim);

    if (off::kFn_GetSkinId)
        DobbyHook(mem::fn(off::kFn_GetSkinId),
                  (void*)hkGetSkin, (void**)&origGetSkin);

    if (off::kFn_IntegrityChk)
        DobbyHook(mem::fn(off::kFn_IntegrityChk),
                  (void*)hkIntegrity, (void**)&origIntegrity);

    NSLog(@"[BrawlMod] hooks installed (attack=%p aim=%p skin=%p chk=%p)",
          (void*)pAttack, mem::fn(off::kFn_ReadAimInput),
          mem::fn(off::kFn_GetSkinId), mem::fn(off::kFn_IntegrityChk));
}
