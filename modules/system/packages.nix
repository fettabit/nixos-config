{pkgs, ...}: {
  environment.systemPackages = with pkgs; [
    vim
    gh
    wget
    cava
    unzip
    curl
    btop
    lutris
    wine-wayland
    winetricks
    wineWow64Packages.staging
    vulkan-tools
    vulkan-loader
    mangohud
    gamescope
    python3
    nautilus
    fastfetch
    proton-cli
    proton-vpn
    proton-pass
    protonmail-desktop
    proton-vpn-cli
    proton-pass-cli
    cmatrix
    pipes-rs
    tty-clock
    figlet
    asciiquarium
    claude-code
    codex
    celluloid
    stylua
    alejandra
    # Ships an XDG autostart entry, so systemd runs nm-applet at every login
    # (app-nm\x2dapplet@autostart): NetworkManager's secret agent (Wi-Fi/VPN
    # password prompts) and connection notifications.
    networkmanagerapplet
    # kitty itself comes from programs.kitty (per-user profile); this keeps
    # the xterm-kitty terminfo in the system profile for root shells
    # (su -, run0) started from kitty.
    kitty.terminfo
    wl-clipboard
    tree
  ];
}
