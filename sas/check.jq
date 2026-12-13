# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Reads the output of `nix derivation show` and reports, for each derivation
# with structured attributes, the same classes as scan.nix, one line each:
# drv path, name, class, attribute, detail.  Class SA marks every structured
# derivation, so that an empty result shows up in the counts.
def flagish:
  test("(Flags|FLAGS|flags|Args|ARGS|args|Opts|OPTS|opts|Options|options|Params|params|Parameters|parameters|Array)$");
def short: if length > 300 then .[0:300] + "..." else . end | gsub("\n"; "\\n") | gsub("\t"; "\\t");

(if has("derivations") then .derivations else . end)
| to_entries[]
| .key as $drv
| (.value.structuredAttrs // (.value.env.__json // empty | fromjson)) as $a
| ($a | to_entries) as $all
| [$all[] | select(.value | type == "string")] as $strs
| ($a.env // {}) as $env
| (
    ["SA", "", ""],
    ($all[] | select(.value | type == "array") | .key as $k | .value as $v
      | (
          ($v[] | select(type == "string") | select(test("\\s")) | ["C1", $k, short]),
          (if ($k | flagish) then ($v[] | select(type == "string") | select(test("[\"'$`]")) | ["Q", $k, short]) else empty end),
          (if (($v | length) > 1 or $k == "outputs")
           then ($strs[] | select(.value | test("\\$\\{?" + $k + "([^A-Za-z0-9_\\[]|$)")) | ["C4", $k, .key])
           else empty end),
          (if any($v[]; type == "array") then ["NESTED", $k, ""] else empty end)
        )),
    ($all[] | select(.key | test("^[A-Z][A-Z0-9_]*$")) | select(.key as $k | $env | has($k) | not)
      | select(.value | type != "object")
      | ["C3", .key, (if (.value | type) == "array" then "[list]" else (.value | tostring | short) end)])
  )
| [$drv, ($a.name // ""), .[0], .[1], .[2]]
| @tsv
