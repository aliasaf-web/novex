# Install Novex on Debian 13

## Option A — One command (recommended)

On a fresh Debian 13 base system (no desktop selected in installer):

```bash
git clone https://github.com/aliasaf-web/novex.git
cd novex
./install.sh
sudo reboot
```

At the login screen, choose **Sway**, enter your password.

## Option B — One package at a time (learning)

If you want to learn, install each package one by one:

```bash
sudo apt update
sudo apt install -y sway
sudo apt install -y waybar
sudo apt install -y fuzzel
sudo apt install -y mako-notifier
sudo apt install -y alacritty
sudo apt install -y swaybg swayidle swaylock xwayland
sudo apt install -y pipewire pipewire-audio pipewire-pulse wireplumber pavucontrol
sudo apt install -y network-manager network-manager-gnome blueman
sudo apt install -y polkitd mate-polkit
sudo apt install -y xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk
sudo apt install -y xdg-utils xdg-user-dirs gvfs gvfs-backends udisks2 udiskie
sudo apt install -y grim slurp wl-clipboard brightnessctl playerctl libnotify-bin
sudo apt install -y fonts-noto-core fonts-noto-color-emoji fonts-dejavu-core adwaita-icon-theme hicolor-icon-theme gnome-themes-extra
sudo apt install -y dbus-daemon dbus-user-session pciutils jq git
sudo apt install -y chromium pcmanfm
sudo apt install -y lightdm lightdm-gtk-greeter
```

Then run `./install.sh --no-packages` to link configs only, or copy configs manually:

```bash
mkdir -p ~/.config/sway ~/.config/waybar ~/.config/fuzzel ~/.config/alacritty ~/.config/mako
cp config/sway/config ~/.config/sway/
cp config/waybar/config.jsonc config/waybar/style.css ~/.config/waybar/
cp config/fuzzel/fuzzel.ini ~/.config/fuzzel/
cp config/alacritty/alacritty.toml ~/.config/alacritty/
cp config/mako/config ~/.config/mako/
sudo mkdir -p /usr/share/wayland-sessions
echo -e "[Desktop Entry]\nName=Sway\nComment=Sway Window Manager\nExec=/usr/bin/sway\nType=Application" | sudo tee /usr/share/wayland-sessions/sway.desktop
sudo systemctl enable lightdm
sudo reboot
```

## After reboot

- Login screen appears (LightDM).
- Choose **Sway** from the session menu.
- Enter your password.
- Press `Super+Enter` for terminal, `Super+Space` for apps, `Super+Q` to close a window.

## Verify

```bash
swaymsg -t get_version
waybar --version
fuzzel --version
alacritty --version
```
