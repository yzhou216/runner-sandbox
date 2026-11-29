{ lib, pkgs, ... }:
{
  programs.htop = {
    enable = true;
    settings.show_program_path = false;
  };

  environment.systemPackages = with pkgs; [
    # FFmpeg without ffplay, which needs SDL
    (lib.lowPrio ffmpeg-headless)

    # NixOS
    nixos-facter
  ];
}
