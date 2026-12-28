#!/usr/bin/env bash
# buildiso.sh — compila la ISO live de Core Linux con mkarchiso.
# Adaptado del flujo de CachyOS (buildiso.sh + util-iso.sh).
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROFILE_DIR="${SCRIPT_DIR}/archiso"
WORK_DIR="${WORK_DIR:-${SCRIPT_DIR}/work}"
OUT_DIR="${OUT_DIR:-${SCRIPT_DIR}}"
BUILD_LOG="${BUILD_LOG:-${SCRIPT_DIR}/build.log}"

# --- Opciones ---
SIGN=false
KEEP_WORK=false

usage() {
    echo "Uso: ${0##*/} [opciones]"
    echo "  -s    Firmar la ISO con GPG (clave: variable GPGKEY o la clave por defecto)"
    echo "  -k    Conservar el directorio de trabajo al terminar"
    echo "  -h    Mostrar esta ayuda"
}

while getopts "skh" opt; do
    case "${opt}" in
        s) SIGN=true ;;
        k) KEEP_WORK=true ;;
        h) usage; exit 0 ;;
        *) usage; exit 1 ;;
    esac
done

# Comprobar la clave antes de compilar, no al final
if [[ "${SIGN}" == true ]]; then
    if ! gpg --list-secret-keys ${GPGKEY:+"${GPGKEY}"} 2>/dev/null | grep -q '^sec'; then
        echo "ERROR: no hay clave privada GPG disponible para firmar" >&2
        exit 1
    fi
    GPG_TTY="$(tty || true)"
    export GPG_TTY
fi

# --- Autenticar sudo una vez y mantener vivo el timestamp durante el build ---
# El build dura ~12 min; si el timestamp de sudo caduca, la limpieza final pide
# la contraseña de nuevo (y sudo espera la del usuario, no la de root).
if ! sudo -v; then
    echo "ERROR: no se pudo autenticar sudo (usa tu contraseña de usuario, no la de root)" >&2
    exit 1
fi
(
    while :; do
        sleep 60
        sudo -n -v || exit 0
    done
) &
SUDO_KEEPALIVE_PID=$!

# Duplicar toda la salida (incluido mkarchiso/pacstrap) en build.log
: > "${BUILD_LOG}"
exec > >(tee "${BUILD_LOG}") 2>&1

# Antes de registrar el trap: cleanup_work_dir hace `sudo rm -rf "${WORK_DIR}"`
if [[ "${WORK_DIR}" == "${SCRIPT_DIR}" ]]; then
    echo "ERROR: WORK_DIR no puede ser la raíz del proyecto (${SCRIPT_DIR})" >&2
    exit 1
fi

# --- Limpieza garantizada del directorio de trabajo ---
# mkarchiso crea archivos como root, así que borrar requiere sudo.
has_submounts() {
    findmnt -rno TARGET | grep -F -- "${WORK_DIR}/" >/dev/null
}

show_time() {
    printf '==> Tiempo total: %d min %d s\n' $((SECONDS / 60)) $((SECONDS % 60))
}

cleanup_work_dir() {
    local status=$?
    trap - EXIT                      # evita recursión
    kill "${SUDO_KEEPALIVE_PID:-}" 2>/dev/null || true
    show_time
    if [[ "${KEEP_WORK}" == true ]]; then
        echo "==> Se conserva ${WORK_DIR}"
        exit "${status}"
    fi
    if has_submounts; then
        echo "AVISO: hay montajes dentro de ${WORK_DIR}; no se borra" >&2
        exit 1
    fi
    if [[ -n "${WORK_DIR:-}" && -d "${WORK_DIR}" ]]; then
        if mountpoint -q "${WORK_DIR}" 2>/dev/null; then
            sudo umount -l "${WORK_DIR}"
        fi
        echo "==> Limpiando ${WORK_DIR}"
        sudo rm -rf -- "${WORK_DIR}"
    fi
    exit "${status}"                 # conserva el código de salida original
}
trap cleanup_work_dir EXIT

ISO_VERSION="$(grep -m1 '^iso_version=' "${PROFILE_DIR}/profiledef.sh" | cut -d'"' -f2)"
ISO_NAME="$(grep -m1 '^iso_name=' "${PROFILE_DIR}/profiledef.sh" | cut -d'"' -f2)"

echo "==> Core Linux ISO ${ISO_VERSION}"
echo "    Profile: ${PROFILE_DIR}"
echo "    Work:    ${WORK_DIR}"
echo "    Out:     ${OUT_DIR}"

