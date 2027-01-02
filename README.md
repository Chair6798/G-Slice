# G-Slice

G-Slice is a Friday Night Funkin' V-Slice port built on **Godot 4.7.2**, focused on Android.

## Features
- Android touch controls
- HScript & GDScript mod support
- CoolHUD 2
- Extended Freeplay
- Character Select
- ABot spectrum visualizer
- ASTC texture support
- Debug Console

## Building
The standard Godot 4.7.2 Android export template files (`godot-lib.template_debug.aar` / `godot-lib.template_release.aar`) are omitted due to GitHub's 100 MB file limit. Install the Godot 4.7.2 Android Build Template from the Godot editor (Project → Install Android Build Template) to rebuild APKs.

## Third-party native code
The native ASTC decoder uses [ARM astc-encoder](https://github.com/ARM-software/astc-encoder) 5.3.0,
licensed under the [Apache License 2.0](native/astc_native/licenses/astc-encoder-LICENSE.txt).
The wrapper source, licenses, and build instructions for Android and Linux are in
[native/astc_native](native/astc_native/README.md).

## Contributors
- **[Chair6798](https://github.com/Chair6798)** — creator & maintainer
- **Grok Bot** — co-developer & engineering assistant
