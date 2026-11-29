{ lib, pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    # Neovim without wl-clipboard, the clipboard tool of Wayland
    (lib.lowPrio (neovim.overrideAttrs { waylandSupport = false; }))
  ];

  # Emacs daemon from master without a graphical toolkit
  services.emacs.package = lib.mkDefault pkgs.emacs-git-nox;

  nixpkgs.overlays = [
    (import (
      builtins.fetchTarball {
        url = "https://github.com/nix-community/emacs-overlay/archive/master.tar.gz";
      }
    ))

    (final: prev: {
      emacs-git = prev.emacs-git.overrideAttrs (
        _: prevAttrs: {
          src = builtins.fetchGit {
            url = "https://github.com/emacsmirror/emacs.git";
            ref = "master";
          };

          # Keep RET from being refilled away by `refill-mode' in Org
          patches = (prevAttrs.patches or [ ]) ++ [ ./emacs-refill-newline.patch ];
        }
      );

      /*
        The emacs-git-nox of emacs-overlay derives from its own emacs-git
        rather than from the one above, so it would miss the source and
        the patch that the one above adds.  Apply the overrides that it
        uses, which drop the graphical toolkit, to the emacs-git above
        instead.
      */
      emacs-git-nox =
        (final.emacs-git.override {
          withNS = false;
          withX = false;
          withGTK3 = false;
          withWebP = false;
        }).overrideAttrs
          (prevAttrs: {
            name = "${prevAttrs.name}-nox";
          });
    })
  ];
}
