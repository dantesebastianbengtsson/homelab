#!/bin/bash
# Kollar priserna i watch.txt på Prisjakt och skickar en ntfy-notis. Körs varje morgon av price-check.timer.
# En vara kommer med i notisen om priset nått målpriset, eller om det är dagen jag väntat till.

ntfy=http://localhost:8090/homelab_alerts
watch=${1:-$(dirname "$0")/watch.txt}   # annan fil som argument, för test
hist=${2:-$(dirname "$0")/data/history.csv}   # prishistoriken som prissidan visar, gitignorerad
mkdir -p "$(dirname "$hist")"
today=$(date +%F)
ua="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130 Safari/537.36"
msg=""

# ponytail: priset läses ur sidans JSON-LD med grep. Byter Prisjakt format blir det "hittade inget pris" i notisen varje morgon, inte tyst fel
while read -r url target until name; do
  [[ -z "$url" || "$url" == \#* ]] && continue
  price=$(curl -s -A "$ua" "$url" | grep -o '"lowPrice":[0-9.]*' | head -1 | cut -d: -f2)
  price=${price%.*}
  [ -n "$price" ] && echo "$today,$url,$price" >> "$hist"
  if [ -z "$price" ]; then
    msg+="$name: hittade inget pris, kolla $url"$'\n'
  elif [ "$price" -le "$target" ]; then
    msg+="$name: $price kr, nått målet $target kr! $url"$'\n'
  elif [ "$today" = "$until" ]; then
    msg+="$name: $price kr (mål $target kr), idag var dagen du väntade till. $url"$'\n'
  fi
  sleep 2   # inte hamra Prisjakt
done < "$watch"

[ -n "$msg" ] && curl -s -H "Title: Prisbevakning" -d "$msg" "$ntfy" > /dev/null
exit 0
