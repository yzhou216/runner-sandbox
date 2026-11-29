{ pkgs, lib, ... }:
{
  /*
    The disko image-builder VM builds its initrd from in-tree kernel
    modules only, but nixpkgs ships bcachefs as an out-of-tree module
    (pkgs.linuxPackages.bcachefs).  Merge it into the kernel module
    tree and regenerate modules.dep so the builder's initrd can find
    it.

    The builder only formats the disk and copies the system into it,
    so it boots the default kernel of nixpkgs rather than the release
    candidate in `boot.kernelPackages`, which disko boots by default
    and on which nixpkgs often marks the bcachefs module broken.
  */
  disko.imageBuilder = {
    extraRootModules = [ "bcachefs" ];
    kernelPackages = lib.mkDefault (
      pkgs.linuxPackages
      // {
        kernel = pkgs.linuxPackages.kernel // {
          modules = pkgs.aggregateModules [
            pkgs.linuxPackages.kernel.modules
            pkgs.linuxPackages.bcachefs
          ];
        };
      }
    );
  };
}
