{
  description = "A collection of utlitity functions designed to facilitate creating 3D games with Vulkan and SDL.";

  inputs = {
    # gfc (and its simple_json / simple_logger) live in a git submodule
    self.submodules = true;
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = {
    self,
    nixpkgs,
    flake-utils,
  }:
    flake-utils.lib.eachDefaultSystem (
      system: let
        pkgs = nixpkgs.legacyPackages.${system};

        libraries = with pkgs; [
          vulkan-loader
          vulkan-headers
          SDL2
          SDL2_ttf
          SDL2_image
          SDL2_mixer
          libpng
          libjpeg
          zlib
        ];

        commonAttrs = {
          version = "0.1.0";
          src = self;
          nativeBuildInputs = [pkgs.SDL2.dev]; # sdl2-config
          buildInputs = libraries;
          hardeningDisable = ["format"];
          enableParallelBuilding = true;
        };

        libDirs = {
          sj = "gfc/simple_json";
          sl = "gfc/simple_logger";
          gfc = "gfc";
        };

        placeLibs = names:
          pkgs.lib.concatMapStrings (n: ''
            mkdir -p ${libDirs.${n}}/libs
            cp ${libs.${n}}/lib/lib${n}.a ${libDirs.${n}}/libs/
          '')
          names;

        mkLib = name: needs:
          pkgs.stdenv.mkDerivation (commonAttrs // {
            pname = "lib${name}";
            src = pkgs.lib.fileset.toSource {
              root = ./.;
              fileset = pkgs.lib.fileset.unions (
                [(./. + "/${libDirs.${name}}/src")]
                ++ map (n: ./. + "/${libDirs.${n}}/include") ([name] ++ needs)
              );
            };
            preBuild = placeLibs needs;

            buildPhase = ''
              runHook preBuild
              mkdir -p ${libDirs.${name}}/libs
              make -C ${libDirs.${name}}/src
              make -C ${libDirs.${name}}/src static
              runHook postBuild
            '';

            installPhase = ''
              runHook preInstall
              mkdir -p $out/lib $out/include
              cp ${libDirs.${name}}/libs/lib${name}.a $out/lib/
              cp -r ${libDirs.${name}}/include/. $out/include/
              runHook postInstall
            '';
          });

        libs = {
          sj = mkLib "sj" [];
          sl = mkLib "sl" [];
          gfc = mkLib "gfc" ["sj" "sl"];
        };

        deps = pkgs.symlinkJoin {
          name = "gf3d-deps";
          paths = builtins.attrValues libs;
        };

        gf3d = pkgs.stdenv.mkDerivation (commonAttrs // {
          pname = "gf3d";

          preBuild = placeLibs ["sj" "sl" "gfc"];

          buildPhase = ''
            runHook preBuild
            make -C src
            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            install -Dm755 gf3d $out/bin/gf3d
            runHook postInstall
          '';
        });
      in {
        packages = {
          inherit deps gf3d;
          simple_json = libs.sj;
          simple_logger = libs.sl;
          gfc = libs.gfc;
          default = gf3d;
        };

        devShells.default = pkgs.mkShell {
          buildInputs = with pkgs; [gcc vulkan-tools] ++ libraries;
        };
      }
    );
}
