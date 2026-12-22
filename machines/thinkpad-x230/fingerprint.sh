#!/usr/bin/env bash
set -euo pipefail

# ThinkPad X230 fingerprint reader (Upek TouchChip 147e:2020). libfprint already drives it
# (upektc_img), so this only turns it on:
#   - fprintd and Mint's Fingwit with their PAM modules;
#   - the Fingwit PAM profile (fingerprint, or password, for sudo and polkit; never over SSH),
#     replacing the plain fprintd profile.
# The LightDM login screen keeps the password (Fingwit's login-enabled stays off), so login still
# unlocks the GNOME keyring.
# Enrolling a finger is manual: fprintd-enroll, or the Fingwit app. --disable undoes all of it.
mode="${1:---enable}"

case "$mode" in
    --enable)
        if ! lsusb -d 147e:2020 >/dev/null 2>&1; then
            printf 'No Upek 147e:2020 fingerprint reader found; skipping fingerprint setup.\n'
            exit 0
        fi
        sudo apt-get install -y fprintd libpam-fprintd fingwit libpam-fingwit
        sudo pam-auth-update --package --disable fprintd
        sudo pam-auth-update --package --enable fingwit
        printf 'Fingerprint enabled for sudo. Enroll a finger with fprintd-enroll (or the Fingwit app).\n'
        ;;
    --disable)
        sudo pam-auth-update --package --disable fingwit
        printf 'Fingerprint authentication disabled; enrolled prints remain (fprintd-delete "$USER" removes them).\n'
        ;;
    *)
        printf 'Usage: %s [--enable|--disable]\n' "$0" >&2
        exit 2
        ;;
esac
