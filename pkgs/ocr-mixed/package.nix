# ocr-mixed-mcp — OCR MCP-сервер (PaddleOCR) с русским/английским профилями
# + batch-режим.
#
# Python-окружение строится при ПЕРВОМ ЗАПУСКЕ (uv → ~/.cache/ocr-mixed/venv),
# как в оригинальном flake.nix репозитория: paddlepaddle тяжёлый и не
# упакован в nixpkgs, проще тянуть с PyPI.
{ lib
, libGL
, glib
, stdenv
, zlib
, fetchFromGitHub
, writeShellScriptBin
, symlinkJoin
, python312
, uv
, ccache
}:

let
  # Нативные библиотеки, нужные PaddleOCR в рантайме.
  libPath = lib.makeLibraryPath [
    libGL
    glib
    stdenv.cc.cc.lib
    zlib
  ];

  src = fetchFromGitHub {
    owner = "Noxistent";
    repo = "ocr-mixed-mcp";
    rev = "ae956974bdc20decbf2841233814531515fbbc85e8f9ac857358d6da2e0f248b";
    hash = "sha256-ViIYGgqts97liZC4TIJtHEmP5Y/w76w1QAy0FEKbEK0=";
  };

  # Обёртка: при первом запуске собирает venv, потом исполняет python-файл.
  mkWrapper = name: pyFile: writeShellScriptBin name ''
set -euo pipefail
VENV="''${XDG_CACHE_HOME:-$HOME/.cache}/ocr-mixed/venv"
PYBIN="${python312}/bin/python"
DEPS=(paddleocr paddlepaddle "mcp<2" pillow)
STAMP="$VENV/.stamp"
WANT="$PYBIN|''${DEPS[*]}"
export PATH="${uv}/bin:${ccache}/bin:${python312}/bin:$PATH"
export LD_LIBRARY_PATH="${libPath}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
if [ ! -x "$VENV/bin/python" ] || [ "$(cat "$STAMP" 2>/dev/null)" != "$WANT" ]; then
  rm -rf "$VENV"
  mkdir -p "$(dirname "$VENV")"
  ${uv}/bin/uv venv --python "$PYBIN" "$VENV"
  ${uv}/bin/uv pip install --python "$VENV/bin/python" "''${DEPS[@]}"
  printf '%s\n' "$WANT" > "$STAMP"
fi
exec "$VENV/bin/python" "${src}/${pyFile}" "$@"
'';

  server = mkWrapper "ocr-mixed-server" "server.py";
  batch = mkWrapper "ocr-mixed-batch" "paddle_batch.py";
in
symlinkJoin {
  name = "ocr-mixed";
  paths = [ server batch ];

  passthru = {
    inherit src;
  };

  meta = {
    description = "OCR MCP server (PaddleOCR) with ru/en profiles";
    homepage = "https://github.com/Noxistent/ocr-mixed-mcp";
    license = lib.licenses.gpl3Plus;
    mainProgram = "ocr-mixed-server";
    platforms = lib.platforms.linux;
  };
}