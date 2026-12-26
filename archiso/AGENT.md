# Notas para agentes — Perfil Archiso "Core" (ArchLatam)

Documento de traspaso. Última actualización: 2026-11-05.

## Contexto

- Perfil archiso (`profiledef.sh`, `iso_name="Core"`), KDE Plasma 6, usuario `liveuser`.
- El home del liveuser se genera desde `airootfs/etc/skel` durante la compilación (confirmado: `/home/liveuser` de la ISO es una copia de skel).
- Directorio de trabajo de esta sesión: `/home/m4teo/Proyectos/archiso`.
- Copias de referencia (más antiguas, no tocar salvo indicación):
  - `/home/m4teo/Proyectos/archiso_a`
  - `/home/m4teo/Proyectos/ArchLatam-Iso`
- Repo git destino: `/home/m4teo/Proyectos/ArchLatam-Iso`
  - Remoto: `https://github.com/archlatam/ArchLatam-profile.git`
  - Rama: `main`
- La carpeta `/home/m4teo/Proyectos/archiso` NO es un repo git.

## Cambios hechos (2026-11-05)

### 1. Favoritos de Kickoff

Archivo: `airootfs/etc/xdg/kicker-extra-favoritesrc`

Contenido actual:

```ini
[General]
Prepend=applications:org.kde.konsole.desktop;applications:org.kde.dolphin.desktop;applications:firefox-esr.desktop;applications:archlatam-welcome.desktop;applications:systemsettings.desktop;applications:gparted.desktop
IgnoreDefaults=true
```

Motivo:

- KDE lee este archivo con `KConfigGroup::readXdgListEntry()`: separador `;`, escape `\`.
- Antes estaba separado por comas, por lo que todo el `Prepend` era un único ítem inválido.
- Al guardar el `ordering`, KConfig escapaba las comas como `\,` → aparecían barras invertidas en `kactivitymanagerd-statsrc` y los favoritos no se creaban.
- El `:` no es separador entre aplicaciones: forma parte del id de recurso `applications:<archivo>.desktop`.

### 2. Eliminado `airootfs/etc/skel/.config/kactivitymanagerd-statsrc`

Motivo:

- Era redundante y frágil: estaba atado a `instance-3` y al UUID de actividad `07206855-a7ab-4524-bdc2-2aaf6c8e6851`.
- Ahora Kickoff genera el orden en el primer arranque con `portOldFavorites()` a partir de `kicker-extra-favoritesrc`.

Reglas asociadas:

- NO definir `favoritesPortedToKAstats` en `plasma-org.kde.plasma.desktop-appletsrc` (debe quedar ausente o en `false`).
- Si alguna vez se copia el home de una sesión en vivo, no poner `favoritesPortedToKAstats=true` sin incluir también la base de KActivities (`~/.local/share/kactivitymanagerd/resources/`) y el estado (`~/.local/state/kactivitymanagerdstaterc`).
- `airootfs/etc/skel/.config/kactivitymanagerdrc` se dejó: solo define la actividad por defecto, no interfiere.

### 3. Botones de ventana a la derecha

Archivo: `airootfs/etc/skel/.config/kwinrc`

Se agregó:

```ini
[org.kde.kdecoration2]
ButtonsOnLeft=M
ButtonsOnRight=IAX
```

Resultado: `[menú]` a la izquierda y `[minimizar] [maximizar] [cerrar]` a la derecha (`X` al final = el botón más a la derecha).

Códigos de botón (KWin):

- `M` menú de ventana
- `X` cerrar
- `I` minimizar
- `A` maximizar
- `S` en todos los escritorios
- `H` ayuda
- `F`/`B` mantener arriba/abajo
- `E` excluir de capturas
- El orden de la cadena es el orden en pantalla de izquierda a derecha.

Importante:

- `ButtonsOnRight=IAX` es el orden estándar (minimizar, maximizar, cerrar). Si se omite, KWin usa el default `HIAX` y aparece también el botón de ayuda.
- La configuración efectiva va en `kwinrc`. `kdedefaults/kwinrc` solo define el tema/plugin de Breeze.

### 4. Navegador: Firefox ESR y enlaces de Calamares

- `packages.x86_64`: `firefox-esr-bin` (instala `/usr/share/applications/firefox-esr.desktop`, `Icon=firefox-esr` y `/usr/share/pixmaps/firefox-esr.png`). `brave-origin-bin` eliminado.
- Panel (icontasks): `launchers=...,applications:firefox-esr.desktop` en `plasma-org.kde.plasma.desktop-appletsrc`. **No usar `preferred://browser`**: resolvía a `open-browser-liveuser.desktop` sin icono («brave (liveuser)»).
- Kickoff: `applications:firefox-esr.desktop` en el `Prepend` de `/etc/xdg/kicker-extra-favoritesrc`.
- `open-browser-liveuser.desktop` tiene `Name=Firefox (liveuser)` e `Icon=firefox-esr`; su script ejecuta `/usr/bin/firefox-esr` como `liveuser` con el entorno de la sesión (DISPLAY/XAUTHORITY/DBUS). Escribe `~/browser-open.log` para diagnosticar.
- Calamares corre como root vía `pkexec-wrapper`. `xdg-open` con `XDG_CURRENT_DESKTOP=KDE` ignora `$BROWSER` y llama a `kde-open`; por eso los botones Support/Issues no abrían navegador. Se agregó `/usr/local/bin/kde-open` (shim que pasa http(s) a `open-browser-liveuser`) y `pkexec-wrapper` antepone `/usr/local/bin` al `PATH`. Ambos scripts tienen permiso `755` en `file_permissions` de `profiledef.sh`.

