// Config.h — shared live toggles the menu writes and features read.
#pragma once
#include <atomic>

struct CheatConfig {
    // ESP / bush reveal
    std::atomic<bool>  espEnabled   {false};
    std::atomic<bool>  espBoxes     {true};
    std::atomic<bool>  espNames     {true};
    std::atomic<bool>  espHealth    {true};
    std::atomic<bool>  espDistance  {true};
    std::atomic<bool>  bushReveal   {false};  // draw/unhide bushed enemies
    std::atomic<bool>  espTracers   {false};

    // Aimbot
    std::atomic<bool>  aimbot       {false};
    std::atomic<bool>  aimOnlyFire  {true};   // only steer while attacking
    std::atomic<bool>  aimLead      {true};   // predictive lead
    std::atomic<float> aimFov       {360.f};  // degrees; 360 = no limit
    std::atomic<float> aimSmooth    {0.5f};   // 0=snap, 1=very soft
    std::atomic<float> projSpeed    {12.f};   // world units/sec for lead calc

    // Kill aura (auto-attack nearest in range)
    std::atomic<bool>  killAura     {false};
    std::atomic<float> auraRange    {0.f};    // 0 = use entity attack range

    // Auto dodge
    std::atomic<bool>  autoDodge    {false};
    std::atomic<float> dodgeRadius  {1.2f};   // world units of threat proximity

    // Auto play (bot)
    std::atomic<bool>  autoPlay     {false};
    std::atomic<bool>  autoCollect  {true};   // path to pickups when safe

    // Skins (LOCAL VISUAL ONLY — see README)
    std::atomic<bool>  skinSwap     {false};
    std::atomic<int>   skinId       {0};

    // Protection
    std::atomic<bool>  bypassIntegrity {true};

    static CheatConfig& get() {
        static CheatConfig c;
        return c;
    }
};
