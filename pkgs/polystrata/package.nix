{
  lib,
  python3,
  fetchFromGitHub,
  stdenv,
  zlib,
  openssl,
  curl,
  libglvnd,
  glib,
  cudaPackages_13_0,
  uv,
}:

let
  version = "0.2.20-poly.12";

  # Python-окружение для чата и CLI (polystrata/polystrata-cli): ядро из
  # terminal/requirements.txt + монитор (rich, textual) + structured API
  # (jsonschema) + TLS (certifi, truststore). Транзитивные nix подтянет сам.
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
  # недостающие библиотеки — libcublas.so.13 и libcudart.so.13. В обычном установе
  # их кладёт pip в .venv; здесь — из nixpkgs, как запасной путь (venv с колёсами
  # setup.py ставит сам и они приоритетнее). libcuda.so.1 — из драйвера.
  cudaLibs = lib.makeLibraryPath [
    cudaPackages_13_0.libcublas
    cudaPackages_13_0.cuda_cudart
  ];

  # Runtime-libs: libstdc++ (движку нужно >= GCC 12), zlib и прочие.
  runtimeLibs = lib.makeLibraryPath [
    stdenv.cc.cc.lib
    zlib
    openssl
    curl
    libglvnd
    glib
  ];

  # Общая обстановка для всех трёх точек входа. Встраивается в каждую обёртку
  # напрямую (nix-интерполяцией): CUDA-библиотеки движка, драйвер, XDG-каталоги
  # (компоненты-движки, данные/discovery).
  commonEnv = ''
    export LD_LIBRARY_PATH="/run/opengl-driver/lib:${cudaLibs}:${runtimeLibs}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    export STRATA_COMPONENTS_DIR="''${STRATA_COMPONENTS_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/polystrata/components}"
    # Where setup.py (normal mode) writes run configs: ROOT of the writable tree.
    # The CLI (launch/models/doctor) looks for configs in STRATA_INSTALL_DIR —
    # it must be the same folder, otherwise the installed model won't be visible.
    export STRATA_INSTALL_DIR="''${STRATA_INSTALL_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/polystrata/app/terminal}"
    export STRATA_DATA_DIR="''${STRATA_DATA_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/polystrata}"
    export PYTHONNOUSERSITE=1
    # NixOS: у Python (в т.ч. uv-managed) нет зашитого пути CA-корней —
    # urllib/certifi иначе падают с CERTIFICATE_VERIFY_FAILED.
    if [ -f /etc/ssl/certs/ca-certificates.crt ]; then export SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt; fi
    if [ -d /etc/ssl/certs ]; then export SSL_CERT_DIR=/etc/ssl/certs; fi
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

  dontBuild = true;
  dontConfigure = true;

  # python3 — для патч-скрипта installPhase
  nativeBuildInputs = [ python3 ];

  installPhase = ''
    runHook preInstall

    app=$out/share/polystrata
    mkdir -p $app $out/bin $out/libexec

    # Терминал (Python) и полное дерево engine/: setup.py считает source_hash()
    # по файлам движка (CMakeLists.txt, cmake, src, include, third_party/ggml,
    # third_party/strata-ggml, tools/vision, third_party/stb) и по отпечатку
    # находит готовый strata-poly на GitHub Releases — компиляция не нужна.
    cp -a terminal $app/terminal
    cp -a engine $app/engine
    cp -a docs README.md LICENSE $app/ 2>/dev/null || true

    # Апстрим-баг poly.12 (в main на 11.12.2026 не исправлен): каталог launch не
    # включает QWEN4_FAMILIES — setup ставит qwen4, а polystrata-cli launch его
    # не видит. Патч добавляет qwen4 в каталог: слияние семейств (catalog.py),
    # таблицы own-path (strata_mcp.py: own_families/own_size_names/sizes_of/sizes)
    # и строку размера модели (own_size — у qwen4 размеры уже с download_gb/ram_gb).
    # Ассерты: если апстрим поменяет строку — сборка упадёт, а не сломается молча.
    python3 - "$app" <<'PYEOF'
import pathlib, sys

app = pathlib.Path(sys.argv[1])

def patch(rel, pairs):
    p = app / rel
    s = p.read_text(encoding="utf-8")
    for old, new in pairs:
        n = s.count(old)
        assert n == 1, rel + ": expected 1 occurrence, got " + str(n) + ": " + repr(old[:70])
        s = s.replace(old, new)
    p.write_text(s, encoding="utf-8")

