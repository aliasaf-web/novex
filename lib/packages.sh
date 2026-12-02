#!/usr/bin/env bash
# Package sets for Novex. All packages come from the official Debian repositories.
# These arrays are consumed by install.sh and tests/run-tests.sh.
# shellcheck disable=SC2034

NOVEX_BASE_PACKAGES=(
    # Wayland session and desktop shell
    sway
    waybar
    fuzzel
    mako-notifier
    foot
    swaybg
    swayidle
    swaylock
    xwayland

    # Everyday applications
    thunar
    thunar-archive-plugin
    xarchiver
    mousepad
    firefox-esr
    imv
    zathura
    zathura-pdf-poppler

    # Audio
    pipewire
    pipewire-audio
    pipewire-pulse
    wireplumber
    pavucontrol
    libspa-0.2-bluetooth

    # Networking and Bluetooth
    network-manager
    network-manager-gnome
    bluez
    bluez-obexd
    blueman

    # Authentication and desktop integration
    polkitd
    mate-polkit
    xdg-desktop-portal
    xdg-desktop-portal-wlr
    xdg-desktop-portal-gtk
    xdg-utils
    xdg-user-dirs
    gvfs
    gvfs-backends
    udisks2
    udiskie

    # Capture, clipboard, and hardware controls
    grim
    slurp
    wl-clipboard
    brightnessctl
    playerctl
    libnotify-bin

    # Appearance and system utilities
    fonts-noto-core
    fonts-noto-color-emoji
    fonts-dejavu-core
    adwaita-icon-theme
    hicolor-icon-theme
    gnome-themes-extra
    dbus-daemon
    dbus-user-session
    pciutils
    jq
)

NOVEX_PRINTING_PACKAGES=(
    cups
    system-config-printer
)