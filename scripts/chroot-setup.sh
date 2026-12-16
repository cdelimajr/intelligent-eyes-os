#!/bin/bash
# =====================================================================
#  Tumatakbo ito SA LOOB ng chroot (ang magiging Delima OS).
#  Ini-install ang apps, Windows-like na desktop, branding at installer.
# =====================================================================
set -euo pipefail
B=/tmp/delima-build
# shellcheck source=../config/delima.conf
source "$B/config/delima.conf"
export DEBIAN_FRONTEND=noninteractive
APT=(apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)
log() { printf '\n\033[1;35m[Delima chroot] %s\033[0m\n' "$*"; }

# Huwag mag-start ng services habang nagbi-build
printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d; chmod +x /usr/sbin/policy-rc.d
dpkg-divert --local --rename --add /sbin/initctl >/dev/null 2>&1 || true
ln -sf /bin/true /sbin/initctl

log "APT sources + walang snap"
rm -f /etc/apt/sources.list
cat > /etc/apt/sources.list.d/ubuntu.sources <<EOF
Types: deb
URIs: ${UBUNTU_MIRROR}
Suites: ${UBUNTU_SUITE} ${UBUNTU_SUITE}-updates ${UBUNTU_SUITE}-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: http://security.ubuntu.com/ubuntu
Suites: ${UBUNTU_SUITE}-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
mkdir -p /etc/apt/preferences.d
cat > /etc/apt/preferences.d/delima-no-snap <<'EOF'
# Delima OS: walang snap. Ang Firefox ay galing sa opisyal na repo ng Mozilla.
Package: snapd
Pin: release a=*
Pin-Priority: -10
EOF
# Delima OS ay Xfce lang: harangin ang GNOME desktop na hinihila ng "recommends"
cat > /etc/apt/preferences.d/delima-no-gnome <<'EOF'
Package: gdm3 gnome-shell gnome-shell-common ubuntu-session ubuntu-desktop ubuntu-desktop-minimal gnome-session gnome-control-center gnome-remote-desktop gnome-initial-setup mutter yaru-theme-gnome-shell
Pin: release a=*
Pin-Priority: -10
EOF
dpkg --add-architecture i386
apt-get update
"${APT[@]}" dist-upgrade

log "Locale at oras"
"${APT[@]}" install locales tzdata
sed -i "s/^# *${DELIMA_LOCALE} /${DELIMA_LOCALE} /" /etc/locale.gen
grep -q "^en_US.UTF-8" /etc/locale.gen || echo "en_US.UTF-8 UTF-8" >> /etc/locale.gen
locale-gen
update-locale LANG="${DELIMA_LOCALE}"
ln -sf "/usr/share/zoneinfo/${DELIMA_TIMEZONE}" /etc/localtime
echo "${DELIMA_TIMEZONE}" > /etc/timezone

log "Pag-install ng lahat ng packages (matagal ito)"
mapfile -t PKGS < <(sed -e 's/#.*//' -e 's/[[:space:]]//g' "$B/config/packages.list" | grep -v '^$')
"${APT[@]}" install "${PKGS[@]}"

log "Wine 32-bit (para sa karamihan ng Windows .exe)"
"${APT[@]}" install wine32:i386 || echo "WARNING: hindi na-install ang wine32:i386"

log "Browser"
BROWSER_DESKTOP=org.kde.falkon.desktop
BROWSER_CMD=falkon
if [ "${DELIMA_BROWSER}" = "firefox" ] && \
   curl -fsSL --max-time 30 https://packages.mozilla.org/apt/repo-signing-key.gpg -o /etc/apt/keyrings/packages.mozilla.org.asc 2>/dev/null; then
  echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" \
    > /etc/apt/sources.list.d/mozilla.list
  cat > /etc/apt/preferences.d/mozilla <<'EOF'
Package: *
Pin: origin packages.mozilla.org
Pin-Priority: 1000
EOF
  apt-get update
  if "${APT[@]}" install firefox; then
    BROWSER_DESKTOP=firefox.desktop; BROWSER_CMD=firefox
  fi
fi
if [ "$BROWSER_CMD" = "falkon" ]; then
  rm -f /etc/apt/sources.list.d/mozilla.list /etc/apt/preferences.d/mozilla /etc/apt/keyrings/packages.mozilla.org.asc
  echo "NOTE: hindi naabot ang Mozilla repo; Falkon ang browser."
  "${APT[@]}" install falkon
