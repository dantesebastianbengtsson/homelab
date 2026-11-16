#!/bin/bash
# Skickar en ntfy-notis när en container dör av annat skäl än ett vanligt stopp.

docker events --filter event=die --format '{{.Actor.Attributes.name}} {{.Actor.Attributes.exitCode}}' |
while read -r name code; do
  # 0 = rent stopp, 143 = stoppad av docker stop/restart/compose down
  if [ "$code" = 0 ] || [ "$code" = 143 ]; then
    continue
  fi
  report=$(~/homelab/ntfy/crash-collect.sh "$name" "$code")
  curl -s -d "$name kraschade (exit $code). Rapport: $report" http://localhost:8090/homelab_alerts > /dev/null
done