### 5. Resolución nativa: espera DRM antes del display manager

CachyOS no fija resolución: usa KMS/EDID y retrasa `display-manager.service` hasta que el driver DRM real está listo (`cachyos-drm-awaiter`, noviembre 2026). Nuestro perfil lo replica sin paquetes de CachyOS:

- `airootfs/usr/lib/systemd/system-generators/core-drm-awaiter` (755): generador que detecta el módulo GPU por vendor (`i915`/`xe`, `amdgpu`/`radeon`, `nvidia_drm`/`nouveau`, `virtio_gpu`…), respeta `module_blacklist=`/`blacklist`/`modeset=0`, escribe reglas `softdep` para que el iGPU cargue antes que NVIDIA, marca `sys-module-<mod>.device` con udev y genera `core-drm-cards-wait.service` + `core-drm-await.target`, con drop-ins `After/Wants` en `plasmalogin.service`, `display-manager.service` y `getty@tty1.service`.
- `airootfs/usr/lib/systemd/scripts/core-drm-cards-wait` (755): `udevadm wait --timeout=20` sobre los nodos `/sys/class/drm/card*` (o `/dev/dri/by-path/...-card`) cuyo driver esté en la lista.
- `airootfs/etc/skel/.config/systemd/user/plasma-login-kwin_wayland.service.d/override.conf`: `kwin_wayland --no-lockscreen --no-global-shortcuts --no-kactivities --locale1`, igual que CachyOS.
- Se desactiva con `nomodeset` o `core-drm-awaiter.disable` en la línea de kernel; si no hay GPU DRM o están todos blacklisteados, el generador no hace nada.
- En QEMU con `-vga virtio` el modalias PCI resuelve a `virtio_pci`; `normalize_module()` lo convierte a `virtio_gpu` (igual que CachyOS). VMware/QXL/VirtualBox se detectan directamente como `vmwgfx`/`qxl`/`vboxvideo`.
- No se instalan `xf86-video-vmware` ni `xf86-input-vmmouse`: con Wayland + `mesa`/`vmwgfx` los DDX de Xorg son innecesarios (CachyOS tampoco los incluye). Están disponibles en `core_repo` si hiciera falta un fallback X11.
- `remove-nvidia` también limpia herramientas de VM solo en hardware real (`systemd-detect-virt` = `none`): desactiva `vboxservice`/`vmtoolsd`/`qemu-guest-agent` y desinstala `virtualbox-guest-utils`, `virtualbox-guest-utils-nox`, `open-vm-tools` y `qemu-guest-agent`. En VM no se toca nada; `spice-vdagent` nunca se quita.
- No hay `kscreenrc`/`xrandr` con resolución fija: KWin/KScreen toman el modo preferido del EDID. Para EDID roto, el parche sería `drm.edid_firmware=...` (ArchWiki), no este mecanismo.

