#!/bin/bash
# Run installer tests locally using quickemu + quicktest
#
# Prerequisites:
#   - quickemu installed
#   - qemu-desktop installed
#   - tesseract-data-eng, ffmpeg, imagemagick installed
#   - A CachyOS ISO file in ./machines/cachyos-dailylive/ (or specify ISO_PATH)
#
# Usage:
#   ./run-tests-local.sh                                    # Show usage
#   ./run-tests-local.sh grub btrfs                         # Run single CLI combo
#   ./run-tests-local.sh --calamares grub btrfs             # Run single Calamares combo
#   ./run-tests-local.sh --list                             # List all combos
#   ./run-tests-local.sh --all                              # Run all combos
#   ISO_PATH=/path/to/cachyos.iso ./run-tests-local.sh ...  # Use specific ISO

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
QUICKTEST_DIR="${SCRIPT_DIR}/quicktest"
QUICKTEST_REPO="https://github.com/quickemu-project/quicktest"
MACHINES_DIR="${SCRIPT_DIR}/machines"
RESULTS_DIR="${SCRIPT_DIR}/results"
TESTCASES_DIR="${SCRIPT_DIR}/testcases"
INSTALLER="cli"

BOOTLOADERS=(grub systemd-boot refind limine)
FILESYSTEMS=(btrfs xfs ext4 f2fs zfs)

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

usage() {
    echo "Usage: $0 [--cli|--calamares] [bootloader] [filesystem]"
    echo "       $0 [--cli|--calamares] --list"
    echo "       $0 [--cli|--calamares] --all"
    echo ""
    echo "Examples:"
    echo "  $0 grub btrfs                  # Test CLI installer with grub + btrfs"
    echo "  $0 --calamares systemd-boot ext4"
    echo "  $0 --all                       # Run all 20 combinations"
    echo "  $0 --list                      # List all combinations"
    echo ""
    echo "Environment variables:"
    echo "  ISO_PATH    Path to CachyOS ISO (default: auto-detect in machines/)"
    echo "  DISPLAY_VM  Set to 'sdl' or 'spice' to show VM window (default: none)"
}

check_deps() {
    local missing=()
    for cmd in quickemu qemu-system-x86_64 tesseract ffmpeg; do
        command -v "$cmd" &>/dev/null || missing+=("$cmd")
    done
    if ! command -v magick &>/dev/null && ! command -v convert &>/dev/null; then
        missing+=("imagemagick")
    fi
    if [ ${#missing[@]} -gt 0 ]; then
        echo -e "${RED}Missing dependencies: ${missing[*]}${NC}"
        echo "Install with: sudo pacman -S quickemu qemu-desktop tesseract-data-eng ffmpeg imagemagick"
        exit 1
    fi
}

setup_quicktest() {
    if [ ! -d "$QUICKTEST_DIR" ]; then
        echo -e "${YELLOW}Cloning quicktest...${NC}"
        git clone "$QUICKTEST_REPO" "$QUICKTEST_DIR"
    fi
}

setup_iso() {
    if [ -n "${ISO_PATH:-}" ]; then
        mkdir -p "$MACHINES_DIR/cachyos-dailylive"
        ln -sf "$(realpath "$ISO_PATH")" "$MACHINES_DIR/cachyos-dailylive/"
    fi

    local iso_count
    iso_count=$(find "$MACHINES_DIR" -name "*.iso" 2>/dev/null | wc -l)
    if [ "$iso_count" -eq 0 ]; then
        echo -e "${RED}No ISO found in $MACHINES_DIR/cachyos-dailylive/${NC}"
        echo "Either place an ISO there or set ISO_PATH=/path/to/cachyos.iso"
        exit 1
    fi
}

run_single_test() {
    local bootloader="$1"
    local filesystem="$2"
    local testcase="test_install_${INSTALLER}"
    local test_label="${INSTALLER}/${bootloader}/${filesystem}"
    local scale_cmd="convert"
    command -v magick &>/dev/null && scale_cmd="magick"

    echo -e "${YELLOW}▶ Testing: ${test_label}${NC}"

    rm -f "$MACHINES_DIR/cachyos-dailylive/disk.qcow2" \
          "$MACHINES_DIR/cachyos-dailylive/OVMF_VARS.fd"

    local exit_code=0
    TEST_BOOTLOADER="$bootloader" \
    TEST_FILESYSTEM="$filesystem" \
    QT_NOTIFY="false" \
    QT_OPEN_RESULTS="false" \
    QT_QUICKGET_SKIP="true" \
    QT_SCALE_COMMAND="$scale_cmd" \
    QT_TESTCASES_DIR="$TESTCASES_DIR" \
    QUICKEMU_DISPLAY="${DISPLAY_VM:-none}" \
    QUICKEMU_VM_DIR="$MACHINES_DIR" \
        "$QUICKTEST_DIR/quicktest" "$testcase" cachyos dailylive || exit_code=$?

    local latest_run
    latest_run=$(ls -dt "$RESULTS_DIR/cachyos/dailylive/$testcase"/* 2>/dev/null | head -n1 || true)
    if [ -n "$latest_run" ] && [ -d "$latest_run" ]; then
        local combo_dir="${RESULTS_DIR}/${INSTALLER}-${bootloader}-${filesystem}"
        rm -rf "$combo_dir"
        mv "$latest_run" "$combo_dir"
    fi

    if [ $exit_code -eq 0 ]; then
        echo -e "${GREEN}✅ PASSED: ${test_label}${NC}"
    else
        echo -e "${RED}❌ FAILED: ${test_label}${NC}"
    fi
    return $exit_code
}

run_all_tests() {
    local passed=0 failed=0 total=0
    local failed_combos=()

    for bootloader in "${BOOTLOADERS[@]}"; do
        for filesystem in "${FILESYSTEMS[@]}"; do
            total=$((total + 1))
            if run_single_test "$bootloader" "$filesystem"; then
                passed=$((passed + 1))
            else
                failed=$((failed + 1))
                failed_combos+=("${bootloader}/${filesystem}")
            fi
        done
    done

    echo ""
    echo "==============================="
    echo "Results ($INSTALLER): $passed/$total passed, $failed failed"
    if [ ${#failed_combos[@]} -gt 0 ]; then
        echo "Failed:"
        for combo in "${failed_combos[@]}"; do
            echo "  - $combo"
        done
    fi
    echo "Results in: $RESULTS_DIR/"
    echo "==============================="

    [ $failed -eq 0 ]
}

list_combos() {
    echo "Available test combinations (${#BOOTLOADERS[@]} × ${#FILESYSTEMS[@]} = $(( ${#BOOTLOADERS[@]} * ${#FILESYSTEMS[@]} ))):"
    for bootloader in "${BOOTLOADERS[@]}"; do
        for filesystem in "${FILESYSTEMS[@]}"; do
            echo "  $bootloader  $filesystem"
        done
    done
}

case "${1:-}" in
    --cli)
        INSTALLER="cli"; shift ;;
    --calamares)
        INSTALLER="calamares"; shift ;;
esac

case "${1:-}" in
    --help|-h|"")
        usage; exit 0 ;;
    --list)
        list_combos; exit 0 ;;
esac

check_deps
setup_quicktest
setup_iso

case "${1:-}" in
    --all)
        run_all_tests ;;
    *)
        bootloader="${1:?Bootloader required}"
        filesystem="${2:?Filesystem required}"
        run_single_test "$bootloader" "$filesystem"
        ;;
esac
