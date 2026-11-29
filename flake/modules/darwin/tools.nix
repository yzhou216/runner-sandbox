{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    coreutils
    ffmpeg

    # NixOS
    #nixos-facter

    # typesetting
    #lilypond-unstable-with-fonts
  ];
}
