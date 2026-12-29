# LumaFX

An extended **MIT** fork of **[BlitzFX](https://github.com/sven-luepke/blitz-fx)** by **Sven Lüpke (Ferroxius)** for **The Witcher 3: Wild Hunt Classic (1.32, DirectX 11)**.

All credit for the core engine belongs to **BlitzFX** — it built the Direct3D 11 hook, shader replacement pipeline, physically based lighting and water rewrites, contact-hardening shadows, TAA, dynamic auroras, refractive raindrops, and the in-game ImGui framework. LumaFX just layers modern anti-aliasing, screen-space lighting, atmospherics, and a few quality-of-life fixes on top of Sven Lüpke's work.

> **Compatibility: Classic 1.32 (DX11) ONLY.**  
> This does **not** work on Next-Gen (4.04) or 5.x DX12 builds.  
> It coexists cleanly with **ReShade** (including Full Add-on Support) as long as ReShade is installed as `dxgi.dll` — LumaFX/BlitzFX runs as `d3d11.dll` and delays its DXGI hook automatically.  
> **Early Beta:** LumaFX is still in early beta and heavily changes fog, GI/AO, exposure, and tonemapping. Custom lighting/weather mods (e.g., STLM, Immersive Lighting, WLM, Phoenix) may clash or look unintended — if you run into issues, switch to original **BlitzFX** or **Vanilla** (LumaLaunch offers a 1-click switcher on Classic 1.32).

---

## What BlitzFX already does (by Sven Lüpke)

Everything that makes this fork possible comes from the original BlitzFX:

- **Direct3D 11 hook & shader replacement pipeline** that intercepts and swaps the game's built-in shaders cleanly at runtime (with hot-reload in dev/performance builds).
- **Physically based surface shading** replacing Witcher 3's vanilla lighting response.
- **Physically based water surface shading & underwater light scattering.**
- **Contact-hardening soft shadows** for sharper close-range shadows that soften with distance.
- **Screen-space shadows & normal-mapping shadows** for finer surface self-shadowing.
- **Normal map filtering** to reduce shimmering and aliasing on glossy/detailed materials.
- **High-quality temporal anti-aliasing (TAA)** (still used automatically as a fallback if DLAA isn't available).
- **HDR bloom.**
- **Dynamic auroras** in the night sky.
- **Refractive raindrops.**
- **In-game ImGui settings menu** for tweaking effects live.

---

## What LumaFX adds on top

- **Native DX11 NVIDIA DLAA** with selectable presets (`Default`, `J`, `K`, `L`, `M`) and **NVIDIA Reflex** (`Off`, `On`, `On + Boost` + optional FPS cap). Falls back cleanly to BlitzFX TAA if `nvngx_dlss.dll` isn't present.
- **Character & HairWorks morphological AA:** Witcher 3 1.32 doesn't output bone/skinned motion vectors for characters, so DLAA tends to smear chainmail and armor. LumaFX keeps full DLAA on the world, foliage, and haircards, while applying a lightweight single-pass edge-aware AA on protected character interiors and HairWorks strands.
- **World-space dual-range SSILVB (GI + AO):** Screen-space indirect color bounce (`5–14 m`) paired with tight local contact AO (`0.85–2.4 m`) that rejects foreground depth jumps (so thin wooden planks, stairs, and fences don't pick up dark halos).
- **Volumetric fog & tree god-rays:** Quarter-resolution shadow-map raymarch with 4-tap PCF filtering and temporal smoothing. Layered after fog so fog and shafts sit *on top* of shadows and AO instead of getting darkened by them.
- **Hi-Z Screen-Space Reflections (SSR)** for wet stone, puddles, and glossy surfaces, plus dynamic rain wetness, animated puddle ripples, and triplanar rain streaks.
- **Local light PCSS soft shadows** for torches, candles, and campfires with a 5×5 joint depth/normal bilateral upsample.
- **Witcher 2-style HDR Bokeh DoF** (with dialogue auto-focus) and **separable skin subsurface scattering (SSSSS)**.
- **Extra tonemappers & exposure:** AgX, Gran Turismo (Uchimura), and Khronos PBR Neutral alongside the original BlitzFX and Vanilla options, plus histogram auto-exposure, local tonemapping, and subtle Purkinje night vision.
- **Atmospherics & material tweaks:** Dual-lobe Mie two-tone fog, aerial perspective, low valley/swamp height fog, drifting cloud shadows, glossy damp ground, foliage backlighting/micro-sheen, and optional pre-HUD AMD FidelityFX CAS.
- **Silent launch:** No debug console window pops up on game startup in Performance/Release builds. Press **`F8`** in-game for the settings menu, **`F7`** to toggle effects.

---

## Installation & DLSS / DLAA Setup

### Easiest way: [LumaLaunch](https://github.com/Erisium7/LumaLaunch)
LumaLaunch handles detection and setup automatically:
1. It detects your **Witcher 3 Classic (1.32 DX11)** installation (even if you keep multiple Witcher 3 builds side by side) and shows a **1-click Install LumaFX** button on the Classic 1.32 banner that pulls the latest GitHub Release automatically.
2. In the **DLSS** tab, grab `nvngx_dlss.dll` directly from the public DLSS Swapper manifest — no NVIDIA binaries are bundled in this repo.
3. In the **ReShade** tab, it checks for BlitzFX/LumaFX on `d3d11.dll` and installs ReShade (Standard or Full Add-on Support) safely as `dxgi.dll` so nothing gets overwritten.
4. For best results with SSILVB, disable the game's built-in SSAO and sharpening in `user.settings` (`SSAOSolution=0`, `SharpenAmount=0`) so vanilla post-processing doesn't draw halos around wooden beams and stairs.

### Manual install
1. Copy `d3d11.dll` and the `blitz_resources\` folder into `<Witcher 3 1.32>\bin\x64\`.
2. Copy `modBlitzFx` into `<Witcher 3 1.32>\mods\`.
3. *(Optional, for DLAA)* Download `nvngx_dlss.dll` yourself (e.g. via LumaLaunch or DLSS Swapper) and drop it into `<Witcher 3 1.32>\bin\x64\`. Without it, LumaFX automatically falls back to BlitzFX TAA.
4. Set `SSAOSolution=0` and `SharpenAmount=0` in `Documents\The Witcher 3\user.settings`.

---

## Building from Source

1. Install Visual Studio 2022 (C++ Desktop workload) and Windows 10/11 SDK.
2. Proprietary NVIDIA SDKs are **not** included in this repository. Download them from NVIDIA's official repo and place them locally:
   - `NVIDIA/DLSS` → headers into `third_party\ngx\include\` and `nvsdk_ngx_d.lib` into `third_party\ngx\lib\`
   - *(No NVAPI SDK download is needed — Reflex loads `nvapi64.dll` dynamically from your installed NVIDIA driver at runtime.)*
3. Open `blitz-fx.sln` and build `Performance|x64` (or run MSBuild with `/p:PostBuildEventUseInBuild=false` if you don't want it to copy directly into `TW3_DIR`).
4. Note: Keep `Performance|x64` for shader editing (`F6` hot-reload works when `PUBLIC_RELEASE` is not defined).

---

## License & Credits

- **Original project:** [BlitzFX](https://github.com/sven-luepke/blitz-fx) (`Copyright (c) 2024 Sven Lüpke`) — see [Nexus Mods #6447](https://www.nexusmods.com/witcher3/mods/6447).
- **License:** Distributed under the original **MIT License** — see [LICENSE](LICENSE).
- **Zero proprietary binaries in Git:** This repository contains no NVIDIA DLLs, SDKs, or game assets.
- **Precompiled release notice:** Precompiled `d3d11.dll` releases statically link NVIDIA NGX SDK stub object code (`nvsdk_ngx_d.lib`) under the NVIDIA RTX SDKs License — see [NVIDIA_SDK_NOTICE.txt](NVIDIA_SDK_NOTICE.txt). `nvngx_dlss.dll` is **never** bundled.
- **Nexus Mods note:** Although the GitHub source code is MIT-licensed, the original BlitzFX Nexus Mods page lists restrictive upload/fork permissions. This fork is kept on GitHub with full attribution and is not re-uploaded to Nexus Mods without the original author's permission.
