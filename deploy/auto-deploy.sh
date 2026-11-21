#!/bin/bash
# Rullar ut det som ligger på master till ~/homelab (GitOps). Körs varje minut av auto-deploy.timer.
# Om origin/master har ändrats: pull, docker compose up -d i varje mapp med ändrad compose-fil, notis.

ntfy=http://localhost:8090/homelab_alerts
failed=~/.cache/auto-deploy-failed   # commit som inte gick att rulla ut, så att notisen bara kommer en gång
cd ~/homelab || exit 1

git fetch -q --prune origin || exit 0   # inget nät, nästa minut försöker igen. --prune glömmer branches borttagna på GitHub

# Städa: branch som är mergad och borttagen på GitHub -> ta bort dess worktree och lokala branch.
# Rör aldrig en branch som inte är mergad eller en worktree med ocommittade ändringar.
# ponytail: kräver att branchen pushats med -u (då blir den [gone]), engångsbranches som följer origin/master städas för hand
git for-each-ref --format="%(refname:short) %(upstream:track)" refs/heads | while read -r b track; do
  [ "$track" = "[gone]" ] || continue
  git merge-base --is-ancestor "$b" origin/master || continue
  wt=$(git worktree list --porcelain | awk -v ref="branch refs/heads/$b" '/^worktree /{w=$2} $0==ref{print w}')
  if [ -n "$wt" ]; then
    [ -z "$(git -C "$wt" status --porcelain)" ] || continue
    git worktree remove "$wt" || continue
  fi
  git branch -q -D "$b" && curl -s -d "Städat: $b${wt:+ och $wt}" "$ntfy" > /dev/null
done

old=$(git rev-parse HEAD)
new=$(git rev-parse origin/master)
[ "$old" = "$new" ] && exit 0

# Bara framåt: har någon committat direkt i ~/homelab, eller finns ocommittade ändringar som krockar, rör vi ingenting
if ! git merge-base --is-ancestor HEAD origin/master || ! git merge -q --ff-only origin/master; then
  if [ "$(cat "$failed" 2>/dev/null)" != "$new" ]; then
    echo "$new" > "$failed"
    curl -s -d "Auto-deploy stoppad: ~/homelab kan inte följa master. Kolla git status där." "$ntfy" > /dev/null
  fi
  exit 1
fi
rm -f "$failed"

changed=$(git diff --name-only "$old" "$new")
msg=""

# Ändrade unit-filer läses inte in förrän systemd laddar om
grep -qE '\.(service|timer)$' <<< "$changed" && systemctl --user daemon-reload
# crash-notify kör sin gamla version tills den startas om (crash-pr.sh och suggest-fix.py läses om vid varje krasch)
# ponytail: en omstart mitt i en krasch-PR avbryter den, krasch-test brukar inte sammanfalla med en deploy
if grep -q '^ntfy/crash-notify' <<< "$changed"; then
  systemctl --user restart crash-notify && msg+="crash-notify omstartad. "
fi

while read -r f; do
  dir=$(dirname "$f")
  if [ ! -f "$f" ]; then
    msg+="$dir: compose-filen borttagen, kör docker compose down själv om den ska stoppas. "
    continue
  fi
  if ! (cd "$dir" && docker compose up -d); then
    msg+="$dir: docker compose up misslyckades, se journalctl --user -u auto-deploy. "
    continue
  fi
  sleep 10   # ge containern tid att krascha innan vi säger att den är igång
  running=$(cd "$dir" && docker compose ps -q --status running | wc -l)
  total=$(cd "$dir" && docker compose config --services | wc -l)
  if [ "$running" = "$total" ]; then
    msg+="$dir igång. "
  else
    msg+="$dir kör inte ($running av $total tjänster). "
  fi
done < <(grep -E '(^|/)compose\.ya?ml$' <<< "$changed")

curl -s -d "Utrullat ${new:0:7} $(git log -1 --format=%s): ${msg:-inga compose-ändringar.}" "$ntfy" > /dev/null
