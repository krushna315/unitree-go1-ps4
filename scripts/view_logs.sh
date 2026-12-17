#!/usr/bin/env bash
set -euo pipefail

ROBOT_USER="${ROBOT_USER:-pi}"
ROBOT_IP="${ROBOT_IP:-192.168.12.1}"
SERVICE_NAME="go1-ps4-teleop.service"

exec ssh "${ROBOT_USER}@${ROBOT_IP}" "journalctl -u '${SERVICE_NAME}' -b -f -a --no-pager"
