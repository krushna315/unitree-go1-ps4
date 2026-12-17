#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

ROBOT_USER="${ROBOT_USER:-pi}"
ROBOT_IP="${ROBOT_IP:-192.168.12.1}"
TARGET_DIR="${TARGET_DIR:-/home/pi/Unitree/ps4_controller}"
SERVICE_NAME="go1-ps4-teleop.service"

echo "[1/4] Checking connectivity to ${ROBOT_USER}@${ROBOT_IP}..."
if ! ping -c 1 -W 2 "$ROBOT_IP" >/dev/null 2>&1; then
    echo "Error: Robot at $ROBOT_IP is unreachable. Connect to the robot network first."
    exit 1
fi
echo "Robot is online."

echo "[2/4] Preparing target directory ${TARGET_DIR} on robot..."
ssh "${ROBOT_USER}@${ROBOT_IP}" "mkdir -p '${TARGET_DIR}'"

echo "[3/4] Copying controller, SDK bindings, and systemd unit..."
scp -O "${REPO_ROOT}/src/go1_ps4_controller.py" "${ROBOT_USER}@${ROBOT_IP}:${TARGET_DIR}/go1_ps4_controller.py"
scp -O "${REPO_ROOT}/lib/"*.so "${ROBOT_USER}@${ROBOT_IP}:${TARGET_DIR}/"
scp -O "${REPO_ROOT}/systemd/${SERVICE_NAME}" "${ROBOT_USER}@${ROBOT_IP}:${TARGET_DIR}/${SERVICE_NAME}"

echo "[4/4] Installing and restarting ${SERVICE_NAME}..."
ssh "${ROBOT_USER}@${ROBOT_IP}" "
    sudo systemctl disable --now unitree_go1_ps4.service 2>/dev/null || true
    sudo cp '${TARGET_DIR}/${SERVICE_NAME}' '/etc/systemd/system/${SERVICE_NAME}'
    sudo systemctl daemon-reload
    sudo systemctl enable '${SERVICE_NAME}'
    sudo systemctl restart '${SERVICE_NAME}'
"

echo "Deployment complete. ${SERVICE_NAME} is active on ${ROBOT_IP}."
