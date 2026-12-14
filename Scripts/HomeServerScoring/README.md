# Hourly scoring job on a home server

These scripts run the backend's scoring job (`POST /admin/performDailyTasks`) every hour from an
Ubuntu machine, using a systemd timer. They replace the GitHub Actions schedule in
`.github/workflows/perform-daily-tasks.yml`, which skipped most of its runs.

## Files

- `install-fwf-daily-tasks.sh`: one-time setup. Run it with sudo.
- `fwf-perform-daily-tasks.sh`: calls the endpoint once and exits non-zero on anything but HTTP 200.

## Install

1. Copy both scripts into one folder on the server.
2. From that folder, run:

   ```
   sudo bash install-fwf-daily-tasks.sh
   ```

3. Paste the admin secret when asked (the same value as the GitHub secret `FWF_ADMIN_AUTH_SECRET`).
   The input is hidden.
4. The installer runs the job once at the end. Check that it says "Test run succeeded" and HTTP 200.

Running the installer again replaces the secret and the job script, so use it to rotate the
secret or pick up script changes.

## What it sets up

- `/etc/fitwithfriends/admin-secret`: the secret, readable only by root.
- `/usr/local/lib/fitwithfriends/fwf-perform-daily-tasks.sh`: the job script.
- `fwf-daily-tasks.service` and `fwf-daily-tasks.timer` in `/etc/systemd/system`. The timer fires at
  17 minutes past every hour, and `Persistent=true` runs a missed slot once after the machine comes
  back up. On systemd 247 or newer the job runs as a throwaway user that only gets the secret
  handed to it; on older systemd it runs as root.

## Day to day

- See the schedule: `systemctl list-timers fwf-daily-tasks.timer`
- Read the logs: `journalctl -u fwf-daily-tasks.service`
- Run it now: `sudo systemctl start fwf-daily-tasks.service`
- Point it at another host: set `FWF_URL` in the service with `sudo systemctl edit fwf-daily-tasks.service`
- Turn it off: `sudo systemctl disable --now fwf-daily-tasks.timer`

The GitHub workflow can still run the job by hand from the Actions tab.
