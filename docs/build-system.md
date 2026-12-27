# Build for the running system

## Fontreal V3 for Qt and Plasma

### Automatic setup

Use the [one-line installer](../README.md#install-v3-with-stock-qt) for automatic setup. It requires Bash, curl, sudo and the standard package tools for a supported x86-64 system listed below. Review [install.sh](../install.sh) before running it. You are trusting the GitHub release, including the installer and its checksum list. The installer checks the selected package against that release’s `SHA256SUMS` before using sudo.

For a local build, put `install.sh`, the matching package and `SHA256SUMS` in a trusted directory. From there run this as your desktop user. Close Wine apps first.

```sh
bash install.sh --local .
```

Local mode reads those files from disk. The package manager may still need dependencies. On Fedora, install any missing dependencies first. The installer detects the distro, installs or reinstalls the package and runs the two setup commands for the invoking account. On KDE Linux it uses the staged extension before reboot. Other users can run the setup tools separately.

Finish [Plasma font setup](../README.md#required-plasma-setup-for-subpixel-rendering) before signing out. In a Plasma terminal, the installer offers to open Fonts in System Settings. Press Enter to skip the window. The installer leaves your display settings unchanged.

For Wine, the installer runs `fontreal-wine --auto`. This enables ClearType in the selected initialized prefix only if Wine is available and you haven't already answered the login prompt or run setup. It respects `WINEPREFIX` and skips missing prefixes. Use [Wine setup](#wine-settings-and-custom-prefixes) to change a previous decision.

### Browser setup

The installer runs `fontreal-browser` automatically. To configure a browser added later, launch it once. Run the command for immediate setup or open **Fontreal Browser Setup** in Plasma with KDialog to review changes first. Fully quit and reopen the browser to load the settings. A new tab is insufficient.

Setup looks for the following native launchers on your path. It also checks the [standard Zen tarball installation](https://docs.zen-browser.app/guides/install-linux).

| Browser | Launcher |
| --- | --- |
| Firefox and Firefox ESR | `firefox`, `firefox-esr` |
| Floorp | `floorp` |
| LibreWolf | `librewolf` |
| Zen | `zen`, `zen-browser` |
| Waterfox | `waterfox` |

Setup checks this account’s current and legacy profile registries for those browsers. It skips uninitialized profiles, Snap and Flatpak. It leaves the default profile selection, logins and extensions alone.

The dialog shows how many profiles need changes and how many already have the settings. Firefox and ESR share a registry and appear together under Firefox. Setup counts each profile once. Canceling leaves all files unchanged. If every profile is current, setup reports that without asking for confirmation. The result lists actual changes and any errors.

For each profile, setup puts this block last in `user.js`. [Mozilla loads this file at startup](https://source.firefox.dev/docs/modules/libpref/index.html#loading-and-saving), so you can run setup with the browser open. These values take precedence over earlier entries each time you start the browser. Running setup again moves the same block to the end.

```js
// Fontreal browser settings
user_pref("gfx.font_rendering.freetype.gamma", 120);
user_pref("gfx.font_rendering.freetype.enhanced_contrast", 5);
```

Package removal leaves your browser and Wine settings in place. To undo browser setup, find each profile’s root directory in `about:profiles`, quit the browser and remove only the block above from `user.js`. Restart, then reset those two preferences in `about:config` or restore your previous values. A managed browser policy may override user settings.

### Install the stock Qt helper

Manual package installation skips automatic profile changes. Download the [Fontreal 3.2.1 package](https://github.com/calculatetech/fontreal/releases/tag/v3.2.1) for your x86-64 Plasma Wayland system. Run the matching command from the download directory to install or upgrade.

| System | Install the downloaded file |
| --- | --- |
| Debian 13 or Ubuntu 26.04 | `sudo apt install ./fontreal_3.2.1_amd64.deb` |
| Fedora 43, 44 or 45 | `sudo dnf install ./fontreal-3.2.1-1.x86_64.rpm` |
| openSUSE Leap 16.0 or 16.1 | `sudo zypper install --allow-unsigned-rpm ./fontreal-3.2.1-1.x86_64.rpm` |
| Arch Linux or CachyOS | `sudo pacman -U ./fontreal-3.2.1-1-x86_64.pkg.tar.zst` |

For KDE Linux Testing, we tested the system extension on live snapshot `202611210254`. On an installed system, run `sudo tar --zstd --no-overwrite-dir -xf fontreal-3.2.1-kde-linux-x86_64.tar.zst -C /` and reboot. A normal extension refresh can skip an upgrade. On the live image, use `sudo systemd-sysext refresh --always-refresh=yes` and start a new Plasma session.

To uninstall the KDE Linux extension, remove `/var/lib/extensions/fontreal`, `/etc/xdg/plasma-workspace/env/fontreal.sh` and `/etc/xdg/autostart/fontreal-wine-login.desktop`. For 3.2, also remove `/etc/fonts/conf.d/60-fontreal-outlines.conf`. Then reboot.

Sign out and back in to Plasma. Open **Fonts** in System Settings and select the layout for your display. **None** uses Fontreal grayscale. Fontreal treats eligible text from 8 to 32 screen pixels. [The README](../README.md#install-v3-with-stock-qt) describes when Qt or Breeze uses color.

The packages select helpers for the loaded Qt libraries. Distro updates run as usual. When a library needs a different helper, Fontreal skips that library's integration. Other matching libraries can still use Fontreal.

On CachyOS, the installer uses the Arch package. The package includes helpers for the desktop ISO’s Qt 6.12.0 and optimized x86-64-v3 and x86-64-v4 Qt 6.12.1 builds. We verified Qt activation in a VM on the live image and with the v3 libraries. The v4 helper was cross-compiled only. Other Qt builds may need a [matching helper](#build-for-stock-qt). Wine setup works independently of Qt.

If you installed an earlier bundle that replaced Qt, restore the distro packages before installing this helper. For the experimental V3 replacement, run its [rollback instructions](https://github.com/calculatetech/fontreal/blob/v3.0.0/docs/build-system.md#patched-qt-visual-reference) from a `v3.0.0` checkout. If a V3 bundle replaced an earlier Fontreal session package, pass the exact retained predecessor bundle with `--previous`. Repeat the V3 rollback for each experimental V3 bundle it restores. If V1 or V2 is installed or a rollback restores either version, use the [legacy rollback instructions](https://github.com/calculatetech/fontreal/blob/v2.0.0/docs/build-system.md#apply-enable-and-restore) from a `v2.0.0` checkout.

To restore stock rendering, remove `fontreal` with `apt remove`, `dnf remove`, `zypper remove` or `pacman -R` as appropriate. Sign out and back in.

### Font outlines

Starting with 3.2, all four packages install `/etc/fonts/conf.d/60-fontreal-outlines.conf` for all users. Some fonts include fixed-size pictures of their letters. Once Fontconfig selects a scalable, non-color outline font, the rule sets `embeddedbitmap` to `false` so apps can draw the outlines instead. It skips bitmap-only fonts, color fonts and matches with antialiasing disabled. It leaves the font choice, hinting and subpixel layout alone.

Restart open apps to pick up changes. In our tests, Calibri looked smoother in Firefox, Floorp, GTK 3 and GTK 4. Some East Asian fonts looked thinner. Character widths can change, so check line breaks in documents where spacing matters. Apps that ignore this preference or use their own fonts may look the same.

To check a match, run `fc-match -f '%{family} %{embeddedbitmap}\n' 'Calibri:pixelsize=15'`. The output shows the selected family and whether embedded bitmaps are allowed. A later Fontconfig rule can override the package default.

Fontreal runs after the standard user settings so it can respect antialiasing exclusions. It can override an earlier request to allow bitmaps. To allow embedded bitmaps system-wide, save this as `/etc/fonts/conf.d/99-allow-bitmaps.conf` and restart the app. This allows bitmaps even if an earlier rule disabled them. Delete the file to undo the override.

```xml
<fontconfig>
  <match target="font">
    <edit name="embeddedbitmap" mode="assign"><bool>true</bool></edit>
  </match>
</fontconfig>
```

For one app, save the same XML in a separate file named `allow-bitmaps.conf`. Insert `<include>/etc/fonts/fonts.conf</include>` immediately after `<fontconfig>` so the app reads the system settings first. From that directory, start the app with `FONTCONFIG_FILE="$PWD/allow-bitmaps.conf" app-name`. Replace `app-name` with its usual command. A normal launch uses the system default again.

To check the rule from a source checkout, run `bash tests/fontconfig.sh` with `fc-match` installed.

### Wine settings and custom prefixes

All four package formats include the same [setup script](../tools/wine-cleartype.sh). Wine stays optional. The package installer never runs Wine as root.

Run your Windows app once to initialize its prefix, the directory where Wine keeps that app's Windows settings. Close your Wine apps. Install the optional `kdialog` package for graphical setup. Select **Fontreal Wine Setup** in the application menu. Plasma also offers setup at login when it finds Wine and an initialized prefix. A reply or successful setup dismisses the login offer for your account. You can still run setup again, including after you install Wine later.

The terminal command works without KDialog and applies the settings immediately. Run it as your desktop user. With `WINEPREFIX` unset, it selects `$HOME/.wine`. To select another existing prefix, set its absolute path. Repeat for each prefix you want to change.

```sh
fontreal-wine
WINEPREFIX="$HOME/Games/My Prefix" fontreal-wine
```

From a source checkout, use `./tools/wine-cleartype.sh` instead of `fontreal-wine`. The script uses the `wine` command on your path. It sets three values under `HKCU\Control Panel\Desktop` and keeps your RGB or BGR order.

| Value | Type | Data |
| --- | --- | --- |
| FontSmoothingGamma | REG_DWORD | 1400 |
| FontSmoothingType | REG_DWORD | 2 |
| FontSmoothing | REG_SZ | 2 |

Reopen your apps normally. If the settings do not take effect, close the apps and wait for the Wine server to exit. GDI and Java applications can use these settings. Fontreal leaves Direct2D, standalone DirectWrite and GDI+ rendering to Wine.

Removing Fontreal removes the setup tool. Your settings stay in the prefix. To restore your previous values, record them with Wine Registry Editor before setup and restore them there afterward. To use standard smoothing instead of ClearType, set `FontSmoothingType` to `1`.

### Build for stock Qt

For automatic setup, copy `install.sh` into the package output directory. From that directory, run `sha256sum fontreal* install.sh > SHA256SUMS` with only the intended packages present. Include both files alongside the packages in the GitHub release. Keep the installer version in sync with `VERSION`. Run `bash tests/install.sh` with Bubblewrap and user namespaces enabled to exercise the documented command with isolated download and package manager fixtures. Run `bash tests/browser-setup.sh` and `bash tests/wine-setup.sh` to check the app tools.

Install the matching Qt 6 private headers for Qt Base and Qt Declarative, the Qt shader baker, and the FreeType and Fontconfig development files. The build also uses Bash, a C and C++ compiler, Binutils, `pkg-config` and `xxd`. On Debian 13 and Ubuntu 26.04:

```sh
sudo apt install build-essential binutils pkg-config xxd libfontconfig-dev libfreetype-dev qt6-base-private-dev qt6-declarative-private-dev qt6-shader-baker
tools/build-qt-stock-helper.sh build/providers
tools/package-qt-stock-helper.sh deb build/packages build/providers/*
```

On Fedora or openSUSE, install `rpm-build` and use the `rpm` format. On Arch and CachyOS, use the `arch` format with `makepkg` and `fakeroot`. On KDE Linux Testing, use the `kde-linux` format with GNU Tar and Zstandard. To build one package for multiple Qt builds, compile each provider on its own distro and combine the provider directories in the packaging command. Run packaging on the oldest supported system for that format. The builder requires Qt Quick’s `QBackingStore::paintDevice` relocation to be on a linker-protected read-only page.

For CachyOS validation, run these commands as a desktop user in a disposable Plasma VM with the build dependencies above. Start with an empty output directory. Initialize a test Wine prefix first and close its apps.

```sh
tools/build-qt-stock-helper.sh build/providers
tools/package-qt-stock-helper.sh arch build/packages build/providers/*
(cd build/packages && sha256sum fontreal-*.pkg.tar.zst > SHA256SUMS)
bash install.sh --local build/packages
pacman -Qkk fontreal
wine reg query 'HKCU\Control Panel\Desktop' /v FontSmoothing
wine reg query 'HKCU\Control Panel\Desktop' /v FontSmoothingType
wine reg query 'HKCU\Control Panel\Desktop' /v FontSmoothingGamma
```

On a fresh account, expect zero altered files and values `2`, `0x2` and `0x578` in that order. Sign out and back in. Launch a Qt Widgets app and a Qt Quick app from a terminal with `QT_FORCE_STDERR_LOGGING=1` and `QT_LOGGING_RULES='*.info=true'`. Check for `Fontreal painter probe active: true` and `Fontreal Quick default probe active: true` respectively. Repeat for each optimized Qt build shipped in the package.

### Konsole pilot with distro libraries

The pilot uses the distro versions of Qt, FreeType, and KWin in a session without the system-wide Fontreal helper. Launch it from a Plasma Wayland session with one unrotated display at 100% scale. In **Fonts**, enable anti-aliasing and select RGB subpixel rendering. Select **Full** hinting and a regular face such as Hack Regular.

The pilot treats pure black on white and white on black in the terminal. It uses the coverage of a single static outline font in each draw. Menus, light faces, and other colors use stock rendering. A draw also uses stock rendering when its glyphs can touch pixels outside the expected solid background.

Install the Qt Widgets, FreeType, and Fontconfig development packages. Build and launch as your normal user.

```sh
cmake -S . -B build/konsole-rgb -DFONTREAL_KONSOLE_RGB=ON
cmake --build build/konsole-rgb --target fontreal-qt-rgb
tools/run-konsole-rgb build/konsole-rgb/libfontreal-qt-rgb.so
```

The launcher opens a separate Konsole process with your usual profiles. Restart the pilot after changing the subpixel mode. A normal launch in that session uses stock Qt. Use the stock Qt helper package for wide Qt Widgets and Qt Quick coverage.

### Patched Qt visual reference

The comparison gallery uses a private Qt 6.10.2 build. This recipe reproduces the reference renderer on Ubuntu 26.04 with the matching Qt development files. It leaves the installed Qt packages in place. Build the Widgets renderer alone, or build both Widgets and Quick.

```sh
python3 tools/build-qt.py --v3-widgets
python3 tools/build-qt.py --v3-quick
```

The libraries are in `build/v3-qt/widgets/qt-build/lib` and `build/v3-qt/quick/qt-build/lib`. The builder uses CMake, Ninja, a C++ compiler, FreeType and Fontconfig development files, and matching Qt shader tools. It downloads Qt source archives and verifies their hashes.

Run the reference checks after changing the reference renderer. Install Xvfb, Pillow, the Qt Test development files and the fonts required by the checks. Download the official runtime packages into a fresh directory for each run.

```sh
mkdir -p build/v3-qt
official=$(mktemp -d build/v3-qt/official.XXXXXX)
(cd "$official" && apt-get download libfreetype6 libqt6core6t64 \
    libqt6dbus6 libqt6gui6 libqt6network6 libqt6opengl6 libqt6qml6 \
    libqt6qmlmodels6 libqt6quick6 libqt6widgets6 qt6-qpa-plugins)
bash tests/v3_widgets_test.sh "$official"
bash tests/v3_quick_test.sh "$official"
```

The Widgets test uses DejaVu Sans, DejaVu Sans ExtraLight, URW Bookman Light Italic and Ubuntu Sans. The optional [Konsole pilot](#konsole-pilot-with-distro-libraries) comparison also needs Konsole, KWin Wayland, Hack, DejaVu Sans Mono, FontTools and Pillow with XCB support. Ubuntu supplies ExtraLight in `fonts-dejavu-extra`. Extract the official packages to one directory, then pass the directory containing the extracted shared libraries, the private Widgets build directory, the pilot library and an output directory to `tests/v3_konsole_rgb_test.py`.

### Development checks for the stock Qt helper

The helper uses Qt's private rendering interfaces. Each provider builds with matching development headers and checks the build IDs of the libraries it uses before enabling a rendering hook. The Quick helper keeps Qt's normal scene graph. It uses grayscale for intermediate targets and the display's selected subpixel layout for eligible direct text.

For a helper or package change, take native Wayland captures on the supported platforms after installation and a fresh Plasma login. Check both text polarities, 100% and 125% scale, Widgets, Qt Quick with OpenGL and both software render loops, and Breeze captions. Include a Quick view opened after the application loads Qt Quick at runtime. Include a visible BC1-compressed KTX texture next to Qt Quick text. Confirm that the texture's pixels stay the same while eligible text changes. Check the loaded library identities. Remove the package, restart the session and compare with stock. See [the test policy](../CONTRIBUTING.md#when-to-run-tests).
