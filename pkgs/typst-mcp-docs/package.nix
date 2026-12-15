# typst-mcp-docs — MCP server providing Typst documentation (search, browse, read)
# https://github.com/FujishigeTemma/typst-mcp
# Provides tools: typst_search, typst_browse, typst_read
# Does NOT compile Typst documents — only serves official documentation.
# Requires mcp 1.x (nixpkgs has 2.3.0 which has breaking API changes)
{ lib
, python3Packages
, fetchFromGitHub
, fetchPypi
}:

let
  version = "0.13.1";
  rev = "cd4db8ff21b29c56846528bc161e8d3a112b81ed";

  # mcp 1.x for compatibility (nixpkgs has 2.3.0 with breaking API)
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
      cryptography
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
in
python3Packages.buildPythonPackage rec {
  pname = "typst-mcp-docs";
  inherit version;

  format = "pyproject";

  src = fetchFromGitHub {
    owner = "FujishigeTemma";
    repo = "typst-mcp";
    inherit rev;
    hash = "sha256-Mi1nhUWP0QBaNHY5AB9Zw6/j3VNQRsJGwLsjtAeEZHc=";
  };

  nativeBuildInputs = with python3Packages; [ hatchling ];

  propagatedBuildInputs = with python3Packages; [
    click
    mcp1
    starlette
    uvicorn
  ];

  doCheck = false;

  pythonImportsCheck = [ "typst_mcp" ];

  meta = with lib; {
    description = "MCP server for Typst documentation (search, browse, read)";
    longDescription = ''
      Model Context Protocol server that provides access to the official
      Typst documentation. Tools: typst_search, typst_browse, typst_read.
      Does not compile Typst documents — only serves documentation.
    '';
    homepage = "https://github.com/FujishigeTemma/typst-mcp";
    license = licenses.mit;
    mainProgram = "typst-mcp";
    platforms = platforms.linux;
    maintainers = with maintainers; [ ];
  };
}