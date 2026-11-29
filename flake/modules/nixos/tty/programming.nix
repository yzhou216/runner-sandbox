{ lib, pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    # Lisp
    (lib.lowPrio racket-minimal) # Racket without DrRacket

    # Java
    (lib.lowPrio jdk21_headless) # OpenJDK 21 without AWT
  ];
}
