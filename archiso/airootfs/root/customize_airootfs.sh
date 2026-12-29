#!/usr/bin/env bash
set -euo pipefail

# pacstrap ejecuta fontconfig.hook contra el root del host, no contra el
# airootfs, por lo que el ISO queda sin caché de fuentes y los glifos Nerd
# Font (PUA) de fastfetch se ven como tofu en la sesión live.
# mkarchiso corre este script con arch-chroot al final del build, cuando ya
# están instaladas todas las fuentes y antes de crear el squashfs.
/usr/bin/fc-cache -f -s
