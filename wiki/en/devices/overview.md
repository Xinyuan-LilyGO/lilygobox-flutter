---
title: Supported Devices & Controls
description: Check supported LILYGO hardware models, wired live device controls, battery telemetry, and AI hardware tools.
---

# Supported Devices & Controls

LilygoBox targets the LILYGO **ESP32-P4** hardware family. Click any device card under **Devices** to open its live views (**Overview** → **Information** / **Battery** → **Connection**).

## Listed Hardware Models

| Model | Revision | Default Wireless Chip | Product Image |
| --- | --- | --- | --- |
| **T-Display-P4 Air** | V1 | `esp32c5` | Placeholder icon (`blur_on`) |
| **T-Display-P4** | V1 | `esp32c6` | Built-in transparent WebP |
| **T-Display-P4** | V2 | `esp32c5` | Placeholder icon (`blur_on`) |
| **T-Glasses-P4** | V1 | `esp32c5` | Placeholder icon (`blur_on`) |

## Live Controls & Telemetry

When offline, control cards are dimmed and disabled (retaining the last known values), while **Information** and **Battery** remain readable.

| Module | Supported Controls & Ranges | View |
| --- | --- | --- |
| **Screen** | On/Off, Lock/Unlock (when reported), Brightness **`10 – 100`**, Rotation **`0° / 90° / 180° / 270°`** (with confirmation) | Overview |
| **Auto-lock timeout** | **`15 / 30 / 60 / 120 / 300 / 600 s`** or **Never (`0`)** (disabled on older firmware without the field) | Overview |
| **Sound & volume** | Mute / unmute toggle, volume slider **`0 – 100`** | Overview |
| **Haptics** | On/Off toggle, strength slider **`0 – 100`** | Overview |
| **Battery telemetry** | Percentage, voltage (V), current (mA), temp (°C), health (%), ETA charge/remaining (shown when current exceeds `30 mA`) | Battery |
| **Rated capacity** | Editable (`1 – 65535 mAh` protocol range, validated against device bounds) | Battery |
| **Device name** | Editable (non-empty, UTF-8 ≤ **`64` bytes**, no control chars) | Information |
| **OTA firmware update** | Main (`esp32p4`) + wireless (`esp32c5`/`c6`) with local/device cache reuse & remote task observation | Information |

## AI Device Control Tools (6)

Once paired, AI agents can invoke 6 approval-exempt device tools:

- **`get_device_state`**: Read online/paired device states and audio bindings.
- **`open_device_page`**: Open one of 9 device pages (`home`, `cit`, `radio`, `music`, `files`, `compass`, `agent`, `camera`, `settings`).
- **`set_device_screen`**: Screen power, unlock, brightness (`10–100`), rotation, and lock timeout.
- **`set_device_audio`**: Mute and volume (`0–100`).
- **`set_device_haptic`**: Enable and strength (`0–100`).
- **`capture_device_camera`**: Capture a native JPEG via `GET /api/v1/camera/snapshot` and inject it into chat.

## Two-Way AI Chat & Speech Sync

- When a device mic or speaker is bound, `wss://<ip>:<port>/api/v1/audio` streams bidirectional **16 kHz mono 16-bit PCM** and pushes live voice states (`listening`/`standby`/`muted`/`thinking`/`speaking`) plus captions (truncated at `260` chars).
- Up to **20** recent chat messages sync to the device (title ≤ `95 B`, body ≤ `384 B`, error ≤ `128 B`), supporting replies sent from the board.

<div class="lb-device-banner">
  <img src="/images/t_display_p4.webp" alt="T-Display-P4" />
  <div>
    <strong>Ready to pair your device?</strong>
    <p style="margin:6px 0 0;color:var(--vp-c-text-2);font-size:0.92rem;">
      Go to <a href="/lilygobox-flutter/docs/en/devices/connection">Provisioning, Pairing &amp; OTA</a> for Windows BLE provisioning, encrypted LAN pairing, and OTA updates.
    </p>
  </div>
</div>
