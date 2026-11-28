{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.ableton-live;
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
    push.enable = lib.mkEnableOption "USB access to Push 2 and Push 3 (a udev rule)" // {
      default = true;
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    services.udev.packages = lib.mkIf cfg.push.enable [ cfg.package ];
    # Without the ALSA plug-in, Live takes the sound card away from the desktop.
    services.pipewire.alsa.enable = lib.mkDefault true;
    # ableton:// links (authorization in the browser) open this Live.
    xdg.mime.defaultApplications."x-scheme-handler/ableton" =
      lib.mkDefault "ableton-live-${toString cfg.package.liveMajor}.desktop";
  };
}
