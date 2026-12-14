# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Website of the Mutopia Project flake at flake, a flake reference such as
# git+file:///path/to/checkout.  It is the packages.default of the flake
# with the LilyPond log and the metadata of every piece installed in logs/
# and meta/ beside the website, for diagnosis.
{
  flake,
  system ? builtins.currentSystem,
}:
(builtins.getFlake flake).packages.${system}.default.overrideAttrs (old: {
  postInstall = (old.postInstall or "") + ''
    cp -r build/logs "$out/logs"
    cp -r build/meta "$out/meta"
  '';
})
