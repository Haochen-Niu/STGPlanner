#!/usr/bin/env bash
# Headless STGPlanner exploration demo (Gazebo Scene4, Jackal + VLP-16).
# Env: DEMO_SECONDS (wall-clock exploration budget, default 1200),
#      DEMO_OUT (where the exploration logs are copied; default: new temp dir),
#      DEMO_MIN_AREA / DEMO_MIN_DIST (PASS thresholds, default 200 m^2 / 20 m).
set -eo pipefail

DEMO_SECONDS="${DEMO_SECONDS:-1200}"
DEMO_OUT="${DEMO_OUT:-$(mktemp -d)}"
REPO=/ws/src/STGPlanner
mkdir -p "$DEMO_OUT"
if [ ! -w "$DEMO_OUT" ]; then
    echo "[demo] DEMO_OUT=$DEMO_OUT is not writable by $(id -un) (uid $(id -u)); chmod it or use --user"
    echo "[demo] RESULT: FAIL"
    exit 1
fi

# shellcheck disable=SC1091
source /ws/devel/setup.bash

# The Jackal lidar is a gpu_ray sensor: it needs an OpenGL context. Without an NVIDIA
# device use Xvfb + Mesa llvmpipe (software rendering).
if [ -z "${DISPLAY:-}" ]; then
    export DISPLAY=:99
    Xvfb :99 -screen 0 1280x1024x24 -nolisten tcp >/dev/null 2>&1 &
    XVFB_PID=$!
    sleep 2
fi
if ! ls /dev/nvidia0 >/dev/null 2>&1; then
    export LIBGL_ALWAYS_SOFTWARE=1
    echo "[demo] no NVIDIA device: software OpenGL (llvmpipe) for the gpu_ray lidar"
fi

rm -f "$REPO"/files/exploration_data/*.txt
export ROS_LOG_DIR="$DEMO_OUT/ros_log"

echo "[demo] launching Gazebo Scene4 + robot_move + STG explorer (budget ${DEMO_SECONDS}s wall time)"
roslaunch --screen "$REPO/docker/demo.launch" max_time:="$DEMO_SECONDS" > "$DEMO_OUT/roslaunch.log" 2>&1 &
LAUNCH_PID=$!

status=0
python3 "$REPO/docker/demo_monitor.py" --timeout $((DEMO_SECONDS + 240)) --pid "$LAUNCH_PID" \
    --data "$REPO/files/exploration_data" || status=$?

kill -INT "$LAUNCH_PID" 2>/dev/null || true
for _ in $(seq 1 30); do kill -0 "$LAUNCH_PID" 2>/dev/null || break; sleep 1; done
kill -KILL "$LAUNCH_PID" 2>/dev/null || true
pkill -KILL -x gzserver 2>/dev/null || true
[ -n "${XVFB_PID:-}" ] && kill "$XVFB_PID" 2>/dev/null || true

cp "$REPO"/files/exploration_data/*.txt "$DEMO_OUT"/ 2>/dev/null || true
grep -E "WARN|ERROR|exploration process|total_time" "$DEMO_OUT/roslaunch.log" | grep -v "TF_REPEATED_DATA\|Shadow" | tail -n 15 || true
echo "[demo] logs in $DEMO_OUT"
python3 "$REPO/docker/demo_monitor.py" --summary --data "$DEMO_OUT" || status=$?
exit "$status"
