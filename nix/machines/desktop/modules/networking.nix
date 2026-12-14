{ lib, ... }:

{
  options.arilence.networking.primaryInterface = lib.mkOption {
    type = lib.types.str;
    description = "Primary physical network interface.";
  };

  config = {
    arilence.networking.primaryInterface = "enp6s0";

    networking.hostName = "anthony-desktop";
  };
}
