<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: GPL-3.0-or-later
-->

# scrollreversed

Darwin daemon reversing mouse or trackpad scrolling

System Settings applies natural scrolling to the mouse and the trackpad alike.
`scrollreversed` reverses one of the two, so they scroll in opposite
directions.  It can also turn off scroll acceleration for mouse wheels, as
[DiscreteScroll](https://github.com/emreyolcu/discrete-scroll) does, so that
every wheel step scrolls the same number of lines.

It runs as a launchd agent with a Quartz event tap.  The tap looks up the
device behind each scroll event in the I/O Registry and classifies it as
System Settings does, so a Magic Mouse counts as a mouse.  Events from unknown
senders are classified by gesture phase.  For the selected device, every delta
in the event is negated, including the one in the embedded HID event that
WebKit reads.

With the `lines` key or the `--lines` option set, every scroll event in whole
lines, which wheels send, gets that many lines in its line, fixed-point, and
point deltas before any reversal.  Trackpads and the Magic Mouse scroll
continuously and keep their acceleration.

## Building

`nix build` builds the binary and manual pages, cross-compiling for Apple
silicon on GNU/Linux.  CI uploads both builds as artifacts, which unpack to the
same layout as `result`.

In `nix develop`, `cargo build --target aarch64-apple-darwin` also works on
GNU/Linux, and `cargo xtask man` renders the manual pages into `target/man`.

## Installing

```sh
sudo mkdir -p /usr/local/bin
sudo install result/bin/scrollreversed /usr/local/bin/
```

To install the manual pages as well, use GNU Stow instead:

```sh
sudo mkdir -p /usr/local/stow/scrollreversed
sudo cp -R result/bin result/share /usr/local/stow/scrollreversed/
sudo stow -d /usr/local/stow scrollreversed
```

Then load the launchd agent:

```sh
cp launchd/io.yiyuzhou.scrollreversed.plist ~/Library/LaunchAgents/
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/io.yiyuzhou.scrollreversed.plist
```

On first start, allow `scrollreversed` under System Settings > Privacy &
Security > Accessibility.  The agent restarts once allowed and logs to
`/tmp/scrollreversed.log`.

The permission belongs to the binary's signature, which changes with the
binary.  After an upgrade, remove `scrollreversed` from the Accessibility list,
run `launchctl kickstart -k gui/$(id -u)/io.yiyuzhou.scrollreversed`, and allow
it again.

Reversal is relative to the direction that System Settings gives every device,
and `scrollreversed` reverses the trackpad by default.  Turn natural scrolling
off under System Settings > Trackpad or Mouse, which share the setting, for a
natural trackpad and a traditional mouse.  The `device` key of
scrollreversed(5) selects other devices.

## Uninstalling

```sh
launchctl bootout gui/$(id -u)/io.yiyuzhou.scrollreversed
rm ~/Library/LaunchAgents/io.yiyuzhou.scrollreversed.plist
sudo rm /usr/local/bin/scrollreversed
```

With Stow, run `sudo stow -D -d /usr/local/stow scrollreversed` in place of the
last command.

## nix-darwin

The module `darwinModules.default` of the flake runs `scrollreversed` as a
launchd agent of `system.primaryUser`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    scrollreversed = {
      url = "github:yzhou216/scrollreversed";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nix-darwin, scrollreversed, ... }:
    {
      darwinConfigurations.mac = nix-darwin.lib.darwinSystem {
        modules = [
          scrollreversed.darwinModules.default
          {
            nixpkgs.hostPlatform = "aarch64-darwin";
            system = {
              primaryUser = "alice";
              stateVersion = 6;
            };
            services.scrollreversed = {
              enable = true;
              settings = {
                device = "trackpad";
                lines = 3;
              };
            };
          }
        ];
      };
    };
}
```

The settings take the keys of scrollreversed(5), and a misspelled key or a bad
value fails to evaluate.  The agent reads them from a file in the store, never
from `~/Library/Application Support/scrollreversed/config.toml`, and restarts
on the next switch after a change.  The module also installs the package, for
its manual pages.

Reversal is relative to the direction that System Settings gives every device,
so the module turns natural scrolling off, which an installation by hand
leaves to System Settings, and `device` selects the devices that scroll
naturally: `"trackpad"`, the default, gives a natural trackpad and a
traditional mouse, `"mouse"` the reverse, and `"all"` both natural, while
disabling the module leaves both traditional.  Setting
`system.defaults.NSGlobalDomain."com.apple.swipescrolldirection"` to `false`
agrees with the module, and setting it to `true` fails to evaluate.

The agent has the label of `launchd/io.yiyuzhou.scrollreversed.plist`, so the
first switch replaces an agent installed from it.  Then remove
`/usr/local/bin/scrollreversed` and its entry under Accessibility.

macOS grants Accessibility access to a binary by its path and code signature,
so every new store path of the package, as after an update of Nixpkgs or of
this flake, is a new program to it.  After a switch to one, the agent asks for
access again and waits; allow it under System Settings > Privacy & Security >
Accessibility, and it starts reversing without a restart by hand.  Remove the
entries of earlier store paths there.

## Usage

See scrollreversed(1) and scrollreversed(5).

## License

scrollreversed is free software: you can redistribute it and/or modify it
under the terms of the GNU General Public License as published by the Free
Software Foundation, either version 3 of the License, or any later version.

This program is distributed in the hope that it will be useful, but WITHOUT
ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
FOR A PARTICULAR PURPOSE.  See the GNU General Public License for more details.

You should have received a copy of the GNU General Public License along with
this program.  If not, see <https://www.gnu.org/licenses/>.
