// Memory.h — in-process memory access + module base resolution (arm64 iOS).
// We run INSIDE the game, so reads are plain dereferences once we have the
// ASLR-slid base. No task_for_pid, no mach VM calls needed.
#pragma once
#include <cstdint>
#include <cstring>
#include <mach-o/dyld.h>

namespace mem {

    // Resolve the loaded base of a named image (the main executable).
    inline uintptr_t moduleBase(const char* name) {
        const uint32_t n = _dyld_image_count();
        for (uint32_t i = 0; i < n; i++) {
            const char* img = _dyld_get_image_name(i);
            if (img && strstr(img, name))
                return (uintptr_t)_dyld_get_image_header(i);
        }
        // Fallback: index 0 is the main executable on iOS.
        return (uintptr_t)_dyld_get_image_header(0);
    }

    inline uintptr_t gBase = 0; // one shared instance; set once in entry.mm

    // Safe-ish typed read. In-process, so guard only against null chains.
    template <typename T>
    inline T read(uintptr_t addr) {
        if (!addr) return T{};
        return *reinterpret_cast<T*>(addr);
    }

    template <typename T>
    inline void write(uintptr_t addr, T val) {
        if (!addr) return;
        *reinterpret_cast<T*>(addr) = val;
    }

    // Resolve a global that lives at base+offset and is itself a pointer.
    inline uintptr_t global(uintptr_t offset) {
        if (!gBase || !offset) return 0;
        return read<uintptr_t>(gBase + offset);
    }

    // Follow a pointer chain: base -> +o0 -> +o1 -> ...  (final = last deref'd ptr)
    inline uintptr_t chain(uintptr_t start, const uintptr_t* offs, int count) {
        uintptr_t p = start;
        for (int i = 0; i < count && p; i++)
            p = read<uintptr_t>(p + offs[i]);
        return p;
    }

    // Absolute runtime address of a module-base-relative offset (functions).
    inline void* fn(uintptr_t offset) {
        if (!gBase || !offset) return nullptr;
        return reinterpret_cast<void*>(gBase + offset);
    }
}
