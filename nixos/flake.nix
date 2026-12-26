{
  description = "ardnas NixOS configuration";

  inputs.nixpkgs.url =
    "github:NixOS/nixpkgs/nixos-26.05";

  inputs.sops-nix = {
    url = "github:Mic92/sops-nix/d5abe5e53200ad48254e8e6bd95e6cef94e66577";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  inputs.disko = {
    url = "git+https://github.com/nix-community/disko.git?ref=refs/tags/latest";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, disko, sops-nix }: {
    nixosConfigurations.ardnas = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";

      modules = [
        ./configuration.nix
        sops-nix.nixosModules.sops
        disko.nixosModules.disko
      ];
    };

    packages.x86_64-linux.ugreen-leds =
      self.nixosConfigurations.ardnas.config.boot.kernelPackages.callPackage
      ./ugreen-leds/package.nix
      { };

    packages.x86_64-linux.ugreen-leds-activity =
      nixpkgs.legacyPackages.x86_64-linux.callPackage
      ./ugreen-leds/activity-package.nix
      { };
  };
}
