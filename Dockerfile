FROM debian:bookworm-slim AS build
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates git build-essential autotools-dev automake libtool autoconf pkg-config \
    libasound2-dev libdbus-1-dev libglib2.0-dev libudev-dev libical-dev libreadline-dev
RUN git clone --depth 1 https://github.com/oxesoft/bluez /src
WORKDIR /src
# Mostra il nome (BLE_NAME) nella scansione Bluetooth invece del solo indirizzo
RUN sed -i 's/flags = MGMT_ADV_FLAG_CONNECTABLE | MGMT_ADV_FLAG_DISCOV;/flags = MGMT_ADV_FLAG_CONNECTABLE | MGMT_ADV_FLAG_DISCOV | MGMT_ADV_FLAG_LOCAL_NAME;/' tools/btmidi-server.c \
 && grep -q MGMT_ADV_FLAG_LOCAL_NAME tools/btmidi-server.c
RUN ./bootstrap \
 && ./configure --enable-midi --disable-systemd --disable-udev --disable-cups --disable-obex \
 && mkdir -p lib/bluetooth \
 && for f in lib/*.h; do ln -sf ../$(basename $f) lib/bluetooth/; done \
 && make -j4 tools/btmidi-server

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends alsa-utils libglib2.0-0 libasound2
COPY --from=build /src/tools/btmidi-server /usr/local/bin/
COPY start.sh /start.sh
CMD ["sh", "/start.sh"]
