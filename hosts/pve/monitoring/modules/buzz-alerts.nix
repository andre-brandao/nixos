# Buzz relay for alerts: Alertmanager (alerts.nix) -> 127.0.0.1:9095 -> Buzz workflow.
# Formats each notification like the Discord ones (title, summary, labels,
# time, link); the logic is in buzz-alerts.py. The Buzz workflow's message
# text must be just: {{trigger.message}}
{ config, pkgs, ... }:
let
  port = 9095;
  relay = pkgs.writers.writePython3 "buzz-alerts" {
    flakeIgnore = [ "E501" ]; # long f-strings read better unwrapped
  } (builtins.readFile ./buzz-alerts.py);
in
{
  # BUZZ_WEBHOOK comes from the env file alerts.nix renders
  sops.templates."alertmanager.env".restartUnits = [ "buzz-alerts.service" ];

  systemd.services.buzz-alerts = {
    description = "Alertmanager to Buzz relay";
    wantedBy = [ "multi-user.target" ];
    before = [ "alertmanager.service" ];
    environment.PORT = toString port;
    environment.TZ = config.time.timeZone; # times in messages
    serviceConfig = {
      ExecStart = relay;
      EnvironmentFile = config.sops.templates."alertmanager.env".path;
      DynamicUser = true;
      Restart = "on-failure";
    };
  };
}
