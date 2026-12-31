# BlueZ for the G2 controllers, apart from the host: see ../README.md. Run it with bluetooth.sh, which sets the permissions.
FROM debian:13-slim
RUN apt-get update && apt-get install -y --no-install-recommends bluez dbus python3 procps && rm -rf /var/lib/apt/lists/*
COPY start.sh pair.py dbus.conf /opt/bt/
ENTRYPOINT ["/bin/bash", "/opt/bt/start.sh"]
