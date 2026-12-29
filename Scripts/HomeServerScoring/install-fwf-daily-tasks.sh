#!/usr/bin/env bash
# One-time setup for the Fit with Friends hourly scoring job on this machine.
#   sudo bash install-fwf-daily-tasks.sh
# It will:
#   1. Ask for the FWF admin secret (hidden input) and save it to
#      /etc/fitwithfriends/admin-secret, readable only by root.
#   2. Install the job script to /usr/local/lib/fitwithfriends/.
#   3. Add a systemd timer that runs it at 17 minutes past every hour and
#      catches up once after a restart if a run was missed.
#   4. Run it once now and show the result.
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Please run with sudo: sudo bash $0" >&2
    exit 1
fi
command -v curl >/dev/null || { echo "curl is needed: sudo apt install curl" >&2; exit 1; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ -f "$here/fwf-perform-daily-tasks.sh" ]] || { echo "Put fwf-perform-daily-tasks.sh in the same folder as this script." >&2; exit 1; }

# 1. Save the admin secret, root-only
read -rsp "Paste the FWF admin secret (same value as the GitHub secret FWF_ADMIN_AUTH_SECRET): " secret
echo
secret="$(printf '%s' "$secret" | tr -d '\r\n')"
[[ -n "$secret" ]] || { echo "No secret entered." >&2; exit 1; }
install -d -m 700 -o root -g root /etc/fitwithfriends
( umask 077; printf '%s' "$secret" > /etc/fitwithfriends/admin-secret )
unset secret
chown root:root /etc/fitwithfriends/admin-secret
chmod 600 /etc/fitwithfriends/admin-secret

# 2. Install the job script
install -d -m 755 /usr/local/lib/fitwithfriends
install -m 755 "$here/fwf-perform-daily-tasks.sh" /usr/local/lib/fitwithfriends/fwf-perform-daily-tasks.sh

# 3. systemd service + timer. Newer systemd (247+) runs it as a throwaway user that
#    only gets the secret handed to it; older systemd runs it as root.
sd_version="$(systemctl --version | awk 'NR==1 {print $2}')"
if [[ "$sd_version" =~ ^[0-9]+$ && "$sd_version" -ge 247 ]]; then
    run_as=$'DynamicUser=yes\nLoadCredential=admin-secret:/etc/fitwithfriends/admin-secret'
else
    run_as='User=root'
fi

cat > /etc/systemd/system/fwf-daily-tasks.service <<UNIT
[Unit]
Description=Fit with Friends hourly scoring (performDailyTasks)
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
$run_as
ExecStart=/usr/local/lib/fitwithfriends/fwf-perform-daily-tasks.sh
TimeoutStartSec=10min
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
UNIT

cat > /etc/systemd/system/fwf-daily-tasks.timer <<UNIT
[Unit]
Description=Run Fit with Friends scoring at 17 minutes past every hour

[Timer]
OnCalendar=*-*-* *:17:00
Persistent=true
RandomizedDelaySec=30

[Install]
WantedBy=timers.target
UNIT

systemctl daemon-reload
systemctl enable --now fwf-daily-tasks.timer

# 4. Run once now and show the result
echo "Running the job once now..."
if systemctl start fwf-daily-tasks.service; then
    echo "Test run succeeded."
else
    echo "Test run FAILED. Details below."
fi
journalctl -u fwf-daily-tasks.service -n 5 --no-pager -o cat | cut -c1-400
echo
systemctl list-timers fwf-daily-tasks.timer --no-pager
