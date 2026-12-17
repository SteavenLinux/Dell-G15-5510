# Dell G15 5510 Linux Tweaks

Scripts, fixes, and configuration utilities for running Linux on the **Dell G15 5510**.

## Contents

- **[`cpu-performance-tune/`](./cpu-performance-tune/)** — Installs a `systemd` service and helper script ([`install-cpu-performance-tune.sh`](./cpu-performance-tune/install-cpu-performance-tune.sh)) to unlock full CPU clock scaling, disable BD PROCHOT throttling, raise/disable the 45 W MMIO RAPL cap, and apply the `performance` platform thermal profile on boot and resume. See [`cpu-performance-tune/README.md`](./cpu-performance-tune/README.md) for details.

## Quick Start

```bash
cd cpu-performance-tune
chmod +x install-cpu-performance-tune.sh
./install-cpu-performance-tune.sh
```
