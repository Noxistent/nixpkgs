# Crabcode — AI coding-агент в терминале на чистом Rust (ratatui + crossterm).
# Позиционируется автором как «OpenCode, но в чистом Rust»: те же темы,
# хоткеи/UX, models.dev, markdown-агенты, скиллы, MCP.
# https://github.com/Blankeos/crabcode
#
# Нюансы сборки:
# - build.rs встраивает ассеты remote-client (web-UI для режима `serve`/remote)
#   через include_bytes!, но remote-client/dist не закоммичен (собирается
#   bun'ом из TS/Vike-проекта). Чтобы не тянуть Node/bun в сборку, кладём
#   минимальную HTML-заглушку: TUI/CLI/MCP/ACP работают полностью, а remote-
#   режим отдаёт страницу-объяснение вместо настоящего веб-клиента.
#   Если понадобится настоящий web-UI — собрать dist отдельным buildNpmPackage
#   и подложить его сюда вместо заглушки.
# - rusqlite с фичей "bundled": в nix-сборках хук nixpkgs
#   (cargo-setup-hook.sh) выставляет LIBSQLITE3_SYS_USE_PKG_CONFIG=1 и
#   RUSTONIG_SYSTEM_LIBONIG=1 — bundled-компиляция C-либ отключается,
#   поэтому системные sqlite/oniguruma/openssl объявлены в buildInputs;
# - native-tls (tokio-tungstenite, reqwest из rmcp) → openssl в buildInputs.
{ lib
, rustPlatform
, fetchFromGitHub
, pkg-config
, openssl
, oniguruma
, sqlite
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "crabcode";
  version = "0.0.14";

  # Локальный патч: обход дерева автокомплита раньше прорезал только .git,
  # а watcher.ignore лишь скрывал результат обхода — запуск из $HOME индексировал
  # весь дом (кэши, node_modules, nix-symlinks) и ел ~100% CPU.
  # Патч прорезает тяжёлые директории и симлинки прямо в обходе (как в opencode).
  patches = [ ./fix-home-indexing.patch ];

  src = fetchFromGitHub {
    owner = "Blankeos";
    repo = "crabcode";
    tag = "v${finalAttrs.version}";
    hash = "sha256-CQ1gp3fh1/wNBIYZYxglSVPVRPM2cuuUi5zG5TSMezI=";
  };

  cargoHash = "sha256-vCONPTi+csgveOsTMbbOZiw6zOQBDfbEWyF14LEgr7c=";

  # Тесты при упаковке не гоняем.
  doCheck = false;

  nativeBuildInputs = [
    pkg-config
  ];

  buildInputs = [
    openssl    # native-tls: openssl-sys (OPENSSL_NO_VENDOR=1 в хуке nixpkgs)
    oniguruma  # syntect/two-face ("syntect-default-onig"): onig_sys ищет
               # системную либу через pkg-config (RUSTONIG_SYSTEM_LIBONIG=1)
    sqlite     # rusqlite "bundled" в nix-сборках не работает: хук nixpkgs
               # выставляет LIBSQLITE3_SYS_USE_PKG_CONFIG=1, и libsqlite3-sys
               # линкуется против системной libsqlite3 через pkg-config
  ];

  preBuild = ''
    # build.rs требует remote-client/dist/client/index.html (include_bytes!).
    # Дист собирается bun'ом (gitignore) — подсовываем заглушку, чтобы TUI/CLI
    # собирались без JS-стек. Remote-режим будет отдавать эту страницу.
    mkdir -p remote-client/dist/client
    cat > remote-client/dist/client/index.html <<'EOF'
    <!doctype html>
    <html lang="en">
    <head>
      <meta charset="utf-8">
      <title>crabcode remote client</title>
      <style>body{font-family:system-ui,sans-serif;background:#111;color:#eee;
        display:grid;place-items:center;min-height:100vh;margin:0}
        main{max-width:40rem;padding:2rem;line-height:1.6}
        code{background:#222;padding:.15rem .4rem;border-radius:4px}</style>
    </head>
    <body>
      <main>
        <h1>🦀 crabcode</h1>
        <p>This build does not bundle the remote web client
        (<code>remote-client/dist</code> is built with bun/vike and was not
        included in the Nix package).</p>
        <p>The terminal agent itself works normally: run <code>crabcode</code>
        in your project directory.</p>
      </main>
    </body>
    </html>
    EOF
  '';

  meta = with lib; {
    description = "AI coding-агент в терминале на чистом Rust (рататуй), альтернатива opencode";
    longDescription = ''
      Crabcode — быстрый TUI-агент для «агентной инженерии» на чистом Rust:
      ratatui + crossterm, мгновенный запуск, мультисессии, скиллы, MCP,
      ACP-интеграция с редакторами, метрики TPS/TTFT. Понимает темы, UX и
      конфиги opencode. Провайдеры: OpenAI (API+OAuth), xAI/Grok, opencode
      zen/go, Ollama и любые OpenAI-совместимые эндпоинты.
    '';
    homepage = "https://github.com/Blankeos/crabcode";
    downloadPage = "https://github.com/Blankeos/crabcode/releases";
    changelog = "https://github.com/Blankeos/crabcode/blob/main/CHANGELOG.md";
    license = licenses.mit;
    mainProgram = "crabcode";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with sourceTypes; [ fromSource ];
  };
})
