# ArchLatam-profile

Perfil archiso de Core Linux (KDE Plasma). La rama de trabajo es `fix-2027`.

## Compilar en otra máquina

Requisitos: `archiso` (`mkarchiso`), `sudo`, `curl`, `pacman-key`,
`sourcecorearch-keyring` y conexión a internet (para los repos
`[core]`/`[extra]`/`[multilib]` y `[core_repo]`).

```bash
git clone https://github.com/archlatam/ArchLatam-profile.git
cd ArchLatam-profile
git switch fix-2027
./buildiso.sh
```

`buildiso.sh` hace automáticamente lo siguiente antes de llamar a `mkarchiso`:

1. Instala `tools/pacman-xfer` en `/usr/local/bin` (host y `airootfs`), como
   respaldo ante un 404 inesperado en `*.sig` (`XferCommand` está comentado en
   ambos `pacman.conf`).
2. Pobla el keyring del host con `pacman-key --init` y
   `--populate archlinux sourcecorearch`. Como `mkarchiso` invoca `pacstrap -G`,
   ese keyring se copia al `airootfs`: así `[core_repo]` verifica la firma de
   `core_repo.db` con `DatabaseRequired TrustedOnly` y `pacman -Q --sysroot` no
   falla al generar `pkglist`.
3. Elimina de la copia temporal (`$WORK_DIR/archiso/airootfs`) los archivos que
   ya instala `core-settings-kde-dev`: `etc/skel/` completo y
   `etc/xdg/kicker-extra-favoritesrc`, `etc/xdg/kde-mimeapps.list` y
   `etc/xdg/menus/applications-kmenuedit.menu`. El repositorio conserva esos
   archivos para comparar; en la ISO los instala el paquete.
4. Llama a `mkarchiso` y renombra la ISO resultante usando `profiledef.sh`.

`WORK_DIR` y `OUT_DIR` se pueden sobrescribir con variables de entorno; por defecto son
`$SCRIPT_DIR/work` y `$SCRIPT_DIR`. No hace falta configurar rutas ni
credenciales de GitHub para compilar.

## Resultado esperado

1. `git clone ... && git switch fix-2027 && ./buildiso.sh`.
2. `buildiso.sh` prepara el keyring del host (que `pacstrap` copia al live),
   limpia los duplicados del `WORK_DIR` y llama a `mkarchiso`.
3. `pacstrap` ya no encuentra archivos sin dueño en esos paths → instala
   `core-settings-kde-dev` desde `[core_repo]` con firma verificada.
4. En la ISO verificar:
   - `pacman -Ql core-settings-kde-dev`
   - `/home/liveuser/.config/plasma-org.kde.plasma.desktop-appletsrc` con
     `applications:firefox-esr.desktop` en `launchers=` y en los favoritos de
     Kickoff, sin `favoritesPortedToKAstats=true`.
   - `~/.config/systemd/user/plasma-login-kwin_wayland.service.d/override.conf`
     presente.
   - Icono de Firefox en el panel y enlaces Support/Issues de Calamares
     abriendo Firefox como `liveuser`.

## Notas

- `packages.x86_64` activa `core-settings-kde-dev` desde `[core_repo]`
  (firmado con la clave `92696E3480C588AA04FEF7DBD7BF0FF5DE135DDD`,
  `SigLevel = PackageRequired DatabaseRequired TrustedOnly`); no se usa
  `core-skel-kde` (obsoleto) ni `core-settings-kde`.
- `SigLevel = Required DatabaseNever` en `[options]` (los repos oficiales no
  publican `.db.sig`, así que no se piden ni hacen rotar la mirrorlist), mientras
  `[core_repo]` exige firma de DB y de paquetes con `TrustedOnly`.
- `XferCommand` está comentado en ambos `pacman.conf` (build y live); el wrapper
  `tools/pacman-xfer` que `buildiso.sh` instala en el host y en `airootfs` queda
  disponible como respaldo ante un 404 inesperado en `*.sig`.
- Las fuentes del paquete están en
  [archlatam/core-settings-kde-dev](https://github.com/archlatam/core-settings-kde-dev)
  (repo privado, licencia MIT); el `.pkg.tar.zst` y su `.sig` se publican
  firmados en [sourcecorearch/core_repo](https://github.com/sourcecorearch/core_repo).
- El keyring del live se inicializa en el primer arranque con
  `pacman-init.service` (`After=time-sync.target`, sin depender de red), antes
  que `pacman-sync.service`, usando `sourcecorearch.gpg` y
  `sourcecorearch-trusted` de `sourcecorearch-keyring`.
- El hook `zzzz98-strip-installed-db.hook` elimina el campo `%INSTALLED_DB%`
  de la DB local al final del build (lo escribe el `libalpm` del host y el
  `pacman` del live no lo reconoce); `zzzz99` borra ambos hooks del live.
- `core-drm-awaiter` retrasa la sesión gráfica hasta que el driver DRM esté
  listo (equivalente a `cachyos-drm-awaiter`).
- El detalle de todos los cambios está en `archiso/AGENT.md`.
