# ECHOES — Sniper Recon (Godot prototype)

This is an early playable vertical slice, not a finished commercial game.

## Target device
Designed as a lightweight starting point for Redmi Note 10 Pro (Snapdragon 732G / Adreno 618).
Uses Godot 4.x Compatibility renderer to favor broad mobile support.

## Current prototype features
- 3D rooftop overlook and procedural city blocks
- Cinematic dusk lighting, shadows, fog-free clear skyline and restrained glow
- Touch drag to aim; desktop mouse drag to aim
- Optics zoom toggle
- Moving recon contact
- Observe action and a simple mission objective
- Fire action with basic aim-alignment check

## Open and run
1. Install Godot 4.3 or newer on a desktop computer.
2. Import this folder by opening `project.godot`.
3. Press Play.

## Android build
To create an installable APK:
1. Install matching Godot export templates.
2. Install Android SDK/JDK and configure them in Editor Settings.
3. Add an Android export preset and export APK.
4. Sign the APK for installation.

The project has not been compiled or tested on a physical Redmi Note 10 Pro yet.
The current prototype is intentionally small; it does not yet include a full weapon model,
mission campaign, save system, enemy AI, or production-quality animation/audio.


## Prototype 0.2 — manual bolt-action animation
- Added a lightweight first-person rifle model built from primitive meshes.
- Added a staged bolt cycle: lift handle, pull rearward, pause, push forward, rotate down to lock.
- Added 5-round ammo counter logic, reload button, R-key reload for desktop testing, and recoil motion.
- Touch users can use the on-screen CYCLE BOLT button.
