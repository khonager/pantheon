# Pantheon

Personal Nix packages for x86_64 Linux.

## TipStroke

`tipstroke` defaults to the **stable branch**. Opt into development with the
`#tipstroke-unstable` selector (or `pkgs.tipstroke-unstable` in the overlay):

```sh
nix run github:khonager/pantheon#tipstroke
nix run github:khonager/pantheon#tipstroke-unstable
nix profile install github:khonager/pantheon#tipstroke-unstable
```

For a flake-based NixOS configuration, add Pantheon's `overlays.default`, enable
`nixpkgs.config.android_sdk.accept_license = true`, permit `tipstroke` and
`tipstroke-unstable` plus Android SDK packages in your unfree predicate (or use `allowUnfree = true`). Androidenv marks its SDK packages
and download archives with
`meta.homepage = "https://developer.android.com/tools"`. Add your user to `kvm`,
and install `pkgs.tipstroke-unstable` in `environment.systemPackages`.
`pkgs.tipstroke.override { channel = "unstable"; }` is equivalent. Direct
`nix run`/`nix build` enables these licenses in Pantheon's package set.

The launcher supplies the full Android app, a Nix-managed AOSP emulator image,
and scrcpy 4+ for a resizable window. No source checkout, Gradle build, Android
Studio, SDK download, or account is needed at launch. This is an emulator-based
Linux package; tablet pressure depends on emulator input support. KVM access is
required. The app appears in desktop application menus after installation.

Channel manifests and APKs are hash-pinned. To get the latest successfully built
channel, refresh its input before rebuilding your NixOS configuration:

```sh
nix flake update --refresh pantheon/tipstroke-unstable
```

Use `pantheon/tipstroke-stable` for stable. In this repository itself, omit the
`pantheon/` prefix. Updating only the outer Pantheon input may retain its nested
pins, so use the explicit channel update when following development. Offline
rebuilds can reuse the existing lock; launching never checks for updates.

Data lives under `$XDG_DATA_HOME/tipstroke/<channel>` (normally
`~/.local/share/tipstroke/<channel>`). Channels use separate libraries, separate
from the TipStroke checkout's debug emulator. Export/import projects to transfer
artwork. Closing the window leaves the emulator running for Android to save.
`tipstroke --stop` shuts down that channel's emulator. For graphics issues try
`TIPSTROKE_EMULATOR_GPU=swiftshader tipstroke`. Logs are in the channel directory.
Downgrading an APK can be rejected by Android; the launcher never deletes your
library to force an install. Install the newer version again to recover.

The Linux channel workflow in TipStroke publishes immutable APK releases and
rolling manifests. Stable follows TipStroke's `stable` branch; unstable follows
`unstable`. A channel advances only after its build and checks succeed.

## Teros

`pkgs.teros` supplies the Teros Plymouth theme pack through the default overlay.
