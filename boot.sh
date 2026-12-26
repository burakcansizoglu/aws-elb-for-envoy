#!/bin/bash
set -euo pipefail

# Preinstalled Python only. No package downloads, SSM, SSH or credentials.
install -d -m 755 /opt/route/stable /opt/route/preview
printf '%s\n' stable > /opt/route/stable/quote
printf '%s\n' preview > /opt/route/preview/quote
for spec in stable:8080 preview:8081; do
  name=${spec%:*}
  port=${spec#*:}
  cat > "/etc/systemd/system/route-$name.service" <<EOF
[Unit]
After=network.target

[Service]
User=nobody
WorkingDirectory=/opt/route/$name
ExecStart=/usr/bin/python3 -m http.server $port --bind 0.0.0.0
NoNewPrivileges=yes
ProtectSystem=strict
PrivateTmp=yes
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
done
systemctl daemon-reload
systemctl enable --now route-stable route-preview
