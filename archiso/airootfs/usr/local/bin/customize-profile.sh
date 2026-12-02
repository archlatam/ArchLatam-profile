#!/bin/bash

# autor: archlatam Core Linux

systemctl enable NetworkManager
systemctl enable bluetooth
systemctl enable plasmalogin
systemctl enable remove-nvidia

xdg-user-dirs-update || true
