{ lib, pkgs, ... }:

{
  virtualisation.libvirtd = {
    enable = true;
    allowedBridges = [ "virbr0" ];

    # Enable TPM emulation (for Windows 11)
    qemu = {
      swtpm.enable = true;
    };
  };

  # We only use QEMU/KVM, and Nixpkgs blocks Cloud Hypervisor 53.1 due to GHSA-v7p5-939x-236r.
  systemd.services.virtchd = lib.mkForce { enable = false; };
  systemd.sockets.virtchd.enable = false;
  systemd.sockets.virtchd-admin.enable = false;
  systemd.sockets.virtchd-ro.enable = false;

  programs.virt-manager.enable = true;

  # TODO: make username configurable
  users.groups.libvirtd.members = [ "anthony" ];
  users.groups.kvm.members = [ "anthony" ];

  # Disable Remmina's start on user login
  home-manager.users.anthony.xdg.configFile."autostart/remmina-applet.desktop" = {
    force = true;
    text = ''
      [Desktop Entry]
      Name=Remmina Applet
      Exec=remmina -i
      Icon=org.remmina.Remmina
      Terminal=false
      Type=Application
      Hidden=true
    '';
  };

  environment.systemPackages = with pkgs; [
    # RDP client for connecting to VMs
    remmina

    # VM networking
    dnsmasq
  ];
}
