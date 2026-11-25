#!/usr/bin/env python3
# Serverar watch.txt och prishistoriken som JSON till prissidan på Vercel. Nås bara via Tailscale (tailscale serve).
# GET /api/products -> [{name, url, target, until, history: [{date, price}]}]
import csv
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DIR = os.environ.get("SHOPPING_DIR", "/shopping")
ORIGIN = os.environ.get("ALLOW_ORIGIN", "*")


def products(d=DIR):
    items = {}
    with open(f"{d}/watch.txt", encoding="utf-8") as f:
        for line in f:
            parts = line.split(maxsplit=3)
            if len(parts) < 4 or parts[0].startswith("#"):
                continue
            url, target, until, name = parts
            items[url] = {"name": name.strip(), "url": url, "target": int(target),
                          "until": None if until == "-" else until, "history": []}
    try:
        with open(f"{d}/data/history.csv", encoding="utf-8") as f:
            for date, url, price in csv.reader(f):
                if url in items:
                    items[url]["history"].append({"date": date, "price": int(price)})
    except FileNotFoundError:
        pass  # ingen körning än
    return list(items.values())


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/api/products":
            self.send_error(404)
            return
        body = json.dumps(products(), ensure_ascii=False).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Access-Control-Allow-Origin", ORIGIN)
        self.end_headers()
        self.wfile.write(body)


def test():
    import tempfile
    with tempfile.TemporaryDirectory() as d:
        os.mkdir(f"{d}/data")
        with open(f"{d}/watch.txt", "w") as f:
            f.write("# kommentar\nhttps://a 950 2026-11-27 YSL La Nuit de L'Homme\nhttps://b 500 - Jeans W33\n\n")
        with open(f"{d}/data/history.csv", "w") as f:
            f.write("2026-11-25,https://a,1049\n2026-11-26,https://a,999\n2026-11-26,https://borttagen,1\n")
        p = products(d)
        assert [x["name"] for x in p] == ["YSL La Nuit de L'Homme", "Jeans W33"]
        assert p[0]["until"] == "2026-11-27" and p[1]["until"] is None
        assert p[0]["history"] == [{"date": "2026-11-25", "price": 1049}, {"date": "2026-11-26", "price": 999}]
        assert p[1]["history"] == []
    print("test ok")


if __name__ == "__main__":
    if "--test" in sys.argv:
        test()
    else:
        ThreadingHTTPServer(("0.0.0.0", 8095), Handler).serve_forever()
