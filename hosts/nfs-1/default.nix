{ config, pkgs, ... }:

let
  # Owns everything under the exports. Clients are squashed to it (all_squash below), so files
  # written over NFS get the same owner whatever uid the client used. Music Assistant's container
  # runs as root, for example.
  mediaUid = 2000;
  mediaGid = 2000;

  # LAN addresses of the clients. They're DHCP leases, so they need reservations in UniFi for the
  # exports to keep matching.
  k8sNode1 = "192.168.100.20";
  homePc = "192.168.100.10";

  squash = "all_squash,anonuid=${toString mediaUid},anongid=${toString mediaGid}";
  exportOptions = "rw,sync,no_subtree_check,${squash}";
  # For clients that only read, like the apps on k8s-node-1 serving a library.
  readOnlyOptions = "ro,sync,no_subtree_check,${squash}";
in
{
  imports = [
    ./hardware-configuration.nix
  ];

  networking.hostName = "nfs-1";
  # 2049: NFSv4. v3 is off below, so rpcbind/mountd/statd ports aren't needed.
  networking.firewall.allowedTCPPorts = [ 2049 ];

  # The exports live on the VM's second disk (scsi1), outside disko, so reinstalling the OS
  # doesn't touch them. It's formatted by hand, once, after the first install:
  #
  #   mkfs.ext4 -L data /dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1
  #   systemctl start srv-nfs.mount
  #   mkdir /srv/nfs/music /srv/nfs/books /srv/nfs/files
  #   chown 2000:2000 /srv/nfs/music /srv/nfs/books /srv/nfs/files
  #   systemctl start nfs-server
  #
  # nofail keeps the VM booting (and reachable over SSH) if the disk goes missing; nfs-server
  # requires the mount below, so it won't serve the empty directory underneath instead.
  fileSystems."/srv/nfs" = {
    device = "/dev/disk/by-label/data";
    fsType = "ext4";
    options = [ "nofail" ];
  };

  users.groups.media.gid = mediaGid;
  users.users.media = {
    isSystemUser = true;
    uid = mediaUid;
    group = "media";
  };

  services.nfs.server = {
    enable = true;
    # music: Music Assistant's library, mounted by its pod on k8s-node-1.
    # books: Kavita's library, read-only for its pod on k8s-node-1.
    # files: general household file sharing, served by copyparty on k8s-node-1.
    # home-pc mounts them all read-write.
    exports = ''
      /srv/nfs/music  ${k8sNode1}(${exportOptions}) ${homePc}(${exportOptions})
      /srv/nfs/books  ${k8sNode1}(${readOnlyOptions}) ${homePc}(${exportOptions})
      /srv/nfs/files  ${k8sNode1}(${exportOptions}) ${homePc}(${exportOptions})
    '';
  };

  services.nfs.settings.nfsd = {
    vers3 = false;
    udp = false;
  };

  systemd.services.nfs-server.unitConfig.RequiresMountsFor = [ "/srv/nfs" ];

  # Decrypted with this host's own age key, which isn't in git. On a reinstall, copy it from
  # 1Password to this path before the first rebuild, or the backup job can't read its secrets.
  sops = {
    defaultSopsFile = ../../secrets/nfs-1.yaml;
    age.keyFile = "/var/lib/sops-nix/key.txt";
    age.sshKeyPaths = [ ];
    gnupg.sshKeyPaths = [ ];
  };

  # Nightly Borg backup of the exports (modules/borg-backup.nix).
  homelab.borgBackup = {
    enable = true;
    subaccount = "u511894-sub1";
    paths = [ "/srv/nfs" ];
    exclude = [ "/srv/nfs/lost+found" ];
  };
  # Don't back up an empty directory if the data disk isn't mounted.
  systemd.services.borgbackup-job-storagebox.unitConfig.RequiresMountsFor = [ "/srv/nfs" ];

  system.stateVersion = "26.11";
}
