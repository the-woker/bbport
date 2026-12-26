# Bloodborne (`bbport`) on NixOS

A Nix flake providing an `autoPatchelfHook` derivation and `buildFHSEnv` wrapper to run the Linux `bbport` release natively on NixOS with NVIDIA Vulkan drivers, GTK4 launcher dependencies, and SDL3 DualSense controller support.

## Usage

1. Extract the official Linux `bbport` archive (`Bloodborne-bbport-*-linux-x86_64.tar.zst`).
2. Copy `flake.nix` into the extracted `Bloodborne-bbport-*-linux-x86_64/` directory.
3. Open the launcher UI to select your legally dumped `CUSA03173` directory:
   ```bash
   nix run path:.
   ```
4. Once configured, launch directly into the game:
   ```bash
   nix run path:. -- --play
   ```

## NixOS Controller Note (PS5 DualSense)

To grant user permissions to `/dev/hidraw*` and prevent the DualSense capacitive touchpad from acting as a desktop pointer, add the following to your NixOS configuration:

```nix
hardware.steam-hardware.enable = true;
services.udev.extraRules = ''
  ATTRS{name}=="*DualSense*Touchpad*", ENV{ID_INPUT_MOUSE}="", ENV{ID_INPUT_TOUCHPAD}=""
'';
```
