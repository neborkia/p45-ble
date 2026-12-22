# p45-ble

Turns a digital piano with a USB MIDI port (built for the Yamaha P-45) into a **Bluetooth LE MIDI** device, using a Raspberry Pi running Docker as a bridge:

```
Piano (USB TO HOST) ──USB cable──▶ Raspberry Pi ──Bluetooth LE MIDI──▶ phone / tablet / headset
```

The Pi reads the piano as a normal USB MIDI device and shows up over Bluetooth as a BLE MIDI peripheral called **P45-BLE** (the name is configurable).

Only **MIDI** is transmitted, not audio. No pairing is needed.

## How it works

- `Dockerfile`: builds `btmidi-server` from the BlueZ fork [oxesoft/bluez](https://github.com/oxesoft/bluez) (only that program, without installing a second BlueZ on your system).
- `compose.yaml`: starts the container with the host network and the permissions it needs to talk to the Pi's Bluetooth.
- `start.sh`: starts `btmidi-server` and, every 5 seconds, connects the piano to the Bluetooth MIDI port in both directions with `aconnect`. The link is therefore restored by itself when you power the piano back on or reconnect from the app.

## Requirements

- A Raspberry Pi with built-in Bluetooth (tested on a Raspberry Pi 5, Raspberry Pi OS Bookworm).
- Docker with Docker Compose.
- Bluetooth enabled on the Pi (`bluetoothctl show` must report `Powered: yes`).
- The piano connected to a USB port of the Pi with a USB A-B cable, from the piano's **USB TO HOST** socket.

## Installation

1. Load the ALSA sequencer module and make it load on every boot:

   ```bash
   echo snd-seq | sudo tee /etc/modules-load.d/snd-seq.conf
   sudo modprobe snd-seq
   ```

2. Clone the repository and start it (the first build takes a few minutes):

   ```bash
   git clone https://github.com/YOUR_USERNAME/p45-ble.git
   cd p45-ble
   docker compose up -d --build
   ```

3. With the piano on and connected, check what it is called:

   ```bash
   docker exec p45-ble aconnect -l
   ```

   Look for the `client NN: '...'` line of the piano (for the P-45 it is usually `Digital Piano`). If the name is different, fix `PIANO` in `compose.yaml` and run `docker compose up -d` again.

## Configuration

Environment variables in `compose.yaml`:

| Variable   | Default         | Meaning                                              |
|------------|-----------------|------------------------------------------------------|
| `BLE_NAME` | `P45-BLE`       | Name the Bluetooth device is advertised with         |
| `PIANO`    | `Digital Piano` | Name of the piano as shown by `aconnect -l`          |

## Usage

Open a music app that supports Bluetooth MIDI and look for **P45-BLE** **inside the app**, in its MIDI settings. It does not appear among the system's Bluetooth devices.

- **iPhone / iPad**: for example the Bluetooth MIDI settings of GarageBand, or the MIDIWrench app.
- **Android**: a bridge app for BLE MIDI is often needed (for example MIDI BLE Connect).
- **macOS**: Audio MIDI Setup → Bluetooth window.

Notes:

- Some apps show the Pi's **address** instead of the name. This is normal: the name is only read after connecting.
- The `P45-BLE` MIDI port exists **only while a device is connected**. That is why `aconnect -l` does not list it when nobody is connected.
- The server is designed for **one device at a time**.

## Troubleshooting

### The container keeps restarting with `Failed to access management interface`

The program has to talk directly to the kernel's Bluetooth interface. This needs `network_mode: host` and the `NET_ADMIN` and `NET_RAW` capabilities, which are already in `compose.yaml`: make sure you did not remove them. Also check that Bluetooth is on:

```bash
bluetoothctl show      # must report "Powered: yes"
rfkill list bluetooth  # no "blocked: yes"
sudo rfkill unblock bluetooth
```

### The piano does not show up in `aconnect -l`

- Check the cable and that the piano is on.
- On the Pi itself (outside Docker) try `aconnect -l` or `lsusb`.
- Check that `snd-seq` is loaded (`lsmod | grep snd_seq`) and that the container has `/dev/snd/seq`.

### `P45-BLE` does not show up in `aconnect -l`

Most likely no device is connected (see above). Connect from the app and try again.

### `P45-BLE` is not visible in the app

1. Check that the Pi is advertising: `sudo btmgmt advinfo` must list at least one instance (`Instances list with 1 item`).
2. Scan with an app such as nRF Connect or LightBlue and look for `P45-BLE`.
3. Turn on verbose logging (next section) and check for `MGMT_OP_ADD_ADVERTISING completed` and `Started listening on ATT channel`.

### Turning on verbose logs with `-v`

By default `btmidi-server` prints almost nothing, so `docker logs` is empty. For debugging, temporarily add `-v` in `start.sh`:

```sh
# before
stdbuf -oL btmidi-server -n "$BLE_NAME" &
# after
stdbuf -oL btmidi-server -v -n "$BLE_NAME" &
```

Then rebuild and follow the logs:

```bash
docker compose up -d --build
docker logs -f p45-ble
```

Useful lines to look for:

| Line                                                 | Meaning                                         |
|------------------------------------------------------|-------------------------------------------------|
| `Started listening on ATT channel`                   | The server is listening                         |
| `MGMT_OP_ADD_ADVERTISING completed`                  | The Pi is broadcasting its advertisement        |
| `Connect from ...` / `MGMT_EV_DEVICE_CONNECTED`      | A device has connected                          |
| `Device disconnected: ...`                           | Disconnection, with the reason reported by the kernel |

> **Remember to remove `-v` when you are done** (and run `docker compose up -d --build` again). With `-v` every MIDI message is logged, including the Active Sensing the piano sends about three times a second, so the logs grow very quickly. The `stdbuf -oL` part makes lines appear in `docker logs` immediately: keep it.

### The Bluetooth connection drops now and then

1. With `-v` on, look for the reason after a drop:

   ```bash
   docker logs -t p45-ble 2>&1 | grep -i "Device disconnected"
   ```

   - `Connection reset by peer`: the other device closed it (app or OS, often because of power saving).
   - `Connection timed out`: the signal was lost (distance, obstacles, interference).
   - `Function not implemented`: a generic kernel code, it does not tell the cause.

2. For the exact Bluetooth-level reason, while playing:

   ```bash
   sudo btmon | grep -i -A4 "Disconnect Complete"
   ```

   Look at the `Reason:` line: `Connection Timeout (0x08)` points to a radio problem, `Remote User Terminated Connection (0x13)` means the other device closed it, `Unacceptable Connection Parameters (0x3b)` means the other device rejects the connection parameters set by the server.

3. Things worth trying: use the Pi on Ethernet instead of Wi-Fi (the Pi's Wi-Fi and Bluetooth share an antenna, especially at 2.4 GHz), keep the Pi in line of sight of the device and away from metal, and disable battery optimization for the app on the phone.

**Known issue**: with some devices, for example Piano Vision on a Meta Quest 3, occasional connection drops while playing have been observed.

## License and credits

The files in this repository are released under the [MIT License](LICENSE).

`btmidi-server` comes from [oxesoft/bluez](https://github.com/oxesoft/bluez), a BlueZ fork with MIDI over BLE support, distributed under BlueZ's GPL license. This repository only contains the files to build and run it in Docker.
