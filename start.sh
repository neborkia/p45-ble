#!/bin/sh
stdbuf -oL btmidi-server -n "$BLE_NAME" &
pid=$!
trap 'kill $pid; exit 0' TERM INT
# Ricollega il piano anche dopo averlo spento e riacceso
while kill -0 $pid 2>/dev/null; do
  aconnect "$PIANO:0" "$BLE_NAME:0" 2>/dev/null
  aconnect "$BLE_NAME:0" "$PIANO:0" 2>/dev/null
  sleep 5
done
exit 1