Q4_OF  = ' or (getattr(self.setup_module(), "QWEN4_FAMILIES", None) or {}).get(family)'
Q4_OF2 = ' or (getattr(s, "QWEN4_FAMILIES", None) or {}).get(family)'

patch("terminal/strata_cli/launch/catalog.py", [
    ('for tbl in ("OWN_PATH_FAMILIES", "HY4_FAMILIES"):',
     'for tbl in ("OWN_PATH_FAMILIES", "HY4_FAMILIES", "QWEN4_FAMILIES"):'),
])

qwen4_families_entry = (
    '        for f, d in (getattr(s, "QWEN4_FAMILIES", None) or {}).items():'
    '   # nixpkgs: Qwen4-35B-A3B в каталоге launch\n'
    '            out[f] = {"title": d["title"], "about": d.get("about"), "tag": d["tag"],'
    ' "license": d.get("license"),\n'
    '                      "vision": bool(d.get("vision", True)), "own_path": True}\n'
)

qwen4_own_size = (
    '        q4 = (getattr(self.setup_module(), "QWEN4_FAMILIES", None) or {}).get(family) if not d else None\n'
    '        if q4 is not None:                             # nixpkgs: Qwen4-35B-A3B (strata-poly)\n'
    '            m = q4.get("models", {}).get(model)\n'
    '            if m is None:\n'
    '                return None\n'
    '            return {"about": m.get("about", ""), "download_gb": m.get("download_gb"),'
    ' "ram_gb": m.get("ram_gb"),\n'
    '                    "arena_gb": m.get("arena_gb"), "vision": bool(q4.get("vision", True)),\n'
    '                    "engine": OWN_PATH_ENGINE, "families": (family,), "context_fit": None,\n'
    '                    "ple_gb": m.get("ple_gb"), "dense_gb": m.get("dense_gb"),'
    ' "vram_beside_gb": m.get("vram_beside_gb")}\n'
)

hy4_anchor = '        if self.hy4_visible():                          # Tencent Hy4-Flash (setup.py HY4_FAMILIES): its own engine program; listed once there is a source or the files are here'
own_size_anchor = (
    '        if not d and family in (getattr(self.setup_module(), "HY4_FAMILIES", None) or {}):\n'
    '            return self.hy4_size(family, model)\n'
)

patch("terminal/tools/strata_mcp.py", [
    # own_size_names: имена размеров own-path семейств
    ('for table in ("OWN_PATH_FAMILIES", "HY4_FAMILIES"):',
     'for table in ("OWN_PATH_FAMILIES", "HY4_FAMILIES", "QWEN4_FAMILIES"):'),
    # sizes_of: размеры семейства
    ('        own = (getattr(self.setup_module(), "OWN_PATH_FAMILIES", None) or {}).get(family) or (getattr(self.setup_module(), "HY4_FAMILIES", None) or {}).get(family)\n',
     '        own = (getattr(self.setup_module(), "OWN_PATH_FAMILIES", None) or {}).get(family) or (getattr(self.setup_module(), "HY4_FAMILIES", None) or {}).get(family)' + Q4_OF + '\n'),
    # sizes: таблица размеров own-path семейства
    ('            fam = (getattr(s, "OWN_PATH_FAMILIES", None) or {}).get(family) or (getattr(s, "HY4_FAMILIES", None) or {}).get(family)\n',
     '            fam = (getattr(s, "OWN_PATH_FAMILIES", None) or {}).get(family) or (getattr(s, "HY4_FAMILIES", None) or {}).get(family)' + Q4_OF2 + '\n'),
    # own_families: запись семейства qwen4 в таблицу
    (hy4_anchor, qwen4_families_entry + hy4_anchor),
    # own_size: строка размера qwen4
    (own_size_anchor, own_size_anchor + qwen4_own_size),
])

import py_compile
for rel in ("terminal/strata_cli/launch/catalog.py", "terminal/tools/strata_mcp.py"):
    py_compile.compile(str(app / rel), doraise=True)
