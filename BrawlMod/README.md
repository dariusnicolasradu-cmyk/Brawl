# BrawlMod

An injectable arm64 dylib for **Brawl Stars** on iOS. You sideload a modified
IPA; at launch the dylib loads, installs hooks, and shows a draggable on-screen
menu (ESP / bush reveal, aimbot, kill aura, auto dodge, auto play, local skin
swap).

This repo is the **cheat engine** — UI, overlay, projection math, hook
scaffolding, injection/signing flow. The only thing it does **not** ship is a
set of memory offsets, because those change every Brawl Stars update and no
static value survives a patch. You derive them once per build (section below);
it takes ~20 minutes with Ghidra the first time.

---

## What actually works (and what can't)

Brawl Stars is **server-authoritative**: the client sends inputs, the server
decides outcomes. That is the whole ceiling.

| Feature | Status | Why |
|---|---|---|
| ESP / bush reveal | ✅ solid | client already knows enemy positions to render them; you just draw/unhide |
| Aimbot | ✅ works | aim is a client input vector you override before it's sent |
| Kill aura (auto-attack) | ✅ works | attack is an input; server still checks ammo/cooldown |
| Auto dodge | ✅ works | movement is an input; you read projectiles and steer |
| Auto play (bot) | ✅ works | pure input automation over the live game state |
| Unlock all skins | ⚠️ **local-visual only** | server owns inventory. You see the skin; other players see your real one; can asset-desync. No persistence. |
| God mode / force kills | ❌ impossible client-side | damage/HP are server-computed |

**Detection is real and server-side.** A sideloaded modified binary breaks the
code signature, and the hooks below patch the client's local integrity/JB
checks — but Supercell's *behavioral* detection (impossible aim stats, win-rate
anomalies, replay validation) runs on their servers and no client trick touches
it. Use a throwaway account. This is the honest engineering position, not a
disclaimer.

---

## Pipeline

```
decrypted IPA  +  BrawlMod.dylib  ->  inject load cmd  ->  re-sign  ->  install
```

### 1. Get a decrypted IPA
The App Store IPA is FairPlay-encrypted; hooks need the plaintext Mach-O.
- Jailbroken device: `frida-ios-dump` (`dump.py 'Brawl Stars'`), or `bagbak`.
- No JB: obtain a pre-decrypted IPA (same version as your target).
Keep this clean IPA as your reversing input too.

### 2. Build the dylib
On macOS with Xcode CLT:
```
# vendor Dobby first:
#   build arm64 iphoneos static -> libs/libdobby.a, header -> libs/dobby.h
cd BrawlMod
make
# -> BrawlMod.dylib
```

### 3. Fill the offsets
Edit `src/Offsets.h`. See "Finding offsets" below. Rebuild (`make`).

### 4. Inject + sign — pick one

**Easiest (non-JB): Sideloadly.** Load the clean IPA, drag `BrawlMod.dylib`
into the *Dylibs/Tweaks to inject* box, sign with your Apple ID, install.
AltStore works the same way with a tweak-injection fork.

**Manual:**
```
tools/inject.sh  clean.ipa  BrawlMod.dylib  "Apple Development: you@mail (TEAMID)"  embedded.mobileprovision
# -> BrawlStars-modded.ipa  ->  install with AltStore / ideviceinstaller
```

**Jailbroken:** skip IPA re-signing — drop the dylib in and load it with a
tweak loader (ElleKit/Substitute), or `ldid -S` pseudo-sign and inject.

### 5. Run
Launch Brawl Stars. After ~1.5s a blue **V** button appears — drag it anywhere,
tap to open the menu, flip switches. Toggles apply live.

---

## Finding offsets (per build — do this every update)

Load the **decrypted** main binary into Ghidra (or IDA) as arm64.

- **`kGameRoot`** — the global that reaches live match state. Search strings for
  `GameMode` / `LogicGameMode` / `Battle`, follow xrefs to the function that
  constructs or fetches the match singleton, find the global it stores into
  (`__DATA`/`__common`). Offset = that global's addr − image base.
- **Entity list / count** — in the match-tick function, find the loop that
  iterates all actors each frame. The array base + count live on the GameWorld
  struct; record their field offsets.
- **Entity fields** (pos/health/team/type/aim/move) — pick the actor update
  function. Position is two adjacent floats written every tick; health is an
  int compared against a max; team/type are small ints used in branches. Use a
  runtime inspector (Frida `Interceptor` + `hexdump`, or a debugger) on a live
  actor pointer to confirm field offsets — static guessing is slow.
- **`kWorld_ViewProj`** — the 64-byte (float[16]) block updated by the camera
  each frame; find it near the render/camera update and verify by projecting a
  known actor and checking the dot lands on it.
- **Hook targets** — `kFn_ReadAimInput` (reads the fire joystick → aim),
  `kFn_AttackCmd` (fires), `kFn_GetSkinId` (returns a skin id for an actor),
  `kFn_IntegrityChk` (the tamper/JB verdict). Find by string/behavior xref;
  confirm the arg0=self convention before enabling.

Tip: write a tiny Frida script against the running game to dump a live actor
struct and the VP matrix — confirming offsets dynamically beats reading
disassembly cold. One wrong function address crashes on launch, so enable hooks
one at a time (comment the others in `Offsets.h` by leaving them `0x0`).

---

## Tuning

Everything live in `src/Config.h` defaults — aim FOV, smoothing, projectile
speed for lead, dodge radius, aura range. The menu writes these atomically;
features read them each tick. For aimbot "on fire only" to gate correctly, wire
a real fire-held signal into `featureTick(attacking)` (hook the fire-button
down/up, or read the joystick-active flag) — right now the loop passes
`attacking=true` whenever a combat feature is on.

## Files
```
src/Offsets.h   per-build addresses (you fill)
src/Memory.h    base resolve + typed read/write
src/Math.h      vec/mat + world->screen + lead
src/Game.h      struct views + frame snapshot
src/Config.h    live toggles
src/Hooks.mm    Dobby hooks: aim override, skin, integrity; attack caller
src/Features.mm aimbot / kill aura / dodge / autoplay logic
src/Overlay.mm  ESP layer + UIKit menu
src/entry.mm    constructor: boot, hooks, overlay, tick loop
tools/inject.sh manual inject + re-sign
Makefile        builds BrawlMod.dylib
```
