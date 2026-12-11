# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# cc-switch-cli of the given Nixpkgs tree without its three darwin test skips.
# The patch of upstream PR 611 is fetched again with the correct hash, since the
# hash in nixpkgs PR 598884 (e99fd9c) does not match.  Variant "fixed" adds the
# upstream fixes for the three tests as fetchpatch2 patches; variant
# "skips-removed" adds nothing.
{
  nixpkgs,
  variant,
  system ? builtins.currentSystem,
}:
let
  pkgs = import nixpkgs { inherit system; };
  inherit (pkgs) lib fetchpatch2;
  darwinSkips = [
    "--skip=init_rejects_unsafe_config_dir"
    "--skip=a_publish_that_fails_midway_keeps_its_staged_file_and_rolls_forward_later"
    "--skip=a_publish_that_fails_on_the_first_file_changes_nothing"
  ];
  pr611 = fetchpatch2 {
    name = "cc-switch-cli-anchor-usage-bucket-rows-to-local-day-boundaries.patch";
    url = "https://github.com/SaladDay/cc-switch-cli/commit/85656940f59998adfcc334c4f574a49a0708a119.patch?full_index=1";
    relative = "src-tauri";
    hash = "sha256-izmIyb0nlP6V6+t7rwyJ1k4cn5fFujXhP9ArUgK/Nv0=";
  };
  fixes = [
    (fetchpatch2 {
      name = "cc-switch-cli-report-macos-symlinked-system-dirs.patch";
      url = "https://github.com/SaladDay/cc-switch-cli/commit/cffefd063bbf2e91edb72fef4ac88dd2cbca6edd.patch?full_index=1";
      relative = "src-tauri";
      hash = "sha256-rL3uzSbQOLOYt00JZSkr2NUyqF38XRKFCeb2DZXRuaI=";
    })
    (fetchpatch2 {
      name = "cc-switch-cli-set-immutable-flag-with-chflags.patch";
      url = "https://github.com/SaladDay/cc-switch-cli/commit/a143fb1a949786f77826e888534cf287f08bad51.patch?full_index=1";
      relative = "src-tauri";
      hash = "sha256-46FooC7A50RN9Q8RgtVlc0/KPHbhgif72j5ISbVvLhg=";
    })
  ];
in
assert lib.all (flag: lib.elem flag pkgs.cc-switch-cli.checkFlags) darwinSkips;
assert builtins.length pkgs.cc-switch-cli.patches == 1;
pkgs.cc-switch-cli.overrideAttrs (old: {
  patches = [ pr611 ] ++ lib.optionals (variant == "fixed") fixes;
  checkFlags = lib.subtractLists darwinSkips old.checkFlags;
})
