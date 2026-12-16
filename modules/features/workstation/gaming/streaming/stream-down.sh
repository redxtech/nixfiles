#!/usr/bin/env bash
set -euo pipefail

output="${1:?missing primary output name}"

systemctl --user stop vibepollo-idle-inhibit.service 2>/dev/null || true
umbriel config unset "output.${output}.mode" 2>/dev/null || true
