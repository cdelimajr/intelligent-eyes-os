#!/bin/bash
# =====================================================================
#  Tumatakbo ito SA LOOB ng chroot (ang magiging IE OS).
#  Ini-install ang apps, Windows-like na desktop, branding at installer.
# =====================================================================
set -euo pipefail
B=/tmp/ie-build
# shellcheck source=../config/ie.conf
source "$B/config/ie.conf"
export DEBIAN_FRONTEND=noninteractive
APT=(apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)
log() { printf '\n\033[1;35m[IE chroot] %s\033[0m\n' "$*"; }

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
cat > /etc/apt/preferences.d/ie-no-snap <<'EOF'
# IE OS: walang snap. Ang Firefox ay galing sa opisyal na repo ng Mozilla.
Package: snapd
Pin: release a=*
Pin-Priority: -10
EOF
# IE OS ay Xfce lang: harangin ang GNOME desktop na hinihila ng "recommends"
cat > /etc/apt/preferences.d/ie-no-gnome <<'EOF'
Package: gdm3 gnome-shell gnome-shell-common ubuntu-session ubuntu-desktop ubuntu-desktop-minimal gnome-session gnome-control-center gnome-remote-desktop gnome-initial-setup mutter yaru-theme-gnome-shell
Pin: release a=*
Pin-Priority: -10
EOF
dpkg --add-architecture i386
apt-get update
"${APT[@]}" dist-upgrade

log "Locale at oras"
"${APT[@]}" install locales tzdata
sed -i "s/^# *${IE_LOCALE} /${IE_LOCALE} /" /etc/locale.gen
grep -q "^en_US.UTF-8" /etc/locale.gen || echo "en_US.UTF-8 UTF-8" >> /etc/locale.gen
locale-gen
update-locale LANG="${IE_LOCALE}"
ln -sf "/usr/share/zoneinfo/${IE_TIMEZONE}" /etc/localtime
echo "${IE_TIMEZONE}" > /etc/timezone

log "Pag-install ng lahat ng packages (matagal ito)"
mapfile -t PKGS < <(sed -e 's/#.*//' -e 's/[[:space:]]//g' "$B/config/packages.list" | grep -v '^$')
"${APT[@]}" install "${PKGS[@]}"

log "Wine 32-bit (para sa karamihan ng Windows .exe)"
"${APT[@]}" install wine32:i386 || echo "WARNING: hindi na-install ang wine32:i386"

log "Browser"
BROWSER_DESKTOP=org.kde.falkon.desktop
BROWSER_CMD=falkon
if [ "${IE_BROWSER}" = "firefox" ] && \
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
mkdir -p /opt/ie/debs
( cd /opt/ie/debs && apt-get download grub-pc grub-gfxpayload-lists )

log "Paglilinis ng hindi kailangan"
"${APT[@]}" purge snapd ubuntu-advantage-tools ubuntu-pro-client ubuntu-pro-client-l10n \
  apport apport-symptoms popularity-contest whoopsie \
  gdm3 gnome-shell gnome-shell-common ubuntu-session gnome-control-center gnome-remote-desktop \
  gnome-initial-setup mutter yaru-theme-gnome-shell 2>/dev/null || true
echo /usr/sbin/lightdm > /etc/X11/default-display-manager
ln -sf /lib/systemd/system/lightdm.service /etc/systemd/system/display-manager.service
"${APT[@]}" autoremove --purge

