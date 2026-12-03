{ inputs, modulesPath, pkgs, ... }:

# Base for NixOS VMs on Proxmox, installed from home-pc with nixos-anywhere. k8s-node-1 predates
# this and doesn't use it.
#
# VM settings: SeaBIOS (the default), VirtIO SCSI single, QEMU guest agent on, OS disk as scsi0.
# Any data disks go on scsi1 onwards and are left alone by disko.
#
# To install a new host:
#   1. Boot the VM from the NixOS minimal ISO and set a password with `passwd` in its console.
#   2. Add hosts/<name> with a placeholder hardware-configuration.nix containing `{ }`, add it to
#      flake.nix, and `git add` both: the flake can only see tracked files, including the
#      hardware config nixos-anywhere writes back.
#   3. From home-pc:
#        nix run github:nix-community/nixos-anywhere -- \
#          --flake ~/flakes#<name> \
#          --generate-hardware-config nixos-generate-config ~/flakes/hosts/<name>/hardware-configuration.nix \
#          --target-host nixos@<ip>
#      This wipes scsi0. For a host with sops secrets, add `--extra-files <dir>` with its age key
#      at <dir>/var/lib/sops-nix/key.txt.
#   4. `sudo tailscale up --ssh` on the new host, for remote access. Then deploy changes with
#      `nixos-rebuild switch --flake ~/flakes#<name> --target-host <name>.lan --sudo`.
#      Use the .lan name: plain <name> goes over Tailscale SSH, whose check mode waits for a
#      browser login, so a deploy through it hangs.
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    inputs.disko.nixosModules.disko
  ];

  # By Proxmox drive name rather than /dev/sda, which isn't guaranteed to be scsi0 when there's a
  # data disk too. disko adds the BIOS boot partition's disk to GRUB's devices itself.
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi0";
    content = {
      type = "gpt";
      partitions = {
        bios = {
          size = "1M";
          type = "EF02";
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };

  nixpkgs.hostPlatform = "x86_64-linux";

  services.qemuGuest.enable = true;

  time.timeZone = "Europe/London";

  i18n.defaultLocale = "en_GB.UTF-8";

  console.keyMap = "uk";

  users.users.david = {
    isNormalUser = true;
    description = "David Muir";
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ6nzFo+z9m8A6pzc4QLkdivW0KPwDV1G7vsMa+Ngsb7"
    ];
  };

  environment.systemPackages = with pkgs; [
    vim
    git
  ];

  # david has no password here: logins are SSH keys only, and wheel can sudo without one. This
  # also lets `nixos-rebuild --target-host` deploy without prompting.
  security.sudo.wheelNeedsPassword = false;

  services.openssh.enable = true;
  services.openssh.settings.PasswordAuthentication = false;

  services.tailscale = {
    enable = true;
    useRoutingFeatures = "server";
  };

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  # Lets `nixos-rebuild --target-host` copy paths built on home-pc here. david already has sudo,
  # so this doesn't grant anything new.
  nix.settings.trusted-users = [ "david" ];
}
