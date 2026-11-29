{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    # Lisp
    racket

    # Java
    temurin-bin # OpenJDK
  ];
}
