# Adding a Nix Flake to an LGL Application

[Back to the project overview](../README.md)

## Status

This is the maintainer playbook for adding a Nix flake to an LGL desktop
application. The template below is derived from the working `lgl-papercutter`
flake; it keeps the same outputs and wrapper approach rather than introducing
new abstractions.

## Purpose and scope

Use this guide when a repository:

- builds a GTK/CMake desktop application from its root `CMakeLists.txt`;
- installs a binary, desktop entry, AppStream metainfo, and hicolor icons;
- should be runnable with `nix run` and installable by NixOS users through a
  flake input or overlay.

`lgl-papercutter` is the reference implementation. Each app still needs its
own dependency list, binary name, tests, and runtime tools. This guide does
not add a NixOS module, Home Manager integration, or CI.

## Template `flake.nix`

Replace every `lgl-app` placeholder with the repository and package name.
Build inputs and runtime tools are the parts most likely to differ per app.

```nix
{
  # TODO: package name and one-line description.
  description = "LGL App - SHORT DESCRIPTION";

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

      # Keep the version in sync with CMakeLists.txt and packaging/lgl-app.spec.
      mkPackage =
        pkgs:
        pkgs.stdenv.mkDerivation {
          pname = "lgl-app";
          version = "0.0.0";

          src = self;

          nativeBuildInputs = with pkgs; [
            cmake
            ninja
            pkg-config
            glib
            wrapGAppsHook4
          ];

          buildInputs = with pkgs; [
            # TODO: match the dependencies found by CMake.
            gtkmm4
            libadwaita
            json-glib
            gsettings-desktop-schemas
          ];

          # TODO: optional runtime tools; remove this block if none are needed.
          preFixup = ''
            gappsWrapperArgs+=(
              --prefix PATH : ${lib.makeBinPath [ pkgs.imagemagick pkgs.exiv2 ]}
            )
          '';

          cmakeFlags = [ "-DBUILD_TESTING=ON" ];
          doCheck = true;

          meta = {
            description = "SHORT DESCRIPTION";
            homepage = "https://github.com/linuxgamerlife/lgl-app";
            license = lib.licenses.mit;
            mainProgram = "lgl-app";
            platforms = systems;
          };
        };
    in
    {
      packages = forAllSystems (pkgs: {
        default = mkPackage pkgs;
        lgl-app = mkPackage pkgs;
      });

      overlays.default = final: _prev: {
        lgl-app = mkPackage final;
      };

      apps = forAllSystems (pkgs: {
        default = {
          type = "app";
          program = "${mkPackage pkgs}/bin/lgl-app";
        };
      });
    };
}
```

The flake exposes `packages.<system>.default`,
`packages.<system>.lgl-app`, `overlays.default`, and
`apps.<system>.default` for `x86_64-linux` and `aarch64-linux`.

## What to change per repository

- [ ] **Version:** keep the flake `version`, the `project(... VERSION ...)`
  value in `CMakeLists.txt`, and `Version:` in `packaging/<name>.spec`
  identical.
- [ ] **Package and binary names:** update `pname`, the package attribute,
  `mainProgram`, and the `apps` program path. The binary name may differ from
  the package name.
- [ ] **Descriptions and meta:** update both the flake `description` and
  `meta.description`; set the correct `homepage` and `license`.
- [ ] **Build inputs:** derive `buildInputs` from the CMake
  `find_package`/`pkg_check_modules` calls and linked libraries. Keep `glib`
  in `nativeBuildInputs` when the build compiles GResources or schemas.
- [ ] **Runtime tools:** list every executable the app launches by name (for
  example `magick` and `exiv2`) and add its package to `lib.makeBinPath`.
  Remove the `preFixup` block entirely when there are none.
- [ ] **Tests:** keep `-DBUILD_TESTING=ON` and `doCheck = true` when the app
  uses the standard CMake test option. If tests need tools or data, add them
  to the build instead of skipping the tests.
- [ ] **Systems:** keep only platforms the dependencies actually support, and
  update the `systems` list. `meta.platforms` follows it automatically.

Stage `flake.nix` before the first build (`git add flake.nix`), because Nix
ignores untracked files in a git repository. The first `nix build .` then
generates `flake.lock`, which belongs in the repository.

## How the wrapper works

