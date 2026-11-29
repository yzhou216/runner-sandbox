{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    emacs-macport
    neovim
  ];

  services.emacs.package = pkgs.emacs-macport;
}
