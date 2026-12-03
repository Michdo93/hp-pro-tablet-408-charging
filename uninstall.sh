#!/usr/bin/bash
set -euo pipefail

if [[ "$EUID" -ne 0 ]]; then
    echo "Please run as root: sudo $0" >&2
    exit 1
fi

CONFIG_FILE="/etc/default/hp-tablet-charging"
LIMIT_FILE="/sys/class/power_supply/axp288_charger/input_current_limit"
ONLINE_FILE="/sys/class/power_supply/axp288_charger/online"

# Stop periodic changes before restoring the normal configured limit.
systemctl disable --now hp-tablet-charging.timer 2>/dev/null || true
systemctl stop hp-tablet-charging.service 2>/dev/null || true

if [[ -r "$CONFIG_FILE" && -w "$LIMIT_FILE" && -r "$ONLINE_FILE" ]] &&
   [[ "$(/usr/bin/cat "$ONLINE_FILE")" == "1" ]]; then
    # shellcheck disable=SC1090
    . "$CONFIG_FILE"
    if [[ -v INPUT_CURRENT_LIMIT_UA && "$INPUT_CURRENT_LIMIT_UA" =~ ^[0-9]+$ ]] &&
       (( INPUT_CURRENT_LIMIT_UA > 0 )); then
        printf '%s\n' "$INPUT_CURRENT_LIMIT_UA" > "$LIMIT_FILE"
    fi
fi

rm -f /etc/systemd/system/hp-tablet-charging.timer
rm -f /etc/systemd/system/hp-tablet-charging.service
rm -f /usr/local/sbin/hp-tablet-charging
rm -f /etc/default/hp-tablet-charging
rm -f /etc/modules-load.d/hp-pro-tablet-408.conf
rm -rf /var/lib/hp-tablet-charging
systemctl daemon-reload
systemctl reset-failed hp-tablet-charging.service hp-tablet-charging.timer 2>/dev/null || true

echo "Uninstalled. The configured normal input-current limit was restored when the charger was online."
echo "Kernel modules already loaded remain loaded until reboot."
