{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.dotfiles.cloud;
in
{
  options.dotfiles.cloud = {
    aws.enable = lib.mkEnableOption "AWS CLI v2";
    gcloud.enable = lib.mkEnableOption "Google Cloud CLI";
    oci.enable = lib.mkEnableOption "Oracle Cloud Infrastructure CLI";
    azure.enable = lib.mkEnableOption "Azure CLI";
    digitalocean.enable = lib.mkEnableOption "DigitalOcean CLI";
  };

  config.home.packages =
    lib.optionals cfg.aws.enable [ pkgs.awscli2 ]
    ++ lib.optionals cfg.gcloud.enable [ pkgs.google-cloud-sdk ]
    ++ lib.optionals cfg.oci.enable [ pkgs.oci-cli ]
    ++ lib.optionals cfg.azure.enable [ pkgs.azure-cli ]
    ++ lib.optionals cfg.digitalocean.enable [ pkgs.doctl ];
}
