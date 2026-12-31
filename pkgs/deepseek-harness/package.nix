{
  lib,
  stdenv,
  bubblewrap,
  copyDesktopItems,
  curl,
  electron,
  fetchFromGitHub,
  fetchPnpmDeps,
  makeBinaryWrapper,
  makeDesktopItem,
  nodejs_24,
  patchelf,
  pnpm_11,
  pnpmBuildHook,
  pnpmConfigHook,
  runCommand,
  nix-update-script,
  testers,
}:

let
  runtimePath = lib.makeBinPath (
    [ pnpm_11 ] ++ lib.optionals stdenv.hostPlatform.isLinux [ bubblewrap ]
  );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "deepseek-harness";
  version = "0.4.1-alpha.1";

  strictDeps = true;
  __structuredAttrs = true;
  # Optional deps in pnpm store leave dangling platform-specific symlinks.
  dontCheckForBrokenSymlinks = true;

  src = fetchFromGitHub {
    owner = "deepseek-ai";
    repo = "deepseek-harness";
    tag = "dsh-v${finalAttrs.version}";
    hash = "sha256-CJGnY/iV7zaXPyDHIei/RIueZC7FUpa/K+BJpgq0GSw=";

    # Capture the commit hash at fetch time to avoid git build dependency
    leaveDotGit = true;
    postFetch = ''
      cd $out
      git rev-parse HEAD > .git-commit
      rm -rf .git
    '';
  };

  # internalModules() calls node-addon-require-builtin unconditionally, but
  # its binary scan does not recognize toolchain-built Node
  # (Unsupported/no-getter), breaking every `dsh --profile …` boot. Prefer a
  # plain require under --expose-internals (which the wrapper below passes).
  patches = [
    ./expose-internals-profile-resolution.patch
  ];

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    pnpm = pnpm_11;
    fetcherVersion = 4;
    hash = "sha256-yPMtZ1i6g4PQlI87i4jZwiYg+r0H6F3XOtBQ7jALFyw=";
  };

  nativeBuildInputs = [
    nodejs_24
    pnpmConfigHook
    pnpmBuildHook
    pnpm_11
    makeBinaryWrapper
    copyDesktopItems
    patchelf
  ];

  preBuild = ''
    export DSH_CLIENT_COMMIT_HASH=$(cat $src/.git-commit)
    export DSH_CLIENT_BUILD_PROFILE="official"

    # tsrs ships a prebuilt ELF with /lib64/ld-linux-x86-64.so.2 interpreter.
    for bin in node_modules/.pnpm/@tsrs+linux-*-gnu*/node_modules/@tsrs/*/tsrs; do
      [ -f "$bin" ] || continue
      patchelf --set-interpreter "$(cat $NIX_CC/nix-support/dynamic-linker)" \
        --set-rpath "${lib.makeLibraryPath [ stdenv.cc.cc.lib ]}" "$bin"
    done
  '';

  # The root 'build' script runs both 'build:lib' and 'build:web'
  # pnpmBuildHook runs 'pnpm run build' by default
  installPhase = ''
    runHook preInstall

    mkdir -p $out/libexec/dsh
    cp -r . $out/libexec/dsh/

    # The .git-commit marker only feeds the build-time commit stamp.
    rm -f $out/libexec/dsh/.git-commit

    # Drop dangling symlinks from optional cross-platform packages.
    find $out/libexec/dsh/node_modules/.pnpm -type l ! -exec test -e {} \; -delete

    # Mirror workspace packages to the root node_modules so the loader's bare import() resolves.
    shopt -s nullglob
    store_scopes=("$out/libexec/dsh/node_modules/.pnpm/node_modules/"@*/)
    for scope in "''${store_scopes[@]}"; do
      scope_name=$(basename "$scope")
      mkdir -p "$out/libexec/dsh/node_modules/$scope_name"
      for pkg in "$scope"*; do
        # -n: do not dereference an existing symlink-to-dir
        ln -sfn "../.pnpm/node_modules/$scope_name/$(basename "$pkg")" \
          "$out/libexec/dsh/node_modules/$scope_name/$(basename "$pkg")"
      done
    done

    # Drop dangling top-level symlinks left by missing optional packages.
    find "$out/libexec/dsh/node_modules" -mindepth 2 -type l ! -exec test -e {} \; -delete

    # --expose-internals is required by the HMR service and the loader's internal module loader
    makeBinaryWrapper ${nodejs_24}/bin/node $out/bin/dsh \
      --prefix PATH : ${runtimePath} \
      --add-flags "--expose-internals $out/libexec/dsh/apps/cli/lib/bin.js"

    # Desktop (Electron): minimal "development project" expected by unpackaged desktop main.
    project=$out/libexec/dsh-desktop-project
    mkdir -p "$project/node_modules/@deepseek-ai"
    ln -sfn "$out/libexec/dsh/node_modules/.pnpm/node_modules/"* "$project/node_modules/" 2>/dev/null || true
    mkdir -p "$project/node_modules/@deepseek-ai"
    for scope in "$out/libexec/dsh/node_modules/.pnpm/node_modules/"@*/; do
      [ -d "$scope" ] || continue
      sname=$(basename "$scope")
      mkdir -p "$project/node_modules/$sname"
      for pkg in "$scope"*; do
        ln -sfn "$pkg" "$project/node_modules/$sname/$(basename "$pkg")"
      done
    done
    ln -sfn "$out/libexec/dsh/apps/cli" "$project/node_modules/@deepseek-ai/dsh"
    ln -sfn "$out/libexec/dsh/apps/desktop-host" "$project/node_modules/@deepseek-ai/dsh-desktop-host"
    cat > "$project/desktop-runtime.json" <<JSON
    {
      "schemaVersion": 1,
      "release": {
        "schemaVersion": 1,
        "version": "${finalAttrs.version}",
        "hostProtocolVersion": 5,
        "nodeVersion": "${nodejs_24.version}",
        "pnpmVersion": "${pnpm_11.version}"
      },
      "platform": "linux",
      "arch": "${stdenv.hostPlatform.node.arch}",
      "sharedPackages": [
        {"name":"@deepseek-ai/dsh","version":"${finalAttrs.version}","path":"node_modules/@deepseek-ai/dsh"},
        {"name":"@deepseek-ai/dsh-desktop-host","version":"${finalAttrs.version}","path":"node_modules/@deepseek-ai/dsh-desktop-host"}
      ],
      "files": []
    }
    JSON

    # Minimal primary runtime dir (pnpm present).
    runtime=$out/libexec/dsh-desktop-runtime
    mkdir -p "$runtime/dependencies/pnpm/bin"
    ln -sfn "${pnpm_11}/libexec/pnpm/bin/pnpm.mjs" "$runtime/dependencies/pnpm/bin/pnpm.mjs"
    ln -sfn "${pnpm_11}/libexec/pnpm/bin/pnpm.cjs" "$runtime/dependencies/pnpm/bin/pnpm.cjs" 2>/dev/null || true

    # dev-mode host expects a node-bin launcher next to desktop app
    mkdir -p "$out/libexec/dsh/apps/desktop/scripts/node-bin"
    printf '#!/bin/sh\nexport ELECTRON_RUN_AS_NODE=1\nexec %s --expose-internals "$@"\n' "${nodejs_24}/bin/node" > "$out/libexec/dsh/apps/desktop/scripts/node-bin/node"
    chmod +x "$out/libexec/dsh/apps/desktop/scripts/node-bin/node"

    makeBinaryWrapper ${electron}/bin/electron $out/bin/dsh-desktop \
      --prefix PATH : ${runtimePath} \
      --set-default DSH_DESKTOP_OPEN_DEVTOOLS 0 \
      --set DSH_DESKTOP_PRIMARY_RUNTIME_DIR "$runtime" \
      --set DSH_DESKTOP_DSH_DIR "$project" \
      --set DSH_DESKTOP_PNPM_ENTRY "${pnpm_11}/libexec/pnpm/bin/pnpm.mjs" \
      --add-flags "$out/libexec/dsh/apps/desktop"

    # Optional platform-specific packages leave dangling symlinks.
    while IFS= read -r -d "" l; do [ -e "$l" ] || rm -f "$l"; done < <(find "$out/libexec/dsh/node_modules" "$project/node_modules" -type l -print0)

    runHook postInstall
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "deepseek-harness";
      desktopName = "DeepSeek Harness";
      comment = "AI agent harness (desktop)";
      exec = "dsh-desktop %U";
      icon = "utilities-terminal";
      categories = [
        "Development"
        "Utility"
      ];
      terminal = false;
    })
  ];

  doInstallCheck = true;
  preFixup = ''
    while IFS= read -r -d "" l; do [ -e "$l" ] || rm -f "$l"; done < <(find "$out/libexec/dsh/node_modules" -type l -print0)
  '';

  installCheckPhase = ''
    export HOME=$TMPDIR
    $out/bin/dsh --version
  '';

  passthru = {
    updateScript = nix-update-script {
      # TODO: Drop after 1.0
      extraArgs = [
        "--version"
        "unstable"
      ];
    };
    tests = {
      version = testers.testVersion { package = finalAttrs.finalPackage; };
      web-boot =
        runCommand "deepseek-harness-web-boot"
          {
            nativeBuildInputs = [
              curl
              finalAttrs.finalPackage
            ];
          }
          ''
            export HOME=$TMPDIR
            dsh --profile web --no-open --port 0 >server.log 2>&1 &
            pid=$!
            trap 'kill $pid 2>/dev/null || true' EXIT
            for i in $(seq 1 30); do
              if launch_url=$(grep -o 'http://127.0.0.1:[0-9]\+/?token=[^[:space:]]*' server.log); then
                break
              fi
              sleep 1
            done
            if [ -z "''${launch_url:-}" ]; then
              echo "dsh web profile failed to print the authenticated launch URL" >&2
              cat server.log >&2
              exit 1
            fi
            echo "✓ Found launch URL on server logs ($launch_url)"
            curl --fail --silent --show-error --location -c cookies.txt "$launch_url" | grep -q '<!doctype html>'
            touch $out
          '';
    };
  };

  meta = {
    description = "AI agent harness with a plugin-based architecture";
    longDescription = ''
      DeepSeek Harness (dsh) is a self-hosted AI agent harness built around a
      plugin architecture — "Everything is a Plugin". It ships a CLI and a web
      UI and is extended through workspace plugins.
    '';
    homepage = "https://github.com/deepseek-ai/deepseek-harness";
    license = lib.licenses.mit;
    mainProgram = "dsh";
    platforms = [
      "aarch64-linux"
      "x86_64-linux"
    ];
    maintainers = with lib.maintainers; [
      Dietr1ch
      tlvince
    ];
  };
})
