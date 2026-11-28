# OSNAP7: the ASAP7 PDK for Xschem and ngspice (https://github.com/sunezh/OSNAP7).
#
# Used only when a project selects ASAP7: PDK=asap7 in project.cfg at the project root, or
# `./env.sh <type> asap7`. Returns OSNAP7's PDK tree (its nix/pdk.nix):
#   <tree>/asap7/libs.tech/xschem   symbols, corner block, example testbenches
#   <tree>/asap7/libs.tech/ngspice  the device models (prebuilt; about 200 KB)
# shell.nix then sets PDK_ROOT=<tree>, PDK=asap7 and ASAP7_MODELS.
#
# To update OSNAP7: set `version` to a newer release tag, then set `sha256` to the output of
#   nix-prefetch-url --unpack https://github.com/sunezh/OSNAP7/archive/refs/tags/<tag>.tar.gz
#
# To try a local OSNAP7 checkout instead of the release (OSNAP7 development):
#   nix-shell .flows/env/shell.nix --argstr pdk asap7 --argstr osnap7 /path/to/OSNAP7
{ pkgs, src ? "" }:
let
  version = "v0.2.1";
  osnap7 =
    if src != "" then
      /. + src
    else
      builtins.fetchTarball {
        url = "https://github.com/sunezh/OSNAP7/archive/refs/tags/${version}.tar.gz";
        sha256 = "1a2r75y4h574lgvx14zy6478np8fpm4kj40647snwq2byn4hmqhk";
      };
in
import (osnap7 + "/nix/pdk.nix") {
  inherit pkgs;
  system = pkgs.stdenv.hostPlatform.system;
}
