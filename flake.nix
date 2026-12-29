{
  description = "McCLIM fork development environment";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/3ec636362e1816bc2f0888fa0fa2c69f1bc9e504";

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      lispDependencies =
        ps: with ps; [
          alexandria
          babel
          bordeaux-threads
          cffi
          cffi-grovel
          check-it
          cl-aa
          cl-base64
          cl-dejavu
          cl-dot
          cl-fad
          cl-freetype2
          cl-opengl
          cl-paths-ttf
          cl-pdf
          cl-pdf-parser
          cl-unicode
          cl-vectors
          cl-who
          closer-mop
          cluffer
          clx
          fiveam
          flexi-streams
          flexichain
          float-features
          log4cl
          lorem-ipsum
          lparallel
          opticl
          parse-number
          sdl2
          shasht
          spatial-trees
          split-sequence
          swank
          trivial-features
          trivial-garbage
          trivial-gray-streams
          zpb-ttf
        ];
      malletSystems = [ "x86_64-linux" ];
      forMalletSystems =
        f: nixpkgs.lib.genAttrs malletSystems (system: f nixpkgs.legacyPackages.${system});
      mallet = pkgs: pkgs.callPackage ./Tools/mallet/mallet.nix { };
    in
    {
      packages = forMalletSystems (pkgs: {
        mallet = mallet pkgs;
      });
      devShells = forAllSystems (pkgs: {
        ${if pkgs.stdenv.hostPlatform.system == "x86_64-linux" then "ccl" else null} =
          let
            # Use the same patched sources and generated Unicode data, not SBCL's FASLs.
            deps = pkgs.lib.filter (p: p ? lispLibs) (
              pkgs.lib.closePropagation (lispDependencies pkgs.sbcl.pkgs)
            );
            sources = pkgs.lib.unique (map (p: p.src) deps);
            libraries = pkgs.lib.concatMap (p: p.nativeLibs) deps;
          in
          pkgs.mkShell {
            packages = with pkgs; [
              ccl
              pkg-config
              fontconfig
              freetype
              harfbuzz
              xvfb-run
              xdotool
            ];
            LANG = "C.UTF-8";
            MCCLIM_FONTS_CONF = pkgs.makeFontsConf { fontDirectories = [ pkgs.dejavu_fonts ]; };
            shellHook = ''
              export CL_SOURCE_REGISTRY="$PWD//:${pkgs.lib.concatMapStringsSep ":" (src: "${src}//") sources}"
              export LD_LIBRARY_PATH=${pkgs.lib.makeLibraryPath (
                libraries ++ [ pkgs.fontconfig pkgs.freetype pkgs.harfbuzz pkgs.libx11 ]
              )}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
            '';
          };
        lint = pkgs.mkShellNoCC {
          packages = [
            pkgs.coreutils
            pkgs.gawk
            pkgs.git
            pkgs.gnused
          ]
          ++ pkgs.lib.optional (builtins.elem pkgs.stdenv.hostPlatform.system malletSystems) (mallet pkgs);
          LANG = "C.UTF-8";
        };
        manual = pkgs.mkShellNoCC {
          packages = [
            pkgs.gnumake
            pkgs.texinfo
            (pkgs.texliveBasic.withPackages (tex: [
              tex.epsf
              tex.texinfo
            ]))
          ];
        };
        default = pkgs.mkShell {
          packages = [
            pkgs.pkg-config
            pkgs.fontconfig
            pkgs.freetype
            pkgs.harfbuzz
            (pkgs.sbcl.withPackages lispDependencies)
            pkgs.coreutils
            pkgs.diffutils
            pkgs.ghostscript
            pkgs.git
            pkgs.util-linux
            pkgs.i3
            pkgs.imagemagick
            pkgs.librsvg
            pkgs.openbox
            pkgs.setxkbmap
            pkgs.xclip
            pkgs.xdotool
            pkgs.xmessage
            pkgs.xprop
            pkgs.xrandr
            pkgs.xvfb
            pkgs.xvfb-run
          ];
          LANG = "C.UTF-8";
          MCCLIM_DEVSHELL = "1";
          MCCLIM_FONTS_CONF = pkgs.makeFontsConf { fontDirectories = [ pkgs.dejavu_fonts ]; };
          shellHook = ''
            export LD_LIBRARY_PATH=${
              pkgs.lib.makeLibraryPath [
                pkgs.fontconfig
                pkgs.freetype
                pkgs.harfbuzz
              ]
            }''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
          '';
        };
      });
    };
}
