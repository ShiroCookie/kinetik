#!/bin/bash
# Starts the game against Monado (open-source OpenXR runtime) with simulated
# controllers and checks that both controllers get a profile and are tracked.
# Needs: monado-service, mesa-vulkan-drivers (lavapipe), xvfb. Run via:
#   xvfb-run -a -s "-screen 0 1920x1080x24" tools/xr_smoke_test.sh path/to/godot
set -u
GODOT=${1:-godot}
LOG=$(mktemp -d)
export XR_RUNTIME_JSON=/usr/share/openxr/1/openxr_monado.json
export QWERTY_ENABLE=1
export XRT_COMPOSITOR_FORCE_XCB=1
export VK_ICD_FILENAMES=$(ls /usr/share/vulkan/icd.d/lvp_icd*.json | head -1)
rm -f /tmp/monado_comp_ipc "${XDG_RUNTIME_DIR:-/tmp}/monado_comp_ipc"
# monado-service needs an open stdin.
(sleep 600 | monado-service) > "$LOG/monado.log" 2>&1 &
sleep 5
timeout 300 "$GODOT" --rendering-method mobile --rendering-driver vulkan --quit-after 300 > "$LOG/godot.log" 2>&1
pkill -f monado-service
grep "Kinetik" "$LOG/godot.log"
if grep -q "Links: .* · getrackt | Rechts: .* · getrackt" "$LOG/godot.log"; then
  echo "OK: beide Controller getrackt"
  exit 0
fi
echo "FEHLER: Controller nicht getrackt"
grep -E "XR_ERROR|ERROR" "$LOG/godot.log" | head -20
exit 1
