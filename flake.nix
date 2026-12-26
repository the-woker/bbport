{
  description = "NixOS FHS environment and autoPatchelf wrapper for Bloodborne (bbport 0.7)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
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

      # Automatically locates the bundled bbport store path regardless of version hash
      bbportSrc = builtins.head (
        builtins.filter (p: builtins.match ".*-bbport-[0-9].*" (toString p) != null)
          (map (name: ./app/nix/store + "/${name}")
            (builtins.attrNames (builtins.readDir ./app/nix/store)))
      );

      patchedBbport = pkgs.stdenv.mkDerivation {
        pname = "bbport-patched";
        version = "0.7";
        src = bbportSrc;

        nativeBuildInputs = [ pkgs.autoPatchelfHook ];
        buildInputs = runtimeLibs;

        autoPatchelfIgnoreMissingDeps = [
          "libcuda.so.1"
          "libnvcuda.so.1"
          "libnvidia-ngx.so.1"
        ];

        dontCheckForBrokenSymlinks = true;

        installPhase = ''
          mkdir -p $out
          cp -r * $out/
          chmod -R u+w $out
        '';
      };

      bbportFhs = pkgs.buildFHSEnv {
        name = "bbport";
        targetPkgs = pkgs: runtimeLibs ++ (with pkgs; [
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
          (python3.withPackages (ps: with ps; [ pygobject3 pycairo ]))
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
          HERE="$(pwd)"
          BBPORT_STORE="${patchedBbport}"
          if [ -z "''${BB_NET_MODULE:-}" ] && [ -f "$HERE/online/libbbnet20.so" ]; then
            export BB_NET_MODULE="$HERE/online/libbbnet20.so"
          fi
          export BB_PREBUILT="1"
          export BB_DATA_DIR="''${BB_DATA_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/bbport}"
          mkdir -p "$BB_DATA_DIR"
          export BB_VULKANINFO="$(command -v vulkaninfo)"
          export SDL_VIDEODRIVER="''${SDL_VIDEODRIVER:-x11}"
          export LD_LIBRARY_PATH="/run/opengl-driver/lib:/usr/lib:$BBPORT_STORE/lib:$BBPORT_STORE/share/bbport/bin/gpu:''${LD_LIBRARY_PATH:-}"
          unset IN_NIX_SHELL NIX_BUILD_TOP
          export PATH="/usr/bin:/bin"
          exec python3 "$BBPORT_STORE/share/bbport/launcher/bbport_launcher.py" "$@"
        '';
      };
    in {
      packages.${system}.default = bbportFhs;
      apps.${system}.default = {
        type = "app";
        program = "${bbportFhs}/bin/bbport";
      };
    };
}
