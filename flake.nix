{
  description = "Nixos config flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:danth/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixcord.url = "github:kaylorben/nixcord";

    # Homelab access (kubectl, talosctl, ssh, Vault): homeManagerModules.default
    homelab = {
      url = "github:FinnPL/Homelab-Setup?dir=access";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hyprland.url = "github:hyprwm/Hyprland";
    hyprland-plugins = {
      url = "github:hyprwm/Hyprland-Plugins";
      inputs.hyprland.follows = "hyprland";
    };
    quickshell = {
      url = "github:quickshell-mirror/quickshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    wallpapers = {
      url = "path:/usr/share/wallpaper"; # Path to wallpapers directory
      flake = false;
    };
  };

  outputs = {
    self,
    nixpkgs,
    ...
  } @ inputs: let
    themes = import ./modules/nixos/themes/defaults.nix;
    activeTheme = themes.dracula; # Change this to switch themes
    wallpaperPath = "${inputs.wallpapers}/${activeTheme.wallpaper}";

    mkHost = host:
      nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs;};
        modules = [
          ./hosts/${host}/configuration.nix
          inputs.home-manager.nixosModules.default
          inputs.stylix.nixosModules.stylix
          {
            home-manager.sharedModules = [
              inputs.nixcord.homeModules.nixcord
            ];
            # Add quickshell overlay
            nixpkgs.overlays = [
              inputs.quickshell.overlays.default
            ];
          }
        ];
      };
  in {
    theme = builtins.path {
      path = activeTheme.colorScheme;
      name = "base16-theme";
    };
    wallpaperPath = wallpaperPath;
    nixosConfigurations = nixpkgs.lib.genAttrs ["centaur" "orthrus"] mkHost;
    homeConfigurations."fpl@macbook-air" = inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages.aarch64-darwin;
      extraSpecialArgs = {inherit inputs;};
      modules = [./hosts/macbook-air/home.nix];
    };
    formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.alejandra;
  };
}