print("patch ok")
PYEOF

    find $app -name __pycache__ -type d -exec rm -rf {} + 2>/dev/null || true
    find $app -name '*.pyc' -delete 2>/dev/null || true
    rm -rf $app/terminal/.venv

    # poly-bootstrap: синхронизирует store-дерево в writable ~/.local/share/polystrata/app.
    # Нужно потому, что setup.py и strata_mcp.py пишут/резолвят рядом с собой
    # (engine-poly/, run-конфиги, .venv), а ROOT у них = Path(__file__).resolve()
    # — симлинк уходит в read-only store (баг Gemma-4: mkdir engine-poly в /nix/store).
    # Поэтому terminal/ копируется РЕАЛЬНЫМИ файлами (26 МБ, один раз на версию
    # пакета — метка .polystrata-store); данные пользователя (.venv, engine-poly/,
    # strata-*.json, run-*.sh) в store отсутствуют и сохраняются. engine/ остаётся
    # симлинками (только чтение — source_hash() находит по нему готовый strata-poly).
    # Печать: путь к writable terminal/.
    # Тело и терминатор heredoc — в колонке 0: nix не деиндентит строку (общий
    # отступ 0), shell найдёт свой терминатор.
cat > $out/libexec/poly-bootstrap <<'BOOTSTRAP'
#!/bin/sh
set -e
store="$1"
app="''${XDG_DATA_HOME:-$HOME/.local/share}/polystrata/app"
mkdir -p "$app/terminal" "$app/engine"
stamp="$app/terminal/.polystrata-store"
if [ ! -f "$stamp" ] || [ "$(cat "$stamp")" != "$store" ]; then
  # Миграция со старой раскладки (симлинки + read-only копии скриптов):
  # снимаем симлинки и файлы, которые cp не перезапишет (444). Каталог
  # пользователя (engine-poly/, .venv, run-конфиги) в store отсутствует —
  # сохраняется как есть.
  for e in "$store/terminal/"*; do
    d="$app/terminal/''${e##*/}"
    if [ -L "$d" ] || [ -f "$d" ]; then rm -f "$d"; fi
  done
  cp -a "$store/terminal/." "$app/terminal/"
  chmod -R u+w "$app/terminal"
  printf '%s\n' "$store" > "$stamp"
fi
for e in "$store/engine/"*; do ln -sfn "$e" "$app/engine/''${e##*/}"; done
printf '%s\n' "$app/terminal"
BOOTSTRAP
    chmod +x $out/libexec/poly-bootstrap

    # Три точки входа. Heredoc'ы quoted ('WRAP'): сборочный shell ничего не
    # раскрывает, а значение commonEnv подставляется nix-интерполяцией заранее.
    # Плейсхолдеры __OUT__/__PYTHON__/__UV__ заменяет sed в конце.
    #
    # polystrata — чат с установленной моделью, --list-models, benchmark.
    cat > $out/bin/polystrata <<'WRAP'
#!/bin/sh
set -e
term="$(__OUT__/libexec/poly-bootstrap __OUT__/share/polystrata)"
cd "$term" || exit 1
${commonEnv}
exec __PYTHON__ "$term/polystrata.py" "$@"
WRAP

    # polystrata-cli — strata.py: serve/doctor/components/models/runtime/bench.
    cat > $out/bin/polystrata-cli <<'WRAP'
#!/bin/sh
set -e
term="$(__OUT__/libexec/poly-bootstrap __OUT__/share/polystrata)"
cd "$term" || exit 1
${commonEnv}
exec __PYTHON__ "$term/strata.py" "$@"
WRAP

    # polystrata-setup — полный установщик (движок + модель + запуск).
    # Официальный nix-путь из docs/SOURCE_INSTALL.md: venv через uv
    # (uv venv --managed-python --seed --python 3.12), затем setup.py в нём.
    # Все записи (engine-poly/, run-конфиги, .venv, PolyStrata-data) уходят
    # в writable-дерево, не в store.
    cat > $out/bin/polystrata-setup <<'WRAP'
#!/bin/sh
set -e
term="$(__OUT__/libexec/poly-bootstrap __OUT__/share/polystrata)"
cd "$term" || exit 1
venv="$term/.venv"
if [ ! -x "$venv/bin/python" ]; then
  echo "Создаю Python-окружение .venv (первый раз: uv скачает CPython 3.12)..."
  __UV__ venv --managed-python --seed --python 3.12 "$venv" || { echo "Не удалось создать .venv"; exit 1; }
fi
${commonEnv}
exec "$venv/bin/python" "$term/setup.py" "$@"
WRAP

    chmod +x $out/bin/polystrata $out/bin/polystrata-cli $out/bin/polystrata-setup

    # Подставить реальные пути в обёртки (__OUT__/__PYTHON__/__UV__).
    for f in $out/bin/polystrata $out/bin/polystrata-cli $out/bin/polystrata-setup; do
      sed -i "s|__OUT__|$out|g; s|__PYTHON__|${pythonEnv}/bin/python|g; s|__UV__|${lib.getExe uv}|g" "$f"
    done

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