fi

log "GRUB packages para sa lumang BIOS PC (gagamitin ng installer)"
mkdir -p /opt/delima/debs
( cd /opt/delima/debs && apt-get download grub-pc grub-gfxpayload-lists )

log "Paglilinis ng hindi kailangan"
# Huwag aksidenteng tanggalin ang mahahalagang base packages kapag inalis ang meta-packages
apt-mark manual $(apt-cache depends --installed ubuntu-minimal ubuntu-standard 2>/dev/null \
  | awk '/(Pre)?Depends:|Recommends:/{print $2}' | grep -v '^<' | sort -u) >/dev/null 2>&1 || true
"${APT[@]}" purge snapd ubuntu-advantage-tools ubuntu-pro-client ubuntu-pro-client-l10n \
  apport apport-symptoms popularity-contest whoopsie \
  gdm3 gnome-shell gnome-shell-common ubuntu-session gnome-control-center gnome-remote-desktop \
  gnome-initial-setup mutter yaru-theme-gnome-shell 2>/dev/null || true
echo /usr/sbin/lightdm > /etc/X11/default-display-manager
ln -sf /lib/systemd/system/lightdm.service /etc/systemd/system/display-manager.service
"${APT[@]}" autoremove --purge

log "Automatic na LAN at Wi-Fi (NetworkManager para sa lahat ng network device)"
mkdir -p /etc/netplan /etc/NetworkManager/conf.d
cat > /etc/netplan/01-network-manager-all.yaml <<'EOF'
# Delima OS: hayaan ang NetworkManager na awtomatikong mag-ayos ng LAN at Wi-Fi
network:
  version: 2
  renderer: NetworkManager
EOF
chmod 600 /etc/netplan/01-network-manager-all.yaml
# Ubuntu default: LAN (ethernet) ay "unmanaged". Pinapalitan ito para automatic ang LAN.
: > /etc/NetworkManager/conf.d/10-globally-managed-devices.conf
cat > /etc/NetworkManager/conf.d/90-delima.conf <<'EOF'
[main]
plugins=keyfile

[connection]
# Mas stable na Wi-Fi (walang power saving na nagdi-disconnect)
wifi.powersave=2

[device]
wifi.scan-rand-mac-address=no
EOF
systemctl disable systemd-networkd.service systemd-networkd-wait-online.service 2>/dev/null || true
systemctl enable NetworkManager.service 2>/dev/null || true

