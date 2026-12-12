# docforge-mcp — MCP-сервер для полного цикла работы с офисными документами:
# создание, чтение, редактирование и конвертация DOCX/XLSX/PPTX/PDF/EML.
# 39 тулзов: create_word_from_markdown, create_excel_from_markdown,
# create_powerpoint_presentation, create_pdf, read_document, docs-редактор,
# таблицы, слайды, шаблоны (mustache с if/each), merge, PDF→текст и т.д.
# https://github.com/filhocf/docforge-mcp
#
# Нюансы сборки:
# - build-backend — hatchling (pyproject.toml);
# - дефолтные шаблоны (default_templates/*.docx|pptx|html) в wheel не входят,
#   а template_utils.py ищет их в <каталог пакета>/default_templates
#   (BASE_DIR = docforge/) или /app/default_templates — поэтому шаблоны
#   кладутся рядом с модулем в postInstall;
# - fastmcp в nixpkgs (3.4.7) собран с mcp 2.3.0, но fastmcp-slim 3.4.7
#   требует mcp<2 (импорт McpError, в mcp 2.x переименован в MCPError) —
#   поэтому fastmcp-slim помечен broken. Берём mcp 1.30.0 с PyPI и
#   overridden-ем fastmcp-slim/fastmcp: флаг broken снимается автоматически
#   (mcp.version < 2), конфликт исчезает;
# - остальные зависимости — из nixpkgs python-packages (версии совпадают
#   с пинами проекта: python-docx==1.2.0, python-pptx==1.0.2).
{ lib
, python3Packages
, fetchPypi
}:

let
  # mcp 1.x для fastmcp-slim 3.4.7 (nixpkgs: mcp 2.3.0 несовместим).
  mcp1 = python3Packages.buildPythonPackage rec {
    pname = "mcp";
    version = "1.30.0";

    format = "pyproject";

    src = fetchPypi {
      inherit pname version;
      hash = "sha256-RFQUYl/OXClfqlBbsRus7OZhq29AKNV8k121eCC3o+Q=";
    };

    nativeBuildInputs = with python3Packages; [
      hatchling
      uv-dynamic-versioning
    ];

    propagatedBuildInputs = with python3Packages; [
      anyio
      cryptography # pyjwt[crypto]
      httpx
      httpx-sse
      jsonschema
      pydantic
      pydantic-settings
      pyjwt
      python-multipart
      sse-starlette
      starlette
      typing-extensions
      typing-inspection
      uvicorn
    ];

    doCheck = false;

    pythonImportsCheck = [ "mcp" ];
  };

  # override снимает meta.broken у fastmcp-slim (проверяет mcp.version < 2).
  # doCheck=false у fastmcp: 1 из 5788 тестов падает от версии authlib в
  # окружении (test_oauth_proxy_storage, ключ 'issuer') — на работу сервера
  # не влияет.
  fastmcp-slim = python3Packages.fastmcp-slim.override { mcp = mcp1; };
  fastmcp = (python3Packages.fastmcp.override { inherit fastmcp-slim; })
    .overridePythonAttrs (old: { doCheck = false; });
in
python3Packages.buildPythonPackage (finalAttrs: {
  pname = "docforge-mcp";
  version = "0.2.1";

  format = "pyproject";

  src = fetchPypi {
    pname = "docforge_mcp";
    inherit (finalAttrs) version;
    hash = "sha256-DCTb5SYCul4Db4ezoKaKXbZkN4InFAM14a5xpSLiz0o=";
  };

  nativeBuildInputs = with python3Packages; [
    hatchling
  ];

  propagatedBuildInputs = with python3Packages; [
    beautifulsoup4
    defusedxml
    fastmcp
    fpdf2
    markdown
    openpyxl
    pydantic
    pypdf
    pystache
    python-docx
    python-dotenv
    python-pptx
    pyyaml
    requests
  ];

  doCheck = false;

  postInstall = ''
    # Шаблоны в wheel не попали, а код ищет их в <пакет>/default_templates.
    local sp="$out/${python3Packages.python.sitePackages}"
    mkdir -p "$sp/docforge/default_templates"
    cp -r default_templates/. "$sp/docforge/default_templates/"
  '';

  pythonImportsCheck = [ "docforge" ];

  meta = with lib; {
    description = "MCP-сервер: создание, чтение, редактирование и конвертация офисных документов (DOCX/XLSX/PPTX/PDF/EML)";
    longDescription = ''
      39 инструментов MCP для полного жизненного цикла документов:
      создание Word/Excel/PowerPoint/PDF из markdown и JSON (живые
      формулы в xlsx), чтение docx/xlsx/pptx/pdf, поточечное
      редактирование, шаблоны mustache с условиями и циклами, слияние
      документов, EML-черновики, XML. Работает по stdio (и streamable-http),
      все вычисления локальные.
    '';
    homepage = "https://github.com/filhocf/docforge-mcp";
    changelog = "https://github.com/filhocf/docforge-mcp/blob/main/CHANGELOG.md";
    license = licenses.mit;
    mainProgram = "docforge-mcp";
    platforms = platforms.linux;
    sourceProvenance = with sourceTypes; [ fromSource ];
  };
})