log "IE branding at Windows-like na settings"
cp -a "$B/overlay/." /
mkdir -p /usr/share/ie /usr/share/backgrounds/ie /usr/share/pixmaps
cp "$B"/branding/*.png "$B"/branding/*.svg /usr/share/ie/
cp "$B/branding/ie-wallpaper.png" "$B/branding/ie-wallpaper-4k.png" "$B/branding/ie-login.png" /usr/share/backgrounds/ie/
cp "$B/branding/ie-logo.svg" /usr/share/pixmaps/ie-logo.svg
cp "$B/branding/ie-logo.png" /usr/share/pixmaps/ie-logo.png
cp "$B/branding/ie-logo.png" /etc/skel/.face
for s in 48 128 256; do
  mkdir -p "/usr/share/icons/hicolor/${s}x${s}/apps"
done
cp "$B/branding/ie-logo-48.png" /usr/share/icons/hicolor/48x48/apps/ie-logo.png
cp "$B/branding/ie-logo-128.png" /usr/share/icons/hicolor/128x128/apps/ie-logo.png
cp "$B/branding/ie-logo.png" /usr/share/icons/hicolor/256x256/apps/ie-logo.png
mkdir -p /usr/share/icons/hicolor/scalable/apps
cp "$B/branding/ie-logo.svg" /usr/share/icons/hicolor/scalable/apps/ie-logo.svg
cp "$B/branding/ie-start.svg" /usr/share/icons/hicolor/scalable/apps/ie-start.svg
gtk-update-icon-cache -f /usr/share/icons/hicolor >/dev/null 2>&1 || true

# Gawing IE wallpaper ang lahat ng default na Xfce wallpaper (para sa bagong monitor)
for f in /usr/share/backgrounds/xfce/xfce-shapes.svg /usr/share/backgrounds/xfce/xfce-x.svg \
         /usr/share/backgrounds/xfce/xfce-flower.svg /usr/share/backgrounds/xfce/xfce-leaves.svg \
         /usr/share/backgrounds/xfce/xfce-verticals.png /usr/share/backgrounds/xfce/xfce-stripes.png \
         /usr/share/backgrounds/xfce/xfce-blue.jpg /usr/share/backgrounds/xfce/xfce-teal.jpg; do
  [ -e "$f" ] || continue
  dpkg-divert --local --rename --add "$f" >/dev/null
  case "$f" in
    *.svg) cp "$B/branding/ie-wallpaper.svg" "$f" ;;
    *)     cp "$B/branding/ie-wallpaper.png" "$f" ;;
  esac
done

# Default browser sa panel/menu/shortcuts
sed -i "s|@BROWSER_DESKTOP@|${BROWSER_DESKTOP}|g" /etc/xdg/xfce4/panel/default.xml /usr/lib/ie/ie-firstrun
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
}
rename_app thunar.desktop "File Explorer" "Files and folders"
rename_app xfce-settings-manager.desktop "Settings" "Control Panel"
rename_app xfce4-taskmanager.desktop "Task Manager" "Running apps and performance"
rename_app org.xfce.ristretto.desktop "Photos" "Image viewer"
rename_app com.github.maoschanz.drawing.desktop "Paint" "Simple drawing"
rename_app org.xfce.mousepad.desktop "Notepad" "Text editor"
rename_app galculator.desktop "Calculator" "Calculator"
rename_app org.gnome.Cheese.desktop "Camera" "Webcam photos and videos"
rename_app xarchiver.desktop "IE Zip" "Compress and extract ZIP, RAR, 7z (like WinRAR)"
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
rename_app libreoffice-writer.desktop "IE Writer (Word)" "Documents - opens .docx"
rename_app libreoffice-calc.desktop "IE Calc (Excel)" "Spreadsheets - opens .xlsx"
rename_app libreoffice-impress.desktop "IE Impress (PowerPoint)" "Presentations - opens .pptx"
update-desktop-database /usr/local/share/applications >/dev/null 2>&1 || true

log "OS identity (IE)"
for f in /usr/lib/os-release /etc/issue /etc/issue.net /etc/legal; do
  [ -e "$f" ] && dpkg-divert --local --rename --add "$f" >/dev/null
done
cat > /usr/lib/os-release <<EOF
PRETTY_NAME="${IE_FULLNAME} ${IE_VERSION}"
NAME="${IE_FULLNAME}"
VERSION_ID="${IE_VERSION}"
VERSION="${IE_VERSION} (${IE_CODENAME})"
VERSION_CODENAME=${UBUNTU_SUITE}
ID=ie
ID_LIKE="ubuntu debian"
UBUNTU_CODENAME=${UBUNTU_SUITE}
LOGO=ie-logo
HOME_URL="https://github.com/cdelimajr/intelligent-eyes-os"
SUPPORT_URL="https://github.com/cdelimajr/intelligent-eyes-os/issues"
BUG_REPORT_URL="https://github.com/cdelimajr/intelligent-eyes-os/issues"
EOF
ln -sf ../usr/lib/os-release /etc/os-release
printf '%s %s \\n \\l\n\n' "${IE_FULLNAME}" "${IE_VERSION}" > /etc/issue
printf '%s %s\n' "${IE_FULLNAME}" "${IE_VERSION}" > /etc/issue.net
echo "${IE_HOSTNAME}" > /etc/hostname
cat > /etc/hosts <<EOF
127.0.0.1 localhost
127.0.1.1 ${IE_HOSTNAME}
::1 localhost ip6-localhost ip6-loopback
EOF
mkdir -p /etc/default/grub.d
cat > /etc/default/grub.d/90-ie.cfg <<'EOF'
GRUB_DISTRIBUTOR="IE"
GRUB_TIMEOUT_STYLE=menu
GRUB_TIMEOUT=3
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"
GRUB_BACKGROUND="/usr/share/ie/ie-grub.png"
EOF

# Live session (casper)
cat > /etc/casper.conf <<EOF
export USERNAME="${IE_LIVE_USER}"
export USERFULLNAME="IE Live User"
export HOST="${IE_HOSTNAME}"
export BUILD_SYSTEM="Ubuntu"
export FLAVOUR="IE"
EOF

log "Boot splash (Plymouth)"
T=/usr/share/plymouth/themes
rm -rf "$T/ie"; cp -a "$T/spinner" "$T/ie"
mv "$T/ie/spinner.plymouth" "$T/ie/ie.plymouth"
sed -i -e '/^Name\[/d' -e 's|^Name=.*|Name=IE (Intelligent Eyes)|' \
  -e 's|^Description=.*|Description=IE (Intelligent Eyes) boot screen|' \
  -e "s|^ImageDir=.*|ImageDir=$T/ie|" -e 's|^Font=.*|Font=Noto Sans 12|' \
  -e 's|^TitleFont=.*|TitleFont=Noto Sans Light 30|' -e 's|^BackgroundStartColor=.*|BackgroundStartColor=0x06122e|' \
  -e 's|^BackgroundEndColor=.*|BackgroundEndColor=0x0b2a6f|' "$T/ie/ie.plymouth"
cp "$B/branding/watermark.png" "$T/ie/watermark.png"
# Ipakita ang IE logo kahit walang vendor logo (BGRT)
[ -f "$T/ie/bgrt-fallback.png" ] && cp "$B/branding/ie-logo-128.png" "$T/ie/bgrt-fallback.png"
update-alternatives --install "$T/default.plymouth" default.plymouth "$T/ie/ie.plymouth" 200
update-alternatives --set default.plymouth "$T/ie/ie.plymouth"

log "Login screen (LightDM)"
mkdir -p /etc/lightdm/lightdm-gtk-greeter.conf.d /etc/lightdm/lightdm.conf.d
cat > /etc/lightdm/lightdm-gtk-greeter.conf.d/50-ie.conf <<'EOF'
[greeter]
background=/usr/share/backgrounds/ie/ie-login.png
theme-name=Materia-dark
icon-theme-name=Papirus-Dark
font-name=Noto Sans 11
default-user-image=/usr/share/ie/ie-logo.png
position=50%,center 50%,center
clock-format=%I:%M %p   %A, %B %d
indicators=~host;~spacer;~clock;~spacer;~language;~session;~a11y;~power
user-background=false
EOF
cat > /etc/lightdm/lightdm.conf.d/50-ie.conf <<'EOF'
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=xfce
EOF

log "Installer (Calamares)"
rm -rf /etc/calamares
cp -a "$B/calamares" /etc/calamares
CAL_MODS=$(dirname "$(ls -d /usr/lib/*/calamares/modules/unpackfs 2>/dev/null | head -1)")
[ -n "$CAL_MODS" ] && sed -i "s|@CALAMARES_MODULES@|${CAL_MODS}|" /etc/calamares/settings.conf
mkdir -p /etc/calamares/branding/ie
cp "$B/branding/ie-logo.png" "$B/branding/ie-wallpaper.png" "$B/branding/ie-wordmark.png" \
  /etc/calamares/branding/ie/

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
