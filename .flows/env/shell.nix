{
  type ? "mixed",
  # The PDK: sky130A or asap7. Empty: a `PDK=<name>` line in project.cfg at the project
  # root, else sky130A. ./env.sh passes its second argument here.
  pdk ? "",
  # OSNAP7 development only: a local OSNAP7 checkout to use instead of the pinned release.
  osnap7 ? "",
  pkgs ?
    import (builtins.fetchTarball "https://github.com/NixOS/nixpkgs/archive/nixos-25.11.tar.gz")
      { },
}:
let
  # Everything the template needs that nixpkgs does not carry, prebuilt and cached:
  # cktimg and spicerack (built there because nothing else caches them) plus VLSI netgen
  # (re-exported from nix-eda — `pkgs.netgen` is an unrelated 3D mesh generator).
  # Run `cachix use omarsiwy` first, or these compile locally.
  eda = builtins.getFlake "github:OmarSiwy/EDA-Packaged";
  analog = import ./Analog.nix { inherit pkgs eda; };
  digital = import ./Digital.nix { inherit pkgs; };

  useAnalog = type == "analog" || type == "mixed";
  useDigital = type == "digital" || type == "mixed";

  # === PDK selection ===
  # The pdk argument, else the first `PDK=<name>` line of project.cfg, else sky130A.
  # ASAP7 (from OSNAP7, see osnap7.nix) is for schematics and simulation only.
  inherit (pkgs) lib;
  projectCfg = ../../project.cfg;
  cfgMatch = lib.findFirst (m: m != null) null (
    map (line: builtins.match "[[:space:]]*PDK[[:space:]]*=[[:space:]]*([^[:space:]#]+).*" line) (
      lib.splitString "\n" (builtins.readFile projectCfg)
    )
  );
  cfgPdk = if builtins.pathExists projectCfg && cfgMatch != null then builtins.head cfgMatch else "";
  pdkName =
    if pdk != "" then
      pdk
    else if cfgPdk != "" then
      cfgPdk
    else
      "sky130A";
  useAsap7 = pdkName == "asap7";
  # Evaluated, and OSNAP7 fetched, only when the project uses ASAP7.
  osnap7Pdk = import ./osnap7.nix {
    inherit pkgs;
    src = osnap7;
  };
  # Shell-hook additions for ASAP7. They are appended to existing lines below and are empty
  # for sky130, so a sky130 shell is exactly the shell it was before ASAP7 support.
  asap7Hook = lib.optionalString useAsap7 ''

    # === ASAP7 (OSNAP7) ===
    # Only after volare: volare installs into $PDK_ROOT, and the cleanup above deletes
    # ~/.volare when $PDK_ROOT/$PDK is missing. sky130 stays installed; re-enter the shell
    # without asap7 to switch back.
    export PDK_ROOT="${osnap7Pdk}"
    export PDK="asap7"
    export ASAP7_MODELS="$PDK_ROOT/asap7/libs.tech/ngspice"'';
  asap7Summary =
    lib.optionalString useAsap7 ''

      echo "  - ASAP7 models: $ASAP7_MODELS (OSNAP7: schematics and simulation only, no layout)"''
    + lib.optionalString (useAsap7 && type == "mixed") ''

      echo ""
      echo "⚠️  ASAP7 in a mixed project: the digital targets (OpenLane, cocotb) need sky130."
      echo "   For digital work, re-enter with: ./env.sh mixed sky130A"'';

  commonPackages = with pkgs; [
    # Builds
    gnumake
    git
    gh
    python312
    ccache

    # C compilation dependencies
    gcc
    clang
    llvmPackages.libclang
    libffi.dev
    fftw

    # Python deps
    python312Packages.pip
    python312Packages.numpy
    python312Packages.setuptools
    python312Packages.wheel

    # Graphics/GUI support
    xorg.libX11
    xorg.libXpm
    xorg.libXt
    cairo
    xterm
    xorg.fontutil
    xorg.fontmiscmisc
    xorg.fontcursormisc
    dejavu_fonts
    liberation_ttf
    inkscape
    vim

    # Viewing docs locally
    bun
  ];