### 6. Rama `fix-profile`: prueba de `core-settings-kde-dev`

- `packages.x86_64` activa `core-settings-kde-dev` desde `[archlatam]`.
- `airootfs/etc/skel` se conserva **temporalmente** para la prueba: mkarchiso copia `airootfs` antes de instalar paquetes (`_make_custom_airootfs` → `_make_packages`), por lo que los archivos del paquete sobrescriben a los del perfil dentro de la ISO. La migración limpia (borrar el skel duplicado) se hará solo después de validar.
- `repo-local/x86_64/` versiona el `.pkg.tar.zst`. `buildiso.sh` lo copia a `$HOME/archlatam/x86_64`, ejecuta `repo-add` sobre `archlatam.db.tar.gz` y reescribe el `Server = file:///home/m4teo/...` de `pacman.conf` usando `$HOME`. `WORK_DIR` y `OUT_DIR` también pasan a usar `$HOME`.
- Así se puede clonar la rama en otra máquina y compilar sin editar rutas absolutas. `core_repo` no se toca.

### 6b. Resolución final (rama `fix-2027`): `[core_repo]` firmado

- `core-settings-kde-dev` se publicó firmado en `sourcecorearch/core_repo/x86_64`
  (DB y paquete con `.sig` de 119 bytes; clave `92696E3480C588AA04FEF7DBD7BF0FF5DE135DDD`).
  `[archlatam]` queda comentado y `repo-local/` se saca del repo y se ignora en `.gitignore`.
- Los `.sig` salieron de Git LFS (commit `5d4f60b` de `core_repo`): son blobs
  normales servidos por `raw.githubusercontent.com`; los paquetes grandes
  siguen en LFS (`x86_64/.gitattributes`).
- `libalpm` reutilizaba el host `media.githubusercontent.com` de la redirección
  LFS del paquete para pedir su `.sig` (404). Se agregó
  `XferCommand = /usr/local/bin/pacman-xfer %u %o` (wrapper `tools/pacman-xfer`)
  en `archiso/pacman.conf` y `archiso/airootfs/etc/pacman.conf`, manteniendo
  `[core_repo] SigLevel = PackageRequired DatabaseRequired TrustedOnly` y
  `SigLevel = Required DatabaseNever` global (los repos oficiales no publican
  `.db.sig`, por lo que no se solicitan y no se recorre la mirrorlist de 295
  espejos). El wrapper es red de seguridad ante un 404 en `*.sig`: evita que
  `curl -f` (código 22) provoque rotación de espejos; otros errores se propagan.
- `buildiso.sh` inicializa un keyring limpio en
  `airootfs/etc/pacman.d/gnupg` (`pacman-key --gpgdir ... --init` y
  `--populate archlinux sourcecorearch`) para que `pacman -Q --sysroot` no
  emita `Public keyring not found / keyring is not writable` al crear
  `pkglist.x86_64.txt`; `pacman-init.service` espera `time-sync.target` (sin
  `network-online.target`) y `pacman-sync.service` va `After=pacman-init.service`.
- `zzzz98-strip-installed-db.hook` limpia `%INSTALLED_DB%` de
  `/var/lib/pacman/local/*/desc` al final del build: el `libalpm` del host
  (`pacman 7.1.0.r9.g54d9411-6`) añade ese campo durante `pacstrap`, pero el
  `pacman 7.1.0.r9.g54d9411-4` del ISO no lo conoce y emitía
  `warning: <paquete>: unknown key '%INSTALLED_DB%' in local database`.
  Lleva `# remove from airootfs!` para que `zzzz99` lo borre del live.

## Verificación ya realizada sobre la ISO anterior

ISO analizada: `/home/m4teo/Proyectos/iso/Core-2026.11.05-x86_64.iso`

- Confirmado el bug: `Prepend` con comas, sin base de KActivities en `/home/liveuser`, sin `favoritesPortedToKAstats`.
- Confirmado que los 6 `.desktop` del `Prepend` existen en `/usr/share/applications` de la ISO.
- Validado con un parser equivalente a `readXdgListEntry()`: el nuevo `Prepend` produce exactamente 6 ítems válidos.
- Captura de una sesión en vivo: `/home/m4teo/Proyectos/skel.new4.zip` (contiene home, base de KActivities, stats, etc.).

