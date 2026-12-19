# CPU Performance Tune (`install-cpu-performance-tune.sh`)

Installs a `systemd` oneshot service and helper script for the **Dell G15 5510** on Linux to unlock CPU frequency scaling, disable BD PROCHOT throttling, raise the MSR/MMIO RAPL sustained PL1 limit to 135 W (and disable the MMIO RAPL cap), and apply the `performance` platform thermal profile on boot and resume from sleep.

## What It Does

Running [`install-cpu-performance-tune.sh`](./install-cpu-performance-tune.sh) creates and enables:

- **Helper script:** `/usr/local/sbin/cpu-performance-tune.sh`
- **Systemd unit:** `/etc/systemd/system/cpu-min-freq.service` (runs after `multi-user.target`, `suspend.target`, `hibernate.target`, and `hybrid-sleep.target`)

On each boot or resume, `/usr/local/sbin/cpu-performance-tune.sh` applies the following settings:

1. **Disable BD PROCHOT (optional):** If `msr-tools` (`rdmsr` / `wrmsr`) is installed and `/dev/cpu/0/msr` is available, clears bit 0 of MSR `0x1FC` across all CPUs.
2. **CPU Frequency & Governor:** Sets `intel_pstate` bounds (`min_perf_pct=16`, `max_perf_pct=100`) and configures every `cpufreq/policy*` with:
   - `scaling_governor`: `performance`
   - `energy_performance_preference`: `performance`
   - `scaling_min_freq`: `800000` kHz (800 MHz)
   - `scaling_max_freq`: `5000000` kHz (5.0 GHz)
3. **MSR & MMIO RAPL Power Limits:** Raises sustained PL1 to `135000000` (135 W) on both MSR RAPL (`/sys/class/powercap/intel-rapl/intel-rapl:0/constraint_0_power_limit_uw`) and MMIO RAPL (`/sys/class/powercap/intel-rapl-mmio/intel-rapl-mmio:0/constraint_0_power_limit_uw`), and disables the MMIO RAPL constraint (`enabled=0`) so sustained CPU power is not capped at 45 W.
4. **Platform Thermal Profile:** Writes `performance` to all `/sys/class/platform-profile/*/profile` interfaces (e.g., `alienware-wmi`, `dell-pc`).
5. **Automatic EC/BIOS Fan Control:** Resets manual fan overrides (`fan*_boost=0` on `alienware_wmi`, `pwm*_enable=2` on `dell_smm`) so the EC/BIOS manages fan curves automatically under the `performance` profile.

## Prerequisites

- Linux with `systemd` and `sudo`
- Optional: `msr-tools` (required for disabling BD PROCHOT via MSR `0x1FC`)

## Usage

Make sure the script is executable and run it (it will automatically re-run with `sudo` if not invoked as root):

```bash
chmod +x install-cpu-performance-tune.sh
./install-cpu-performance-tune.sh
```

At the end of installation, the script reloads `systemd`, enables and restarts `cpu-min-freq.service`, and prints the active sysfs values for verification.

## Configuration

Default tuning values are defined near the top of [`install-cpu-performance-tune.sh`](./install-cpu-performance-tune.sh):

| Variable | Default | Description |
| --- | --- | --- |
| `MIN_FREQ_KHZ` | `800000` | Minimum scaling frequency (kHz) |
| `MAX_FREQ_KHZ` | `5000000` | Maximum scaling frequency (kHz) |
| `MIN_PERF_PCT` | `16` | `intel_pstate` minimum performance (%) |
| `MAX_PERF_PCT` | `100` | `intel_pstate` maximum performance (%) |
| `GOVERNOR` | `performance` | CPU `scaling_governor` |
| `EPP` | `performance` | `energy_performance_preference` |
| `RAPL_PL1_UW` | `135000000` | MSR & MMIO RAPL PL1 limit (µW) |
| `PLATFORM_PROFILE` | `performance` | Platform thermal profile |

Edit these variables and re-run `./install-cpu-performance-tune.sh` to apply changes.

## Managing & Uninstalling

Check service status:

```bash
systemctl status cpu-min-freq.service
```

Disable and remove the installed service and helper script:

```bash
sudo systemctl disable --now cpu-min-freq.service
sudo rm -f /etc/systemd/system/cpu-min-freq.service /usr/local/sbin/cpu-performance-tune.sh
sudo systemctl daemon-reload
```
