#!/usr/bin/env bash
# Calls the Fit with Friends performDailyTasks endpoint once.
# Run every hour by the fwf-daily-tasks systemd timer. Output goes to the journal:
#   journalctl -u fwf-daily-tasks.service
set -uo pipefail

URL="${FWF_URL:-https://fitwithfriends.azurewebsites.net/admin/performDailyTasks}"

# systemd hands the secret over in $CREDENTIALS_DIRECTORY; fall back to the root-only file.
if [[ -n "${CREDENTIALS_DIRECTORY:-}" && -r "$CREDENTIALS_DIRECTORY/admin-secret" ]]; then
    secret_file="$CREDENTIALS_DIRECTORY/admin-secret"
else
    secret_file="/etc/fitwithfriends/admin-secret"
fi
if [[ ! -r "$secret_file" ]]; then
    echo "ERROR: can't read the admin secret ($secret_file). Run install-fwf-daily-tasks.sh again." >&2
    exit 2
fi

body_file="$(mktemp)"
trap 'rm -f "$body_file"' EXIT

# The header goes in on stdin so the secret never shows up in the process list.
status="$(printf 'Authorization: %s\n' "$(tr -d '\r\n' < "$secret_file")" |
    curl -sS --max-time 300 -o "$body_file" -w '%{http_code}' \
        -X POST -H @- -H 'Content-Type: application/json' -d '{}' "$URL")"
curl_exit=$?

if [[ $curl_exit -ne 0 ]]; then
    echo "ERROR: request failed before a response came back (curl exit $curl_exit)" >&2
    exit 3
fi

echo "HTTP $status"
cat "$body_file"; echo

if [[ "$status" != "200" ]]; then
    echo "ERROR: performDailyTasks did not return 200" >&2
    exit 1
fi
exit 0
