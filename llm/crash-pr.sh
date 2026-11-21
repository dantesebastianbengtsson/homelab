#!/bin/bash
# Ber Claude om en fix för en kraschad container och öppnar en PR om fixen ändrar compose-filen.
# Användning: crash-pr.sh CONTAINERNAMN RAPPORTFIL [EXITKOD]
# Skriver ut en rad till notisen: PR-länken, eller varför det inte blev någon PR.

name="$1"; report="$2"; code="${3:-?}"
repo=~/homelab
cd "$repo" || exit 1

# Spärr 1: öppen PR för containern finns redan (kraschloop), ingen ny
open=$(gh pr list --state open --json headRefName --jq ".[].headRefName | select(startswith(\"fix/$name-\"))")
if [ -n "$open" ]; then echo "PR finns redan ($open), ingen ny."; exit 0; fi

# Spärr 2: högst ett Claude-anrop per container och timme
# ponytail: stoppar även en ny krasch direkt efter en mergad fix, byt till kortare tid om det stör
if [ -n "$(find ntfy/crashes -name "$name-*.fix.json" -mmin -60)" ]; then
  echo "Claude har redan fått en krasch från $name senaste timmen, hoppar över."; exit 0
fi

fix=$(llm/suggest-fix.py "$report") || { echo "suggest-fix.py misslyckades, se journalctl --user -u crash-notify"; exit 1; }
diagnos=$(jq -r .diagnos "$fix")

if [ "$(jq -r .fix_behovs "$fix")" != true ]; then
  echo "Ingen fix i compose-filen. $diagnos"; exit 0
fi
# Spärr 3: maskerade hemligheter får aldrig skrivas tillbaka som ***
if jq -e '.ny_compose | contains("***")' "$fix" > /dev/null; then
  echo "Fixen innehåller maskerade hemligheter, ingen PR. $diagnos"; exit 0
fi

# Compose-filens sökväg står i rapportens rubrik från crash-collect.sh
compose=$(sed -n 's/^=== compose-fil: \(.*\) ===$/\1/p' "$report")
case "$compose" in
  "$repo"/*) rel=${compose#"$repo"/} ;;
  *) echo "Compose-filen ligger inte i homelab-repot, ingen PR. $diagnos"; exit 0 ;;
esac

set -e
branch="fix/$name-$(date +%Y%m%d-%H%M)"
wt=~/homelab-worktrees/${branch//\//-}
trap 'echo "crash-pr.sh föll på rad $LINENO, kolla $wt och branchen $branch"' ERR

# Worktree från origin/master så att ~/homelab, där containrarna läser sina filer, aldrig byter branch.
# ponytail: fixen är hela compose-filen som den såg ut i ~/homelab, ocommittade ändringar där följer med i diffen
git fetch -q origin
git worktree add -q -b "$branch" "$wt" origin/master
jq -j .ny_compose "$fix" > "$wt/$rel"   # -j, inte -r: texten slutar redan med radbrytning

if git -C "$wt" diff --quiet; then
  git worktree remove "$wt"; git branch -q -D "$branch"
  echo "Fixen är identisk med master, ingen PR. $diagnos"; exit 0
fi

git -C "$wt" commit -q -am "Fix: $name kraschade (exit $code)"
git -C "$wt" push -q -u origin "$branch"
url=$(cd "$wt" && gh pr create --base master --head "$branch" \
  --title "Fix: $name kraschade (exit $code)" \
  --body "$diagnos

Skapad automatiskt av crash-pr.sh från $(basename "$report").")

# Branchen finns kvar på GitHub, lokalt behövs varken den eller worktree:n
git worktree remove "$wt"; git branch -q -D "$branch"
echo "PR: $url"
