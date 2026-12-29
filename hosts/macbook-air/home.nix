# Standalone Home Manager for the MacBook Air (aarch64-darwin).
# Apps come from Homebrew (./Brewfile)
# Apply: nix run --inputs-from ~/NixOS-Configuration home-manager -- switch --flake ~/NixOS-Configuration#fpl@macbook-air
{config, ...}: {
  home.username = "fpl";
  home.homeDirectory = "/Users/fpl";
  nixpkgs.config.allowUnfree = true;

  imports = [
    ../../modules/home-manager/zsh.nix
    ../../modules/home-manager/git.nix
    ../../modules/home-manager/homelab.nix
    ../../modules/home-manager/claude-eu.nix
  ];

  programs.zsh.envExtra = ''
    if [ -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]; then
      . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
    fi
  '';

  programs.zsh.profileExtra = ''
    eval "$(/opt/homebrew/bin/brew shellenv)"
  '';

  # Tailscale DNS stays off so the DoH profile (own DNS) works in split mode. macOS needs it
  # on while an exit node is in use, or DNS breaks, so both switch together.
  programs.zsh.initContent = ''
    exit-on() { tailscale set --exit-node="''${1:-connector-aah1}" --accept-dns=true; }
    exit-off() { tailscale set --exit-node= --accept-dns=false; }
  '';

  home.file.".Brewfile".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/NixOS-Configuration/hosts/macbook-air/Brewfile";

  # Plain `home-manager switch` finds this flake (and fpl@macbook-air once HostName is set).
  xdg.configFile."home-manager".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/NixOS-Configuration";

  home.stateVersion = "26.05";
  programs.home-manager.enable = true;
}
