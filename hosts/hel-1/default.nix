{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  networking.hostName = "hel-1"; # Define your hostname.

  time.timeZone = "Etc/UTC";

  i18n.defaultLocale = "en_GB.UTF-8";
  console.keyMap = "uk";

  environment.systemPackages = with pkgs; [
    vim
    wget
  ];

  services.openssh.enable = true;

  services.tailscale = {
    enable = true;
    useRoutingFeatures = "server";
  };

  # Hetzner backups are off, so previous generations are the only rollback
  system.autoUpgrade = {
    enable = true;
    flake = "github:davidMuir/flakes#hel-1";
    flags = [ "--print-build-logs" ];
    operation = "switch";
    allowReboot = true;
    rebootWindow = {
      lower = "04:00";
      upper = "06:00";
    };
    dates = "04:00";
    randomizedDelaySec = "30min";
    persistent = true;
  };

  system.stateVersion = "25.05";

}