# --- Limpiar directorio de trabajo ---
if has_submounts; then
    echo "ERROR: hay montajes dentro de ${WORK_DIR}; desmóntalos primero" >&2
    trap - EXIT
    exit 1
fi
if mountpoint -q "${WORK_DIR}" 2>/dev/null; then
    sudo umount -l "${WORK_DIR}"
fi
sudo rm -rf "${WORK_DIR}"
mkdir -p "${WORK_DIR}"

# --- Copiar el perfil al work dir ---
cp -a "${PROFILE_DIR}" "${WORK_DIR}/archiso"

# --- MOTD: mensaje que se ve al iniciar sesión en la terminal ---
cat > "${WORK_DIR}/archiso/airootfs/etc/motd" <<MOTD
Bienvenido a Core Linux ${ISO_VERSION} (sistema live)
https://github.com/archlatam

Para instalar, ejecuta: archlatam-installer

MOTD

# --- Instalar el wrapper de XferCommand (host y sistema live) ---
echo "==> Instalando ${SCRIPT_DIR}/tools/pacman-xfer"
sudo install -m 755 "${SCRIPT_DIR}/tools/pacman-xfer" /usr/local/bin/pacman-xfer
install -d -m 755 "${WORK_DIR}/archiso/airootfs/usr/local/bin"
install -m 755 "${SCRIPT_DIR}/tools/pacman-xfer" "${WORK_DIR}/archiso/airootfs/usr/local/bin/pacman-xfer"

# --- Poblar el keyring del host (pacstrap -G lo copia al airootfs) ---
echo "==> Poblando keyring (archlinux, sourcecorearch)"
sudo pacman-key --init
sudo pacman-key --populate archlinux sourcecorearch

# --- Evitar conflicto de archivos: estos paths los instala core-settings-kde-dev ---
# El repo conserva airootfs/etc/skel para comparar; solo se quita de la copia
# temporal que usa mkarchiso, porque pacstrap no sobrescribe archivos sin dueño.
rm -rf "${WORK_DIR}/archiso/airootfs/etc/skel"
rm -f  "${WORK_DIR}/archiso/airootfs/etc/xdg/kicker-extra-favoritesrc" \
       "${WORK_DIR}/archiso/airootfs/etc/xdg/kde-mimeapps.list" \
       "${WORK_DIR}/archiso/airootfs/etc/xdg/menus/applications-kmenuedit.menu"

# El permiso de este archivo ya no aplica: lo fija el paquete.
sed -i '\|\["/etc/skel/Desktop/archlatam-welcome.desktop"\]|d' \
    "${WORK_DIR}/archiso/profiledef.sh"

# --- Parche mkarchiso: evitar el timer de keyring durante el build ---
if grep -q 'archlinux-keyring-wkd-sync.timer' /usr/bin/mkarchiso; then
    echo "==> mkarchiso ya está parcheado (keyring timer)"
else
    echo "==> Parcheando /usr/bin/mkarchiso (keyring timer)"
    sudo sed 's|_run_once _make_customize_airootfs|_run_once _make_customize_airootfs\n\trm -f "${pacstrap_dir}/usr/lib/systemd/system/timers.target.wants/archlinux-keyring-wkd-sync.timer"|' -i /usr/bin/mkarchiso
fi

mkdir -p "${OUT_DIR}"

# --- Compilar ---
echo "==> mkarchiso"
sudo mkarchiso -v -w "${WORK_DIR}" -o "${OUT_DIR}" "${WORK_DIR}/archiso"

# --- Renombrar y generar artefactos ---
final="${OUT_DIR}/${ISO_NAME}-${ISO_VERSION}-x86_64.iso"
if [[ ! -f "${final}" ]]; then
    echo "ERROR: no se encontró ${final}" >&2
    exit 1
fi

pkglist="${WORK_DIR}/iso/arch/pkglist.x86_64.txt"
if [[ -f "${pkglist}" ]]; then
    cp "${pkglist}" "${final%.iso}.pkgs.txt"
fi

(cd "${OUT_DIR}" && sha256sum "${final##*/}" > "${final##*/}.sha256")

if [[ "${SIGN}" == true ]]; then
    echo "==> Firmando la ISO"
    gpg --detach-sign --yes ${GPGKEY:+-u "${GPGKEY}"} "${final}"
else
    rm -f "${final}.sig"             # evita dejar una firma de una ISO anterior
fi

echo "==> Listo: ${final}"
