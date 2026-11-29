# The shim, the AVX-512 emulator, the launchers and make-assets, built with the
# repository's own build scripts. One build serves Live 12 and Live 11.
{
  lib,
  stdenv,
  pkg-config,
  qt5,
  pipewire,
  alsa-lib,
  libjack2,
  libpulseaudio,
  libx11,
  libxcursor,
  libxcb,
  glib,
  glibc,
}:

stdenv.mkDerivation {
  pname = "ableton-live-shim";
  version = lib.fileContents ../VERSION;

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../shim
      ../avx512emu
      ../tools/launcher.c
      ../tools/linkhandler.h
      ../tools/build-launchers.sh
      ../tools/make-assets.cpp
    ];
  };

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    qt5.qtbase
    pipewire
    alsa-lib
    glib
    libjack2
    libpulseaudio
    libx11
    libxcursor
    libxcb
  ];
  dontWrapQtApps = true;
  # The scripts' own flags, as upstream builds them (the emulator has asm thunks and a SIGILL handler).
  hardeningDisable = [ "all" ];

  buildPhase = ''
    runHook preBuild
    mkdir out
    # Preloaded into Live (and libpackmeta.so into its helpers): no RUNPATH, so they bind to Live's bundled Qt, not nixpkgs'.
    export NIX_DONT_SET_RPATH=1
    sh shim/build.sh "$PWD/out/libmenufix.so"
    sh avx512emu/build.sh "$PWD/out/libavx512emu.so"
    unset NIX_DONT_SET_RPATH
    NIX_LDFLAGS="$NIX_LDFLAGS -L${glibc.static}/lib" sh tools/build-launchers.sh # static
    g++ -O2 -fPIC -std=c++17 $(pkg-config --cflags Qt5Gui) tools/make-assets.cpp -o out/make-assets -lQt5Gui -lQt5Core
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 -t $out/lib out/libmenufix.so out/libpackmeta.so out/libavx512emu.so out/libswupdate.so.0.1
    install -Dm755 -t $out/bin out/make-assets tools/AbletonLive12-launcher tools/AbletonLive11-launcher
    runHook postInstall
  '';

  meta = {
    description = "Shim, AVX-512 emulator and launcher that run the Push 3 Linux build of Ableton Live on the desktop";
    license = lib.licenses.gpl3Only;
    platforms = [ "x86_64-linux" ];
  };
}
