#!/usr/bin/env bash
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
    exec sudo "$0" "$@"
fi

SERVICE_PATH="/etc/systemd/system/cpu-min-freq.service"
HELPER_PATH="/usr/local/sbin/cpu-performance-tune.sh"

MIN_FREQ_KHZ="800000"
MAX_FREQ_KHZ="5000000"
MIN_PERF_PCT="16"
MAX_PERF_PCT="100"
GOVERNOR="performance"
EPP="performance"
RAPL_PL1_UW="135000000"
PLATFORM_PROFILE="performance"

cat > "${HELPER_PATH}" <<EOF
#!/usr/bin/env bash
set -euo pipefail

# Disable BD PROCHOT (MSR 0x1FC bit 0) if msr-tools is installed
if command -v rdmsr >/dev/null 2>&1 && command -v wrmsr >/dev/null 2>&1; then
    modprobe msr 2>/dev/null || true
    if [[ -c /dev/cpu/0/msr ]]; then
        val="\$(rdmsr -p 0 -d 0x1FC)"
        wrmsr -a 0x1FC "\$((val & ~1))"
    fi
fi

# CPU frequency limits (full 800 MHz - 5.0 GHz range) & performance governor
if [[ -w /sys/devices/system/cpu/intel_pstate/max_perf_pct ]]; then
    echo "${MAX_PERF_PCT}" > /sys/devices/system/cpu/intel_pstate/max_perf_pct
fi
if [[ -w /sys/devices/system/cpu/intel_pstate/min_perf_pct ]]; then
    echo "${MIN_PERF_PCT}" > /sys/devices/system/cpu/intel_pstate/min_perf_pct
fi

for d in /sys/devices/system/cpu/cpufreq/policy*; do
    [[ -d "\$d" ]] || continue
    [[ -w "\$d/scaling_governor" ]] && echo "${GOVERNOR}" > "\$d/scaling_governor" || true
    [[ -w "\$d/energy_performance_preference" ]] && echo "${EPP}" > "\$d/energy_performance_preference" || true
    [[ -w "\$d/scaling_max_freq" ]] && echo "${MAX_FREQ_KHZ}" > "\$d/scaling_max_freq" || true
    [[ -w "\$d/scaling_min_freq" ]] && echo "${MIN_FREQ_KHZ}" > "\$d/scaling_min_freq" || true
done

# Raise sustained PL1 to 135W on MSR RAPL and disable/raise MMIO RAPL PL1 cap
RAPL_MSR_DIR="/sys/class/powercap/intel-rapl/intel-rapl:0"
if [[ -d "\${RAPL_MSR_DIR}" ]]; then
    [[ -w "\${RAPL_MSR_DIR}/constraint_0_power_limit_uw" ]] && echo "${RAPL_PL1_UW}" > "\${RAPL_MSR_DIR}/constraint_0_power_limit_uw" || true
fi

RAPL_MMIO_DIR="/sys/class/powercap/intel-rapl-mmio/intel-rapl-mmio:0"
if [[ -d "\${RAPL_MMIO_DIR}" ]]; then
    [[ -w "\${RAPL_MMIO_DIR}/constraint_0_power_limit_uw" ]] && echo "${RAPL_PL1_UW}" > "\${RAPL_MMIO_DIR}/constraint_0_power_limit_uw" || true
    [[ -w "\${RAPL_MMIO_DIR}/enabled" ]] && echo "0" > "\${RAPL_MMIO_DIR}/enabled" || true
fi

# Switch platform thermal/fan profiles (alienware-wmi, dell-pc) to performance
for p in /sys/class/platform-profile/*/profile; do
    [[ -w "\$p" ]] && echo "${PLATFORM_PROFILE}" > "\$p" || true
done

# Let EC/BIOS manage fans automatically under the performance profile (no 100% manual lock)
for hw in /sys/class/hwmon/hwmon*; do
    [[ -r "\$hw/name" ]] || continue
    name="\$(cat "\$hw/name")"
    case "\$name" in
        alienware_wmi)
            for b in "\$hw"/fan*_boost; do
                [[ -w "\$b" ]] && echo 0 > "\$b" 2>/dev/null || true
            done
            ;;
        dell_smm)
            for en in "\$hw"/pwm*_enable; do
                [[ -w "\$en" ]] && echo 2 > "\$en" 2>/dev/null || true
            done
            ;;
    esac
done
EOF

chmod 0755 "${HELPER_PATH}"

cat > "${SERVICE_PATH}" <<EOF
[Unit]
Description=Unlock CPU clocks, disable BD PROCHOT, >45W RAPL, and performance thermal profile
After=multi-user.target suspend.target hibernate.target hybrid-sleep.target

[Service]
Type=oneshot
ExecStart=${HELPER_PATH}
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target suspend.target
EOF

systemctl daemon-reload
systemctl enable cpu-min-freq.service
systemctl restart cpu-min-freq.service

echo "Installed and enabled ${SERVICE_PATH}"
echo "governor: $(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_governor)"
echo "epp: $(cat /sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference)"
echo "min_perf_pct: $(cat /sys/devices/system/cpu/intel_pstate/min_perf_pct)"
echo "max_perf_pct: $(cat /sys/devices/system/cpu/intel_pstate/max_perf_pct)"
echo "cpu0 scaling_min_freq: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_min_freq)"
echo "cpu0 scaling_max_freq: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq)"
echo "rapl-msr pl1_uw: $(cat /sys/class/powercap/intel-rapl/intel-rapl:0/constraint_0_power_limit_uw 2>/dev/null || echo N/A)"
echo "rapl-mmio enabled: $(cat /sys/class/powercap/intel-rapl-mmio/intel-rapl-mmio:0/enabled 2>/dev/null || echo N/A)"
echo "rapl-mmio pl1_uw: $(cat /sys/class/powercap/intel-rapl-mmio/intel-rapl-mmio:0/constraint_0_power_limit_uw 2>/dev/null || echo N/A)"
for p in /sys/class/platform-profile/*/profile; do
    echo "$(basename "$(dirname "$p")") ($(cat "$(dirname "$p")/name")): $(cat "$p")"
done
