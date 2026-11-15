{ lib, stdenvNoCC, fetchurl, makeWrapper, makeDesktopItem, copyDesktopItems
, androidenv, jdk17, scrcpy, coreutils, gnused, gnugrep, findutils, util-linux
, libnotify, channel ? "stable", manifests
}:
assert lib.assertMsg (builtins.elem channel [ "stable" "unstable" ]) "TipStroke channel must be stable or unstable";
let
  manifest = builtins.fromJSON (builtins.readFile manifests.${channel});
  sdk = (androidenv.composeAndroidPackages {
    platformVersions = [ "35" ];
    buildToolsVersions = [ ];
    includeEmulator = true;
    includeSystemImages = true;
    systemImageTypes = [ "default" ];
    abiVersions = [ "x86_64" ];
    includeCmake = false;
  }).androidsdk;
  apk = fetchurl {
    inherit (manifest) url hash;
    name = "tipstroke-${manifest.version}.apk";
  };
in
assert manifest.schemaVersion == 1 && manifest.channel == channel;
assert lib.versionAtLeast scrcpy.version "4.0";
stdenvNoCC.mkDerivation {
  pname = "tipstroke${lib.optionalString (channel == "unstable") "-unstable"}";
  inherit (manifest) version;
  src = ./.;
  nativeBuildInputs = [ makeWrapper copyDesktopItems ];
  desktopItems = [ (makeDesktopItem {
    name = "tipstroke";
    desktopName = "TipStroke${lib.optionalString (channel == "unstable") " (Development)"}";
    comment = "Local drawing with TipStroke (${channel})";
    exec = "tipstroke";
    icon = "tipstroke";
    categories = [ "Graphics" "2DGraphics" ];
    terminal = false;
    startupWMClass = "tipstroke";
  }) ];
  installPhase = ''
    runHook preInstall
    install -Dm755 launcher.sh "$out/libexec/tipstroke"
    install -Dm644 tipstroke.png "$out/share/pixmaps/tipstroke.png"
    makeWrapper "$out/libexec/tipstroke" "$out/bin/tipstroke" \
      --prefix PATH : ${lib.makeBinPath [ jdk17 scrcpy coreutils gnused gnugrep findutils util-linux libnotify ]} \
      --set JAVA_HOME ${jdk17} \
      --set TIPSTROKE_SDK ${sdk}/libexec/android-sdk \
      --set TIPSTROKE_APK ${apk} \
      --set TIPSTROKE_CHANNEL ${channel}
    runHook postInstall
  '';
  meta = {
    description = "TipStroke drawing app in a resizable Android window (${channel})";
    homepage = "https://github.com/khonager/TipStroke";
    # Upstream currently has no license file; do not invent an open-source license.
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "tipstroke";
  };
}
