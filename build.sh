#!/usr/bin/env bash
# =====================================================================
#  Delima OS - ISO builder
#
#  Gamit (bilang root, sa Ubuntu 24.04 o mas bago):
#     sudo ./build.sh            # buong build -> out/Delima-OS-<version>-amd64.iso
#     sudo ./build.sh chroot     # ulitin mula sa pag-install ng apps
#     sudo ./build.sh iso        # ulitin lang ang paggawa ng ISO (squashfs + boot)
#     sudo ./build.sh clean      # burahin ang work/ folder
# =====================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=config/delima.conf
source "$ROOT/config/delima.conf"

WORK="${WORK:-$ROOT/work}"
OUT="${OUT:-$ROOT/out}"
CHROOT="$WORK/chroot"
IMAGE="$WORK/image"
BRAND="$WORK/branding"
ISO_NAME="Delima-OS-${DELIMA_VERSION}-amd64.iso"
VOLID="DELIMA_OS_${DELIMA_VERSION//./_}"

log() { printf '\n\033[1;36m[Delima] %s\033[0m\n' "$*"; }
die() { printf '\033[1;31m[Delima] ERROR: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "Patakbuhin bilang root: sudo ./build.sh"

need() {
  local missing=()
  for c in debootstrap mksquashfs xorriso grub-mkstandalone mkfs.vfat mcopy rsvg-convert convert; do
    command -v "$c" >/dev/null || missing+=("$c")
  done
  [ -f /usr/lib/grub/i386-pc/cdboot.img ] || missing+=("grub-pc-bin")
  [ -f /usr/lib/grub/x86_64-efi-signed/gcdx64.efi.signed ] || missing+=("grub-efi-amd64-signed")
  [ -f /usr/lib/shim/shimx64.efi.signed.latest ] || [ -f /usr/lib/shim/shimx64.efi.signed ] || missing+=("shim-signed")
  if [ ${#missing[@]} -gt 0 ]; then
    die "Kulang ang build tools (${missing[*]}). I-install muna:
  sudo apt install debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin \\
       grub-efi-amd64-signed shim-signed mtools dosfstools librsvg2-bin imagemagick fonts-dejavu"
  fi
}

mounted=()
mount_chroot() {
  for d in dev dev/pts proc sys run; do
    mkdir -p "$CHROOT/$d"
    if ! mountpoint -q "$CHROOT/$d"; then
      case $d in
        proc) mount -t proc proc "$CHROOT/proc" ;;
        sys)  mount -t sysfs sys "$CHROOT/sys" ;;
        run)  mount -t tmpfs run "$CHROOT/run" ;;
        *)    mount --bind "/$d" "$CHROOT/$d" ;;
      esac
      mounted+=("$CHROOT/$d")
    fi
  done
}
umount_chroot() {
  for ((i=${#mounted[@]}-1; i>=0; i--)); do umount -lf "${mounted[$i]}" 2>/dev/null || true; done
  mounted=()
}
trap umount_chroot EXIT

# ---------------------------------------------------------------------
stage_bootstrap() {
  log "1/4 Bootstrap ng base system (Ubuntu ${UBUNTU_SUITE})"
  rm -rf "$CHROOT"; mkdir -p "$CHROOT"
  debootstrap --arch=amd64 --components=main,restricted,universe,multiverse \
    "$UBUNTU_SUITE" "$CHROOT" "$UBUNTU_MIRROR"
}

stage_chroot() {
  log "2/4 Pag-install ng desktop, apps at Delima branding"
  [ -x "$CHROOT/bin/bash" ] || die "Walang base system. Patakbuhin muna: sudo ./build.sh"
  "$ROOT/scripts/make-branding.sh" "$BRAND"

  local B="$CHROOT/tmp/delima-build"
  rm -rf "$B"; mkdir -p "$B"
  cp -a "$ROOT/config" "$ROOT/overlay" "$ROOT/calamares" "$B/"
  cp -a "$BRAND" "$B/branding"
  cp "$ROOT/scripts/chroot-setup.sh" "$B/"
  mount_chroot
  rm -f "$CHROOT/etc/resolv.conf"
  cat /etc/resolv.conf > "$CHROOT/etc/resolv.conf"
  chroot "$CHROOT" /usr/bin/env -i HOME=/root TERM="${TERM:-xterm}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 \
    http_proxy="${http_proxy:-}" https_proxy="${https_proxy:-}" \
    HTTP_PROXY="${HTTP_PROXY:-}" HTTPS_PROXY="${HTTPS_PROXY:-}" \
    /bin/bash /tmp/delima-build/chroot-setup.sh
  umount_chroot
  rm -rf "$B"
}

stage_iso() {
  log "3/4 Paggawa ng compressed filesystem (squashfs) - matagal ito"
  [ -d "$CHROOT/usr" ] || die "Walang chroot. Patakbuhin muna: sudo ./build.sh"
  [ -d "$BRAND" ] || "$ROOT/scripts/make-branding.sh" "$BRAND"
  rm -rf "$IMAGE"; mkdir -p "$IMAGE"/{casper,boot/grub,.disk,EFI/boot}

  local kver
  kver="$(ls -1 "$CHROOT"/boot/vmlinuz-* | sed 's|.*/vmlinuz-||' | sort -V | tail -1)"
  [ -n "$kver" ] || die "Walang kernel sa chroot"
  install -m 0644 "$CHROOT/boot/vmlinuz-$kver" "$IMAGE/casper/vmlinuz"
  cp "$CHROOT/boot/initrd.img-$kver" "$IMAGE/casper/initrd"

  chroot "$CHROOT" dpkg-query -W --showformat='${Package} ${Version}\n' > "$IMAGE/casper/filesystem.manifest"
  grep -E '^(calamares|casper) ' "$IMAGE/casper/filesystem.manifest" | cut -d' ' -f1 \
    > "$IMAGE/casper/filesystem.manifest-remove" || true
  du -sx --block-size=1 "$CHROOT" | cut -f1 > "$IMAGE/casper/filesystem.size"

  local comp=(-comp xz -Xbcj x86 -b 1M)
  [ "$DELIMA_SQUASHFS_COMP" = "zstd" ] && comp=(-comp zstd -Xcompression-level 15 -b 1M)
  mksquashfs "$CHROOT" "$IMAGE/casper/filesystem.squashfs" -noappend -no-progress \
    "${comp[@]}" -e boot/grub -e tmp/delima-build

  echo "${DELIMA_FULLNAME} ${DELIMA_VERSION} \"${DELIMA_CODENAME}\" - amd64 ($(date -u +%Y%m%d))" > "$IMAGE/.disk/info"
  touch "$IMAGE/.disk/base_installable"
  echo "full_cd/single" > "$IMAGE/.disk/cd_type"

  log "4/4 Bootloader (BIOS + UEFI + Secure Boot) at ISO"
  sed -e "s|@DELIMA_FULLNAME@|${DELIMA_FULLNAME}|g" -e "s|@DELIMA_VERSION@|${DELIMA_VERSION}|g" \
    "$ROOT/iso/boot/grub/grub.cfg" > "$IMAGE/boot/grub/grub.cfg"
  cp "$BRAND/delima-grub.png" "$IMAGE/boot/grub/delima-grub.png"
  mkdir -p "$IMAGE/boot/grub/fonts"
  cp /usr/share/grub/unicode.pf2 "$IMAGE/boot/grub/fonts/unicode.pf2"
  cp "$BRAND/delima-logo.png" "$IMAGE/delima-logo.png"
  cat > "$IMAGE/autorun.inf" <<EOF
[autorun]
label=${DELIMA_FULLNAME} ${DELIMA_VERSION}
icon=delima-logo.png
EOF

  # --- BIOS (legacy) boot: GRUB i386-pc ---
  mkdir -p "$IMAGE/boot/grub/i386-pc"
  cp /usr/lib/grub/i386-pc/*.mod /usr/lib/grub/i386-pc/*.lst "$IMAGE/boot/grub/i386-pc/"
  local tmpcfg="$WORK/grub-embed.cfg"
  cat > "$tmpcfg" <<'EOF'
search --no-floppy --set=root --file /.disk/info
set prefix=($root)/boot/grub
configfile $prefix/grub.cfg
EOF
  grub-mkstandalone --format=i386-pc --output="$WORK/core.img" \
    --install-modules="linux normal iso9660 biosdisk memdisk search tar ls configfile all_video gfxterm png font echo test" \
    --modules="linux normal iso9660 biosdisk search configfile" \
    --locales="" --fonts="" "boot/grub/grub.cfg=$tmpcfg"
  cat /usr/lib/grub/i386-pc/cdboot.img "$WORK/core.img" > "$IMAGE/boot/grub/bios.img"

  # --- UEFI boot (Secure Boot ready: Microsoft-signed shim + Canonical-signed GRUB) ---
  local shim=/usr/lib/shim/shimx64.efi.signed.latest
  [ -f "$shim" ] || shim=/usr/lib/shim/shimx64.efi.signed
  cp "$shim" "$IMAGE/EFI/boot/bootx64.efi"
  cp /usr/lib/shim/mmx64.efi "$IMAGE/EFI/boot/mmx64.efi"
  cp /usr/lib/grub/x86_64-efi-signed/gcdx64.efi.signed "$IMAGE/EFI/boot/grubx64.efi"

  local efiimg="$WORK/efiboot.img"
  rm -f "$efiimg"
  mkfs.vfat -C -n DELIMA_EFI "$efiimg" 10240 >/dev/null
  mmd -i "$efiimg" ::/EFI ::/EFI/boot
  mcopy -i "$efiimg" "$IMAGE/EFI/boot/bootx64.efi" "$IMAGE/EFI/boot/mmx64.efi" \
    "$IMAGE/EFI/boot/grubx64.efi" ::/EFI/boot/

  ( cd "$IMAGE" && find . -type f ! -name md5sum.txt ! -path './boot/grub/bios.img' -print0 \
      | xargs -0 md5sum > md5sum.txt )

  mkdir -p "$OUT"
  xorriso -as mkisofs \
    -iso-level 3 -full-iso9660-filenames -J -joliet-long -rational-rock \
    -volid "$VOLID" -appid "${DELIMA_FULLNAME} ${DELIMA_VERSION}" -publisher "Delima Project" \
    -output "$OUT/$ISO_NAME" \
    --grub2-mbr /usr/lib/grub/i386-pc/boot_hybrid.img \
    -partition_offset 16 --mbr-force-bootable \
    -append_partition 2 0xef "$efiimg" -appended_part_as_gpt \
    -c /boot.catalog \
    -b /boot/grub/bios.img -no-emul-boot -boot-load-size 4 -boot-info-table --grub2-boot-info \
    -eltorito-alt-boot -e '--interval:appended_partition_2:all::' -no-emul-boot \
    "$IMAGE"

  ( cd "$OUT" && sha256sum "$ISO_NAME" > "$ISO_NAME.sha256" )
  log "TAPOS! ISO: $OUT/$ISO_NAME ($(du -h "$OUT/$ISO_NAME" | cut -f1))"
}

cd "$ROOT"
case "${1:-all}" in
  all)       need; stage_bootstrap; stage_chroot; stage_iso ;;
  bootstrap) need; stage_bootstrap ;;
  chroot)    need; stage_chroot ;;
  iso)       need; stage_iso ;;
  clean)     umount_chroot; rm -rf "$WORK"; log "Nabura ang $WORK" ;;
  *) die "Hindi kilalang command: $1 (all|bootstrap|chroot|iso|clean)" ;;
esac
