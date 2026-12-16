<p align="center">
  <img src="branding/delima-logo.svg" width="128" alt="Delima logo"/>
</p>

<h1 align="center">Delima OS</h1>

<p align="center">
Magaan, mabilis, at pamilyar na operating system na parang Windows.<br/>
Batay sa Ubuntu 24.04 LTS (Debian family) + Xfce desktop.
</p>

---

## Ano ang Delima OS?

Ang **Delima OS** (dating "IE - Intelligent Eyes") ay isang lightweight na Linux OS na inayos para **gumana at magmukhang Windows**:

| Parang Windows | Sa Delima |
|---|---|
| Start menu (Windows key) | **Start** button na may Delima logo, may search |
| Taskbar sa ibaba | Taskbar na may naka-pin na apps, system tray, orasan at petsa |
| File Explorer (Win+E) | **File Explorer**: sidebar (Desktop, Downloads, Documents...), columns na Name / Date modified / Type / Size, tabs, search |
| Right-click menu | New > Text Document / Document / Spreadsheet / Presentation, Extract All, Compress to ZIP, Open in Terminal, Copy as path, Set as desktop background, Properties |
| LAN at Wi-Fi | Awtomatikong kumokonekta ang LAN; Wi-Fi sa icon sa taskbar |
| Control Panel / Settings (Win+I) | **Settings** |
| Task Manager (Ctrl+Shift+Esc, Ctrl+Alt+Del) | **Task Manager** |
| Snipping Tool (Win+Shift+S), Print Screen | Screenshot tool |
| Show desktop (Win+D), Snap (Win+←/→) | Pareho |
| Lock (Win+L), Run (Win+R) | Pareho |
| Recycle Bin, USB icons sa desktop | Pareho |
| Patakbuhin ang `.exe` | **Wine** (i-double click lang ang `.exe`) |

### Mga app na naka-install na

| Kategorya | App sa Start menu | (Totoong pangalan) |
|---|---|---|
| Office | Delima Docs, Delima Sheets, Delima Slides | LibreOffice na may ribbon-style na menu, Office-style icons, Calibri-compatible na font, at default na save bilang .docx/.xlsx/.pptx |
| Compressor (parang WinRAR) | Delima Zip + right-click "Extract here / Compress" | Xarchiver + 7-Zip + unrar (zip, rar, 7z, tar) |
| Photo editor | Photo Editor | GIMP |
| Paint | Paint | Drawing |
| Image viewer | Photos | Ristretto |
| Camera | Camera | Cheese |
| Video editor | Video Editor | Shotcut |
| Video/music player | Media Player | VLC |
| Music player | Music Player | Audacious |
| Music/audio editor | Audio Editor | Audacity |
| Browser | Firefox (o Falkon kung walang access sa Mozilla repo habang nagbi-build) | |
| Iba pa | Notepad, Calculator, PDF Reader, Scanner, Disk Management, Search Files | |

## Hardware na kaya

- **64-bit (x86_64) na PC** mula sa panahon ng Windows 7 hanggang sa pinakabagong Windows 11 na hardware
- **BIOS (Legacy)** at **UEFI**, kasama ang **Secure Boot** (Microsoft-signed shim)
- Bagong Linux kernel (HWE) para sa pinakabagong CPU, GPU, Wi-Fi at laptop
- Minimum: 2 GB RAM (4 GB mas maganda), 20 GB storage
- Hindi suportado: 32-bit na PC

## Paano i-build ang ISO

Kailangan: PC o VM na may **Ubuntu 24.04** (o mas bago), ~40 GB libreng space, internet. Mga 30–60 minuto.

```bash
sudo apt install git debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin \
     grub-efi-amd64-signed shim-signed mtools dosfstools librsvg2-bin imagemagick fonts-dejavu
git clone https://github.com/cdelimajr/intelligent-eyes-os.git
cd intelligent-eyes-os
sudo ./build.sh
```

Lalabas ang ISO sa `out/Delima-OS-1.0-amd64.iso` (kasama ang `.sha256`).

Iba pang commands:

```bash
sudo ./build.sh chroot   # ulitin mula sa pag-install ng apps (pagkatapos baguhin ang packages.list)
sudo ./build.sh iso      # gumawa ulit ng ISO lang (pagkatapos baguhin ang boot menu/branding)
sudo ./build.sh clean    # burahin ang work/ folder
```

## Paano ilagay sa USB at i-install

1. Gumamit ng USB na **8 GB pataas** (mabubura ang laman nito).
2. Isulat ang ISO sa USB:
   - **Sa Windows:** [Rufus](https://rufus.ie) (piliin ang ISO, "DD Image mode" kung tatanungin) o [balenaEtcher](https://etcher.balena.io)
   - **Sa Linux:** `sudo dd if=Delima-OS-1.0-amd64.iso of=/dev/sdX bs=4M status=progress oflag=sync`
3. I-boot ang PC mula sa USB (karaniwang F12, F11, F9, Esc o F2 habang nag-o-on).
4. Piliin ang **"Try or Install Delima OS"**. Makikita mo ang desktop at masusubukan mo muna.
5. I-double click ang **"Install Delima OS"** sa desktop at sundin ang installer
   (wika, oras, keyboard, disk, user account).

> Tip: Kung itim ang screen sa lumang PC, piliin ang **"Safe Graphics"** sa boot menu.

## Paano baguhin ang Delima OS

| Gusto mong baguhin | File |
|---|---|
| Pangalan, version, timezone, browser | `config/delima.conf` |
| Mga app na naka-install | `config/packages.list` |
| Logo at wallpaper | `branding/*.svg` |
| Taskbar at Start menu | `overlay/etc/xdg/xfce4/panel/default.xml` |
| Theme, shortcuts, wallpaper ng bagong user | `overlay/usr/lib/delima/delima-firstrun` |
| Boot menu ng USB | `iso/boot/grub/grub.cfg` |
| Installer | `calamares/` |
| LibreOffice settings (ribbon, fonts, save format) | `overlay/usr/lib/libreoffice/share/registry/delima.xcd` |
| Right-click menu ng File Explorer | `overlay/etc/xdg/Thunar/uca.xml` |
| "New" na mga file sa right-click | `overlay/etc/skel/Templates/` |
| Lahat ng ibang setup | `scripts/chroot-setup.sh` |

## Paano ito gumagana

1. `debootstrap` - ginagawa ang base Ubuntu 24.04 system
2. `scripts/chroot-setup.sh` - ini-install ang desktop, apps, Wine, branding at installer sa loob ng system
3. `mksquashfs` - kinocompress ang buong system
4. GRUB (BIOS) + shim/GRUB (UEFI, Secure Boot) + `xorriso` - ginagawa ang hybrid ISO na pwedeng i-boot sa USB o DVD

## License

Ang build scripts at Delima branding ay malayang gamitin at baguhin. Ang bawat app ay may sariling open-source license
(LibreOffice: MPL, GIMP: GPL, atbp.). Hindi ito produkto ng Microsoft; ang "parang Windows" ay tumutukoy lang sa
pamilyar na paraan ng paggamit.
