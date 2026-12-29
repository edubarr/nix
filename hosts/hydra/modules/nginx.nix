{
  security.acme = {
    acceptTerms = true;
    defaults = {
      email = "eduaraujobarros@gmail.com";
      dnsProvider = "cloudflare";
      dnsResolver = "1.1.1.1:53";
      dnsAuthoritativePropagationCheck = true;
      dnsRecursivePropagationCheck = true;
      environmentFile = "/var/lib/acme/cloudflare-credentials";
    };
  };

  services.nginx = {
    enable = true;
    recommendedProxySettings = true;
    recommendedTlsSettings = true;
    
    virtualHosts = 
      let
        makeVirtualHost = { name, port, maxUploadSize ? null }: {
          "${name}.edubarr.dev" = {
            enableACME = true;
            acmeRoot = null;
            forceSSL = true;
            locations."/" = {
              proxyPass = "http://127.0.0.1:${toString port}";
              proxyWebsockets = true;
              extraConfig = ''
                ${if maxUploadSize != null then "client_max_body_size ${maxUploadSize};" else ""}
                proxy_connect_timeout 600s;
                proxy_send_timeout 600s;
                proxy_read_timeout 600s;
                send_timeout 600s;
              '';
            };
          };
        };

        services = [
          { name = "plex"; port = 32400; }
          { name = "jellyfin"; port = 8096; }
          { name = "lanfin"; port = 8096; }
          { name = "sonarr"; port = 8989; }
          { name = "radarr"; port = 7878; }
          { name = "bazarr"; port = 6767; }
          { name = "seerr"; port = 5055; }
          { name = "prowlarr"; port = 9696; }
          { name = "qbit"; port = 8180; }
          { name = "heimdall"; port = 4080; }
          { name = "glance"; port = 8085; }
          { name = "immich"; port = 2283; maxUploadSize = "10g"; }
          { name = "ittools"; port = 8086; }
        ];
      in
        builtins.foldl' (acc: svc: acc // makeVirtualHost svc) {} services;
  };

   # Cloudflare Tunnel Configuration
  services.cloudflared = {
    enable = true;
    tunnels = {
      "hydra-tunnel" = {
        credentialsFile = "/var/lib/cloudflared/hydra-tunnel-credentials.json";
        certificateFile = "/var/lib/cloudflared/cert.pem";
        default = "http_status:404";
        
        ingress = {
          # Use 127.0.0.1, not localhost: localhost may resolve to ::1, and not
          # every container listens on IPv6.
          "plex.edubarr.dev" = "http://127.0.0.1:32400";
          "jellyfin.edubarr.dev" = "http://127.0.0.1:8096";
          "seerr.edubarr.dev" = "http://127.0.0.1:5055";
          "ittools.edubarr.dev" = "http://127.0.0.1:8086";
        };
      };
    };
  };
}