in
assert lib.assertMsg (builtins.elem pdkName [
  "sky130A"
  "asap7"
]) "PDK must be sky130A or asap7 (./env.sh's second argument, or PDK= in project.cfg), not '${pdkName}'";
assert lib.assertMsg (
  !(useAsap7 && type == "digital")
) "ASAP7 has no digital flow (no OpenLane support, no standard cells): a digital project needs sky130A";
pkgs.mkShell {
  name = "eda-env";

  buildInputs =
    commonPackages
    ++ (if useAnalog then analog.packages else [ ])
    ++ (if useDigital then digital.packages else [ ]);

  env = {
    NIX_ENFORCE_PURITY = "0";
  };

  shellHook = ''
    export PROJECT_ROOT="$(pwd)"

    # === Environment Variables Setup ===
    export CC="ccache gcc"
    export CXX="ccache g++"
    export CCACHE_DIR="$PROJECT_ROOT/.tools/ccache"

    # === Fonts ===
    # GUI tools find fonts through fontconfig. The Docker image (nixos/nix, used on macOS)
    # has no /etc/fonts, so Xschem prints "Fontconfig error" and finds no fonts there:
    # point fontconfig at the fonts above. Systems with their own fontconfig setup keep it.
    if [ -z "$FONTCONFIG_FILE" ] && [ ! -e /etc/fonts/fonts.conf ]; then
      export FONTCONFIG_FILE="${pkgs.makeFontsConf { fontDirectories = [ pkgs.dejavu_fonts pkgs.liberation_ttf ]; }}"
    fi

    # === PDK Configuration ===
    export PDK="sky130A"
    export PDK_VERSION="fa87f8f4bbcc7255b6f0c0fb506960f531ae2392"
    export PDK_ROOT="$HOME/.volare"

    # === Python Dependencies Installation ===
    export VENV_DIR="$PROJECT_ROOT/.venv"
    if [ -z "$VIRTUAL_ENV" ] || [ "$VIRTUAL_ENV" != "$VENV_DIR" ]; then
      if [ ! -d "$VENV_DIR" ]; then
        echo "Creating Python virtual environment..."
        python3 -m venv "$VENV_DIR"
      fi
      source "$VENV_DIR/bin/activate"
    fi

    # === PDK SETUP WITH VOLARE ===
    pip install --upgrade pip==24.2 setuptools==75.1.0 wheel==0.44.0 >/dev/null 2>&1
    pip install volare==0.20.6  >/dev/null 2>&1 || true

    if [ -d "$PDK_ROOT/volare/sky130/versions" ]; then
      echo "Cleaning up old PDK versions (keeping $PDK_VERSION)..."
      cd "$PDK_ROOT/volare/sky130/versions"
      find . -maxdepth 1 -mindepth 1 -type d ! -name "$PDK_VERSION" -exec echo "  Removing old version: {}" \; -exec rm -rf {} \;
      if [ ! -d "$PDK_ROOT/$PDK" ]; then
        echo "  Removing potentially invalid cache link: ~/.volare"
        rm -rf "$HOME/.volare"
      fi
      cd "$PROJECT_ROOT"
    fi

    # Enable the PDK with volare
    volare enable --pdk sky130 "$PDK_VERSION"${asap7Hook}

    # === Mode Specific Hooks ===
    ${if useAnalog then analog.shellHook else ""}
    ${if useDigital then digital.shellHook else ""}

    echo "=== EDA Environment ==="
    echo "Mode: ${type}"
    echo ""
    echo "System tools available:"
    echo "  - Python: $(python --version)"

    if [ "${type}" = "analog" ] || [ "${type}" = "mixed" ]; then
      echo "  - xschem: $(xschem --version 2>/dev/null | head -n 1 || echo 'custom build')"
      echo "  - magic: $(magic --version 2>/dev/null || echo 'from nixpkgs')"
      echo "  - cktimg-json: $(command -v cktimg-json >/dev/null && echo ok || echo 'not found')"
      echo "  - spicerack: $(python -c 'import spicerack' 2>/dev/null && echo ok || echo 'not found')"
    fi

    if [ "${type}" = "digital" ] || [ "${type}" = "mixed" ]; then
      echo "  - yosys: $(yosys -V 2>/dev/null | head -1 || echo 'not found')"
      echo "  - verilator: $(verilator --version 2>/dev/null | head -1 || echo 'not found')"
      echo "  - openroad: $(openroad -version 2>/dev/null | head -1 || echo 'not found')"
      echo "  - openlane: $(openlane --version 2>/dev/null || echo 'not found')"
    fi

    echo "  - PDK: $PDK in $PDK_ROOT"${asap7Summary}
    echo ""
  '';
}
