// Features.mm — per-tick cheat logic: aimbot, kill aura, dodge, auto play.
// Driven from a background loop in entry.mm (~120 Hz).
#import <Foundation/Foundation.h>
#include <atomic>
#include <algorithm>
#include <cmath>
#include "Game.h"
#include "Config.h"
#include "Math.h"

// From Hooks.mm
extern std::atomic<uintptr_t> gAimSelf;
extern std::atomic<float>     gAimX, gAimY;
extern std::atomic<bool>      gAimActive;
void callAttack(uintptr_t self, float ax, float ay);

static constexpr float kPI = 3.14159265f;

// Pick the best enemy: closest within FOV cone of current aim.
static const EntitySnap* selectTarget(const WorldSnap& w, float fovDeg) {
    const EntitySnap* best = nullptr;
    float bestScore = 1e9f;
    Vec2 aim = { mem::read<float>(w.localAddr + off::kEnt_AimX),
                 mem::read<float>(w.localAddr + off::kEnt_AimY) };
    bool haveAim = aim.len() > 1e-3f;
    float cosLimit = std::cos((fovDeg * 0.5f) * kPI / 180.f);

    for (const auto& e : w.ents) {
        if (!game::isEnemyPlayer(e, w.localTeam)) continue;
        Vec2 to = (e.pos - w.localPos);
        float dist = to.len();
        if (dist < 1e-3f) continue;
        if (haveAim && fovDeg < 359.f) {
            float c = aim.norm().dot(to.norm());
            if (c < cosLimit) continue; // outside cone
        }
        if (dist < bestScore) { bestScore = dist; best = &e; }
    }
    return best;
}

static void doAimbot(const WorldSnap& w, bool attacking) {
    auto& cfg = CheatConfig::get();
    if (!cfg.aimbot.load()) { gAimActive = false; return; }
    if (cfg.aimOnlyFire.load() && !attacking) { gAimActive = false; return; }

    const EntitySnap* t = selectTarget(w, cfg.aimFov.load());
    if (!t) { gAimActive = false; return; }

    Vec2 aimPoint = t->pos;
    if (cfg.aimLead.load())
        aimPoint = predictLead(w.localPos, t->pos, t->vel, cfg.projSpeed.load());

    Vec2 want = (aimPoint - w.localPos).norm();

    // Smoothing: lerp current aim toward target.
    Vec2 cur = { mem::read<float>(w.localAddr + off::kEnt_AimX),
                 mem::read<float>(w.localAddr + off::kEnt_AimY) };
    float s = cfg.aimSmooth.load();            // 0 snap .. 1 soft
    float a = 1.0f - std::min(std::max(s, 0.f), 0.98f);
    Vec2 out = (cur * (1.f - a) + want * a).norm();

    gAimSelf = w.localAddr;
    gAimX = out.x; gAimY = out.y;
    gAimActive = true;

    // If the aim hook isn't resolved, stamp the field directly as fallback.
    if (!off::kFn_ReadAimInput)
        game::setLocalAim(w.localAddr, out);
}

static void doKillAura(const WorldSnap& w) {
    auto& cfg = CheatConfig::get();
    if (!cfg.killAura.load()) return;
    const EntitySnap* t = selectTarget(w, 360.f);
    if (!t) return;
    float range = cfg.auraRange.load();
    if (range <= 0.f)
        range = mem::read<float>(w.localAddr + off::kEnt_AttackRange);
    Vec2 to = t->pos - w.localPos;
    if (to.len() > range) return;
    Vec2 d = to.norm();
    callAttack(w.localAddr, d.x, d.y); // server validates ammo/cooldown anyway
}

static void doDodge(const WorldSnap& w) {
    auto& cfg = CheatConfig::get();
    if (!cfg.autoDodge.load()) return;
    float R = cfg.dodgeRadius.load();

    Vec2 threat{0, 0};
    bool danger = false;
    for (const auto& e : w.ents) {
        if (e.type != off::kType_Projectile) continue;
        if (e.team == w.localTeam) continue; // ignore own shots
        Vec2 rel = w.localPos - e.pos;        // from projectile to us
        Vec2 v = e.vel;
        if (v.len() < 1e-3f) continue;
        // Closest approach: project rel onto velocity direction.
        Vec2 vn = v.norm();
        float t = rel.dot(vn);                // time-ish along path
        if (t < 0) continue;                  // moving away
        Vec2 closest = e.pos + vn * t;
        float miss = (w.localPos - closest).len();
        if (miss < R) {
            danger = true;
            // Dodge perpendicular to the projectile's travel.
            Vec2 perp = { -vn.y, vn.x };
            // Pick the side that increases miss distance.
            if ((w.localPos - closest).dot(perp) < 0) perp = perp * -1.f;
            threat = threat + perp;
        }
    }
    if (danger)
        game::setLocalMove(w.localAddr, threat.norm());
}

static void doAutoPlay(const WorldSnap& w) {
    auto& cfg = CheatConfig::get();
    if (!cfg.autoPlay.load()) return;

    int hp  = mem::read<int>(w.localAddr + off::kEnt_Health);
    int max = mem::read<int>(w.localAddr + off::kEnt_MaxHealth);
    bool lowHP = (max > 0 && hp * 100 / max < 35);

    const EntitySnap* enemy = selectTarget(w, 360.f);

    // 1) Low HP -> retreat from nearest enemy (into cover direction).
    if (lowHP && enemy) {
        Vec2 away = (w.localPos - enemy->pos).norm();
        game::setLocalMove(w.localAddr, away);
        return;
    }
    // 2) Enemy in attack range -> hold and fire (aimbot handles aim).
    if (enemy) {
        float range = mem::read<float>(w.localAddr + off::kEnt_AttackRange);
        Vec2 to = enemy->pos - w.localPos;
        if (to.len() > range) {
            game::setLocalMove(w.localAddr, to.norm()); // close the gap
        } else {
            game::setLocalMove(w.localAddr, {0, 0});
            Vec2 d = to.norm();
            callAttack(w.localAddr, d.x, d.y);
        }
        return;
    }
    // 3) No enemy -> seek nearest pickup if enabled, else hold.
    if (cfg.autoCollect.load()) {
        const EntitySnap* pick = nullptr; float bd = 1e9f;
        for (const auto& e : w.ents) {
            if (e.type != off::kType_Pickup) continue;
            float d = (e.pos - w.localPos).len();
            if (d < bd) { bd = d; pick = &e; }
        }
        if (pick) {
            game::setLocalMove(w.localAddr, (pick->pos - w.localPos).norm());
            return;
        }
    }
    game::setLocalMove(w.localAddr, {0, 0});
}

// Public entry: run one tick. `attacking` = is the fire input currently held
// (wire from a UI toggle or an input hook; defaults true so aimbot engages).
void featureTick(bool attacking) {
    WorldSnap w = game::snapshot();
    if (!w.valid) { gAimActive = false; return; }
    doDodge(w);        // safety first
    doAimbot(w, attacking);
    doKillAura(w);
    doAutoPlay(w);
}
