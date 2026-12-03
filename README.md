# HP Pro Tablet 408 – AXP288 charging configuration

This repository configures the AXP288 power-supply driver on HP Pro Tablet 408
systems running Linux (tested by the author on Lubuntu 26.04 / kernel 7.0.0-43).

It installs:

- a systemd service and timer that apply a 40–80% battery policy by changing
  the AXP288 input-current limit;
- a configurable setting in `/etc/default/hp-tablet-charging`;
- a `modules-load.d` file that requests the AXP288-related modules at boot.

## Charge policy

The timer checks battery capacity once per minute and applies hysteresis:

- At or above 80%, it requests the configured pause input-current limit
  (default `0`).
- At or below 40%, it restores the configured charging input-current limit
  (default repository value 1.5 A).
- Between 40% and 80%, it keeps the previous policy state.
- At the first run in the middle band, charging is allowed.

The policy reads battery percentage from
`/sys/class/power_supply/axp288_fuel_gauge/capacity` and changes
`/sys/class/power_supply/axp288_charger/input_current_limit`. It does not
change `constant_charge_current` or `constant_charge_voltage`.

The requested pause value of 0 is not a literal 0 A setting in the AXP288.
The Linux AXP288 driver maps input-current requests below 500 mA to its 100 mA
hardware step. The driver-reported value will therefore be `100000` µA after
requesting 0. In the author's observed tablet workload, this low input limit
stops battery charging; behavior can vary with tablet power consumption.
If the tablet's load is lower than the available input power, the battery may
still charge slowly. Monitor battery capacity and `current_now` after
installation to confirm behavior on each device.

The script stores the last policy mode in
`/var/lib/hp-tablet-charging/mode` so that a reboot between 40% and 80% does
not automatically switch back to charging. The existing normal input-current
configuration is preserved when the installer is run again.

## Electrical safety

The configured charging value is a software input-current limit, not a
measurement of current actually drawn by the tablet. Setting it to
`2000000` (2 A) does not prove that the power supply, cable, Micro-USB
connector, tablet input circuitry, or connector contacts are rated for
continuous 2 A operation.

The tablet previously reported USB charger detection as `SDP=1`, not `DCP`.
Raising the limit bypasses the conservative limit implied by that detection.
Validate each hardware/charger/cable combination under sustained load before
deploying this setting to other tablets. Monitor connector, cable and PSU
temperature and stop if anything becomes unusually hot, unstable, or smells.
A USB power meter can help measure VBUS and current, but some meters interfere
with USB charger detection.

The repository default remains **1.5 A**. Change it to `2000000` only after
independently validating the complete power path. Do not assume that a
Raspberry Pi 5.1 V / 2.5 A supply makes every cable and tablet port safe at 2 A.

## Supported hardware and assumptions

- HP Pro Tablet 408 with X-Powers AXP288
- Linux exposes:
  - `/sys/class/power_supply/axp288_charger`
  - `/sys/class/power_supply/axp288_fuel_gauge`
- `input_current_limit` is writable

The policy timer also handles a charger plugged in after boot: while no charger
is online, it records the desired policy without writing the sysfs value; on a
later timer run after connection, it applies the current policy.

## Configuration

Edit:

```bash
sudo nano /etc/default/hp-tablet-charging
```

Settings use microamps and integer percentages:

```bash
INPUT_CURRENT_LIMIT_UA=2000000
PAUSE_INPUT_CURRENT_LIMIT_UA=0
START_CHARGING_AT_PERCENT=40
STOP_CHARGING_AT_PERCENT=80
```

The charging limit defaults to 1.5 A. Use 2 A only after validating the full
power path. The default pause request is 0, which the AXP288 driver reports
back as its 100 mA minimum input-current step.

## Install

Clone the repository, then run:

```bash
sudo ./install.sh
```

The installer preserves an existing `/etc/default/hp-tablet-charging` file.
It enables the timer, runs the policy once immediately, and checks it every
minute after boot.

Check service and timer status:

```bash
systemctl status hp-tablet-charging.timer --no-pager -l
systemctl status hp-tablet-charging.service --no-pager -l
journalctl -u hp-tablet-charging.service
```

Check live values:

```bash
cat /sys/class/power_supply/axp288_fuel_gauge/capacity
cat /sys/class/power_supply/axp288_fuel_gauge/current_now
cat /sys/class/power_supply/axp288_fuel_gauge/status
cat /sys/class/power_supply/axp288_charger/input_current_limit
```

`current_now` is battery current, not USB input current. Positive values
usually indicate charging and negative values discharging, but readings vary
with workload and battery-management behavior. At 100% and `Full`, a value of
0 is expected and does not by itself verify the pause mode.

To manually run one policy check:

```bash
sudo systemctl start hp-tablet-charging.service
journalctl -u hp-tablet-charging.service -n 10 --no-pager
```

## Kernel modules

The installed file `/etc/modules-load.d/hp-pro-tablet-408.conf` requests:

- `axp288_charger`
- `axp288_fuel_gauge`
- `axp288_adc`
- `extcon_axp288`

On this hardware these modules may already be loaded automatically by the
kernel when the AXP288 platform devices are discovered. The file makes the
request explicit; it does not replace correct ACPI/platform-device discovery.
If a module is unavailable in a particular kernel, inspect `modprobe` and
`dmesg` output rather than forcing a different driver.

## Uninstall

```bash
sudo ./uninstall.sh
```

When the charger is online, uninstall restores the configured normal
input-current limit before removing the policy. It removes only the files
installed by this repository and does not unload kernel modules or alter
firmware settings.
