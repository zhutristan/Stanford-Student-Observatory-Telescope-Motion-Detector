-- Telescope motion indicator for ArduPilot (Lua scripting)
--
-- Drives the Pixhawk's OWN onboard notification LED and buzzer port directly -
-- no relay, no AUX pin, no external transistor/wiring needed.
--
-- Live state, not a one-shot alarm:
--   IDLE   -> slow green heartbeat blink, silent (proves the system is alive
--             and monitoring; dead silence = unpowered, not "safe")
--   MOVING -> fast red flash + beep, repeating for as long as rotation is detected
--
-- Uses raw/filtered gyro rate (deg/s), not fused attitude or GPS - a telescope
-- mount rotates, it doesn't translate, so angular rate is the right signal.
--
-- Setup:
--   1. SCR_ENABLE = 1, reboot.
--   2. Copy this file to APM/scripts/motion_alarm.lua on the SD card.
--   3. Plug the stock buzzer+safety-switch module into the Pixhawk's BUZZER
--      port (the one that ships with most Pixhawk kits) - that port already
--      has its own driver circuit, nothing else to wire.
--
-- NOTE ON notify:handle_rgb_id()/notify:play_tune(): exact call signatures and
-- tune-string syntax can shift slightly between ArduPilot versions. If you get
-- a Lua error naming one of these, check the Messages panel for the exact
-- error text and we'll adjust - same process as the gyro binding earlier.
--
-- If ahrs:get_gyro() isn't available on your firmware version, switch to
-- ins:get_gyro(0) instead (raw IMU instance 0) - same Vector3f-in-rad/s shape.

local ON_THRESHOLD_DEGS  = 0.8   -- smoothed angular rate (deg/s) that counts as "moving" -- calibrated on bench, noise floor settled under ~0.7 deg/s
local OFF_THRESHOLD_DEGS = 0.5   -- must drop below this to go back to idle (hysteresis, avoids chatter)
local ON_CONFIRM_SAMPLES  = 3    -- consecutive above-threshold samples required to latch MOVING
local OFF_CONFIRM_SAMPLES = 5    -- consecutive below-threshold samples required to drop back to IDLE
local AVG_WINDOW = 10            -- samples averaged together (10 samples @ 10Hz = ~1s smoothing)

local LED_ID = 0                 -- scripting LED override slot
local HEARTBEAT_ON_MS  = 80      -- blink length while idle
local HEARTBEAT_PERIOD_MS = 4000 -- time between idle heartbeat blinks
local MOVING_BEEP_ON_MS = 150    -- beep/flash length while moving
local MOVING_BEEP_PERIOD_MS = 300 -- time between beeps while moving (150 on / 150 off)
local MOVING_TUNE = "MFT200L8C"  -- short single-note beep - adjust if it sounds wrong/doesn't play

local LOOP_MS = 100              -- ~10 Hz sampling

local samples = {}
local sample_idx = 1
local sample_count = 0

local state = "IDLE"             -- "IDLE" or "MOVING"
local on_streak = 0
local off_streak = 0

local heartbeat_phase_start = 0
local moving_phase_start = 0
local output_on = false

local last_print_ms = 0

local function set_output(on, r, g, b, tune)
  if on then
    notify:handle_rgb_id(r, g, b, LED_ID)
  else
    notify:handle_rgb_id(0, 0, 0, LED_ID)
  end
  if on and not output_on and tune then
    notify:play_tune(tune)
  end
  output_on = on
end

function update()
  local now = millis():toint()

  local gyro = ahrs:get_gyro()  -- Vector3f, rad/s -- swap to ins:get_gyro(0) if this binding is missing
  local mag_degs = math.deg(math.sqrt(gyro:x()^2 + gyro:y()^2 + gyro:z()^2))

  samples[sample_idx] = mag_degs
  sample_idx = (sample_idx % AVG_WINDOW) + 1
  if sample_count < AVG_WINDOW then sample_count = sample_count + 1 end

  local sum = 0
  for i = 1, sample_count do sum = sum + samples[i] end
  local avg_degs = sum / sample_count

  if avg_degs > ON_THRESHOLD_DEGS then
    on_streak = on_streak + 1
    off_streak = 0
  elseif avg_degs < OFF_THRESHOLD_DEGS then
    off_streak = off_streak + 1
    on_streak = 0
  else
    on_streak = 0
    off_streak = 0
  end

  if state == "IDLE" and on_streak >= ON_CONFIRM_SAMPLES then
    state = "MOVING"
    gcs:send_text(5, "MOTION DETECTED (" .. string.format("%.4f", avg_degs) .. " deg/s)")
  elseif state == "MOVING" and off_streak >= OFF_CONFIRM_SAMPLES then
    state = "IDLE"
    gcs:send_text(6, "Motion stopped")
  end

  if state == "MOVING" then
    -- fast red flash + beep while moving, more attention-grabbing than a steady tone
    local phase = now - moving_phase_start
    if phase < 0 or phase >= MOVING_BEEP_PERIOD_MS then
      moving_phase_start = now
      phase = 0
    end
    set_output(phase < MOVING_BEEP_ON_MS, 255, 0, 0, MOVING_TUNE)
  else
    -- heartbeat: brief silent green pulse every HEARTBEAT_PERIOD_MS, off otherwise
    local phase = now - heartbeat_phase_start
    if phase < 0 or phase >= HEARTBEAT_PERIOD_MS then
      heartbeat_phase_start = now
      phase = 0
    end
    set_output(phase < HEARTBEAT_ON_MS, 0, 255, 0, nil)
  end

  -- periodic calibration printout (every ~2s) so you can watch real values in Mission Planner
  if now - last_print_ms > 2000 then
    last_print_ms = now
    gcs:send_text(7, "gyro avg=" .. string.format("%.4f", avg_degs) .. " deg/s state=" .. state)
  end

  return update, LOOP_MS
end

return update, 1000
