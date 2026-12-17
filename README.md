# Unitree Go1 — PS4 DualShock 4 Teleoperation

A production-grade, 50 Hz teleoperation and ROS 2/MQTT arbitration daemon for the **Unitree Go1** quadruped robot using a Sony **PS4 DualShock 4** controller.

Built directly on Unitree's **High-Level UDP SDK (`192.168.123.161:8082`)**, it delivers deterministic 20 ms control loops, closed-loop IMU heading hold for stair climbing, anti-stumble gait completion, BMS battery protection, and automatic coexistence with ROS 2 / MQTT autonomous navigation.

---

## Key Features

* **Direct 50 Hz High-Level UDP Control (`port 8082`)**
  Communicates directly with `Legged_sport` at 50 Hz for low-latency manual teleoperation.
* **Automatic PS4 ↔ ROS 2 / MQTT Arbitration**
  * Listens asynchronously to `controller/stick`, `controller/action`, and `cmd_vel` topics on the local Mosquitto broker (`127.0.0.1:1883`).
  * When ROS 2 / MQTT sends motion commands and the PS4 sticks are idle, the daemon automatically yields UDP port `8082` so autonomous navigation runs with zero conflict.
  * Touching any PS4 stick or button **immediately overrides** ROS 2 / MQTT as a safety takeover (with a `0.5 s` cooldown on release), matching the behavior of the official Unitree RF remote.
* **Closed-Loop Stair Climbing Heading Hold**
  * Uses official stair climb crawl (`mode 2`, `gaitType 3`) with `0.08 m` foot-raise delta.
  * Latches the heading setpoint $\psi_0$ on straight climbs and applies proportional yaw-rate correction ($K_p = 1.20$, clamped to $\pm 0.35\text{ rad/s}$) from live IMU yaw telemetry, eliminating open-loop stair drift.
  * Right Stick X provides instant manual steering override.
* **Anti-Stumble Stance Completion**
  * Ramps velocities smoothly to zero in `Mode 2` (`0.60\text{ m/s}^2` in `STAIRS`) on stick release instead of cutting abruptly to `Mode 1`, allowing the MPC gait controller to finish its swing phase and plant all four feet squarely.
* **Dynamic Body Height & Pitch Control (`STAND` Mode)**
  * Hold **D-Pad UP / DOWN** to adjust body height continuously between $-0.10\text{ m}$ and $+0.08\text{ m}$ at $0.12\text{ m/s}$.
  * **Right Stick Y** tilts body pitch up to $\pm 0.35\text{ rad}$ ($\pm 20^\circ$) with smooth auto-centering.
* **BMS Battery Protection & Disconnect Failsafe**
  * Reads real-time battery SOC via `unitree_bms` (`pybind11` bindings).
  * Automatically executes a controlled stop and 4-stage sit-down to `DAMP` at $\le 20\%$ SOC, and blocks standing up at $\le 22\%$ SOC.
  * If Bluetooth disconnects mid-motion, velocities clamp to zero and safe stance is held at 50 Hz until reconnection.

---

## System Architecture

```text
 +-------------------------------------------------------+
 |             PS4 DualShock 4 Controller                |
 |  (Analog Sticks, Face Buttons, L2/R2 Triggers, D-Pad) |
 +---------------------------+---------------------------+
                             | Bluetooth HID (/dev/input/js0)
                             v
 +-------------------------------------------------------+     MQTT (127.0.0.1:1883)
 |            Raspberry Pi (192.168.12.1)                | <--- controller/stick,
 |                                                       |      controller/action, cmd_vel
 |   src/go1_ps4_controller.py (50 Hz Daemon)            |      (ROS 2 / Autonomous Nav)
 |   - Chorded Mode FSM (DAMP, STAND, WALK, STAIRS)      |
 |   - PS4 <-> ROS 2/MQTT Safety Arbiter                 |
 |   - Closed-Loop Stair Yaw Heading Hold (IMU feedback) |
 |   - Slew-Rate Velocity Ramping & BMS Safety Guard     |
 +---------------------------+---------------------------+
                             | UDP Port 8082 (50 Hz)
                             v
 +-------------------------------------------------------+
 |      Unitree Go1 Motion Controller (192.168.123.161)  |
 |                 Binary: Legged_sport                  |
 +-------------------------------------------------------+
```

---

## Controller Mapping

