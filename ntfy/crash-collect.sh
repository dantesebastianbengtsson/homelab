
#!/bin/bash
# Samlar logg och compose-fil för en kraschad container till en rapportfil.
# Användning: crash-collect.sh CONTAINERNAMN [EXITKOD]

name="$1"
exitcode="${2:-?}"
dir=~/homelab/ntfy/crashes
mkdir -p "$dir"
file="$dir/$name-$(date +%Y%m%d-%H%M%S).txt"

# ponytail: etiketten kan lista flera filer med komma, hanteras när det händer
compose=$(docker inspect -f '{{ index .Config.Labels "com.docker.compose.project.config_files" }}' "$name")

{
  echo "Container: $name   Exitkod: $exitcode   Tid: $(date)"
  echo
  echo "=== compose-fil: ${compose:-ingen (startad med docker run)} ==="
  [ -n "$compose" ] && cat "$compose"
  echo
  echo "=== senaste 100 loggrader ==="
  docker logs --tail 100 "$name" 2>&1
} > "$file"

echo "$file"