## Pendiente

1. Recompilar la ISO.
2. Arranque limpio en VM:
   - Kickoff → Favoritos: Konsole, Dolphin, Firefox ESR, ArchLatam Welcome, System Settings, GParted, en ese orden.
   - Barra de título: `[menú] [cerrar] [minimizar] [maximizar]` a la izquierda, nada a la derecha.
3. Repetir un segundo arranque limpio para confirmar consistencia.
4. Opcional: en la sesión en vivo revisar que `~/.config/kactivitymanagerd-statsrc` tenga `ordering=applications:...` separado por comas (sin `\,`).
5. Si funciona, replicar los cambios en el repo git.

## Merge al repo git (solo cuando la ISO funcione)

Repo: `/home/m4teo/Proyectos/ArchLatam-Iso`

Estado actual del repo (sucio/desactualizado respecto a `archiso`):

- Tiene `favoritesPortedToKAstats=true` en el `appletsrc` del repo: hay que quitarlo o el arreglo de favoritos no funciona.
- Tiene un `kicker-extra-favoritesrc` distinto (con `;` pero sin prefijos `applications:` y sin `systemsettings`).
- Tiene borrados y modificaciones sin commitear (`kactivitymanagerd-statsrc`, `kactivitymanagerdrc`, menús, appletsrc).
- El `kicker-extra-favoritesrc` figura como archivo sin trackear.

Pasos sugeridos:

1. Copiar `airootfs/etc/xdg/kicker-extra-favoritesrc` y `airootfs/etc/skel/.config/kwinrc` desde `archiso` al repo.
2. Eliminar `archiso/airootfs/etc/skel/.config/kactivitymanagerd-statsrc` en el repo.
3. Quitar `favoritesPortedToKAstats=true` de `archiso/airootfs/etc/skel/.config/plasma-org.kde.plasma.desktop-appletsrc` en el repo.
4. Revisar el resto de diferencias del perfil y decidir si se sincroniza todo `archiso` o solo este arreglo.
5. Commit y push a `main`.

## Separadores de listas en KDE (para no repetir el error)

| Archivo / clave | Separador de lista | Ejemplo de ítem |
|---|---|---|
| `kicker-extra-favoritesrc` → `Prepend` | `;` (XDG, escape `\`) | `applications:org.kde.konsole.desktop` |
| `kactivitymanagerd-statsrc` → `ordering` | `,` (KConfig, escape `\,`) | `applications:org.kde.konsole.desktop` |
| `plasma-org.kde.plasma.desktop-appletsrc` → `launchers` | `,` (KConfig) | `applications:org.kde.konsole.desktop` |
| `plasma-org.kde.plasma.desktop-appletsrc` → `favorites` (legacy) | `,` (KConfig) | `applications:org.kde.konsole.desktop` |

- El `\` nunca es separador: es carácter de escape.
- El `:` pertenece al id `applications:<archivo>.desktop`, no separa aplicaciones.

## Datos útiles

- Applet de Kickoff en `plasma-org.kde.plasma.desktop-appletsrc`: id `3`.
- `clientId` que usa Kickoff: `org.kde.plasma.kickoff.favorites.instance-3`.
- Secciones en `kactivitymanagerd-statsrc`: `Favorites-<clientId>-<uuid-actividad>` y `Favorites-<clientId>-global`.
- Código de referencia de KDE: `plasma-workspace/applets/kicker/kastatsfavoritesmodel.cpp` (`portOldFavorites`, `saveOrdering`).
- Compilar (usar el comando habitual del proyecto; ejemplo estándar):
  `sudo mkarchiso -v -w /tmp/archiso-work -o /home/m4teo/Proyectos/iso /home/m4teo/Proyectos/archiso`

## Rollback

- Favoritos: reponer `kactivitymanagerd-statsrc` desde `skel.new4.zip` y volver al `Prepend` anterior. No recomendado: el `Prepend` con comas es inválido.
- Botones: quitar la sección `[org.kde.kdecoration2]` de `kwinrc` (vuelve al default `MSE` / `HIAX`).