log "Delima branding at Windows-like na settings"
cp -a "$B/overlay/." /
mkdir -p /usr/share/delima /usr/share/backgrounds/delima /usr/share/pixmaps
cp "$B"/branding/*.png "$B"/branding/*.svg /usr/share/delima/
cp "$B/branding/delima-wallpaper.png" "$B/branding/delima-wallpaper-4k.png" "$B/branding/delima-login.png" /usr/share/backgrounds/delima/
cp "$B/branding/delima-logo.svg" /usr/share/pixmaps/delima-logo.svg
cp "$B/branding/delima-logo.png" /usr/share/pixmaps/delima-logo.png
cp "$B/branding/delima-logo.png" /etc/skel/.face
for s in 48 128 256; do
  mkdir -p "/usr/share/icons/hicolor/${s}x${s}/apps"
done
cp "$B/branding/delima-logo-48.png" /usr/share/icons/hicolor/48x48/apps/delima-logo.png
cp "$B/branding/delima-logo-128.png" /usr/share/icons/hicolor/128x128/apps/delima-logo.png
cp "$B/branding/delima-logo.png" /usr/share/icons/hicolor/256x256/apps/delima-logo.png
mkdir -p /usr/share/icons/hicolor/scalable/apps
cp "$B/branding/delima-logo.svg" /usr/share/icons/hicolor/scalable/apps/delima-logo.svg
cp "$B/branding/delima-start.svg" /usr/share/icons/hicolor/scalable/apps/delima-start.svg
gtk-update-icon-cache -f /usr/share/icons/hicolor >/dev/null 2>&1 || true

# Gawing Delima wallpaper ang lahat ng default na Xfce wallpaper (para sa bagong monitor)
for f in /usr/share/backgrounds/xfce/xfce-shapes.svg /usr/share/backgrounds/xfce/xfce-x.svg \
         /usr/share/backgrounds/xfce/xfce-flower.svg /usr/share/backgrounds/xfce/xfce-leaves.svg \
         /usr/share/backgrounds/xfce/xfce-verticals.png /usr/share/backgrounds/xfce/xfce-stripes.png \
         /usr/share/backgrounds/xfce/xfce-blue.jpg /usr/share/backgrounds/xfce/xfce-teal.jpg; do
  [ -e "$f" ] || continue
  dpkg-divert --local --rename --add "$f" >/dev/null
  case "$f" in
    *.svg) cp "$B/branding/delima-wallpaper.svg" "$f" ;;
    *)     cp "$B/branding/delima-wallpaper.png" "$f" ;;
  esac
done

# Default browser sa panel/menu/shortcuts
sed -i "s|@BROWSER_DESKTOP@|${BROWSER_DESKTOP}|g" /etc/xdg/xfce4/panel/default.xml /usr/lib/delima/delima-firstrun
mkdir -p /etc/skel/.config/xfce4
cat > /etc/skel/.config/xfce4/helpers.rc <<EOF
WebBrowser=${BROWSER_CMD}
FileManager=thunar
TerminalEmulator=xfce4-terminal
MailReader=
EOF
cat > /etc/xdg/mimeapps.list <<EOF
[Default Applications]
x-scheme-handler/http=${BROWSER_DESKTOP}
x-scheme-handler/https=${BROWSER_DESKTOP}
text/html=${BROWSER_DESKTOP}
inode/directory=thunar.desktop
image/jpeg=org.xfce.ristretto.desktop
image/png=org.xfce.ristretto.desktop
image/gif=org.xfce.ristretto.desktop
image/webp=org.xfce.ristretto.desktop
image/bmp=org.xfce.ristretto.desktop
video/mp4=vlc.desktop
video/x-matroska=vlc.desktop
video/x-msvideo=vlc.desktop
video/webm=vlc.desktop
audio/mpeg=audacious.desktop
audio/x-wav=audacious.desktop
audio/flac=audacious.desktop
audio/ogg=audacious.desktop
audio/mp4=audacious.desktop
application/pdf=atril.desktop
application/zip=xarchiver.desktop
application/x-rar=xarchiver.desktop
application/vnd.rar=xarchiver.desktop
application/x-7z-compressed=xarchiver.desktop
application/x-compressed-tar=xarchiver.desktop
text/plain=org.xfce.mousepad.desktop
application/x-ms-dos-executable=wine.desktop
application/x-msdownload=wine.desktop
application/x-msi=wine.desktop
application/vnd.openxmlformats-officedocument.wordprocessingml.document=libreoffice-writer.desktop
application/msword=libreoffice-writer.desktop
application/vnd.openxmlformats-officedocument.spreadsheetml.sheet=libreoffice-calc.desktop
application/vnd.ms-excel=libreoffice-calc.desktop
application/vnd.openxmlformats-officedocument.presentationml.presentation=libreoffice-impress.desktop
application/vnd.ms-powerpoint=libreoffice-impress.desktop
EOF

# Windows-style na pangalan ng apps sa Start menu
rename_app() { # <desktop file> <Bagong pangalan> <Paliwanag>
  local src dst
  src=$(ls /usr/share/applications/"$1" 2>/dev/null | head -1) || true
  [ -n "$src" ] && [ -f "$src" ] || { echo "skip rename: $1"; return 0; }
  dst="/usr/local/share/applications/$(basename "$src")"
  mkdir -p /usr/local/share/applications
  sed -e '/^Name\[/d' -e '/^GenericName\[/d' -e '/^Comment\[/d' \
      -e "0,/^Name=.*/s||Name=$2|" "$src" > "$dst"
  if grep -q '^GenericName=' "$dst"; then sed -i "s|^GenericName=.*|GenericName=$3|" "$dst"
  else sed -i "0,/^Name=.*/s||&\nGenericName=$3|" "$dst"; fi
  if [ -n "${4:-}" ]; then
    sed -i '/^Keywords/d' "$dst"
    sed -i "0,/^Name=.*/s||&\nKeywords=$4|" "$dst"
  fi
}
rename_app thunar.desktop "File Explorer" "Files and folders" "Explorer;This PC;My Computer;Files;Folder;"
rename_app xfce-settings-manager.desktop "Settings" "Control Panel" "Control Panel;Settings;Preferences;"
rename_app xfce4-taskmanager.desktop "Task Manager" "Running apps and performance"
rename_app org.xfce.ristretto.desktop "Photos" "Image viewer"
rename_app com.github.maoschanz.drawing.desktop "Paint" "Simple drawing"
rename_app org.xfce.mousepad.desktop "Notepad" "Text editor"
rename_app galculator.desktop "Calculator" "Calculator"
rename_app org.gnome.Cheese.desktop "Camera" "Webcam photos and videos"
rename_app xarchiver.desktop "Delima Zip" "Compress and extract ZIP, RAR, 7z (like WinRAR)"
rename_app audacious.desktop "Music Player" "Play music (Audacious)"
rename_app audacity.desktop "Audio Editor" "Record and edit audio (Audacity)"
rename_app org.shotcut.Shotcut.desktop "Video Editor" "Edit videos (Shotcut)"
rename_app gimp.desktop "Photo Editor" "Edit photos (GIMP)"
rename_app vlc.desktop "Media Player" "Play videos and music (VLC)"
rename_app atril.desktop "PDF Reader" "View PDF documents"
rename_app org.gnome.DiskUtility.desktop "Disk Management" "Disks and USB drives"
rename_app xfce4-terminal.desktop "Terminal" "Command prompt"
rename_app org.xfce.Catfish.desktop "Search Files" "Find files"
rename_app org.kde.falkon.desktop "Falkon Web Browser" "Browse the internet"
rename_app simple-scan.desktop "Scanner" "Scan documents"
rename_app libreoffice-writer.desktop "Delima Docs" "Word processor - opens and saves .docx" "Word;docx;doc;Document;Writer;"
rename_app libreoffice-calc.desktop "Delima Sheets" "Spreadsheets - opens and saves .xlsx" "Excel;xlsx;xls;Spreadsheet;Calc;"
rename_app libreoffice-impress.desktop "Delima Slides" "Presentations - opens and saves .pptx" "PowerPoint;pptx;ppt;Presentation;Slides;Impress;"
rename_app libreoffice-startcenter.desktop "Delima Office" "Office suite" "Office;LibreOffice;"
update-desktop-database /usr/local/share/applications >/dev/null 2>&1 || true

