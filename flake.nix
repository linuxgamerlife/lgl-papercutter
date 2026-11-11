{
  description = "LGL Papercutter - compose wallpapers for a chosen desktop resolution";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # Keep the version in sync with CMakeLists.txt and packaging/lgl-papercutter.spec.
      mkPapercutter =
        pkgs:
        pkgs.stdenv.mkDerivation {
          pname = "lgl-papercutter";
          version = "0.4.1";

          src = self;

          nativeBuildInputs = with pkgs; [
            cmake
            ninja
            pkg-config
            glib
            wrapGAppsHook4
          ];

          buildInputs = with pkgs; [
            gtkmm4
            libadwaita
            json-glib
            gsettings-desktop-schemas
          ];

          # ImageMagick and Exiv2 are looked up in PATH at runtime.
          preFixup = ''
            gappsWrapperArgs+=(
              --prefix PATH : ${lib.makeBinPath [ pkgs.imagemagick pkgs.exiv2 ]}
            )
          '';

          cmakeFlags = [ "-DBUILD_TESTING=ON" ];
          doCheck = true;

          meta = {
            description = "Compose wallpapers for a chosen desktop resolution";
            homepage = "https://github.com/linuxgamerlife/lgl-papercutter";
            license = lib.licenses.mit;
            mainProgram = "lgl-papercutter";
            platforms = systems;
          };
        };
    in
    {
      packages = forAllSystems (pkgs: {
        default = mkPapercutter pkgs;
        lgl-papercutter = mkPapercutter pkgs;
      });

      overlays.default = final: _prev: {
        lgl-papercutter = mkPapercutter final;
      };

      apps = forAllSystems (pkgs: {
        default = {
          type = "app";
          program = "${mkPapercutter pkgs}/bin/lgl-papercutter";
        };
      });
    };
}