`wrapGAppsHook4` wraps executables installed into `$out/bin` and sets up the
runtime environment GTK applications expect. That includes GSettings schema
paths, `XDG_DATA_DIRS`, and GTK icon and pixbuf data. Standard schemas come
from `gsettings-desktop-schemas`; an application's own schema must still be
compiled and installed by its CMake rules. The desktop entry, AppStream
metainfo, and hicolor icons are installed under `$out/share` and are found
through those data paths.

Some tools are runtime-only. The papercutter process builder invokes `magick`
and `exiv2` by name on `PATH`, so they are not linked at build time. Adding
them through `gappsWrapperArgs` puts their store paths on the wrapped
application's `PATH`, independent of the user's shell.

Extend the hook through `preFixup` and `gappsWrapperArgs` as shown in the
template. Do **not** add a second `wrapProgram` call in `postFixup`: the GApps
hook already performs the wrapping, and a manual wrapper can discard the
environment it sets. If the app needs no runtime tools, remove the whole
`preFixup` block.

## Verify before pushing

Run these from the repository root.

1. Stage the flake files. Nix only sees tracked/staged files in a git
   repository:

   ```bash
   git add flake.nix flake.lock
   ```

2. Evaluate all outputs without building:

   ```bash
   nix flake check --no-build
   ```

3. Build and launch the result:

   ```bash
   nix build .
   ./result/bin/<binary>
   ```

   Confirm the window opens without GSettings warnings, the desktop entry and
   icon exist under `result/share`, and any runtime tools work.

4. Test integration without pushing. Add the local repository as an input in
   the consuming flake:

   ```nix
   inputs.lgl-app.url = "path:/absolute/path/to/repo";
   ```

   Rebuild the consuming configuration. A `path:` input copies the working
   tree, including uncommitted and untracked files, so no push is needed.

5. Optionally test from a personal fork or branch after committing and
   pushing it:

   ```bash
   nix run github:<user>/<repo>/<branch>
   ```

## Publish and consume

After the flake is merged, users can run it directly:

```bash
nix run github:linuxgamerlife/<repo>
```

For a system-wide install, add the flake as an input and use the overlay,
matching the NixOS section of the project overview:

```nix
# flake.nix
inputs.lgl-app.url = "github:linuxgamerlife/<repo>";
```

```nix
# configuration.nix
nixpkgs.overlays = [ inputs.lgl-app.overlays.default ];
environment.systemPackages = [ pkgs.lgl-app ];
```

Without an overlay, use the package directly:
`inputs.lgl-app.packages.${pkgs.system}.default`.

Replace any temporary `path:` input with the `github:` URL after merge and
update the consuming flake's lock.

## Maintenance and releases

- [ ] Bump the version in the flake, `CMakeLists.txt`, and the RPM spec in the
  same change.
- [ ] Run `nix flake update` when refreshing nixpkgs, then rerun
  `nix flake check --no-build` and `nix build .`.
- [ ] Keep `flake.lock` committed so builds are reproducible.
- [ ] Keep `/result` in `.gitignore`; it is a local build symlink, not source.
- [ ] Add `nix build` to the release checks when preparing a tagged release.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `flake.nix does not exist` from a GitHub flake | Flake files are untracked, uncommitted, or not pushed | Commit and push `flake.nix`, `flake.lock`, and the sources; verify the branch with `git ls-tree`. |
| App starts but reports missing GSettings schemas | Schema dependency missing, or the app's schema was not installed/compiled | Add `gsettings-desktop-schemas`; install and compile the app's schema; keep `wrapGAppsHook4` enabled. |
| `magick: command not found` or `exiv2: command not found` | Runtime tools are not on the wrapped `PATH` | Add the tools to `lib.makeBinPath` in `preFixup` and rebuild. |
| Desktop entry or icon is missing from the menu | CMake install rules are missing or install outside `$out/share` | Check `result/share/applications` and `result/share/icons/hicolor`; fix the CMake `install()` rules. |
| Package or displayed version is stale | Flake, CMake, and RPM versions diverged | Update all three; compare with `nix eval .#packages.x86_64-linux.default.version` and rebuild. |
| `aarch64-linux` evaluation or build fails | A dependency is unavailable or broken on aarch64 | Test on a native or remote aarch64 builder; fix it, or remove aarch64 from `systems` and document the limitation. |

## Related documents

- [Project overview](../README.md)
- [Planned tools and dependencies](TOOLS.md)
- [Product and engineering principles](PRINCIPLES.md)