### Mode Chords (Hold `L2` + Button)

| Button Combo | Mode | Description | Allowed From |
| :--- | :--- | :--- | :--- |
| **`L2` + `▲ (Triangle)`** | **`WALK`** | Trot gait (`gaitType 1`), `8 cm` foot raise, 3-DOF velocity | `STAND`, `STAIRS` |
| **`L2` + `✖ (Cross)`** | **`STAIRS`** | Stair crawl (`gaitType 3`), `8 cm` foot raise, closed-loop heading hold | `STAND`, `WALK` |
| **`L2` + `■ (Square)`** | **`STAND`** | Force stand lock (`mode 1`), D-Pad height & Right Stick pitch | `WALK`, `STAIRS` |
| **`L2` + `■ (Square)`** | **`STAND UP`** | 4-stage ascent (`7 → 5 → 6 → 1`) from floor to `STAND` | `DAMP`, `PRONE` |
| **`L2` + `⭕ (Circle)`** | **`SIT DOWN`** | 4-stage descent (`1 → 6 → 5 → 7`) to resting flat in `DAMP` | `STAND` |

### Analog Sticks & D-Pad

| Input | Mode | Function | Range |
| :--- | :--- | :--- | :--- |
| **Left Stick `Y`** | `WALK` | Forward / Backward ($V_x$) | $+1.50\text{ m/s}$ / $-1.00\text{ m/s}$ |
| **Left Stick `X`** | `WALK` | Lateral Strafe ($V_y$) | $\pm 1.00\text{ m/s}$ |
| **Right Stick `X`** | `WALK` | Yaw Turn ($V_{\text{yaw}}$) | $\pm 2.50\text{ rad/s}$ |
| **Left Stick `Y`** | `STAIRS` | Ascent / Descent ($V_x$) | $+0.20\text{ m/s}$ / $-0.15\text{ m/s}$ |
| **Right Stick `X`** | `STAIRS` | Manual Steering Override | $\pm 0.50\text{ rad/s}$ |
| **Right Stick `Y`** | `STAND` | Body Pitch Tilt | $\pm 0.35\text{ rad}$ ($\pm 20^\circ$), auto-centers |
| **D-Pad `UP` / `DOWN`** | `STAND` | Body Height Adjust | $-0.10\text{ m}$ to $+0.08\text{ m}$ at $0.12\text{ m/s}$ |

---

## Repository Structure

```text
├── src/
│   ├── __init__.py
│   └── go1_ps4_controller.py                    # Main 50 Hz UDP teleoperation & MQTT arbiter
├── lib/
│   ├── robot_interface_high_level.*.so          # Unitree High-Level UDP SDK (aarch64)
│   └── unitree_bms.*.so                         # pybind11 BMS telemetry bindings (aarch64)
├── systemd/
│   └── go1-ps4-teleop.service                   # Systemd unit file
├── scripts/
│   ├── deploy.sh                                # Deploy to robot & restart systemd service
│   └── view_logs.sh                             # Stream live journalctl telemetry logs
├── requirements.txt                             # Optional Python dependencies (paho-mqtt)
├── LICENSE                                      # Apache 2.0 License
└── README.md
```

---

## Quick Start

### 1. Pair the PS4 DualShock 4 on the Robot Pi
Hold **Share + PS** on the controller until the light bar double-flashes, then pair via `bluetoothctl` on the robot:
```bash
ssh pi@192.168.12.1
bluetoothctl
# Inside bluetoothctl:
agent on
default-agent
scan on
pair <CONTROLLER_MAC>
trust <CONTROLLER_MAC>
connect <CONTROLLER_MAC>
```
Verify `/dev/input/js0` appears:
```bash
ls -la /dev/input/js*
```

### 2. Install Optional MQTT Support (on Robot Pi)
If you want automatic PS4 ↔ ROS 2/MQTT arbitration:
```bash
pip3 install -r requirements.txt
```

### 3. Deploy to the Robot
Connect your workstation to the robot's network (`192.168.12.1`) and run:
```bash
./scripts/deploy.sh
```
You can override target host/user/path via environment variables if needed:
```bash
ROBOT_USER=pi ROBOT_IP=192.168.12.1 ./scripts/deploy.sh
```

### 4. View Live Telemetry & Logs
```bash
./scripts/view_logs.sh
```

---

## License

Licensed under the [Apache License 2.0](LICENSE).
