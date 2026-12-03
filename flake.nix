{
  description = "A very basic flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    # k8s-node-1's OS is pinned to the nixpkgs it was deployed with. Its k3s comes from
    # `nixpkgs-k3s` instead, by explicit minor version (k3s_1_xx) in hosts/k8s-node-1, so updating
    # the lock only moves it to a newer patch release. It's a separate input from `nixpkgs` so k3s
    # patches can be taken without moving home-pc and hel-1 too. See the cluster README
    # in ~/src/k8s.
    nixpkgs-k8s-node-1.url = "github:nixos/nixpkgs/1306659b587dc277866c7b69eb97e5f07864d8c4";
    nixpkgs-k3s.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    # Decrypts secrets/ at activation. See .sops.yaml for which keys can read what.
    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";
    # Disk layouts for VMs installed with nixos-anywhere. See modules/proxmox-vm.nix.
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-k8s-node-1,
      home-manager,
      sops-nix,
      ...
    }@inputs:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      nixosConfigurations.home-pc = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          ./hosts/home-pc
          ./modules/common.nix
          ./modules/borg-backup.nix
          sops-nix.nixosModules.sops
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;

            home-manager.users = {
              david = import ./home/david;
            };
          }
        ];
      };
      nixosConfigurations.hel-1 = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          ./hosts/hel-1
          ./modules/common.nix
        ];
      };
      nixosConfigurations.k8s-node-1 = nixpkgs-k8s-node-1.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          # No autoUpgrade here: each deploy restarts k3s, so it's upgraded by hand (see the cluster
          # README in ~/src/k8s).
          ./hosts/k8s-node-1
          ./modules/common.nix
        ];
      };
      nixosConfigurations.nfs-1 = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          # No autoUpgrade: deployed from home-pc with `nixos-rebuild --target-host`, and a reboot
          # would take Music Assistant's library away from k8s-node-1 mid-stream.
          ./hosts/nfs-1
          ./modules/common.nix
          ./modules/proxmox-vm.nix
          ./modules/borg-backup.nix
          sops-nix.nixosModules.sops
        ];
      };
    };
}
