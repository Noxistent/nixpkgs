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
  cudaPackages_13_0,
}:

let
  version = "0.2.20-poly.12";

  # Python-окружение: ядро из terminal/requirements.txt (numpy, jinja2, regex, pyyaml,
  # tqdm, requests, pillow, psutil), терминальный монитор/дашборды (rich, textual),
  # structured-ответы API (jsonschema) и TLS (certifi, truststore). Транзитивные
  # зависимости (markupsafe, urllib3, attrs, ...) nix подтянет сам.
  pythonEnv = python3.withPackages (ps: with ps; [
    numpy
    jinja2
    regex
    pyyaml
    tqdm
    requests
    pillow
    psutil
    rich
    textual
    jsonschema
    certifi
    truststore
  ]);

  # Готовый движок strata-poly собран под CUDA 13: ldd релиза показывает ровно две
  # недостающие библиотеки — libcublas.so.13 и libcudart.so.13 (в обычном установе
  # их кладёт pip в .venv; здесь — из nixpkgs). libcuda.so.1 — из драйвера,
  # libstdc++.so.6 — из runtimeLibs ниже.
  cudaLibs = lib.makeLibraryPath [
    cudaPackages_13_0.libcublas
    cudaPackages_13_0.cuda_cudart
  ];

  # Runtime-libs для предсобранных CUDA-движков (как в пакете strata): libstdc++,
  # zlib и прочие; libcuda.so.1 приходит из /run/opengl-driver/lib.
  runtimeLibs = lib.makeLibraryPath [
    stdenv.cc.cc.lib
    zlib
    openssl
    curl
    libglvnd
    glib
  ];

  # Обёртка CLI: окружение и библиотеки одинаковые для всех трёх точек входа.
  # Директории — в XDG (~/.local/share/polystrata), тот же механизм, что у strata:
  #   STRATA_COMPONENTS_DIR — сюда ставится движок (строчный конфиг ссылается на него как component:...),
  #   STRATA_INSTALL_DIR    — сюда setup пишет run-конфиги и логи,
  #   STRATA_DATA_DIR       — данные/discovery.
  mkWrapper = name: script: ''
    makeWrapper ${pythonEnv}/bin/python $out/bin/${name} \
      --add-flags "$out/share/polystrata/terminal/${script}" \
      --run "cd $out/share/polystrata/terminal" \
      --run 'export STRATA_COMPONENTS_DIR="''${STRATA_COMPONENTS_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/polystrata/components}"' \
      --run 'export STRATA_INSTALL_DIR="''${STRATA_INSTALL_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/polystrata/install}"' \
      --run 'export STRATA_DATA_DIR="''${STRATA_DATA_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/polystrata}"' \
      --prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib:${cudaLibs}:${runtimeLibs}" \
      --set PYTHONNOUSERSITE "1"
  '';
in
stdenv.mkDerivation {
  pname = "polystrata-terminal";
  inherit version;

  src = fetchFromGitHub {
    owner = "simplexai-labs";
    repo = "PolyStrata";
    tag = "v${version}";
    hash = "sha256-z+orfpfV8rhAaoS8mf6bCw3BXh4gMnIUd6FDa3VN8hY=";
  };

  nativeBuildInputs = [ makeWrapper ];

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall

    app=$out/share/polystrata
    mkdir -p $app $out/bin

    # Терминал (Python): polystrata.py (чат/--list-models/benchmark), strata.py
    # (serve/doctor/components/models), setup.py (установщик), serve/ (API-сервер),
    # strata_cli/ и strata_control/ (CLI и рантайм-контроль), tools/ (чат и утилиты).
    cp -a terminal $app/terminal

    # Полное дерево engine/: setup.py считает source_hash() по файлам движка
    # (CMakeLists.txt, cmake, src, include, third_party/ggml, third_party/strata-ggml,
    # tools/vision, third_party/stb) и по этому отпечатку находит готовый strata-poly
    # на GitHub Releases (asset strata-poly-linux-x64-cuda13-<hash>.tar.gz).
    # Без настоящих исходников хеш не совпадёт с релизом и setup полезет компилировать.
    cp -a engine $app/engine

    cp -a docs README.md LICENSE $app/ 2>/dev/null || true

    # Вычистить артефакты, которые не должны попасть в store
    find $app -name __pycache__ -type d -exec rm -rf {} + 2>/dev/null || true
    find $app -name '*.pyc' -delete 2>/dev/null || true
    rm -rf $app/terminal/.venv

    # Три точки входа:
    #   polystrata       — чат с установленной моделью, --list-models, benchmark;
    #   polystrata-setup — установщик (движок + модель, интерактив или --check/--yes);
    #   polystrata-cli   — strata.py: serve/doctor/components/models/runtime/bench.
    ${mkWrapper "polystrata" "polystrata.py"}
    ${mkWrapper "polystrata-setup" "setup.py"}
    ${mkWrapper "polystrata-cli" "strata.py"}

    runHook postInstall
  '';

  meta = with lib; {
    description = "PolyStrata — локальный inference engine для больших MoE-моделей (Qwen4-35B-A3B, Qwen3.6-35B-A3B, LFM2.5 и др.): terminal + setup";
    homepage = "https://github.com/simplexai-labs/PolyStrata";
    changelog = "https://github.com/simplexai-labs/PolyStrata/releases/tag/v${version}";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "polystrata";
  };
}
