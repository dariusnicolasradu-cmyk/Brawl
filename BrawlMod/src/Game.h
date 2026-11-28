// Game.h — typed views over the game's memory via Offsets + Memory.
#pragma once
#include <vector>
#include "Offsets.h"
#include "Memory.h"
#include "Math.h"

struct EntitySnap {
    uintptr_t addr = 0;
    Vec2  pos;
    Vec2  vel;
    int   health = 0, maxHealth = 0;
    int   team = -1, type = -1;
    bool  visible = false;
    float attackRange = 0;
};

struct WorldSnap {
    bool   valid = false;
    Mat4   vp{};
    int    localTeam = -1;
    Vec2   localPos;
    uintptr_t localAddr = 0;
    std::vector<EntitySnap> ents; // excludes local player
};

namespace game {

    inline uintptr_t worldPtr() {
        return mem::global(off::kGameRoot);
    }

    inline EntitySnap readEntity(uintptr_t e) {
        EntitySnap s;
        s.addr = e;
        if (!e) return s;
        s.pos  = { mem::read<float>(e + off::kEnt_PosX),
                   mem::read<float>(e + off::kEnt_PosY) };
        s.vel  = { mem::read<float>(e + off::kEnt_VelX),
                   mem::read<float>(e + off::kEnt_VelY) };
        s.health    = mem::read<int>(e + off::kEnt_Health);
        s.maxHealth = mem::read<int>(e + off::kEnt_MaxHealth);
        s.team      = mem::read<int>(e + off::kEnt_Team);
        s.type      = mem::read<int>(e + off::kEnt_Type);
        s.visible   = mem::read<uint8_t>(e + off::kEnt_IsVisible) != 0;
        s.attackRange = mem::read<float>(e + off::kEnt_AttackRange);
        return s;
    }

    // Build a frame snapshot. Returns invalid snap if not in a match.
    inline WorldSnap snapshot() {
        WorldSnap w;
        uintptr_t world = worldPtr();
        if (!world) return w;

        int count = mem::read<int>(world + off::kWorld_EntityCount);
        if (count <= 0 || count > 4096) return w; // sanity guard

        // View-projection matrix.
        for (int i = 0; i < 16; i++)
            w.vp.m[i] = mem::read<float>(world + off::kWorld_ViewProj + i * 4);

        uintptr_t listBase = mem::read<uintptr_t>(world + off::kWorld_EntityList);
        int localIdx = mem::read<int>(world + off::kWorld_LocalIdx);
        if (!listBase) return w;

        for (int i = 0; i < count; i++) {
            uintptr_t slot = listBase + (uintptr_t)i * off::kEntityStride;
            uintptr_t e = mem::read<uintptr_t>(slot);
            if (!e) continue;
            EntitySnap s = readEntity(e);
            if (i == localIdx) {
                w.localAddr = e;
                w.localPos  = s.pos;
                w.localTeam = s.team;
            } else {
                w.ents.push_back(s);
            }
        }
        w.valid = (w.localAddr != 0);
        return w;
    }

    inline bool isEnemyPlayer(const EntitySnap& e, int localTeam) {
        return e.type == off::kType_Player && e.team != localTeam && e.health > 0;
    }

    // Write aim vector into the local player entity (feeds the next input read).
    inline void setLocalAim(uintptr_t local, Vec2 dir) {
        if (!local) return;
        Vec2 n = dir.norm();
        mem::write<float>(local + off::kEnt_AimX, n.x);
        mem::write<float>(local + off::kEnt_AimY, n.y);
    }

    inline void setLocalMove(uintptr_t local, Vec2 dir) {
        if (!local) return;
        mem::write<float>(local + off::kEnt_MoveX, dir.x);
        mem::write<float>(local + off::kEnt_MoveY, dir.y);
    }
}
