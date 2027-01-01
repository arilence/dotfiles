{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./gamemode.nix
    ./heroic.nix
    ./moonlight.nix
  ];

  # Better performance in Wine and Proton applications
  boot.kernelModules = [ "ntsync" ];

  hardware.xone.enable = true;

  # Use the wireless pairing fixes from unstable with the system kernel.
  boot.kernelPackages = pkgs.linuxPackages.extend (final: _: {
    xone = (pkgs.nixosUnstable.linuxPackagesFor final.kernel).xone;
  });

  programs.steam = lib.mkMerge [
    {
      enable = true;
    }
    (lib.mkIf config.programs.niri.enable {
      package = pkgs.steam.override {
        extraArgs = "-system-composer";
      };
    })
  ];

  programs.gamescope = {
    enable = true;
    capSysNice = false;
  };

  # Libratbag and piper are used to modify gaming mouse settings like polling rate and DPI presets.
  # Super handy as an alternative to installing the manufacturers software like Logitech G Hub.
  services.ratbagd.enable = true;
  environment.systemPackages = with pkgs; [
    libratbag
    (lutris.override {
      # Runtime dependencies for Ahwoo Launcher and Gruntz.
      extraPkgs =
        pkgs': with pkgs'; [
          dotnet-runtime_10 # Gruntz
          icu
          libsecret
          openssl
        ];
    })
    piper
    nixosUnstable.protonup-qt
  ];
}