log "LibreOffice: huwag ipakita ang \"What's new\" banner sa unang bukas"
LOVER=$(dpkg-query -W -f='${Version}' libreoffice-core 2>/dev/null | sed -E 's/^[0-9]+://; s/^([0-9]+\.[0-9]+).*/\1/')
if [ -n "$LOVER" ]; then
  cat > /etc/libreoffice/registry/delima-version.xcd <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<oor:data xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:oor="http://openoffice.org/2001/registry">
<dependency file="main"/>
<oor:component-data oor:name="Setup" oor:package="org.openoffice">
 <node oor:name="Product">
  <prop oor:name="ooSetupLastVersion" oor:op="fuse"><value>${LOVER}</value></prop>
 </node>
</oor:component-data>
</oor:data>
EOF
fi

log "OS identity (Delima)"
for f in /usr/lib/os-release /etc/issue /etc/issue.net /etc/legal; do
  [ -e "$f" ] && dpkg-divert --local --rename --add "$f" >/dev/null
done
cat > /usr/lib/os-release <<EOF
PRETTY_NAME="${DELIMA_FULLNAME} ${DELIMA_VERSION}"
NAME="${DELIMA_FULLNAME}"
VERSION_ID="${DELIMA_VERSION}"
VERSION="${DELIMA_VERSION} (${DELIMA_CODENAME})"
VERSION_CODENAME=${UBUNTU_SUITE}
ID=delima
ID_LIKE="ubuntu debian"
UBUNTU_CODENAME=${UBUNTU_SUITE}
LOGO=delima-logo
HOME_URL="https://github.com/cdelimajr/intelligent-eyes-os"
SUPPORT_URL="https://github.com/cdelimajr/intelligent-eyes-os/issues"
BUG_REPORT_URL="https://github.com/cdelimajr/intelligent-eyes-os/issues"
EOF
ln -sf ../usr/lib/os-release /etc/os-release
printf '%s %s \\n \\l\n\n' "${DELIMA_FULLNAME}" "${DELIMA_VERSION}" > /etc/issue
printf '%s %s\n' "${DELIMA_FULLNAME}" "${DELIMA_VERSION}" > /etc/issue.net
echo "${DELIMA_HOSTNAME}" > /etc/hostname
cat > /etc/hosts <<EOF
127.0.0.1 localhost
127.0.1.1 ${DELIMA_HOSTNAME}
::1 localhost ip6-localhost ip6-loopback
EOF
mkdir -p /etc/default/grub.d
cat > /etc/default/grub.d/90-delima.cfg <<'EOF'
GRUB_DISTRIBUTOR="Delima"
GRUB_TIMEOUT_STYLE=menu
GRUB_TIMEOUT=3
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"
GRUB_BACKGROUND="/usr/share/delima/delima-grub.png"
EOF

