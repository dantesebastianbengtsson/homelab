#!/home/dsebb/homelab/llm/.venv/bin/python
"""Läser en kraschrapport från crash-collect.sh och ber Claude om diagnos och fix.
Användning: suggest-fix.py RAPPORTFIL   -> skriver RAPPORTFIL.fix.json
            python3 suggest-fix.py --test   (testar tvätten, ingen nyckel behövs)"""
import json, re, sys
from pathlib import Path

MODEL = "claude-opus-5"  # ponytail: claude-sonnet-5 kostar mindre, byt här om svaren räcker
KEYFILE = Path(__file__).with_name("api-key")  # bara nyckeln, chmod 600, utanför git

# ponytail: fångar NAMN=värde, NAMN: värde och "Bearer xyz", inte hemligheter i fritext
SECRET = re.compile(r"(?i)\b([\w-]*(?:password|passwd|secret|token|api[_-]?key)[\w-]*\s*[=:]\s*)\S+")
BEARER = re.compile(r"(?i)(bearer\s+)\S+")

SYSTEM = """Du får en kraschrapport från en Docker-container i ett homelab: compose-filen och de sista loggraderna. Hemligheter är maskerade som ***.
Förklara kort på svenska vad som gick fel och varför.
Om felet går att lösa i compose-filen: sätt fix_behovs till true och ge hela den nya compose-filen i ny_compose, med *** kvar där det står. Annars: fix_behovs false och tom ny_compose.
Ändra bara det som orsakar felet i loggen. Annat som ser konstigt ut kan vara avsiktligt: låt det stå kvar och nämn det i diagnosen i stället."""


def wash(text):
    return BEARER.sub(r"\1***", SECRET.sub(r"\1***", text))


def ask_claude(report):
    # Utbytbar: en lokal modell kan ersätta den här funktionen med samma in och ut.
    import anthropic
    from pydantic import BaseModel

    class Forslag(BaseModel):
        diagnos: str
        fix_behovs: bool
        ny_compose: str

    client = anthropic.Anthropic(api_key=KEYFILE.read_text().strip())
    r = client.messages.parse(
        model=MODEL,
        max_tokens=16000,
        system=SYSTEM,
        messages=[{"role": "user", "content": report}],
        output_format=Forslag,
    )
    if r.parsed_output is None:
        sys.exit(f"Inget förslag från Claude (stop_reason: {r.stop_reason})")
    return r.parsed_output.model_dump()


if sys.argv[1:] == ["--test"]:
    assert wash("DB_PASSWORD=hemligt") == "DB_PASSWORD=***"
    assert wash("  - API_KEY: abc123") == "  - API_KEY: ***"
    assert wash("Authorization: Bearer xyz.abc") == "Authorization: Bearer ***"
    assert wash("TZ=Europe/Stockholm") == "TZ=Europe/Stockholm"
    assert wash("token expired") == "token expired"
    sys.exit(print("tvätten ok"))

if len(sys.argv) != 2:
    sys.exit(__doc__)

report = Path(sys.argv[1])
result = ask_claude(wash(report.read_text()))
out = report.with_name(report.name + ".fix.json")
out.write_text(json.dumps(result, ensure_ascii=False, indent=2))
print(out)
