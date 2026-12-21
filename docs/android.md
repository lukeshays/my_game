# Building for Android

Debug builds only: a plain APK (no Gradle build, no AAB), arm64-v8a, signed with the
debug keystore. The export preset is `export_presets.cfg` (preset name `Android`,
package `com.sugarrush.game`).

## Prerequisites (all Windows-side)

| What | Where |
|------|-------|
| Godot 4.8 (console build) | `C:\Users\lukes\Tools\Godot\Godot_v4.8-stable_win64_console.exe` |
| Export templates 4.8.stable | `%APPDATA%\Godot\export_templates\4.8.stable\` |
| Java 17 | `%APPDATA%\Godot\java-sdk-17` |
| Android SDK (incl. `adb`) | `%APPDATA%\Godot\android-sdk` |
| Debug keystore (pass `android`) | `%APPDATA%\Godot\keystores\debug.keystore` |

Godot finds Java, the SDK and the keystore through its editor settings
(`export/android/*`), so the preset needs no paths or passwords. Don't install Godot,
Java or Android tools inside WSL.

USB debugging must be enabled on the phone and the computer authorized.

## Export, install, launch (from WSL, in the project root)

```bash
G=/mnt/c/Users/lukes/Tools/Godot/Godot_v4.8-stable_win64_console.exe
ADB=/mnt/c/Users/lukes/AppData/Roaming/Godot/android-sdk/platform-tools/adb.exe
P="$(wslpath -w "$PWD")"

mkdir -p exports   # gitignored
"$G" --headless --path "$P" --export-debug "Android" "$P\\exports\\sugar-rush-debug.apk"

"$ADB" install -r "$(wslpath -w exports/sugar-rush-debug.apk)"
"$ADB" shell monkey -p com.sugarrush.game -c android.intent.category.LAUNCHER 1
"$ADB" logcat -s godot   # Godot's own output
```

Add `-s <serial>` to the `adb` commands if more than one device is connected.

The export prints `ERROR: No project icon specified`. That doesn't stop the build;
there's no app icon yet.

## Notes

- **"unauthorized" after adb restarts:** when the adb server has just started (for
  example after an export), the phone shows as `unauthorized` for a few seconds. Wait
  and retry, or run `"$ADB" wait-for-device`. Only if it stays unauthorized, check
  the phone for the USB debugging prompt.
- **Orientation is fixed landscape** (`display/window/handheld/orientation=0`). The
  game doesn't rotate when the phone is turned 180°.
- Android export needs `rendering/textures/vram_compression/import_etc2_astc=true` in
  `project.godot`. It's already set.
