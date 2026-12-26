{
  description = "NixOS FHS environment, patchelf wrapper, and desktop entry for Bloodborne (bbport)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = {
    self,
    nixpkgs,
  }: let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};

    runtimeLibs = with pkgs; [
      stdenv.cc.cc.lib
      glibc
      systemd
      zlib
      zstd
      xxhash
      openssl
      curl
      spdlog
      fmt
      libunwind
      vulkan-loader
      libglvnd
      sdl3
      glfw
      wayland
      libxkbcommon
      libx11
      libxext
      libxcursor
      libxi
      libxrandr
      libxinerama
      libxcb
      libdecor
      pipewire
      libpulseaudio
      alsa-lib
      openal
      ffmpeg-headless
    ];

    libPath = pkgs.lib.makeLibraryPath runtimeLibs;

    bbportFhs = pkgs.buildFHSEnv {
      name = "bbport";
      targetPkgs = pkgs:
        runtimeLibs
        ++ (with pkgs; [
          patchelf
          vulkan-tools
          gtk4
          libadwaita
          adwaita-icon-theme
          gsettings-desktop-schemas
          glib
          gobject-introspection
          gdk-pixbuf
          pango
          harfbuzz
          cairo
          graphene
          (python3.withPackages (ps: with ps; [pygobject3 pycairo]))
        ]);

      profile = ''
        export GI_TYPELIB_PATH=/usr/lib/girepository-1.0''${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}
        export XDG_DATA_DIRS=/usr/share''${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}
        export SDL_JOYSTICK_HIDAPI=1
        export SDL_JOYSTICK_HIDAPI_PS5=1
        if [ -f /run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json ]; then
          export VK_DRIVER_FILES=/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json
        elif [ -f /run/opengl-driver/share/vulkan/icd.d/nvidia_icd.x86_64.json ]; then
          export VK_DRIVER_FILES=/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.x86_64.json
        fi
        export LD_LIBRARY_PATH=/run/opengl-driver/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
      '';

      runScript = pkgs.writeShellScript "bbport-launch" ''
        set -euo pipefail

        export BB_DATA_DIR="''${BB_DATA_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/bbport}"
        mkdir -p "$BB_DATA_DIR"

        # Locate extracted bbport folder (override with BBPORT_DIR if stored elsewhere)
        BBPORT_DIR="''${BBPORT_DIR:-}"
        if [ -z "$BBPORT_DIR" ]; then
          for candidate in "$PWD" "$HOME"/Bloodborne-bbport-*-linux-x86_64 "$HOME"/Games/Bloodborne-bbport-*-linux-x86_64; do
            if [ -d "$candidate/app/nix/store" ]; then
              BBPORT_DIR="$candidate"
              break
            fi
          done
        fi

        if [ -z "$BBPORT_DIR" ] || [ ! -d "$BBPORT_DIR/app/nix/store" ]; then
          echo "Error: Could not find extracted Bloodborne-bbport-*-linux-x86_64 directory."
          echo "Extract the archive to ~/Bloodborne-bbport-0.7-linux-x86_64 or set BBPORT_DIR=/path/to/folder."
          exit 1
        fi

        RAW_STORE="$(ls -d "$BBPORT_DIR"/app/nix/store/*-bbport-[0-9]* | head -n1)"
        VERSION_TAG="$(basename "$RAW_STORE")"
        PATCHED_STORE="$BB_DATA_DIR/runtime/$VERSION_TAG"

        # Patch ELF interpreter & RPATH once into ~/.local/share/bbport/runtime/
        if [ ! -f "$PATCHED_STORE/.patched-ok" ]; then
          echo "First-time setup: patching bbport binaries for NixOS..."
          rm -rf "$PATCHED_STORE"
          mkdir -p "$PATCHED_STORE"
          cp -r "$RAW_STORE"/* "$PATCHED_STORE/"
          chmod -R u+w "$PATCHED_STORE"

          INTERP="$(cat ${pkgs.stdenv.cc}/nix-support/dynamic-linker)"
          RPATH="/run/opengl-driver/lib:/usr/lib:$PATCHED_STORE/lib:$PATCHED_STORE/share/bbport/bin/gpu:${libPath}"

          find "$PATCHED_STORE" -type f -executable | while read -r bin; do
            if head -c 4 "$bin" 2>/dev/null | grep -q $'\x7fELF'; then
              patchelf --set-interpreter "$INTERP" "$bin" 2>/dev/null || true
              patchelf --set-rpath "$RPATH" "$bin" 2>/dev/null || true
            fi
          done
          find "$PATCHED_STORE" -type f -name "*.so*" | while read -r so; do
            if head -c 4 "$so" 2>/dev/null | grep -q $'\x7fELF'; then
              patchelf --set-rpath "$RPATH" "$so" 2>/dev/null || true
            fi
          done
          touch "$PATCHED_STORE/.patched-ok"
        fi

        if [ -z "''${BB_NET_MODULE:-}" ] && [ -f "$BBPORT_DIR/online/libbbnet20.so" ]; then
          export BB_NET_MODULE="$BBPORT_DIR/online/libbbnet20.so"
        fi

        export BB_PREBUILT="1"
          export BB_GAME_PROFILE="''${BB_GAME_PROFILE:-CUSA03173}"
          export BB_NP_COUNTRY="''${BB_NP_COUNTRY:-us}"
        export BB_VULKANINFO="$(command -v vulkaninfo)"
        export SDL_VIDEODRIVER="''${SDL_VIDEODRIVER:-x11}"
        export LD_LIBRARY_PATH="/run/opengl-driver/lib:/usr/lib:$PATCHED_STORE/lib:$PATCHED_STORE/share/bbport/bin/gpu:${libPath}:''${LD_LIBRARY_PATH:-}"

        unset IN_NIX_SHELL NIX_BUILD_TOP
        export PATH="/usr/bin:/bin"
        exec python3 "$PATCHED_STORE/share/bbport/launcher/bbport_launcher.py" "$@"
      '';
    };

    desktopItemPlay = pkgs.makeDesktopItem {
      name = "bloodborne-bbport";
      desktopName = "Bloodborne";
      genericName = "Action RPG";
      comment = "Launch Bloodborne via bbport";
      exec = "bbport --play";
      icon = "input-gaming";
      categories = ["Game"];
      terminal = false;
    };

    desktopItemLauncher = pkgs.makeDesktopItem {
      name = "bloodborne-bbport-launcher";
      desktopName = "Bloodborne (bbport Launcher)";
      genericName = "Game Launcher";
      comment = "Configure Bloodborne settings, mods, and online options";
      exec = "bbport";
      icon = "input-gaming";
      categories = ["Game" "Settings"];
      terminal = false;
    };

    bbportPackage = pkgs.symlinkJoin {
      name = "bbport";
      paths = [
        bbportFhs
        desktopItemPlay
        desktopItemLauncher
      ];
    };
  in {
    packages.${system}.default = bbportPackage;
    apps.${system}.default = {
      type = "app";
      program = "${bbportPackage}/bin/bbport";
    };
  };
}
