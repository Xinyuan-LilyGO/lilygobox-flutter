---
title: Provisioning, Pairing & OTA
description: Provision Wi-Fi over Windows BLE, pair LILYGO devices via encrypted LAN UDP/WSS, manage multi-app priority, and install OTA firmware updates.
---

# Provisioning, Pairing & OTA

Under **Devices → Add device**, Windows runs **LAN UDP discovery (port `18463`)** and **BLE Bluetooth scanning** concurrently.

## Option 1: BLE Wi-Fi Provisioning (Windows)

Best for unprovisioned boards (`12 s` discovery, `30 s` op timeout, `45 s` provisioning timeout):

1. Bring the device close to your PC and pick it from the BLE scan list.
2. Enter the **6-digit PIN** shown on the device screen if prompted.
3. Choose a Wi-Fi network (sorted by RSSI) and enter the password.
4. Once connected, LilygoBox hands off directly to LAN port **`18464`** using the provisioned pairing token.

## Option 2: LAN UDP Discovery & TLS Pairing

1. On the device, open **Settings → More Connections → LilygoBox App** and enable **Auto-connect**.
2. Keep both PC and device on the same reachable LAN (no internet required; allow **Private networks** only in Windows Firewall).
3. Start pairing in LilygoBox and tap **Allow** on the device prompt (up to **`60 s`** timeout).

::: warning First-Use Trust (TOFU)
Sessions use TLS ≥ 1.2 WebSocket (`wss://<ip>:18464/api/v1/ws`) with a per-device ECDSA P-256 self-signed cert whose SHA-256 fingerprint is pinned in secure storage. Complete first-time pairing on a trusted LAN and verify the device name and MAC address.
:::

## Reconnect, Disconnect & Multi-App Priority

- **Heartbeat**: Sent every **`5 s`**; offline after **`15 s`** with no response.
- **Auto-reconnect**: Rediscovers by stable `deviceId` every **`3 s`** (handles IP changes and restarts).
- **Manual disconnect**: Pauses auto-reconnect for the current run while keeping credentials.
- **Multi-app priority**: Devices store multiple independent app authorizations (5-app cap in current firmware; returns `pairing_full` when full). Reorder priority in **Authorized apps** — active connections are never preempted.
- **Delete device**: Right-click → **Delete** clears PC credentials only; remove the app entry in **Authorized apps** on the device to revoke on-board authorization.

## OTA Firmware Updates

Upon receiving `ready`, LilygoBox checks the `stable` OTA manifest once automatically (manual trigger in **Information** view):

- Updates both main (`esp32p4`) and wireless (`esp32c5`/`c6`) chips (max **`64 MiB`** per component, SHA-256 + revision verified).
- Falls back from GitHub Releases to `gh-proxy.com` (including on HTTP `404`).
- Reuses device-side or local cache (max **8** components, **`30-day`** expiry, **`1-day`** temp transfer cleanup).
- Waits for confirmation to install and reboot after transfer; cancellation is blocked only during `installing`.

::: tip In-Page Help Drawer
Use the top-right `⋯` menu on Add Device or Device Detail views to open the 3-section **Connection Help** drawer (`400 px` side panel on wide screens, bottom sheet on narrow screens).
:::
