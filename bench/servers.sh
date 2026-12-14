# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Sourced by the other scripts: the servers, how to fetch the latest release
# of each, and the command line that serves a directory on 127.0.0.1.

# Default order of the servers
servers=(
  static-web-server miniserve dufs ferron simple-http-server
  nano-web www pingap pingclair
)

# Repository and release asset of each server, the GNU/Linux build where a
# release has one and the musl build otherwise
declare -A repos=(
  [static-web-server]=static-web-server/static-web-server
  [miniserve]=svenstaro/miniserve
  [dufs]=sigoden/dufs
  [ferron]=ferronweb/ferron
  [simple-http-server]=TheWaWaR/simple-http-server
  [nano-web]=radiosilence/nano-web
  [www]=nbari/www
  [pingap]=vicanso/pingap
  [pingclair]=dorianverlaine/pingclair
)
declare -A patterns=(
  [static-web-server]='*-x86_64-unknown-linux-gnu.tar.gz'
  [miniserve]='*-x86_64-unknown-linux-gnu'
  [dufs]='*-x86_64-unknown-linux-musl.tar.gz'
  [ferron]='*-x86_64-unknown-linux-gnu.zip'
  [simple-http-server]='x86_64-unknown-linux-musl-simple-http-server'
  [nano-web]='nano-web-linux-amd64-gnu'
  [www]='*-x86_64-unknown-linux-gnu.tar.gz'
  [pingap]='pingap-linux-gnu-x86.tar.gz'
  [pingclair]='pingclair-linux-x86_64.tar.gz'
)

# fetch NAME DIR: downloads the latest release of NAME, unpacks its program
# to DIR/NAME, and prints the release tag and asset name
fetch() {
  local name=$1 dir=$2 repo=${repos[$1]} tag asset
  local dl=$dir/download-$name
  tag=$(gh release view --repo "$repo" --json tagName --jq .tagName)
  rm --recursive --force "$dl"
  gh release download "$tag" --repo "$repo" --pattern "${patterns[$name]}" --dir "$dl"
  asset=$(ls "$dl")
  case $asset in
    *.tar.gz)
      tar --extract --file="$dl/$asset" --directory="$dl"
      ;;
    *.zip)
      unzip -q -o "$dl/$asset" -d "$dl"
      ;;
  esac
  # Program inside the archive, or the asset itself
  local prog
  prog=$(find "$dl" -type f \( -name "$name" -o -name "$asset" -o -name 'pingap-linux-*' \) \
    ! -name '*.tar.gz' ! -name '*.zip' -print -quit)
  install --mode=755 "$prog" "$dir/$name"
  rm --recursive --force "$dl"
  printf '%s\t%s\n' "$tag" "$asset"
}

# command_for NAME DIR ROOT PORT: sets the array cmd to the command line that
# serves ROOT on 127.0.0.1:PORT with the program in DIR, with directory
# indexes and without per-request logging
command_for() {
  local name=$1 dir=$2 root=$3 port=$4
  case $name in
    static-web-server)
      # Logs only errors by default
      cmd=("$dir/$name" --host 127.0.0.1 --port "$port" --root "$root")
      ;;
    miniserve)
      # Logs requests only with --verbose
      cmd=("$dir/$name" --interfaces 127.0.0.1 --port "$port" --index index.html "$root")
      ;;
    dufs)
      # Logs every request unless the log format is empty
      cmd=("$dir/$name" --bind 127.0.0.1 --port "$port" --render-index --log-format '' "$root")
      ;;
    ferron)
      cmd=("$dir/$name" serve --listen-ip 127.0.0.1 --port "$port" --root "$root" --log off)
      ;;
    simple-http-server)
      # Logs every request unless silent
      cmd=("$dir/$name" --ip 127.0.0.1 --port "$port" --index --silent "$root")
      ;;
    nano-web)
      # Has no option for the address and listens on every interface
      cmd=("$dir/$name" serve "$root" --port "$port" --log-level warn)
      ;;
    www)
      # -p, -q, and -r have no long form
      cmd=("$dir/$name" --bind 127.0.0.1 -p "$port" -q -r "$root")
      ;;
    pingap)
      local conf=$dir/pingap-$port.toml
      cat >"$conf" <<EOF
[basic]
pid_file = "$dir/pingap-$port.pid"
log_level = "WARN"

[servers.web]
addr = "127.0.0.1:$port"
locations = ["site"]

[locations.site]
path = "/"
plugins = ["site"]

# Streams files in chunks of 4 KB by default, which cuts the throughput
# for large files to a fifth; 64 KB is the value of its own example
[plugins.site]
category = "directory"
path = "$(realpath "$root")"
chunk_size = "64kb"
EOF
      cmd=("$dir/$name" --conf "$conf")
      ;;
    pingclair)
      # Logs requests only with --access-log
      cmd=("$dir/$name" file-server --listen "127.0.0.1:$port" --root "$root")
      ;;
    *)
      echo "unknown server: $name" >&2
      return 1
      ;;
  esac
}
