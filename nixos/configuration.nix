{ config, lib, pkgs, ... }:

{
  imports = [
    ./network-transport.nix
    ./hardware-configuration.nix
    ./disko-config.nix
    ./hdd-disko.nix
    ./samba.nix
    ./ugreen-leds
    ./nfs.nix
  ];

  # Use an alternative mirror in China
  nix.settings.substituters = [
    "https://mirror.sjtu.edu.cn/nix-channels/store?priority=10"
  ];

  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };

  i18n.supportedLocales = [
    "en_US.UTF-8/UTF-8"
  ];
  i18n.defaultLocale = "en_US.UTF-8";

  time.timeZone = "Asia/Singapore";

  environment.systemPackages = with pkgs; [
    vim
    git
    gh
    yazi
    neovim
    curl
    tree-sitter
    ripgrep
    fd
    unzip
    lazygit
    zoxide
    gcc
    eza
    tmux
    direnv
    wget
    smartmontools
    lm_sensors
    i2c-tools
    btop
  ];

  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 10;
  };
  boot.loader.efi.canTouchEfiVariables = true;
  boot.supportedFilesystems = [ "zfs" ];
  boot.zfs.forceImportRoot = false;
  boot.kernelModules = [ "zfs" "i2c-dev"];
  boot.zfs.requestEncryptionCredentials = [ "tank" ];

  networking.hostName = "vault";
  services.networkTransport = {
    enable = false;
    interface = "enp3s0";
    tailscaleProxy.enable = false;
  };
  services.tailscale.extraSetFlags = [
    "--accept-dns=true"
    "--hostname=${config.networking.hostName}"
  ];
  networking.hostId = "62370f7e";
  networking.networkmanager.enable = true;
  networking.firewall.enable = true;
  networking.firewall.trustedInterfaces = [ config.services.tailscale.interfaceName ];

  # NetworkManager starts its own DHCP server for "shared" IPv4 profiles.
  assertions = [
    {
      assertion = lib.all (profile: (profile.ipv4.method or null) != "shared")
        (lib.attrValues config.networking.networkmanager.ensureProfiles.profiles);
      message = "vault is a DHCP client; do not enable NetworkManager IPv4 sharing on the NAS.";
    }
  ];

  programs.zsh = {
    enable = true;
    autosuggestions.enable = true;
    syntaxHighlighting.enable = true;

    ohMyZsh = {
      enable = true;
      theme = "bira";
      plugins = [ "git" "vi-mode" ];

      # Change cursor based on the vim mode you're currently in
      preLoaded = ''
        VI_MODE_SET_CURSOR=true
     '';
    };
  };

  users.users.ardnep = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" ];
    shell = pkgs.zsh;

    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMRSqUFxb23VOEHw8ULJYpTrSAZiSWnfiU/uK7jYb5lm pixel7-termux"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMqdt15kkGLkQ1H26mSVloh8fRz5feegM90U5FApm2IA"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM34h67NEChFTnjwn4YvPNzG6MI7PGu/sVIZFXnDz454"
    ];
  };

  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  services.smartd = {
    enable = true;
    autodetect = true;
  };

  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

  systemd.tmpfiles.rules = [
    "d /srv/nas/files 0700 ardnep users - -"
  ];

  system.stateVersion = "26.05";
}
