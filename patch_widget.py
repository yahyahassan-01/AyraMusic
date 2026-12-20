#!/usr/bin/env python3
"""Wires the AyraMusic home screen widgets into the fork. Safe to run more than once."""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent
changed = []

RECEIVERS = """
        <receiver
            android:name=".widget.MusicWidgetProvider"
            android:exported="true"
            android:label="@string/widget_label">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/music_widget_info" />
        </receiver>

        <receiver
            android:name=".widget.MusicWidgetWideProvider"
            android:exported="true"
            android:label="@string/widget_wide_label">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/music_widget_wide_info" />
        </receiver>

        <receiver
            android:name=".widget.WidgetActionReceiver"
            android:exported="false" />
    </application>"""

FAVORITE_SYNC = """        me.ayra.music.widget.FavoriteSync.register(application) {
            viewModelScope.launch(Dispatchers.IO) {
                val widgetFavoriteItems =
                    LibraryDatabase.get(getApplication<Application>()).libraryDao().loadLibraryFavorites()
                _library.update { state ->
                    state.copy(
                        favorites = widgetFavoriteItems.trackIds(),
                        favoriteItems = widgetFavoriteItems,
                    )
                }
            }
        }
"""


def read(relative):
    return (ROOT / relative).read_text(encoding="utf-8")


def write(relative, text):
    (ROOT / relative).write_text(text, encoding="utf-8")
    changed.append(relative)


def require(text, needle, relative):
    if needle not in text:
        sys.exit(f"patch anchor missing in {relative}: {needle!r}")


manifest_path = "app/src/main/AndroidManifest.xml"
manifest = read(manifest_path)
if "MusicWidgetWideProvider" not in manifest:
    require(manifest, "\n    </application>", manifest_path)
    manifest = re.sub(
        r'\n\s*<receiver\s+android:name="\.widget\.MusicWidgetProvider".*?</receiver>',
        "",
        manifest,
        flags=re.S,
    )
    manifest = manifest.replace("\n    </application>", RECEIVERS, 1)
    write(manifest_path, manifest)

service_path = "app/src/main/java/me/ayra/music/MusicPlaybackService.kt"
service = read(service_path)
if "WidgetSync.attach" not in service:
    anchor = "            .setCallback(playbackSessionCallback())\n            .build()\n"
    require(service, anchor, service_path)
    service = service.replace(
        anchor,
        anchor + "        me.ayra.music.widget.WidgetSync.attach(this, player)\n",
        1,
    )
    write(service_path, service)

main_path = "app/src/main/java/me/ayra/music/MainActivity.kt"
main = read(main_path)

if "FavoriteSync.register" not in main:
    anchor = "        AppEvents.rescanLibrary += rescanLibraryObserver\n"
    require(main, anchor, main_path)
    main = main.replace(anchor, FAVORITE_SYNC + anchor, 1)
    write(main_path, main)

main = read(main_path)
if "MusicWidgetProvider.refreshAll(getApplication())" not in main:
    anchor = "            libraryScanner.setFavoriteItem(type, normalizedKey, favoriteNow)\n"
    require(main, anchor, main_path)
    main = main.replace(
        anchor,
        anchor + "            me.ayra.music.widget.MusicWidgetProvider.refreshAll(getApplication())\n",
        1,
    )
    write(main_path, main)

strings_path = "app/src/main/res/values/strings.xml"
strings = read(strings_path)
if '<string name="app_name">Music</string>' in strings:
    strings = strings.replace(
        '<string name="app_name">Music</string>',
        '<string name="app_name">Ayra Music</string>',
        1,
    )
    write(strings_path, strings)

settings_path = "settings.gradle.kts"
settings = read(settings_path)
if "vgmstream-core" in settings:
    settings = re.sub(
        r'\ninclude\(":vgmstream-core"\)\nproject\(":vgmstream-core"\)\.projectDir = file\("vgmstream-android/vgmstream-core"\)\ninclude\(":vgmstream-media3"\)\nproject\(":vgmstream-media3"\)\.projectDir = file\("vgmstream-android/vgmstream-media3"\)',
        "",
        settings,
        count=1,
    )
    if "vgmstream-core" in settings:
        sys.exit("failed to drop vgmstream modules from settings.gradle.kts")
    write(settings_path, settings)

gradle_path = "app/build.gradle.kts"
gradle = read(gradle_path)

if "if (keystorePropertiesFile.exists()) {" not in gradle:
    gradle = gradle.replace(
        "keystoreProperties.load(FileInputStream(keystorePropertiesFile))",
        "if (keystorePropertiesFile.exists()) {\n"
        "    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n"
        "}",
        1,
    )
    write(gradle_path, gradle)

gradle = read(gradle_path)
if 'signingConfig = signingConfigs["release"]' in gradle:
    gradle = gradle.replace(
        'signingConfig = signingConfigs["release"]',
        'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs["release"] else signingConfigs["debug"]',
    )
    write(gradle_path, gradle)

gradle = read(gradle_path)
if re.search(r'\n\s*add\("(?:debug|release)VGM(?:YTM)?Implementation", project\(":vgmstream-', gradle):
    gradle = re.sub(
        r'\n\s*add\("(?:debug|release)VGM(?:YTM)?Implementation", project\(":vgmstream-(?:core|media3)"\)\)',
        "",
        gradle,
    )
    write(gradle_path, gradle)

gradle = read(gradle_path)
if 'applicationId = "me.ayra.music"' in gradle:
    gradle = gradle.replace(
        'applicationId = "me.ayra.music"',
        'applicationId = "me.ayra.music.widget"',
        1,
    )
    write(gradle_path, gradle)

gradle = read(gradle_path)
if "versionCode = 5" not in gradle:
    gradle = re.sub(r"versionCode = \d+", "versionCode = 5", gradle, count=1)
    write(gradle_path, gradle)

gradle = read(gradle_path)
if 'versionName = "1.3.1-widget"' not in gradle:
    gradle = re.sub(r'versionName = "[^"]*"', 'versionName = "1.3.1-widget"', gradle, count=1)
    write(gradle_path, gradle)

print("patched:", ", ".join(sorted(set(changed))) if changed else "nothing (already applied)")
