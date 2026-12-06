# asr-mixed-mcp — локальный ASR MCP-сервер (faster-whisper) + batch-режим.
#
# Python-окружение строится при ПЕРВОМ ЗАПУСКЕ (uv → ~/.cache/asr-local/venv),
# как в оригинальном flake.nix репозитория: ML-зависимости проще тянуть
# с PyPI, чем упаковывать в них.
{ lib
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
  # Нативные библиотеки, нужные faster-whisper / PyAV в рантайме.
  libPath = lib.makeLibraryPath [
    stdenv.cc.cc.lib
    zlib
  ];

  src = fetchFromGitHub {
    owner = "Noxistent";
    repo = "asr-mixed-mcp";
    rev = "1680a84ea50cd0bd4327629825b4c4930a85fc8a5c2e78f6bdde66cd6c738f75";
    hash = "sha256-RsDVwKFsUvHWPE5iWS9GtGYCXIcZj6jz/otK71x+bpo=";
  };

  # Обёртка: при первом запуске собирает venv, потом исполняет python-файл.
  mkWrapper = name: pyFile: writeShellScriptBin name ''
set -euo pipefail
VENV="''${XDG_CACHE_HOME:-$HOME/.cache}/asr-local/venv"
PYBIN="${python312}/bin/python"
DEPS=(faster-whisper==1.2.1 av==18.1.1 mcp==2.3.0)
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

  server = mkWrapper "asr-local-server" "server.py";
  batch = mkWrapper "asr-local-batch" "asr_batch.py";
in
symlinkJoin {
  name = "asr-local";
  paths = [ server batch ];

  passthru = {
    inherit src;
  };

  meta = {
    description = "Local ASR MCP server (faster-whisper) with batch mode";
    homepage = "https://github.com/Noxistent/asr-mixed-mcp";
    license = lib.licenses.gpl3Plus;
    mainProgram = "asr-local-server";
    platforms = lib.platforms.linux;
  };
}