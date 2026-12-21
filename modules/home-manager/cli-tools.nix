{
  config,
  pkgs,
  ...
}: {
  imports = [./git.nix];

  home.packages = with pkgs; [
    git
    gh
    fastfetch
    htop
    btop
    traceroute
    wget
    docker
    dysk
  ];

  programs.btop = {
    enable = true;
    settings = {
      color_theme = "stylix";
    };
  };
}
