# Rustidian — нативный Markdown-блокнот для Linux (Rust + egui, без Electron).
# Открывает vault'ы формата Obsidian как есть: обычные .md-файлы, wiki-ссылки,
# backlinks, граф, daily notes, таблицы, Excalidraw, Mermaid, LaTeX.
# https://github.com/MasihMoafi/rustidian
#
# Нюансы сборки:
# - epaint/egui подменяются path-патчами из vendor/ (см. [patch.crates-io]
#   в Cargo.toml репозитория), остальные крейты грузятся с crates.io;
# - build.rs собирает зашитый emoji-шрифт из частей assets/fonts/
#   (обычные файлы в репо, не LFS — попадают в fetchFromGitHub-архив);
# - wayland-client с фичей "system" линкуется против системной libwayland,
#   поэтому wayland/x11-библиотеки в buildInputs, а в рантайме они
#   прописаны через LD_LIBRARY_PATH в обёртке.
{ lib
, rustPlatform
, fetchFromGitHub
, pkg-config
, makeWrapper
, makeDesktopItem
, wayland
, libx11
, libxcursor
, libxrandr
, libxi
, libglvnd
, libxkbcommon
}:

let
  desktopItem = makeDesktopItem {
    name = "rustidian";
    desktopName = "Rustidian";
    genericName = "Markdown notebook";
    comment = "Нативный Markdown-блокнот: ваши файлы, без аккаунта";
    exec = "rustidian %F";
    icon = "rustidian";
    categories = [ "TextEditor" ];
    keywords = [ "markdown" "notes" "obsidian" "zettelkasten" ];
  };
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "rustidian";
  version = "0.1.10";

  src = fetchFromGitHub {
    owner = "MasihMoafi";
    repo = "rustidian";
    tag = "v${finalAttrs.version}";
    hash = "sha256-DEzvbx/CGystqUPV85IWxsPNNdR0jGMZIn/7+yrgUUI=";
  };

  cargoHash = "sha256-wRB3dryD6Jy2gd3MgA1XqY07fZDaOTzaqaWrpCD16fw=";

  # Тесты при упаковке не гоняем — только сборка бинарника.
  doCheck = false;

  nativeBuildInputs = [
    pkg-config
    makeWrapper
  ];

  buildInputs = [
    wayland     # "system"-фича wayland-client: линковка против системной libwayland
    libx11
    libxcursor
    libxrandr
    libxi
    libglvnd    # OpenGL для glow-рендера
    libxkbcommon # xkbcommon-dl грузит libxkbcommon(.so и -x11.so) через dlopen в рантайме:
                # без неё wayland-бэкенд паникует XKBNotFound, x11-бэкенд — "Library could not be loaded"
  ];

  # Системные библиотеки подтягиваем в рантайме обёрткой (rustc сам rpath не пишет).
  postFixup = ''
    wrapProgram $out/bin/${finalAttrs.pname} \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath finalAttrs.buildInputs}
  '';

  postInstall = ''
    install -Dm444 docs/brand/rustidian.png \
      $out/share/icons/hicolor/512x512/apps/${finalAttrs.pname}.png

    install -Dm444 ${desktopItem}/share/applications/rustidian.desktop \
      $out/share/applications/rustidian.desktop

    # Демо-vault для первого запуска: vaults.rs ищет его как
    # <exe>/../share/rustidian/demo-vault и копирует в app data.
    mkdir -p $out/share/rustidian
    cp -r demo-vault $out/share/rustidian/
  '';

  meta = with lib; {
    description = "Нативный Markdown-блокнот для Linux на Rust/egui, открывает vault'ы формата Obsidian";
    longDescription = ''
      Rustidian — локальный first-редактор заметок без Electron: интерфейс рисуется
      самим приложением (egui), поэтому одинаково выглядит в любом WM.
      Открывает vault'ы Obsidian как есть (обычная папка .md-файлов).
    '';
    homepage = "https://github.com/MasihMoafi/rustidian";
    downloadPage = "https://github.com/MasihMoafi/rustidian/releases";
    changelog = "https://github.com/MasihMoafi/rustidian/releases/tag/v${finalAttrs.version}";
    license = licenses.mit;
    mainProgram = "rustidian";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with sourceTypes; [ fromSource ];
  };
})
