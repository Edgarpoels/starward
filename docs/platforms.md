# Project Starward on Windows, web and Android

Made by DNEP Education

## What is set up

- **Touch controls** (`autoload/TouchPad.gd`): on any touch screen (or with `--touch`) an on-screen pad appears. Arrows on the left; SPACE, E, X and ESC on the right; V, M, G, F, D and Z down the right edge; PAD hides it. Each button presses the same key the keyboard would, so every scene works by touch. Taps on buttons and the map work as mouse clicks.
- **Export presets** (`export_presets.cfg`): Windows Desktop, Web and Android (arm64, landscape, package `uk.dnep.starward`). Builds go to `E:\Games\Starward-builds\`.
- **Renderer:** GL Compatibility, which runs in browsers (WebGL 2) and on older Android phones.
- **Android tools:** Godot uses the JDK 17 and Android SDK that came with Unity (paths set in Godot's editor settings).
- **Web build** is single-threaded, so it runs on any static host (GitHub Pages, Cloudflare Pages) with no special headers.

## Still needed (one download)

The Godot 4.3 export templates (about 1 GB, from godotengine.org) are not installed. Once they are in
`%APPDATA%\Godot\export_templates\4.3.stable\`, build with:

```powershell
E:\Tools\Godot\Godot_v4.3-stable_win64_console.exe --headless --path E:\Games\Starward --export-release "Web" E:\Games\Starward-builds\web\index.html
E:\Tools\Godot\Godot_v4.3-stable_win64_console.exe --headless --path E:\Games\Starward --export-release "Android" E:\Games\Starward-builds\android\Starward.apk
E:\Tools\Godot\Godot_v4.3-stable_win64_console.exe --headless --path E:\Games\Starward --export-release "Windows Desktop" E:\Games\Starward-builds\windows\Starward.exe
```

A release APK for the Play Store also needs a release keystore (debug builds use Godot's debug keystore).
