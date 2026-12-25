#!/bin/bash


systemctl enable NetworkManager
systemctl enable bluetooth
systemctl enable plasmalogin
systemctl enable remove-nvidia
systemctl enable load-nouveau
systemctl enable pacman-sync

xdg-user-dirs-update || true
