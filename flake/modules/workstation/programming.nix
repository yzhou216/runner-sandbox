{
  pkgs,
  ...
}:
{
  environment.systemPackages = with pkgs; [
    # syntax highlighting (for less)
    source-highlight

    # source code tagging
    universal-ctags
    cscope

    # toolchain
    gcc
    gdb
    gnumake
    cmake
    libtool

    # C
    libclang
    bear

    # Bash
    bash-language-server
    shfmt

    # Rust
    rustup
    bacon
    dioxus-cli

    # Go
    go
    gopls
    delve
    gofumpt
    golines

    # Lisp
    guile
    # akkuPackages.scheme-langserver # broken
    sbcl
    steel

    # Python
    rustpython
    uv
    pylyzer
    python3.pkgs.debugpy

    # Haskell
    ihaskell # bin/ghci
    haskellPackages.stack
    haskellPackages.haskell-language-server

    # Java
    (jdt-language-server.override { jdk25 = jdk25_headless; }) # On a JDK without AWT

    # WWW
    vscode-langservers-extracted

    # SQL
    sqlite-interactive
    sqls

    # Markdown
    glow
    marksman

    # Nix
    nil
    nixfmt
    devenv
    nix-init

    # LLMs
    opencode
    claude-code
  ];
}
