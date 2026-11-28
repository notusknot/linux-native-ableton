# Nix flake

Packages Ableton Live 12 (and 11) for NixOS. The zips come from Ableton's CDN and the shim is built from source. Live runs unmodified inside an FHS environment, so you need no loader link and no sudo. You still authorize Live with your own Ableton account.

## Try it

```sh
nix run github:velkajelka/linux-native-ableton          # Live 12
nix run github:velkajelka/linux-native-ableton#ableton-live-11
```

## Install with the NixOS module

A complete `flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    ableton.url = "github:velkajelka/linux-native-ableton";
    ableton.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, ableton, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [ ./configuration.nix ableton.nixosModules.default ];
    };
  };
}
```

and in `configuration.nix`:

```nix
nixpkgs.config.allowUnfreePredicate = pkg: lib.hasPrefix "ableton-live" (lib.getName pkg);
programs.ableton-live.enable = true;
programs.ableton-live.edition = "Intro";   # if your licence is not for Suite
```

| Option | Default | What it does |
|---|---|---|
| `programs.ableton-live.enable` | `false` | Installs Live with its menu entry, file types and icon |
| `programs.ableton-live.package` | Live 12 | `inputs.ableton.packages.x86_64-linux.ableton-live-11` for Live 11 |
| `programs.ableton-live.edition` | `"Suite"` | The edition your licence is for: `Suite`, `Standard`, `Intro` or `Lite` (Live 12 only). Live accepts only a licence for this edition |
| `programs.ableton-live.push.enable` | `true` | udev rule that gives the desktop user USB access to Push 2 / Push 3 |

The module also sets `services.pipewire.alsa.enable` (without it Live takes the sound card from the desktop) and makes Live the default for `.als`, `.alp` and `.auz` files and for `ableton://` links, which browser authorization uses. All are `mkDefault`, so you can override them.

## Install the package only

Use this for Home Manager or when you don't want the module:

```nix
environment.systemPackages = [ inputs.ableton.packages.x86_64-linux.default ];  # or home.packages
services.udev.packages = [ inputs.ableton.packages.x86_64-linux.default ];      # Push access (optional)
```

Without the module, pick the edition with `ableton-live-12.override { edition = "Intro"; }`. The overlay works too: `nixpkgs.overlays = [ inputs.ableton.overlays.default ];` gives `pkgs.ableton-live-12` and `pkgs.ableton-live-11`.

## Configure

The environment variables in the [main README](../README.md) still work. Set them with `environment.sessionVariables`, for example:

```nix
environment.sessionVariables.LIVE_AVX512EMU = "1";   # force the AVX-512 emulator
```

There are no portable, prefix or CPU choices. The launcher picks the AVX-512 emulator at runtime, and `LIVE_DATA_DIR=<folder>` keeps Live's settings, licence and libraries in one folder.

## Good to know

- **The first build is big.** Live 12 downloads about 12 GB and needs about 25 GB of space in the Nix build directory while it builds (Live 11: about 9 GB and 12 GB). If `/tmp` is a tmpfs, set `nix.settings.build-dir` to a folder on disk. The build runs locally because unfree packages aren't on cache.nixos.org.
- **Updates are cheap.** The extracted files are a separate derivation that depends only on the zips, so a shim update rebuilds in about a minute without unpacking again. The store keeps those extracted files plus one copy of the program; `nix.settings.auto-optimise-store = true` deduplicates them.
- **The Core Library stays in the Nix store.** Each start mounts it read-only at `<Music>/Ableton/Live 12 Core Library`, so it takes no space in your home folder.
- **Uninstall** by removing Live from your configuration and running `nix-collect-garbage`. Your settings in `~/.config/Ableton` and `~/.local/share/Ableton`, and your projects in `<Music>/Ableton`, stay.

## Updating to a new Live version (maintainers)

In `nix/package.nix`, edit the `versions` table:

1. Bump `live` and `push`.
2. Get the new hashes with `nix store prefetch-file <url>` for both zips.
3. Keep `compat`, `nsl` and `parts` in sync with `set_version` in `install.sh`.
