#!/bin/bash
# Skickar en ntfy-notis när en container dör av annat skäl än ett vanligt stopp,
# och en andra notis med Claudes diagnos och eventuell PR.

docker events --filter event=die --format '{{.Actor.Attributes.name}} {{.Actor.Attributes.exitCode}}' |
while read -r name code; do
  # 0 = rent stopp, 143 = stoppad av docker stop/restart/compose down
  if [ "$code" = 0 ] || [ "$code" = 143 ]; then
    continue
  fi
  report=$(~/homelab/ntfy/crash-collect.sh "$name" "$code")
  curl -s -d "$name kraschade (exit $code). Rapport: $report" http://localhost:8090/homelab_alerts > /dev/null
  # ponytail: körs i tur och ordning, nästa krasch väntar medan Claude svarar (runt en halv minut)
  msg=$(~/homelab/llm/crash-pr.sh "$name" "$report" "$code" | tail -1)
  curl -s -d "$name: $msg" http://localhost:8090/homelab_alerts > /dev/null
done
