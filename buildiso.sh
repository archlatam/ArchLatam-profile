#!/usr/bin/env bash
# buildiso.sh — compila la ISO live de Core Linux con mkarchiso.
# Adaptado del flujo de CachyOS (buildiso.sh + util-iso.sh).
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROFILE_DIR="${SCRIPT_DIR}/archiso"
WORK_DIR="${WORK_DIR:-${SCRIPT_DIR}/work}"
OUT_DIR="${OUT_DIR:-${SCRIPT_DIR}}"

# Antes de registrar el trap: cleanup_work_dir hace `sudo rm -rf "${WORK_DIR}"`
if [[ "${WORK_DIR}" == "${SCRIPT_DIR}" ]]; then
    echo "ERROR: WORK_DIR no puede ser la raíz del proyecto (${SCRIPT_DIR})" >&2
    exit 1
fi

# --- Limpieza garantizada del directorio de trabajo ---
# mkarchiso crea archivos como root, así que borrar requiere sudo.
cleanup_work_dir() {
    local status=$?
    trap - EXIT                      # evita recursión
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
if mountpoint -q "${WORK_DIR}" 2>/dev/null; then
    sudo umount -l "${WORK_DIR}"
fi
sudo rm -rf "${WORK_DIR}"
mkdir -p "${WORK_DIR}"

# --- Copiar el perfil al work dir ---
cp -a "${PROFILE_DIR}" "${WORK_DIR}/archiso"

# --- Preparar el repo local [archlatam] con los paquetes versionados ---
LOCAL_REPO_DIR="${HOME}/archlatam/x86_64"
PKG_REPO_DIR="${SCRIPT_DIR}/repo-local/x86_64"
if compgen -G "${PKG_REPO_DIR}/*.pkg.tar.zst" >/dev/null; then
    echo "==> Preparando ${LOCAL_REPO_DIR} desde ${PKG_REPO_DIR}"
    if compgen -G "${PKG_REPO_DIR}/*.sha256" >/dev/null; then
        echo "==> Verificando checksums en ${PKG_REPO_DIR}"
        (cd "${PKG_REPO_DIR}" && sha256sum -c *.sha256)
    fi
    mkdir -p "${LOCAL_REPO_DIR}"
    (
        cd "${LOCAL_REPO_DIR}"
        for src_pkg in "${PKG_REPO_DIR}"/*.pkg.tar.zst; do
            pkg="$(basename "$src_pkg")"
            cp -f "$src_pkg" "${LOCAL_REPO_DIR}/"
            repo-add archlatam.db.tar.gz "$pkg"
        done
    )
fi

# --- Hacer portable la ruta file:// del repo [archlatam] ---
sed -i "s|file:///home/m4teo/|file://${HOME}/|" "${WORK_DIR}/archiso/pacman.conf"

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
shopt -s nullglob
isos=("${OUT_DIR}"/"${ISO_NAME}"-*.iso)
if ((${#isos[@]} == 0)); then
    echo "ERROR: no se encontró la ISO generada en ${OUT_DIR}" >&2
    exit 1
fi

iso="${isos[0]}"
final="${OUT_DIR}/${ISO_NAME}-${ISO_VERSION}-x86_64.iso"
if [[ "${iso}" != "${final}" ]]; then
    mv -f "${iso}" "${final}"
fi

pkglist="${WORK_DIR}/iso/arch/pkglist.x86_64.txt"
if [[ -f "${pkglist}" ]]; then
    cp "${pkglist}" "${final%.iso}.pkgs.txt"
fi

sha256sum "${final}" > "${final}.sha256"

echo "==> Listo: ${final}"
