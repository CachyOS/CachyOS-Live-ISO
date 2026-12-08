#!/bin/bash
# Generate settings.json for headless CLI installer testing
# Usage: TEST_BOOTLOADER=grub TEST_FILESYSTEM=btrfs generate-installer-config.sh [output_path]

set -euo pipefail

OUTPUT="${1:-settings.json}"
BOOTLOADER="${TEST_BOOTLOADER:-grub}"
FILESYSTEM="${TEST_FILESYSTEM:-btrfs}"
DEVICE="${TEST_DEVICE:-/dev/vda}"
HOSTNAME="${TEST_HOSTNAME:-cachyos}"
USERNAME="${TEST_USERNAME:-cachyos}"
PASSWORD="${TEST_PASSWORD:-ILoveCandy}"
KERNEL="${TEST_KERNEL:-linux-cachyos}"
DESKTOP="${TEST_DESKTOP:-kde}"

cat > "$OUTPUT" << EOF
{
    "install_type": "simple",
    "headless_mode": true,
    "allow_auto_partition": true,
    "device": "${DEVICE}",
    "fs_name": "${FILESYSTEM}",
    "hostname": "${HOSTNAME}",
    "locale": "en_US.UTF-8",
    "xkbmap": "us",
    "timezone": "America/New_York",
    "user_name": "${USERNAME}",
    "user_pass": "${PASSWORD}",
    "user_shell": "/bin/bash",
    "root_pass": "${PASSWORD}",
    "kernel": "${KERNEL}",
    "desktop": "${DESKTOP}",
    "bootloader": "${BOOTLOADER}"
}
EOF

echo "Generated ${OUTPUT}: bootloader=${BOOTLOADER} filesystem=${FILESYSTEM} device=${DEVICE}"