# Live session (casper)
cat > /etc/casper.conf <<EOF
export USERNAME="${DELIMA_LIVE_USER}"
export USERFULLNAME="Delima Live User"
export HOST="${DELIMA_HOSTNAME}"
export BUILD_SYSTEM="Ubuntu"
export FLAVOUR="Delima"
EOF

log "Boot splash (Plymouth)"
T=/usr/share/plymouth/themes
rm -rf "$T/delima"; cp -a "$T/spinner" "$T/delima"
mv "$T/delima/spinner.plymouth" "$T/delima/delima.plymouth"
sed -i -e '/^Name\[/d' -e 's|^Name=.*|Name=Delima OS|' \
  -e 's|^Description=.*|Description=Delima OS boot screen|' \
  -e "s|^ImageDir=.*|ImageDir=$T/delima|" -e 's|^Font=.*|Font=Noto Sans 12|' \
  -e 's|^TitleFont=.*|TitleFont=Noto Sans Light 30|' -e 's|^BackgroundStartColor=.*|BackgroundStartColor=0x06122e|' \
  -e 's|^BackgroundEndColor=.*|BackgroundEndColor=0x0b2a6f|' "$T/delima/delima.plymouth"
cp "$B/branding/watermark.png" "$T/delima/watermark.png"
# Ipakita ang Delima logo kahit walang vendor logo (BGRT)
[ -f "$T/delima/bgrt-fallback.png" ] && cp "$B/branding/delima-logo-128.png" "$T/delima/bgrt-fallback.png"
update-alternatives --install "$T/default.plymouth" default.plymouth "$T/delima/delima.plymouth" 200
update-alternatives --set default.plymouth "$T/delima/delima.plymouth"

log "Login screen (LightDM)"
mkdir -p /etc/lightdm/lightdm-gtk-greeter.conf.d /etc/lightdm/lightdm.conf.d
cat > /etc/lightdm/lightdm-gtk-greeter.conf.d/50-delima.conf <<'EOF'
[greeter]
background=/usr/share/backgrounds/delima/delima-login.png
theme-name=Materia-dark
icon-theme-name=Papirus-Dark
font-name=Noto Sans 11
default-user-image=/usr/share/delima/delima-logo.png
position=50%,center 50%,center
clock-format=%I:%M %p   %A, %B %d
indicators=~host;~spacer;~clock;~spacer;~language;~session;~a11y;~power
user-background=false
EOF
cat > /etc/lightdm/lightdm.conf.d/50-delima.conf <<'EOF'
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=xfce
EOF

log "Installer (Calamares)"
rm -rf /etc/calamares
cp -a "$B/calamares" /etc/calamares
CAL_MODS=$(dirname "$(ls -d /usr/lib/*/calamares/modules/unpackfs 2>/dev/null | head -1)")
[ -n "$CAL_MODS" ] && sed -i "s|@CALAMARES_MODULES@|${CAL_MODS}|" /etc/calamares/settings.conf
mkdir -p /etc/calamares/branding/delima
cp "$B/branding/delima-logo.png" "$B/branding/delima-wallpaper.png" "$B/branding/delima-wordmark.png" \
  /etc/calamares/branding/delima/

log "Initramfs + linis"
update-initramfs -u -k all
rm -f /usr/sbin/policy-rc.d
rm -f /sbin/initctl; dpkg-divert --local --rename --remove /sbin/initctl >/dev/null 2>&1 || true
apt-get clean
rm -rf /var/lib/apt/lists/* /var/cache/apt/*.bin /tmp/* /var/tmp/* /root/.cache
rm -f /etc/machine-id /var/lib/dbus/machine-id; touch /etc/machine-id
rm -f /etc/ssh/ssh_host_* 2>/dev/null || true
ln -sf ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
find /var/log -type f -exec truncate -s 0 {} + 2>/dev/null || true
log "Tapos ang chroot setup"
