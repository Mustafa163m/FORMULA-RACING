"""Looks on Wikimedia Commons for real, freely licensed engine recordings and
fetches the likely ones as mono WAV, with their licence and author."""
import json, os, re, subprocess, time, urllib.parse, urllib.request

API = "https://commons.wikimedia.org/w/api.php?"
UA = {"User-Agent": "formula-racing-hobby/1.0 (https://github.com/Mustafa163m/FORMULA-RACING)"}
QUERIES = ["Lexus LFA engine exhaust sound", "Porsche Carrera GT engine exhaust sound", "Ferrari 812 Superfast engine exhaust sound",
    "Ferrari 458 engine exhaust sound", "Ferrari FF engine exhaust sound", "McLaren P1 engine exhaust sound",
    "Formula One engine sound", "Formula car engine onboard", "V10 racing engine sound", "Ferrari F50 engine exhaust sound",
    "Lamborghini Huracan engine exhaust sound"]

def get(url):
    for k in range(4):
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60).read()
        except Exception as error:
            print("retry", error)
            time.sleep(5 * (k + 1))
    return None

os.makedirs("out", exist_ok=True)
seen, rows, fetched = set(), [], 0
for query in QUERIES:
    raw = get(API + urllib.parse.urlencode({"action": "query", "format": "json", "generator": "search", "gsrnamespace": 6,
        "gsrsearch": "filetype:audio " + query, "gsrlimit": 6, "prop": "imageinfo", "iiprop": "url|size|extmetadata"}))
    if not raw:
        continue
    pages = sorted(json.loads(raw).get("query", {}).get("pages", {}).values(), key=lambda p: p.get("index", 99))
    taken = 0
    for page in pages:
        title = page["title"]
        if title in seen:
            continue
        seen.add(title)
        info = page["imageinfo"][0]
        meta = info.get("extmetadata", {})
        licence = meta.get("LicenseShortName", {}).get("value", "?")
        author = re.sub("<[^>]+>", "", meta.get("Artist", {}).get("value", "?")).strip()
        row = {"title": title, "url": info["url"], "page": info.get("descriptionurl"), "licence": licence, "author": author,
               "seconds": info.get("duration"), "bytes": info.get("size"), "query": query}
        rows.append(row)
        free = licence.startswith(("CC BY", "CC0", "Public domain")) and "NC" not in licence and "ND" not in licence
        if free and taken < 2 and fetched < 18 and (info.get("size") or 0) < 15_000_000:
            data = get(info["url"])
            if data:
                name = "%02d" % fetched
                open("/tmp/in_" + name, "wb").write(data)
                if subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "/tmp/in_" + name, "-t", "200", "-ac", "1", "-ar", "32000",
                                   "-c:a", "flac", "out/%s.flac" % name]).returncode == 0:
                    row["file"] = name + ".flac"
                    fetched += 1
                    taken += 1
            time.sleep(2)
json.dump(rows, open("out/list.json", "w"), ensure_ascii=False, indent=1)
print(fetched, "fetched of", len(rows))
