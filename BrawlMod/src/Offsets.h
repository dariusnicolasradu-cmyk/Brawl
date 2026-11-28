// Offsets.h — per-build configuration for Brawl Stars (arm64, iOS)
// EVERY game update shifts these. Nothing here is static-safe. Re-derive each
// patch in Ghidra/IDA on the DECRYPTED binary (see README "Finding offsets").
//
// All values are byte offsets from the main executable's load base, or field
// offsets inside a struct, as noted. Fill the 0x0 placeholders.
#pragma once
#include <cstdint>

namespace off {

    // Main executable Mach-O name (the app binary inside Payload/*.app/).
    // Usually "Brawl Stars" — confirm with `otool -L` / the app bundle.
    static constexpr const char* kModuleName = "Brawl Stars";

    // ---- Global roots (offset from module base) ------------------------------
    // Singleton pointer that reaches the live match state. Find via the string
    // "GameMode" / "LogicGameMode" xrefs, or a stable global in __DATA.
    static constexpr uintptr_t kGameRoot        = 0x0; // -> GameWorld*

    // ---- GameWorld struct (offsets from *GameWorld) --------------------------
    static constexpr uintptr_t kWorld_EntityList = 0x0; // -> Entity* array base
    static constexpr uintptr_t kWorld_EntityCount= 0x0; // int32
    static constexpr uintptr_t kWorld_LocalIdx   = 0x0; // int32 index of local player
    static constexpr uintptr_t kWorld_ViewProj   = 0x0; // float[16] column-major VP matrix
    static constexpr uintptr_t kWorld_TileW      = 0x0; // float, tiles->world scale (optional)

    // ---- Entity struct (offsets from *Entity) --------------------------------
    static constexpr uintptr_t kEnt_PosX         = 0x0; // float (world units)
    static constexpr uintptr_t kEnt_PosY         = 0x0; // float
    static constexpr uintptr_t kEnt_PosZ         = 0x0; // float (0 for 2.5D top-down)
    static constexpr uintptr_t kEnt_Health       = 0x0; // int32
    static constexpr uintptr_t kEnt_MaxHealth    = 0x0; // int32
    static constexpr uintptr_t kEnt_Team         = 0x0; // int32 (compare to local team)
    static constexpr uintptr_t kEnt_Type         = 0x0; // int32 enum: player/proj/pickup...
    static constexpr uintptr_t kEnt_IsVisible    = 0x0; // bool/byte (false while bushed)
    static constexpr uintptr_t kEnt_AimX         = 0x0; // float, local player's aim vector
    static constexpr uintptr_t kEnt_AimY         = 0x0; // float
    static constexpr uintptr_t kEnt_MoveX        = 0x0; // float, injected move input
    static constexpr uintptr_t kEnt_MoveY        = 0x0; // float
    static constexpr uintptr_t kEnt_AttackRange  = 0x0; // float
    static constexpr uintptr_t kEnt_SkinId       = 0x0; // int32 (local-visual swap target)
    static constexpr uintptr_t kEnt_VelX         = 0x0; // float (projectiles: dir*speed)
    static constexpr uintptr_t kEnt_VelY         = 0x0; // float

    // Entity type enum values (fill from reversing the type field).
    static constexpr int32_t kType_Player   = 0;
    static constexpr int32_t kType_Projectile = 1;
    static constexpr int32_t kType_Pickup   = 2;

    // ---- Hook targets (offset from module base) ------------------------------
    // Resolve each by signature; a single wrong address crashes on launch.
    static constexpr uintptr_t kFn_AttackCmd   = 0x0; // void(Entity* self, float ax, float ay)
    static constexpr uintptr_t kFn_ReadAimInput= 0x0; // reads joystick -> aim (aimbot override)
    static constexpr uintptr_t kFn_GetSkinId   = 0x0; // int32(Entity*) -> skin id (skin swap)
    static constexpr uintptr_t kFn_IntegrityChk= 0x0; // returns tamper/JB verdict (optional)

    // Entity slot stride in the entity list (sizeof pointer or inline struct).
    static constexpr uintptr_t kEntityStride   = sizeof(void*);
}
