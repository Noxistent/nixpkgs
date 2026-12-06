{
  lib,
  python3,
  makeWrapper,
  fetchFromGitHub,
  stdenv,
  zlib,
  openssl,
  curl,
  libglvnd,
  glib,
}:

let
  version = "0.2.28";

  # Python-окружение: прямые зависимости (транзитивные nix подтянет сам).
  # Повторяет набор из оригинальной сборки strata-terminal.
  pythonEnv = python3.withPackages (ps: with ps; [
    # runtime (requirements.txt)
    numpy
    jinja2
    regex
    pyyaml
    tqdm
    requests
    pillow
    psutil
    zstandard
    # server / API / TUI / TLS
    httpx
    aiohttp
    textual
    rich
    cryptography
    pyopenssl
    truststore
  ]);

  # Runtime-libs для предсобранных CUDA-движков (как в оригинале).
  runtimeLibs = lib.makeLibraryPath [
    stdenv.cc.cc.lib
    zlib
    openssl
    curl
    libglvnd
    glib
  ];
in
stdenv.mkDerivation {
  pname = "strata-terminal";
  inherit version;

  src = fetchFromGitHub {
    owner = "Niko1221";
    repo = "Strata";
    tag = "v${version}";
    hash = "sha256-0X94bRnm2u/CIrDXGJoCuWJQqWCAlrHiUMyR97yHFgI=";
  };

  nativeBuildInputs = [ makeWrapper ];

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall

    app=$out/share/strata
    mkdir -p $app/terminal $app/engine/third_party $out/bin

    # Код терминала (read-only app code)
    cp -a terminal/strata.py terminal/strata_cli terminal/strata_control terminal/serve \
      terminal/setup.py terminal/requirements.txt terminal/requirements-build.txt \
      terminal/requirements-monitor.txt terminal/requirements-nvfp4-local.txt \
      terminal/ref terminal/data terminal/tools terminal/bin $app/terminal/
    cp -a terminal/conftest.py $app/terminal/ || true
    if [ -d terminal/docs ]; then cp -a terminal/docs $app/terminal/docs; fi

    # vendored gguf-py (ожидается по пути engine_src()/third_party/strata-gguf-py)
    cp -a engine/third_party/strata-gguf-py $app/engine/third_party/
    # Минимальный маркер engine, чтобы setup.py engine_src() резолвилась в engine/
    cat > $app/engine/CMakeLists.txt <<'CMAKE'
cmake_minimum_required(VERSION 3.18)
project(strata VERSION ${version} LANGUAGES C CXX)
CMAKE

    # Документация, на которую ссылается CLI/help
    mkdir -p $app/terminal/docs-root
    cp -a docs $app/docs || true
    cp -a README.md LICENSE $app/ || true

    echo "${version}" > $app/terminal/VERSION

    # Вычистить артефакты, которые не должны попасть в store
    find $app -name __pycache__ -type d -exec rm -rf {} + 2>/dev/null || true
    find $app -name '*.pyc' -delete 2>/dev/null || true
    rm -f $app/terminal/run-*.sh $app/terminal/strata-*.json $app/terminal/strata-*.log 2>/dev/null || true

    # Основной CLI
    makeWrapper ${pythonEnv}/bin/python $out/bin/strata \
      --add-flags "$app/terminal/strata.py" \
      --run 'export STRATA_COMPONENTS_DIR="''${STRATA_COMPONENTS_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/strata/components}"' \
      --run 'export STRATA_INSTALL_DIR="''${STRATA_INSTALL_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/strata/install}"' \
      --run 'export STRATA_DATA_DIR="''${STRATA_DATA_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/strata}"' \
      --prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib:${runtimeLibs}" \
      --set PYTHONNOUSERSITE "1"

    # Обёртка для setup.py (совместимость с setup.sh)
    makeWrapper ${pythonEnv}/bin/python $out/bin/strata-setup \
      --add-flags "$app/terminal/setup.py" \
      --run "cd $app/terminal" \
      --run 'export STRATA_COMPONENTS_DIR="''${STRATA_COMPONENTS_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/strata/components}"' \
      --run 'export STRATA_INSTALL_DIR="''${STRATA_INSTALL_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/strata/install}"' \
      --run 'export STRATA_DATA_DIR="''${STRATA_DATA_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/strata}"' \
      --prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib:${runtimeLibs}" \
      --set PYTHONNOUSERSITE "1"

    runHook postInstall
  '';

  meta = with lib; {
    description = "Strata — локальный inference engine для запуска ИИ-моделей (terminal/CLI)";
    homepage = "https://github.com/Niko1221/Strata";
    changelog = "https://github.com/Niko1221/Strata/releases/tag/v${version}";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "strata";
  };
}
