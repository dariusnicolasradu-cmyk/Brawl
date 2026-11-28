// Math.h — vectors, 4x4 matrix, world->screen projection, aim helpers.
#pragma once
#include <cmath>
#include <cstdint>

struct Vec2 {
    float x = 0, y = 0;
    Vec2() {}
    Vec2(float X, float Y) : x(X), y(Y) {}
    Vec2 operator-(const Vec2& o) const { return {x - o.x, y - o.y}; }
    Vec2 operator+(const Vec2& o) const { return {x + o.x, y + o.y}; }
    Vec2 operator*(float s) const { return {x * s, y * s}; }
    float len() const { return std::sqrt(x * x + y * y); }
    Vec2 norm() const { float l = len(); return l > 1e-5f ? Vec2{x / l, y / l} : Vec2{0, 0}; }
    float dot(const Vec2& o) const { return x * o.x + y * o.y; }
};

struct Vec3 {
    float x = 0, y = 0, z = 0;
    Vec3() {}
    Vec3(float X, float Y, float Z) : x(X), y(Y), z(Z) {}
};

struct Vec4 { float x = 0, y = 0, z = 0, w = 0; };

// Column-major 4x4 (matches most engine VP matrices stored as float[16]).
struct Mat4 {
    float m[16];
    Vec4 mul(const Vec4& v) const {
        Vec4 r;
        r.x = m[0] * v.x + m[4] * v.y + m[8]  * v.z + m[12] * v.w;
        r.y = m[1] * v.x + m[5] * v.y + m[9]  * v.z + m[13] * v.w;
        r.z = m[2] * v.x + m[6] * v.y + m[10] * v.z + m[14] * v.w;
        r.w = m[3] * v.x + m[7] * v.y + m[11] * v.z + m[15] * v.w;
        return r;
    }
};

// World position -> screen point (UIKit points, origin top-left).
// Returns false if behind camera / clipped. screenW/H in POINTS.
inline bool worldToScreen(const Mat4& vp, const Vec3& world,
                          float screenW, float screenH, Vec2& out) {
    Vec4 clip = vp.mul({world.x, world.y, world.z, 1.0f});
    if (clip.w < 0.01f) return false;              // behind camera
    float ndcX = clip.x / clip.w;
    float ndcY = clip.y / clip.w;
    out.x = (ndcX * 0.5f + 0.5f) * screenW;
    out.y = (1.0f - (ndcY * 0.5f + 0.5f)) * screenH; // flip Y for UIKit
    return true;
}

// Angle (radians) from a->b in the game's top-down plane.
inline float aimAngle(const Vec2& from, const Vec2& to) {
    Vec2 d = to - from;
    return std::atan2(d.y, d.x);
}

// Lead a moving target: predict where it will be after the projectile's
// travel time (dist / projSpeed). Simple first-order prediction.
inline Vec2 predictLead(const Vec2& shooter, const Vec2& tgtPos,
                        const Vec2& tgtVel, float projSpeed) {
    if (projSpeed < 1e-3f) return tgtPos;
    float t = (tgtPos - shooter).len() / projSpeed;
    return tgtPos + tgtVel * t;
}
