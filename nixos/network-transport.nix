{ config, lib, pkgs, ... }:

let
  cfg = config.services.networkTransport;
  secretNames = [
    "server-address" "server-route" "hysteria-password" "obfs-password"
    "vless-uuid" "reality-public-key" "reality-short-id" "certificate"
  ];
  secret = name: { _secret = config.sops.secrets."transport/${name}".path; };
  settings = {
    log = { level = "warn"; timestamp = true; };
    dns = {
      servers = [
        { type = "https"; tag = "remote"; server = "1.1.1.1"; detour = "gateway"; }
        { type = "udp"; tag = "tailnet"; server = "100.100.100.100"; }
      ];
      rules = [
        { domain_suffix = [ "ts.net" ]; action = "route"; server = "tailnet"; }
      ];
      final = "remote";
      strategy = "prefer_ipv4";
    };
    inbounds = [
      {
        type = "tun";
        tag = "system";
        interface_name = "net-transport";
        address = [ "172.30.255.1/30" "fd12:3456:789a::1/126" ];
        auto_route = true;
        strict_route = true;
        stack = "gvisor";
        route_exclude_address = [
          "127.0.0.0/8" "10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16"
          "100.64.0.0/10"
          (secret "server-route")
          "::1/128" "fc00::/7" "fe80::/10"
        ];
      }
    ] ++ lib.optional cfg.tailscaleProxy.enable {
      type = "http";
      tag = "tailnet-proxy";
      listen = "127.0.0.1";
      listen_port = 18681;
    };
    outbounds = [
      {
        type = "urltest";
        tag = "gateway";
        outbounds = [ "hy2" "reality" ];
        url = "https://www.gstatic.com/generate_204";
        interval = "1m";
        tolerance = 100;
        interrupt_exist_connections = true;
      }
      {
        type = "hysteria2";
        tag = "hy2";
        server = secret "server-address";
        server_port = 443;
        bind_interface = cfg.interface;
        password = secret "hysteria-password";
        obfs = {
          type = "salamander";
          password = secret "obfs-password";
        };
        tls = {
          enabled = true;
          server_name = "gateway.internal";
          certificate = [ (secret "certificate") ];
        };
      }
      {
        type = "vless";
        tag = "reality";
        server = secret "server-address";
        server_port = 443;
        bind_interface = cfg.interface;
        uuid = secret "vless-uuid";
        flow = "xtls-rprx-vision";
        tls = {
          enabled = true;
          server_name = "www.apple.com";
          utls = { enabled = true; fingerprint = "chrome"; };
          reality = {
            enabled = true;
            public_key = secret "reality-public-key";
            short_id = secret "reality-short-id";
          };
        };
      }
    ];
    route = {
      rules = [
        { port = 53; action = "hijack-dns"; }
      ];
      final = "gateway";
      default_domain_resolver = "remote";
    };
  };
in {
  options.services.networkTransport = {
    enable = lib.mkEnableOption "system network transport";
    tailscaleProxy.enable = lib.mkEnableOption "local proxy for tailscaled HTTPS connections";
    interface = lib.mkOption { type = lib.types.str; default = "wlp0s20f3"; };
    searchDomain = lib.mkOption { type = lib.types.str; default = "tail2266e.ts.net"; };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ pkgs.sops pkgs.age ];
    sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
    sops.secrets = lib.genAttrs (map (name: "transport/${name}") secretNames) (name: {
      sopsFile = ./secrets/transport.json;
      format = "json";
      key = lib.removePrefix "transport/" name;
      mode = "0400";
      restartUnits = [ "sing-box.service" ];
    });
    services.sing-box = {
      enable = true;
      inherit settings;
    };
    networking.networkmanager.dns = "none";
    networking.resolvconf.enable = false;
    environment.etc."resolv.conf".text = ''
      search ${cfg.searchDomain}
      nameserver 1.1.1.1
      options timeout:2 attempts:2
    '';
    # The transport provides split DNS; keep the existing tailnet identity/routes.
    services.tailscale.extraSetFlags = [ "--accept-dns=false" ];

    systemd.services.sing-box = {
      description = "Network transport service";
      serviceConfig = {
        UMask = "0077";
      };
    };

    systemd.services.tailscaled = lib.mkIf cfg.tailscaleProxy.enable {
      wants = [ "sing-box.service" ];
      after = [ "sing-box.service" ];
      environment = {
        HTTP_PROXY = "http://127.0.0.1:18681";
        HTTPS_PROXY = "http://127.0.0.1:18681";
        NO_PROXY = "localhost,127.0.0.1,::1,100.64.0.0/10,fd7a:115c:a1e0::/48";
        # Temporary workaround for tailscale/tailscale#20801 (v1.104.6).
        TS_USE_CONTROL_DIAL_PLAN = "false";
      };
    };

  };
}
