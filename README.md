# ArchLatam-profile

Perfil archiso de Core Linux (KDE Plasma). La rama de trabajo es `fix-profile`.

## Compilar en otra máquina

Requisitos: `mkarchiso`, `sudo`, `repo-add` (pacman-contrib) y conexión a internet
(para los repos `[core]`/`[extra]` y `[core_repo]`).

```bash
git clone https://github.com/archlatam/ArchLatam-profile.git
cd ArchLatam-profile
git switch fix-profile
./buildiso.sh
```

`buildiso.sh` hace automáticamente lo siguiente antes de llamar a `mkarchiso`:

1. Copia `repo-local/x86_64/*.pkg.tar.zst` a `$HOME/archlatam/x86_64` y ejecuta
   `repo-add` sobre `archlatam.db.tar.gz` (sincroniza `.db` y `.files`).
2. Reescribe en la copia del perfil el `Server = file:///home/m4teo/...` de
   `pacman.conf` para usar `$HOME`. `WORK_DIR` y `OUT_DIR` quedan en la raíz del
   script: `${SCRIPT_DIR}/work` y `${SCRIPT_DIR}` (la ISO se genera junto a
   `buildiso.sh`). Ambos se pueden override con variables de entorno.
3. Elimina de la copia temporal (`$WORK_DIR/archiso/airootfs`) los archivos que
   ya instala `core-settings-kde-dev`: `etc/skel/` completo y
   `etc/xdg/kicker-extra-favoritesrc`, `etc/xdg/kde-mimeapps.list` y
   `etc/xdg/menus/applications-kmenuedit.menu`. El repositorio conserva esos
   archivos para comparar; en la ISO los instala el paquete.
4. Llama a `mkarchiso` y renombra la ISO resultante usando `profiledef.sh`.

No hace falta configurar rutas ni credenciales de GitHub para compilar.

## Resultado esperado

1. `git clone ... && git switch fix-profile && ./buildiso.sh`.
2. `buildiso.sh` prepara `$HOME/archlatam/x86_64` desde `repo-local/`, reescribe
   el `file://` con `$HOME`, limpia los duplicados del `WORK_DIR`
   (`<raíz del repo>/work`) y llama a `mkarchiso`; la ISO queda en la raíz del
   repo junto a `buildiso.sh`.
3. `pacstrap` ya no encuentra archivos sin dueño en esos paths → instala
   `core-settings-kde-dev` sin conflicto.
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

- `packages.x86_64` activa `core-settings-kde-dev` desde `[archlatam]`; no se
  usa `core-skel-kde` (obsoleto) ni `core-settings-kde`.
- Las fuentes del paquete están en
  [archlatam/core-settings-kde-dev](https://github.com/archlatam/core-settings-kde-dev)
  (repo privado, licencia MIT). El tarball compilado se versiona aquí en
  `repo-local/x86_64/` junto a su `.sha256`; `buildiso.sh` lo valida con
  `sha256sum -c` antes de copiarlo al repo local e indexarlo.
- `core-drm-awaiter` retrasa la sesión gráfica hasta que el driver DRM esté
  listo (equivalente a `cachyos-drm-awaiter`).
- El detalle de todos los cambios está en `archiso/AGENT.md`.
