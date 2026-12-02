#!/usr/bin/env bash
# Free Supabase projects pause after about a week without activity, and a paused project
# doesn't wake by itself when the pipeline connects. This asks Supabase to restore it and waits
# until it's healthy. Needs SUPABASE_ACCESS_TOKEN and SUPABASE_URL (the staging project).
source "$(dirname "$0")/lib.sh"
[ -n "${SUPABASE_ACCESS_TOKEN:-}" ] || { warn "SUPABASE_ACCESS_TOKEN not set; can't check whether staging is paused."; exit 0; }
REF="$(project_ref "${SUPABASE_URL:?SUPABASE_URL missing}")"
API="https://api.supabase.com/v1/projects/$REF"
status() { curl -sS -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" "$API" > /tmp/wake.json || true; jq -r '.status // "UNKNOWN"' /tmp/wake.json 2>/dev/null || echo UNKNOWN; }
s="$(status)"; echo "Staging project $REF: $s"
if [ "$s" = UNKNOWN ]; then
  # The access token can't see this project (wrong token, or a project in another Supabase organisation).
  warn "Couldn't read the staging project's status from Supabase: $(head -c 300 /tmp/wake.json). Carrying on; if staging is paused, restore it in the dashboard."
  exit 0
fi
case "$s" in
  ACTIVE_HEALTHY) exit 0;;
  INACTIVE|PAUSED)
    note "Staging was paused (no activity for a week); restoring it. This takes a few minutes."
    curl -sS -X POST -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" "$API/restore" >/dev/null;;
esac
for i in $(seq 1 40); do
  s="$(status)"; [ "$s" = ACTIVE_HEALTHY ] && { echo "Staging is up."; sleep 20; exit 0; }
  echo "  … $s"; sleep 15
done
fail "Staging project is still '$s' after 10 minutes. Restore it in the Supabase dashboard and re-run."
