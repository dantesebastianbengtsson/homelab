# homelab

Hemmaserver med Docker. Kraschar en container skriver Claude en diagnos och en fix som en PR, och när jag mergar rullar servern ut den. Jag godkänner allt, AI:n föreslår bara.

Den 27 november dog en container utan en enda loggrad, och på under en minut låg orsaken och en fix på en rad som PR ([se nedan](#första-riktiga-kraschen)).

## Vad som körs

| Tjänst | Vad den gör |
|---|---|
| Jellyfin | Filmer och serier, omkodning på GPU:n med NVENC |
| Audiobookshelf | Ljudböcker |
| ntfy | Självhostade push-notiser till mobilen |
| krasch-test | En container som dör med flit, för att testa kedjan nedan |
| Prisbevakning (pågår) | Kollar priser på Prisjakt varje morgon och skickar en notis när en vara når mitt målpris |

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

### Första riktiga kraschen

Den 27 november dog `shopping-api` med exitkod 137 och en helt tom logg. Diagnosen i [PR #11](https://github.com/dantesebastianbengtsson/homelab/pull/11) var att Python körs som PID 1 utan någon hanterare för SIGTERM. Vid en omstart ignoreras signalen, Docker väntar i tio sekunder och skickar sedan SIGKILL. Fixen var en rad i compose-filen, `init: true`.

Modellen såg också att containern saknar minnesgräns. Den ändrade inte det, utan skrev det i diagnosen. Det är regeln nedan som gör det.

## Besluten

**Ingen godkännandeknapp.** Planen var först en knapp i notisen som mergar och startar om. Men att merga i GitHub-appen var redan två tryck. Det som saknades var att få ut ändringen på servern, så servern hämtar `master` själv varje minut i stället. Inloggningen på GitHub blir godkännandet, och ntfy har ingen inloggning.

**Spärrar innan Claude anropas.** En container som redan har en öppen PR hoppas över, annars ger en krasch i loop en ny PR varje varv. Varje container får högst ett anrop i timmen, för kostnadens skull. Ingen PR skapas om fixen innehåller något som maskats bort, eller om den inte ändrar något.

**Claude ändrar bara det som orsakar felet.** I första testet rättade modellen ett stavfel, men tog samtidigt bort `exit 1` som stod där med flit. Prompten fick regeln att bara ändra det loggen pekar på och nämna resten i diagnosen.

**Worktree i stället för branchbyte.** Containrarna läser sina filer direkt från `~/homelab`. Ett branchbyte där skulle ändra filerna under tjänster som är igång, så varje PR byggs i en egen worktree.

**API-nyckel, inte federation.** Servern har ingen identitetsleverantör att federera mot, så nyckeln ligger i en fil utanför git som bara min användare kan läsa. I Azure eller AWS hade jag använt workload identity federation.

## Mapparna

- `jellyfin/`, `audiobookshelf/`, `ntfy/`, `krasch-test/`: en compose-fil per tjänst.
- `ntfy/crash-notify.sh` och `crash-collect.sh`: lyssnar på `docker events` och samlar ihop kraschrapporten. Körs som en systemd-tjänst.
- `llm/suggest-fix.py`: maskerar lösenord och nycklar och frågar Claude. `llm/crash-pr.sh` gör PR av svaret.
- `deploy/`: `auto-deploy.sh` och en systemd-timer som kör den varje minut.
- `shopping/`: prisbevakningen. `price-check.sh` och en timer, plus ett litet API och en sida som visar prishistoriken. Inte klar.

## Så jobbar jag i repot

`master` är det som körs. Varje minut spolar servern fram `~/homelab` till `origin/master`, så en merge är samma sak som en utrullning.

Varje ändring får en egen kort branch (`feat/...`) i en git worktree under `~/homelab-worktrees/` och blir en PR mot master. Jag har ingen dev-branch, eftersom det bara finns en server att köra den på.

`~/homelab` redigerar jag aldrig för hand. Containrarna läser sina filer därifrån, och om en ändring där krockar med master stannar auto-deployen och skickar en notis. Går något sönder efter en merge räcker `git revert` och en push, så rullar servern tillbaka själv.
