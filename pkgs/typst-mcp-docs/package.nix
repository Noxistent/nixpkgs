# typst-mcp-docs — MCP server providing Typst documentation (search, browse, read)
# https://github.com/FujishigeTemma/typst-mcp
# Provides tools: typst_search, typst_browse, typst_read
# Does NOT compile Typst documents — only serves official documentation.
{ lib
, python3Packages
, fetchFromGitHub
}:

let
  version = "0.13.1";
  rev = "cd4db8ff21b29c56846528bc161e8d3a112b81ed";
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
    mcp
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