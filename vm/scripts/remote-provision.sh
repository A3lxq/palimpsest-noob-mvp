#!/usr/bin/env bash
# remote-provision.sh — runs INSIDE the guest (invoked by provision.sh
# over SSH as ctfbuilder, with sudo). Native build: real Python3 +
# venv + Flask + openssh-server, no Docker anywhere -- a direct
# translation of this same box's own docker/entrypoint.sh (see
# docker/). Idempotent.
#
# Flags are STATIC (same convention as every other VM-distributed
# box): derived once from a fixed release secret at provisioning time,
# baked into this image -- not per-deployment-secret like the Docker
# build. Reuses the box's own real flags/generate_flags.py verbatim
# (scp'd in by provision.sh), so there's exactly one place the HMAC
# formula lives, not two.
set -euo pipefail

: "${RELEASE_SECRET:?RELEASE_SECRET must be passed in (never hardcode it here -- this script is public)}"
export CTF_SECRET="$RELEASE_SECRET"
DEPLOY_PASSWORD="Palimpsest2017!"  # fixed/narrative -- discoverable via the leaked backup script, same for every team by design (matches the Docker build exactly)

flag() { python3 /tmp/generate_flags.py "$1"; }

echo "[*] Initializing Palimpsest Retail -- Build One (the MVP)..."

echo "== Python venv + Flask =="
sudo python3 -m venv /opt/venv
sudo /opt/venv/bin/pip install --quiet flask==3.0.3

echo "== 'deploy' Linux account: the SSH foothold =="
sudo id -u deploy >/dev/null 2>&1 || sudo useradd -m -s /bin/bash deploy
echo "deploy:${DEPLOY_PASSWORD}" | sudo chpasswd

echo "== App source =="
sudo mkdir -p /opt/app/templates
sudo cp /tmp/app-src/app.py /opt/app/app.py
sudo cp /tmp/app-src/templates/*.html /opt/app/templates/
sudo cp /tmp/generate_flags.py /opt/generate_flags.py

echo "== Public webroot: flags substituted in place =="
sudo mkdir -p /srv/public/legacy-admin
sudo cp /tmp/public-seed/legacy-admin/backup.php.bak /srv/public/legacy-admin/backup.php.bak
sudo sed -i "s/FLAG2_PLACEHOLDER/$(flag 2)/" /srv/public/legacy-admin/backup.php.bak
sudo cp /tmp/public-seed/DEPLOY_NOTES.txt /srv/public-seed-deploy-notes.txt
sudo sed -i "s/FLAG3_PLACEHOLDER/$(flag 3)/" /srv/public-seed-deploy-notes.txt
sudo chmod -R a+rX /srv/public

echo "== Building the exposed .git history fresh =="
# DEPLOY_NOTES.txt gets added then removed, matching the "oops,
# already public" narrative -- only recoverable from history.
sudo rm -rf /srv/public/.git
(
  cd /srv/public
  sudo git init -q
  sudo git config user.email "ci@palimpsest.invalid"
  sudo git config user.name "palimpsest-ci"
  sudo git add legacy-admin/backup.php.bak
  sudo git commit -q -m "initial public launch"
  sudo cp /srv/public-seed-deploy-notes.txt /srv/public/DEPLOY_NOTES.txt
  sudo git add DEPLOY_NOTES.txt
  sudo git commit -q -m "add internal deploy notes"
  sudo rm -f /srv/public/DEPLOY_NOTES.txt
  sudo git rm -q --cached DEPLOY_NOTES.txt
  sudo git commit -q -m "remove internal deploy notes before going live"
)
sudo chmod -R a+rX /srv/public/.git

echo "== deploy's home: SSH foothold (flag 6) + GTFOBins hint (flag 7) =="
HOME_DIR="/home/deploy"
echo "$(flag 6)" | sudo tee "$HOME_DIR/user.txt" >/dev/null

sudo tee "$HOME_DIR/notes.txt" >/dev/null <<EOF
To-do:
- Stop reusing the backup script's password everywhere (yeah, right).
- Ops gave me passwordless sudo on 'find' ages ago so I can clean up
  old log files without bugging anyone for root. Never got around to
  asking for anything narrower.

Flag 7: $(flag 7)
EOF
sudo chown -R deploy:deploy "$HOME_DIR"
sudo chmod 600 "$HOME_DIR/user.txt"
sudo chmod 644 "$HOME_DIR/notes.txt"

echo "== Root-only log, reachable via the 'find' GTFOBins trick (flag 8) =="
sudo tee /var/log/palimpsest_ops.log >/dev/null <<EOF
[ops] another relaunch shipped on top of the last one, again
[ops] deploy account password unchanged since 2017

Flag 8: $(flag 8)
EOF
sudo chown root:root /var/log/palimpsest_ops.log
sudo chmod 600 /var/log/palimpsest_ops.log

echo "== sudoers: deploy may run 'find' as root, no password =="
sudo tee /etc/sudoers.d/deploy >/dev/null <<'EOF'
deploy ALL=(ALL) NOPASSWD: /usr/bin/find
EOF
sudo chmod 440 /etc/sudoers.d/deploy

echo "== Post-escalation checkpoint (flag 9) + final root flag (flag 10) =="
sudo tee /root/migration_notes.txt >/dev/null <<EOF
Build One was supposed to be decommissioned once Build Two shipped.
Nobody ever did. It's still live, right underneath everything else.

Flag 9: $(flag 9)
EOF
sudo chmod 600 /root/migration_notes.txt

echo "$(flag 10)" | sudo tee /root/root.txt >/dev/null
sudo chmod 600 /root/root.txt

echo "== Enabling SSH password auth for deploy only (everyone else stays key-only) =="
sudo tee /etc/ssh/sshd_config.d/90-deploy-password-auth.conf >/dev/null <<'EOF'
Match User deploy
    PasswordAuthentication yes
EOF
sudo chmod 644 /etc/ssh/sshd_config.d/90-deploy-password-auth.conf
sudo sshd -t

echo "== Web app: systemd service =="
sudo tee /etc/systemd/system/palimpsest-web.service >/dev/null <<EOF
[Unit]
Description=Palimpsest Retail Build One web app
After=network.target

[Service]
Environment=CTF_SECRET=$RELEASE_SECRET
ExecStart=/opt/venv/bin/python3 /opt/app/app.py
WorkingDirectory=/opt/app
Restart=always

[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
sudo systemctl enable --now palimpsest-web.service

echo "== Restarting ssh to pick up the password-auth config =="
# Same sshd socket-activation gotcha seen on other boxes: kill any
# stray listener before restarting, or roughly half of new connections
# can be served by a stale process running an old sshd_config.
sudo pkill -9 -f 'sshd: /usr/sbin/sshd -D \[listener\]' 2>/dev/null || true
sleep 1
sudo systemctl restart ssh
sudo systemctl enable ssh

echo "Provisioning complete."
