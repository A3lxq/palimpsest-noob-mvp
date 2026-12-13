#!/bin/bash
set -e

: "${CTF_SECRET:?CTF_SECRET must be set}"
export CTF_SECRET

flag() { python3 /opt/generate_flags.py "$1"; }

DEPLOY_PASSWORD="Palimpsest2017!"  # fixed/narrative -- discoverable via the leaked backup script, same for every team by design

echo "[*] Initializing Palimpsest Retail -- Build One (the MVP)..."

# --- 'deploy' Linux account: the SSH foothold -------------------------
if ! id deploy &>/dev/null; then
    useradd -m -s /bin/bash deploy
fi
echo "deploy:${DEPLOY_PASSWORD}" | chpasswd
mkdir -p /run/sshd

# --- Web content: flags substituted in place ---------------------------
sed -i "s/FLAG2_PLACEHOLDER/$(flag 2)/" /srv/public/legacy-admin/backup.php.bak
sed -i "s/FLAG3_PLACEHOLDER/$(flag 3)/" /srv/public-seed-deploy-notes.txt
chmod -R a+rX /srv/public

# --- Build the exposed .git history fresh, now that real flag values --
# --- exist. DEPLOY_NOTES.txt gets added then removed, matching the ---
# --- "oops, already public" narrative -- only recoverable from history.
cd /srv/public
git init -q
git config user.email "ci@palimpsest.invalid"
git config user.name "palimpsest-ci"
git add legacy-admin/backup.php.bak
git commit -q -m "initial public launch"
cp /srv/public-seed-deploy-notes.txt /srv/public/DEPLOY_NOTES.txt
git add DEPLOY_NOTES.txt
git commit -q -m "add internal deploy notes"
rm -f /srv/public/DEPLOY_NOTES.txt
git rm -q --cached DEPLOY_NOTES.txt
git commit -q -m "remove internal deploy notes before going live"
cd /

# --- deploy's home: SSH foothold (flag 6) + GTFOBins hint (flag 7) ----
HOME_DIR="/home/deploy"
echo "$(flag 6)" > "$HOME_DIR/user.txt"

cat << EOF > "$HOME_DIR/notes.txt"
To-do:
- Stop reusing the backup script's password everywhere (yeah, right).
- Ops gave me passwordless sudo on 'find' ages ago so I can clean up
  old log files without bugging anyone for root. Never got around to
  asking for anything narrower.

Flag 7: $(flag 7)
EOF
chown -R deploy:deploy "$HOME_DIR"
chmod 600 "$HOME_DIR/user.txt"
chmod 644 "$HOME_DIR/notes.txt"

# --- A root-only log, reachable via the 'find' GTFOBins trick before --
# --- going for a full root shell (flag 8) -------------------------------
mkdir -p /var/log
cat << EOF > /var/log/palimpsest_ops.log
[ops] another relaunch shipped on top of the last one, again
[ops] deploy account password unchanged since 2017

Flag 8: $(flag 8)
EOF
chown root:root /var/log/palimpsest_ops.log
chmod 600 /var/log/palimpsest_ops.log

# --- sudoers: deploy may run 'find' as root, no password ---------------
cat << 'EOF' > /etc/sudoers.d/deploy
deploy ALL=(ALL) NOPASSWD: /usr/bin/find
EOF
chmod 440 /etc/sudoers.d/deploy

# --- Post-escalation checkpoint (flag 9) + final root flag (flag 10) --
mkdir -p /root
cat << EOF > /root/migration_notes.txt
Build One was supposed to be decommissioned once Build Two shipped.
Nobody ever did. It's still live, right underneath everything else.

Flag 9: $(flag 9)
EOF
chmod 600 /root/migration_notes.txt

echo "$(flag 10)" > /root/root.txt
chmod 600 /root/root.txt

ssh-keygen -A

python3 /app/app.py &

exec /usr/sbin/sshd -D -e
