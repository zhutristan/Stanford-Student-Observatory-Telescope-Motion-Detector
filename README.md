# Stanford Student Observatory Telescope Motion Detector

Built a low-cost motion and collision-warning system for the 24" Cassegrain/Newtonian telescope at the Stanford Student Observatory from a repurposed Pixhawk 2.4.8 drone flight controller.

<img width="1440" height="1920" alt="4c7a2c15-8e05-453f-817c-5e8f33f7e87a" src="https://github.com/user-attachments/assets/5d137d1e-5a53-4d2f-aaf3-8c6a79eadfdb" /> Me with the 24" telescope and the motion detector

## Motivation

The 24" Cassegrain/Newtonian telescope at the Stanford Student Observatory is a powerful and popular instrument for Stanford students and faculty. However, during operation the mount can moves extremely slowly (from ~3 to 0.01 degrees/sec) and nearly silently making it a collision hazard for items, researchers, or tour groups in the relatively small observatory dome.

Through an open call to Physics lab students from Dr. Adam Mantz, I designed and built this motion detector alarm, which is now installed and in active use at the observatory.

## How it works

The detector runs entirely on a Pixhawk 2.4.8's built-in sensors and ArduPilot's onboard Lua scripting engine:

- Reads live angular velocity from the onboard gyroscope (`ahrs:get_gyro()`, falling back to `ins:get_gyro(0)`), sampled at **10 Hz**
- Applies a 10-sample (~1 second) moving average to smooth sensor noise
- Runs a hysteresis-based state machine so the alarm doesn't chatter on/off at the trigger boundary:

| State | Condition | Indicator |
|---|---|---|
| **IDLE** | rotation rate stays below ~0.5°/s | onboard LED blinks green every 4 s (confirms it's powered and running) |
| **MOVING** | rotation rate exceeds ~0.8°/s for 3+ consecutive samples | LED flashes red + buzzer beeps (150 ms on/off) until motion drops back below threshold for 5+ consecutive samples |

Sensitivity Note: The Pixhawk's gyroscope hardware itself is sensitive down to ~0.001°/s — well below the alarm's trigger thresholds — so the limiting factor on detection speed is the toggeable thresholds/averaging window above, not the sensor itself. Additionally, the Pixhawk can sampling frequency can be up to ~400 Hz. Both the 0.8°/s threshold and the 10 Hz sampling rate were  experimentally determined to be ideal threshold for this use case. 

## Hardware

- **Pixhawk 2.4.8** flight controller uses its built-in gyroscope and buzzer
- Powered via **micro-USB** or a **LiPo battery**, either of which is sufficient to run the detector standalone (no companion computer or ground link required once configured)
- Mounted directly on the telescope mount

## Getting Started

### 1. Install QGroundControl

Download and install [QGroundControl](http://qgroundcontrol.com/) on a laptop — this is only needed for the one-time setup/flashing below and for optional live gyroscope data readout. 

### 2. Enable scripting on the Pixhawk

1. Connect the Pixhawk to your computer via micro-USB and open QGroundControl.
2. Go to **Vehicle Setup → Parameters**, search for `SCR_ENABLE`, and set it to `1`.
3. Reboot the flight controller.

### 3. Load the firmware

1. Grab [`motion_alarm_firmware.lua`](motion_alarm_firmware.lua) from this repo.
2. Connect to the Pixhawk's file system (via QGroundControl's MAVFTP file browser, or by pulling the microSD card directly) and copy the script into the `APM/scripts/` folder.
3. Reboot the Pixhawk.

### 4. Confirm it's running

Power the board on (micro-USB or LiPo) — a **green blink every 4 seconds** means the script is running and the telescope is reading as stationary. Rotate the mount past ~0.8°/s and the LED should switch to rapid red flashing with an audible beep.

### 5. \[Optional: Live Readout]

In QGroundControl, click on the logo/main icon and select "fly". Ignoring all error messages (except power issues), the flight log should print the live degrees/sec readout of the onboard sensors as well as the status (IDLE or MOVING). 

## Configuration

All thresholds live as constants at the top of `motion_alarm_firmware.lua` and can be tuned for a different mount or sensitivity requirement:

| Parameter | Default | Meaning |
|---|---|---|
| `ON_THRESHOLD_DEGS` | 0.8 °/s | rotation rate that triggers the MOVING alarm |
| `OFF_THRESHOLD_DEGS` | 0.5 °/s | rotation rate the mount must drop below to return to IDLE |
| `AVG_WINDOW` | 10 samples | smoothing window (~1 s at 10 Hz) |
| `LOOP_MS` | 100 ms | script update rate (10 Hz) |
| `MOVING_BEEP_PERIOD_MS` | 300 ms | buzzer on/off cycle while alarmed |
| `HEARTBEAT_PERIOD_MS` | 4000 ms | idle "I'm alive" blink interval |



https://github.com/user-attachments/assets/380203ec-c648-4a38-8ba8-aae3bbdc4e06

Quick demonstration video (still attached to old drone body)

## Acknowledgments

Built in response to an open call from **Dr. Adam Mantz** for the Stanford Student Observatory. Currently installed and in active use protecting staff and visitors during telescope operation.

## Disclaimer

This is a supplementary visual/audible warning aid, not a certified safety interlock — it does not stop or override telescope motion. Always maintain situational awareness around the mount regardless of alarm state.
