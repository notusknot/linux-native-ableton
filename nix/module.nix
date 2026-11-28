{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.ableton-live;
  package = cfg.package.override { inherit (cfg) edition; };
in
{
  options.programs.ableton-live = {
    enable = lib.mkEnableOption "Ableton Live (the Push 3 Linux build)";
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      defaultText = lib.literalMD "Ableton Live 12 from this flake";
      example = lib.literalExpression "inputs.ableton.packages.x86_64-linux.ableton-live-11";
      description = "The Live package; Live 11 is `ableton-live-11`.";
    };
    edition = lib.mkOption {
      type = lib.types.enum [
        "Suite"
        "Standard"
        "Intro"
        "Lite"
      ];
      default = "Suite";
      description = "The edition your licence is for (Lite: Live 12 only); Live accepts only a licence for this edition.";
    };
    push.enable = lib.mkEnableOption "USB access to Push 2 and Push 3 (a udev rule)" // {
      default = true;
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ package ];
    services.udev.packages = lib.mkIf cfg.push.enable [ package ];
    # Without the ALSA plug-in, Live takes the sound card away from the desktop.
    services.pipewire.alsa.enable = lib.mkDefault true;
    # Sets, packs, authorization files and ableton:// links (authorization in the browser) open this Live.
    xdg.mime.defaultApplications = lib.genAttrs [
      "application/x-ableton-live-set"
      "application/x-ableton-live-pack"
      "application/x-ableton-authorization"
      "x-scheme-handler/ableton"
    ] (_: lib.mkDefault "ableton-live-${toString package.liveMajor}.desktop");
  };
}
