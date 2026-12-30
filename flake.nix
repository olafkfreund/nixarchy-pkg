{
  description = "nixarchy.pkg -- manage nixpkgs packages, services and NixOS options from the Omarchy shell";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAll = nixpkgs.lib.genAttrs systems;
      # One source of truth for the version: the manifest is what the shell
      # validates at load, so the derivation reads it rather than repeating
      # it. Two places stating a number is two places to forget.
      version = (builtins.fromJSON (builtins.readFile ./manifest.json)).version;
    in
    {
      packages = forAll (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        rec {
          default = nixarchy-pkg;

          # runCommand and a plain copy, deliberately: omarchy-plugin-validate
          # refuses ANY symlink inside a plugin folder, so symlinkJoin, a
          # wrapped binary or a linkFarm all fail validation at rebuild time.
          #
          # Only what the plugin is. The artifacts, the tests and the README
          # are for whoever reads the repository, not for the shell that
          # loads this.
          nixarchy-pkg =
            pkgs.runCommand "nixarchy-pkg-${version}"
              {
                inherit version;
                meta = with pkgs.lib; {
                  description = "Omarchy plugin for managing nixpkgs packages, services and NixOS options";
                  homepage = "https://github.com/olafkfreund/nixarchy-pkg";
                  license = licenses.mit;
                  platforms = platforms.linux;
                };
              }
              ''
                mkdir -p "$out/bin"
                cp ${./manifest.json} "$out/manifest.json"
                cp ${./qmldir} "$out/qmldir"
                for f in ${./Menu.qml} ${./Panel.qml} ${./Card.qml} \
                         ${./PkgModel.qml} ${./OptionForm.qml} ${./OptionValues.js} ${./Rows.js}; do
                  cp "$f" "$out/$(basename "$f" | sed 's/^[a-z0-9]*-//')"
                done
                # The bar mark. Without it the widget draws nothing, and the
                # validator does not catch a missing asset -- only the manifest's
                # own entry points.
                mkdir -p "$out/assets"
                cp ${./assets/package.svg} "$out/assets/package.svg"
                cp ${./bin/nixarchy-pkg}      "$out/bin/nixarchy-pkg"
                cp ${./bin/nixarchy-pkg-keys} "$out/bin/nixarchy-pkg-keys"
                chmod +x "$out/bin/"*
                mkdir -p "$out/lib"
                cp ${./lib/flake.sh} "$out/lib/flake.sh"
              '';
        }
      );

      checks = forAll (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          # The adapter is shellcheck-clean, and stays that way.
          shellcheck =
            pkgs.runCommand "nixarchy-pkg-shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; }
              ''
                # One tree, so the adapter's `source` line is followed.
                cd ${./.}
                shellcheck -x -P SCRIPTDIR bin/nixarchy-pkg bin/nixarchy-pkg-keys lib/flake.sh \
                  tests/adapter.sh tests/qml-load.sh tools/record-tour.sh tests/fixtures/apply-1820.sh
                touch "$out"
              '';

          nixfmt = pkgs.runCommand "nixarchy-pkg-nixfmt" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
            nixfmt --check ${./flake.nix}
            touch "$out"
          '';

          # shellcheck is on PATH, so actionlint reads the run: scripts too.
          actionlint =
            pkgs.runCommand "nixarchy-pkg-actionlint"
              {
                nativeBuildInputs = [
                  pkgs.actionlint
                  pkgs.shellcheck
                ];
              }
              ''
                actionlint ${./.github/workflows/ci.yml} ${./.github/workflows/pages.yml}
                touch "$out"
              '';

          # Every file the manifest names is in the built plugin. The list is
          # read first: a `for` over $(jq ...) would hide a jq that failed.
          entry-points = pkgs.runCommand "nixarchy-pkg-entry-points" { nativeBuildInputs = [ pkgs.jq ]; } ''
            built=${self.packages.${system}.default}
            files=$(jq -er '.entryPoints | to_entries[].value' "$built/manifest.json")
            [ -n "$files" ]
            while IFS= read -r f; do
              test -f "$built/$f" || { echo "missing entry point: $f" >&2; exit 1; }
            done <<< "$files"
            # The adapter as shipped finds the file it sources. `bash`, because
            # the sandbox has no /usr/bin/env; a bare `flake` answers an error
            # with exit 0 either way, so ask for something that succeeds.
            mkdir empty
            HOME=$PWD NIXARCHY_FLAKE=$PWD/empty bash "$built/bin/nixarchy-pkg" flake list > answer
            jq -es 'length == 1 and .[0].ok and .[0].inputs == []' answer > /dev/null ||
              { cat answer >&2; exit 1; }
            touch "$out"
          '';

          # The manifest is what the shell validates at load, so a typo in it
          # is a plugin that silently never appears.
          manifest = pkgs.runCommand "nixarchy-pkg-manifest" { nativeBuildInputs = [ pkgs.jq ]; } ''
            jq -e '
              .schemaVersion == 1
              and (.id | startswith("omarchy.") | not)
              and (.kinds | index("menu"))
              and (.entryPoints.menu == "Menu.qml")
              and (.entryPoints.barWidget == "Panel.qml")
              and (has("keepLoaded") | not)
            ' ${./manifest.json} > /dev/null
            touch "$out"
          '';

          # qml-lint proves the QML parses and its types resolve. These tests assert what
          # PkgModel, Card, OptionForm, Panel and Menu do through inert
          # stubs that spawn nothing and decide nothing: tests hand them
          # a canned answer or a death. Menu uses PanelWindow as plain
          # items with three layer-shell lines removed. Drawing, the
          # host types' real behaviour and compositor are not covered.
          # #43's four defects were behaviour: a stale write closing a
          # reopened form, a mode surviving a tab change, a shared
          # Process dropping a read, and a writer dying during a write
          # (#50).
          qml-tests =
            pkgs.runCommand "nixarchy-pkg-qml-tests" { nativeBuildInputs = [ pkgs.qt6.qtdeclarative ]; }
              ''
                cp ${./PkgModel.qml} PkgModel.qml
                # The shipped qmldir lists only the singleton, which hides the
                # other types from the tests' root files here. Add them to
                # this copy only.
                cp ${./Rows.js} Rows.js; cp ${./OptionValues.js} OptionValues.js
                cp ${./qmldir} qmldir; chmod u+w qmldir
                printf '%s\n' 'Card 1.0 Card.qml' 'OptionForm 1.0 OptionForm.qml' \
                  'Panel 1.0 Panel.qml' 'Menu 1.0 Menu.qml' >> qmldir
                cp ${./tests/qml/tst_pkgmodel.qml} tst_pkgmodel.qml
                cp -r ${./tests/qml/imports} imports; chmod u+w imports
                cp -r ${./tests/qml/host/qs} imports/qs
                # Qt's own modules are not on the path inside the sandbox --
                # outside it the devShell supplies them, which is exactly the
                # kind of difference a check should not depend on.
                export QT_QPA_PLATFORM=offscreen HOME=$PWD
                cp ${./Card.qml} Card.qml
                cp ${./tests/qml/tst_card.qml} tst_card.qml
                qmltestrunner -input tst_card.qml \
                  -import "$PWD/imports" \
                  -import "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
                qmltestrunner -input tst_pkgmodel.qml \
                  -import "$PWD/imports" \
                  -import "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
                cp ${./tests/qml/tst_js.qml} tst_js.qml
                qmltestrunner -input tst_js.qml \
                  -import "$PWD/imports" \
                  -import "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
                cp ${./OptionForm.qml} OptionForm.qml
                cp ${./tests/qml/tst_optionform.qml} tst_optionform.qml
                qmltestrunner -input tst_optionform.qml \
                  -import "$PWD/imports" \
                  -import "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
                cp ${./Panel.qml} Panel.qml
                cp ${./tests/qml/tst_panel.qml} tst_panel.qml
                qmltestrunner -input tst_panel.qml \
                  -import "$PWD/imports" \
                  -import "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
                cp ${./Menu.qml} Menu.src
                # WlrLayershell is an attached type of the host's C++ plugin and no QML file
                # can stand in for one. Remove exactly its three known assignments, which
                # carry no logic; any other use, or a changed line, fails here rather than
                # passing unseen. (`! grep` would not: set -e ignores a negated command.)
                [ "$(grep -c WlrLayershell Menu.src)" = 3 ]
                grep -Fxv \
                  -e '    WlrLayershell.namespace: "nixarchy-pkg-menu"' \
                  -e '    WlrLayershell.layer: WlrLayer.Overlay' \
                  -e '    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive' \
                  Menu.src > Menu.qml
                [ "$(grep -c WlrLayershell Menu.qml)" = 0 ]
                cp ${./tests/qml/tst_menu.qml} tst_menu.qml
                qmltestrunner -input tst_menu.qml \
                  -import "$PWD/imports" \
                  -import "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
                touch "$out"
              '';

          # The adapter suite skips network and writable-store cases in the sandbox
          # (NIXARCHY_PKG_TEST_OFFLINE). The catalogue sections use the template
          # fixtures here and name each check that needs a nixarchy writer; the
          # live search-index section runs only on a nixarchy machine.
          adapter =
            pkgs.runCommand "nixarchy-pkg-adapter-tests"
              {
                nativeBuildInputs = with pkgs; [
                  bash
                  jq
                  nix
                  git
                  util-linux
                  gawk
                  gnused
                  gnugrep
                  coreutils
                  diffutils
                  findutils
                  gnutar
                  procps
                  which
                ];
              }
              ''
                export HOME=$TMPDIR NIX_STATE_DIR=$TMPDIR/nix-state NIXARCHY_PKG_TEST_OFFLINE=1
                cp -r ${./.} repo; chmod -R u+w repo; cd repo
                patchShebangs bin tests >/dev/null
                # Stubs written at run time start #!/usr/bin/env, which the sandbox lacks.
                sed -i "s|#!/usr/bin/env bash|#!$(command -v bash)|g" tests/adapter.sh
                bash tests/adapter.sh
                touch "$out"
              '';

          # A syntax error, a type or module that does not resolve, or an
          # unused import fails here, not at runtime in the shell, where the
          # symptom is a plugin that silently never draws (#44, #120).
          #
          # Quickshell's types are the real ones; only the shell's own qs.*
          # modules are the tests' stand-ins. `unqualified` and
          # `missing-property` stay off: about 300 hits, mostly from the
          # host's untyped theme objects.
          #
          # qmllint must come from the Qt that Quickshell was built with: a
          # newer one reports false import errors.
          qml-lint =
            pkgs.runCommand "nixarchy-pkg-qml-lint" { nativeBuildInputs = [ pkgs.qt6.qtdeclarative ]; }
              ''
                # One directory with the qmldir, or the PkgModel singleton does
                # not resolve. From the built plugin, so an imported file that
                # is not shipped fails here.
                cp ${self.packages.${system}.default}/{qmldir,*.qml,*.js} .
                for f in *.qml; do
                  qmllint --unqualified disable --missing-property disable \
                    --import error --unresolved-type error --unused-imports error \
                    -I ${./tests/qml/host} \
                    -I "${pkgs.quickshell}/lib/qt-6/qml" \
                    -I "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml" "$f"
                done
                touch "$out"
              '';

          # The menu used to multiply every Style.font token by a flat 1.45.
          # Those tokens already follow `omarchy display text size`, so the
          # multiplier never made the menu scale-aware -- it just held the
          # menu 45% above the rest of the shell at every size, and reached
          # only the text this plugin draws, leaving the shell's own qs.Ui
          # widgets at 1x inside it (#38).
          no-text-multiplier = pkgs.runCommand "nixarchy-pkg-text-scale" { } ''
            # Every file: no second scale, under any name.
            for f in ${./Menu.qml} ${./Panel.qml} ${./Card.qml} \
                     ${./PkgModel.qml} ${./OptionForm.qml} ${./OptionValues.js} ${./Rows.js}; do
              if grep -nE 'textScale|uiScale|\bpx\(' "$f"; then
                echo "a text multiplier above; size from a Style.font.* token" >&2
                exit 1
              fi
            done
            # The three that carried it: every font size IS a token, so a
            # literal cannot creep back one line at a time. Panel.qml is
            # exempt from THIS rule only -- it sizes the badge's digits from
            # the badge's own height, a derived size with no multiplier in
            # it, and the loop above still covers it.
            for f in ${./Menu.qml} ${./Card.qml} ${./OptionForm.qml}; do
              if grep -nE 'font\.pixelSize:' "$f" |
                 grep -vE 'font\.pixelSize:[[:space:]]*Style\.font\.[a-zA-Z]+[[:space:]]*$'; then
                echo "font size above is not a bare Style.font.* token" >&2
                exit 1
              fi
            done
            touch "$out"
          '';

          # A literal colour survives a theme switch and looks wrong, and it
          # is the one visual bug a user cannot fix from their own config.
          no-hardcoded-colours = pkgs.runCommand "nixarchy-pkg-colours" { } ''
            for f in ${./Menu.qml} ${./Panel.qml} ${./Card.qml} \
                     ${./PkgModel.qml} ${./OptionForm.qml} ${./OptionValues.js} ${./Rows.js}; do
              if grep -nE '"#[0-9a-fA-F]{3,8}"' "$f"; then
                echo "hardcoded colour above; use a Color.* token" >&2
                exit 1
              fi
            done
            touch "$out"
          '';
        }
      );

      devShells = forAll (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              shellcheck
              jq
              qt6.qtdeclarative
              nixfmt
              actionlint
              nixd
              bash-language-server
            ];
            # For qmlls and qmllint, both with -E.
            shellHook = ''
              export QML_IMPORT_PATH="${./tests/qml/host}:${pkgs.quickshell}/lib/qt-6/qml:${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
            '';
          };
        }
      );
    };
}
