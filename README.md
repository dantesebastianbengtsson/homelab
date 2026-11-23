# homelab

Min hemmaserver: en Ubuntu-maskin med en GTX 1080 som kör mina tjänster i Docker.
Allt som körs finns i det här repot, och servern rullar själv ut det som ligger på `master`.

## Vad som körs

| Tjänst | Port | Vad den gör |
|---|---|---|
| Jellyfin | 8096 | Filmer och serier, omkodning på GPU:n med NVENC |
| Audiobookshelf | 13378 | Ljudböcker |
| ntfy | 8090 | Självhostade push-notiser till mobilen |
| krasch-test | ingen | En container som dör med flit, för att testa kedjan nedan |

Utanför hemmet når jag servern via Tailscale.

## När en container kraschar

```
container dör
  → crash-notify.sh      notis: "jellyfin kraschade"
  → crash-collect.sh     sparar compose-fil och de sista 100 loggraderna
  → crash-pr.sh          tvättar bort hemligheter, ber Claude om diagnos och fix
                         öppnar en PR om fixen ändrar compose-filen
                         notis: diagnosen och länken till PR:en
  → jag läser och mergar i GitHub-appen
  → auto-deploy.sh       servern hämtar master och startar om containern
                         notis: "jellyfin igång"
  → städning             worktree och branch tas bort när jag tagit bort branchen på GitHub
```

Det enda jag gör för hand är att merga. Claude får aldrig ändra något som körs, bara föreslå.

## Mapparna

- `jellyfin/`, `audiobookshelf/`, `ntfy/`, `krasch-test/`: en compose-fil per tjänst.
- `ntfy/crash-notify.sh` och `crash-collect.sh`: lyssnar på `docker events` och samlar ihop kraschrapporten. Körs som en systemd-tjänst.
- `llm/suggest-fix.py`: maskerar lösenord och nycklar och frågar Claude. `llm/crash-pr.sh` gör PR av svaret.
- `deploy/`: `auto-deploy.sh` och en systemd-timer som kör den varje minut.

## Så jobbar jag i repot

`master` är det som körs. Varje minut spolar servern fram `~/homelab` till `origin/master`, så en merge är samma sak som en utrullning.

Varje ändring får en egen kort branch (`feat/...`) i en git worktree under `~/homelab-worktrees/` och blir en PR mot master. Jag har ingen dev-branch, eftersom det bara finns en server att köra den på.

`~/homelab` redigerar jag aldrig för hand. Containrarna läser sina filer därifrån, och om en ändring där krockar med master stannar auto-deployen och skickar en notis. Går något sönder efter en merge räcker `git revert` och en push, så rullar servern tillbaka själv.
