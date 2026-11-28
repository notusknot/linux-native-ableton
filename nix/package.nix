# Ableton Live 12 (or 11) from the Push 3 recovery image, completed with the
# Windows Suite installer's content, run with the shim inside an FHS
# environment (Live's ELF stays unmodified and asks for /lib/ld-linux-x86-64.so.2).
#
#   content  Ableton's files, extracted from the zips (built once per version)
#   tree     content + shim + launcher in the layout tools/launcher.c expects
#   (result) the FHS wrapper, desktop entry, MIME types, Push udev rule
{
  lib,
  stdenvNoCC,
  runCommand,
  fetchurl,
  buildFHSEnv,
  makeDesktopItem,
  writeText,
  callPackage,
  unzip,
  e2fsprogs,
  innoextract,
  cabextract,
  python3,
  qt5,
  liveMajor ? 12,
  # The edition your licence is for; Live accepts only a licence for this one.
  edition ? "Suite",
}:

let
  major = toString liveMajor;

  # To update: bump the versions, then `nix store prefetch-file <url>` for both zips.
  # Keep compat, fallback and parts in sync with set_version in install.sh.
  versions = {
    "12" = {
      live = "12.4.7";
      push = "2.4.7";
      pushHash = "sha256-Bqb21azeI7hVU6lWihbCF3zK35RiWe3N5IYEuTnheog=";
      suiteHash = "sha256-A6rPrMS0SydHxMP41RU/jHT/WXAkb7tZnnzXcIlqM+w=";
      # FFmpeg 5, ICU 70, Theora
      compat = [
        "libavcodec.so.59.18.100"
        "libavformat.so.59.16.100"
        "libavutil.so.57.17.100"
        "libswresample.so.4.3.100"
        "libswscale.so.6.4.100"
        "libicudata.so.70.1"
        "libicui18n.so.70.1"
        "libicuuc.so.70.1"
        "libtheoradec.so.1.1.4"
        "libtheoraenc.so.1.1.2"
      ];
      nsl = "libnsl.so.3.0.0";
      parts = [
        "/app/Resources/Core Library"
        "/app/Resources/Builtin Lessons"
        "/app/Resources/Builtin/Models"
        "/app/Resources/Cursors"
        "/app/Resources/Icons"
        "/app/Program/Installation.cfg"
      ];
    };
    "11" = {
      live = "11.3.43";
      push = "1.2.23";
      pushHash = "sha256-TsIqkW/+6AL7pKLkECtbCJtnkAxgeHzL4uHrsBZVsho=";
      suiteHash = "sha256-ZdO8j8vSGcbkLG6+Ephd5+f7JbXmVKlUg/F4vilT91c=";
      # FFmpeg 4.2, ICU 66, OpenSSL 1.1, Theora, bzip2 under its .so.1 name
      compat = [
        "libavcodec.so.58.54.100"
        "libavformat.so.58.29.100"
        "libavutil.so.56.31.100"
        "libswresample.so.3.5.100"
        "libicudata.so.66.1"
        "libicui18n.so.66.1"
        "libicuuc.so.66.1"
        "libcrypto.so.1.1"
        "libssl.so.1.1"
        "libtheoradec.so.1.1.4"
        "libtheoraenc.so.1.1.2"
        "libbz2.so.1.0.8"
      ];
      nsl = "libnsl.so.2.0.0";
      parts = [
        "Resources/Core Library"
        "Resources/Builtin Lessons"
        "Resources/Builtin"
        "Resources/Cursors"
        "Resources/Icons"
        "Program/Installation.cfg"
      ];
    };
  };
  v = versions.${major};

  # Qt's xcb helpers, next to Live's Qt (install.sh: XCB_LIBS / FALLBACK)
  xcbLibs = [
    "libxcb-icccm.so.4.0.0"
    "libxcb-image.so.0.0.0"
    "libxcb-util.so.1.0.0"
    "libxcb-keysyms.so.1.0.0"
    "libxcb-render-util.so.0.0.0"
    "libxcb-xinerama.so.0.0.0"
    "libxcb-xinput.so.0.1.0"
    "libxcb-xkb.so.1.0.0"
  ];

  pushZip = fetchurl {
    url = "https://cdn-downloads.ableton.com/hardware_updates/push3/${v.push}/Push3-RecoveryImage-${v.push}.zip";
    hash = v.pushHash;
  };
  suiteZip = fetchurl {
    url = "https://cdn-downloads.ableton.com/channels/${v.live}/ableton_live_suite_${v.live}_64.zip";
    hash = v.suiteHash;
  };

  meta = {
    description = "Ableton Live ${major}, the Push 3 Linux build as a desktop app";
    homepage = "https://github.com/velkajelka/linux-native-ableton";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
  };

  shim = callPackage ./shim.nix { };

  content = stdenvNoCC.mkDerivation {
    pname = "ableton-live-${major}-content";
    version = v.live;
    nativeBuildInputs = [
      unzip
      e2fsprogs
    ]
    ++ (
      if major == "12" then
        [ innoextract ]
      else
        [
          cabextract
          python3
        ]
    );
    preferLocalBuild = true;
    allowSubstitutes = false;
    dontUnpack = true;
    dontFixup = true;
    env.DEBUGFS_PAGER = "__none__";

    buildPhase = ''
      runHook preBuild
      set -o pipefail
      soname() { local rest=''${1#*.so.}; echo "''${1%%.so.*}.so.''${rest%%.*}"; }
      # part ZIP N OUT: partition N of the .wic disk image in ZIP, streamed (as install.sh does).
      part() {
        local wic table esize entry first last size
        wic=$(unzip -Z1 "$1" | awk 'tolower($0) ~ /\.wic$/ && !f { print; f = 1 }')
        { unzip -p "$1" "$wic" || true; } | head -c 1048576 > gpt.bin
        table=$(od -An -tu8 -j584 -N8 gpt.bin) esize=$(od -An -tu4 -j596 -N4 gpt.bin)
        entry=$((table * 512 + ($2 - 1) * esize))
        first=$(od -An -tu8 -j$((entry + 32)) -N8 gpt.bin) last=$(od -An -tu8 -j$((entry + 40)) -N8 gpt.bin)
        size=$(((last - first + 1) * 512))
        { unzip -p "$1" "$wic" || true; } | dd of="$3" bs=4M iflag=fullblock,skip_bytes,count_bytes \
          skip=$((first * 512)) count=$size conv=sparse status=none
        [ "$(stat -c %s "$3")" = "$size" ]
      }

      part ${pushZip} 2 recovery.img
      debugfs -R "dump /opt/recovery/CombinedImage.zip combined.zip" recovery.img
      rm recovery.img
      part combined.zip 3 rootfs.img
      rm combined.zip
      mkdir -p $out/push3_opt $out/compat_lib lib
      debugfs -R "rdump /opt/push3 $out/push3_opt" rootfs.img
      for f in ${
        toString (v.compat ++ [ v.nsl ] ++ xcbLibs)
      }; do echo "dump /usr/lib/$f lib/$f"; done > libs.cmd
      debugfs -f libs.cmd rootfs.img
      rm rootfs.img
      app=$out/push3_opt/push3
      chmod -R u+w $out
      for f in ${toString v.compat}; do mv lib/$f $out/compat_lib/; ln -s $f $out/compat_lib/$(soname $f); done
      mv lib/${v.nsl} $out/compat_lib/$(soname ${v.nsl})
      for f in ${toString xcbLibs}; do mv lib/$f $app/lib/$(soname $f); done

      mkdir suite
      unzip -q ${suiteZip} -d suite
      exe=$(find suite -maxdepth 2 -name '*Installer.exe' -print -quit)
      mkdir -p x/app
      ${
        if major == "12" then
          ''innoextract -s -d x ${
            lib.concatMapStringsSep " " (p: "-I ${lib.escapeShellArg p}") v.parts
          } "$exe"''
        else
          ''python3 -I ${../tools/wix-suite-extract.py} "$(dirname "$exe")" x/app ${lib.escapeShellArgs v.parts}''
      }
      rm -rf suite

      # The repository's own placement: lessons, models, Installation.cfg, Core Library.
      mkdir -p root/tools
      ln -s $out/push3_opt root/push3_opt
      cp ${../tools/import-windows-content.sh} root/tools/import-windows-content.sh
      LIVE_MAJOR=${major} LIVE_MUSIC_DIR=$out bash root/tools/import-windows-content.sh x/app
      mkdir $out/Resources
      mv x/app/Resources/Cursors x/app/Resources/Icons $out/Resources/
      runHook postBuild
    '';

    meta = meta // {
      description = "Ableton Live ${major} files extracted from the Push 3 image and the Suite installer";
    };
  };

  editions = [
    "Suite"
    "Standard"
    "Intro"
  ]
  ++ lib.optional (major == "12") "Lite";

  tree = runCommand "ableton-live-${major}-tree" { } ''
    app=$out/push3_opt/push3
    mkdir -p $out/push3_opt $out/shim $out/compat_lib $out/tools
    cp -a --reflink=auto ${content}/push3_opt/push3 $out/push3_opt/
    chmod -R u+w $app
    printf '{\r\n  "variant": "%s"\r\n}\r\n' ${edition} > $app/Installation.cfg
    QT_PLUGIN_PATH=${qt5.qtbase.bin}/${qt5.qtbase.qtPluginPrefix} ${shim}/bin/make-assets ${content}/Resources $app
    install -m755 ${shim}/bin/AbletonLive${major}-launcher $app/AbletonLive${major}
    install -m755 -t $out/shim ${shim}/lib/{libmenufix,libpackmeta,libavx512emu}.so
    ln -s ${content}/compat_lib/* $out/compat_lib/
    install -m755 ${shim}/lib/libswupdate.so.0.1 $out/compat_lib/
    install -m644 ${../Options-desktop.txt} $out/Options-desktop.txt
    install -m755 ${../tools/kwin-plugin-rule.sh} $out/tools/kwin-plugin-rule.sh
  '';

  desktopItem = makeDesktopItem {
    name = "ableton-live-${major}";
    desktopName = "Ableton Live ${major}";
    comment = "Music production software";
    exec = "ableton-live-${major} %U";
    icon = "ableton-live-${major}";
    categories = [
      "Audio"
      "AudioVideo"
    ];
    startupWMClass = if major == "12" then "ableton-live" else "ableton-live-${major}";
    mimeTypes = [
      "application/x-ableton-live-set"
      "application/x-ableton-live-pack"
      "application/x-ableton-authorization"
      "x-scheme-handler/ableton"
    ];
  };

  mimeXml = writeText "ableton-live.xml" ''
    <?xml version="1.0" encoding="UTF-8"?>
    <mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
      <mime-type type="application/x-ableton-live-set">
        <comment>Ableton Live Set</comment>
        <glob pattern="*.als"/>
      </mime-type>
      <mime-type type="application/x-ableton-live-pack">
        <comment>Ableton Live Pack</comment>
        <glob pattern="*.alp"/>
      </mime-type>
      <mime-type type="application/x-ableton-authorization">
        <comment>Ableton Authorization File</comment>
        <glob pattern="*.auz"/>
      </mime-type>
    </mime-info>
  '';

  # Push 2 / Push 3 over raw USB for the user at the desktop (install.sh: PUSH_RULE_TEXT).
  udevRule = writeText "70-ableton-push.rules" ''
    SUBSYSTEM=="usb", ATTR{idVendor}=="2982", TAG+="uaccess"
  '';

  core = "${content}/Ableton/Live ${major} Core Library";
  app = "${tree}/push3_opt/push3";
in
assert lib.assertOneOf "edition" edition editions;
buildFHSEnv {
  pname = "ableton-live-${major}";
  version = v.live;

  # What Live, its helpers, Qt's xcb plug-in and Max link or load that the image's libraries don't cover.
  targetPkgs =
    pkgs: with pkgs; [
      alsa-lib
      pipewire
      pipewire.jack # libjack for the JACK driver type
      libpulseaudio
      dbus
      glib
      libsecret
      openssl
      libuuid
      libtirpc # the image's libnsl
      libogg # the image's Theora
      expat
      libffi
      libxml2_13 # libxml2.so.2, for Max's maxxslt
      zstd
      fontconfig
      freetype
      harfbuzz
      libGL
      libGLU
      libdrm
      libgbm
      pugixml
      avahi-compat
      libxkbcommon
      xorg.libX11
      xorg.libXau
      xorg.libXdmcp
      xorg.libXcursor
      xorg.libXext
      xorg.libXi
      xorg.libXrender
      xorg.libxcb
      xorg.libICE
      xorg.libSM
      libusb1
      systemd
      zlib
      bzip2
      xz
    ];

  runScript = "${tree}/push3_opt/push3/AbletonLive${major}";

  # The Core Library stays in the store; Live sees it as a real folder in
  # <Music>/Ableton (the folder rule of tools/import-windows-content.sh).
  extraPreBwrapCmds = ''
    music=$HOME/Music
    dirs=''${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs
    [ ! -r "$dirs" ] || music=$(. "$dirs"; echo "''${XDG_MUSIC_DIR:-$music}")
    [ -z "''${LIVE_DATA_DIR:-}" ] || music=$LIVE_DATA_DIR/Music
    core="$music/Ableton/Live ${major} Core Library"
    mkdir -p "$core"
  '';
  extraBwrapArgs = [
    "--ro-bind '${core}' \"$core\""
    # Writable on top of the store (writes are dropped at exit): Live makes the sockets it talks
    # to its file indexer through in its working directory, push3_opt/push3, and the shim links
    # the user's own themes in (shim/userthemes.cpp).
    "--overlay-src ${app} --tmp-overlay ${app}"
    # The launcher's own ableton: handler would point at the store path, which cannot run outside
    # this environment; the menu entry handles those links.
    "--setenv LIVE_LINK_HANDLER 0"
  ];

  extraInstallCommands = ''
    install -Dm644 -t $out/share/applications ${desktopItem}/share/applications/*
    install -Dm644 ${tree}/push3_opt/push3/products/live/Live/AppLive/Linux/Icons/live_256.png \
      $out/share/icons/hicolor/256x256/apps/ableton-live-${major}.png
    install -Dm644 ${mimeXml} $out/share/mime/packages/ableton-live-${major}.xml
    install -Dm644 ${udevRule} $out/lib/udev/rules.d/70-ableton-push.rules
  '';

  passthru = {
    inherit
      content
      tree
      shim
      liveMajor
      edition
      ;
  };

  meta = meta // {
    mainProgram = "ableton-live-${major}";
  };
}
