#!/usr/bin/env python3
"""The catalogue behind the Quickshell app store (Store.qml).

It is kept in one SQLite file under ~/.cache/quickshell-store, made from:

  official  the packages of the pacman repositories, read from the sync
            databases pacman already keeps (no network)
  apps      Arch's app catalogue (the archlinux-appstream-data package):
            proper names, descriptions, icons, categories and screenshots of
            desktop applications
  pop       how many Arch users have each package, from pkgstats.archlinux.de
            (fetched every two weeks)
  aur       the AUR's package list (one download a week)
  pkg       the first three folded together; with the AUR's it is what is searched

store.py refresh [--force]                 bring it up to date; a JSON line a step
store.py list [--cat C] [--query Q] [--tag T]   what the list shows, as JSON
store.py shots NAME                        fetch a package's pictures; a JSON
                                           line as each one arrives

Searching never leaves the machine. The network is used for the popularity
figures, the AUR list, and the pictures of a package that is being looked at.
"""
import argparse
import fcntl
import gzip
import hashlib
import json
import math
import os
import re
import sqlite3
import subprocess
import sys
import tarfile
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

HOME = Path.home()
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "quickshell-store"
DB = CACHE / "store.db"
SHOTS = CACHE / "shots"
ICONS = CACHE / "icons"
# where an AppStream catalogue can be: the package's place first
CATALOGUES = [
    Path("/usr/share/swcatalog"),
    Path("/var/lib/swcatalog"),
    Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share") / "swcatalog",
]
CATALOGUE_PACKAGE = "archlinux-appstream-data"

AGENT = "quickshell-store"
POP_URL = "https://pkgstats.archlinux.de/api/packages?limit=10000&offset={}"
AUR_URL = "https://aur.archlinux.org/packages-meta-v1.json.gz"
DAY = 86400
POP_AGE = 14 * DAY
AUR_AGE = 7 * DAY
SHOT_AGE = 90 * DAY
SHOT_LIMIT = 12 * 1024 * 1024
SCHEMA = 3

# key, what it is called, the freedesktop categories it gathers
CATEGORIES = [
    ("internet", "Internet", {"Network"}),
    ("office", "Office", {"Office"}),
    ("development", "Development", {"Development"}),
    ("graphics", "Graphics", {"Graphics"}),
    ("media", "Audio & Video", {"AudioVideo", "Audio", "Video"}),
    ("games", "Games", {"Game"}),
    ("science", "Science & Education", {"Science", "Education"}),
    ("system", "System", {"System", "Settings"}),
    ("utilities", "Utilities", {"Utility"}),
]
FORGES = re.compile(r"^https?://(github\.com|gitlab\.com|codeberg\.org|bitbucket\.org|sr\.ht|git\.sr\.ht"
                    r"|invent\.kde\.org|gitlab\.[\w.-]+|git\.[\w.-]+)/", re.I)
GITHUB = re.compile(r"^https?://github\.com/([\w.-]+)/([\w.-]+?)(?:\.git)?/?$", re.I)
LANG = "{http://www.w3.org/XML/1998/namespace}lang"

TABLES = """
CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE IF NOT EXISTS official (name TEXT PRIMARY KEY, repo TEXT, arch TEXT, version TEXT,
    summary TEXT, url TEXT, size INTEGER, license TEXT, built INTEGER, needed INTEGER);
CREATE TABLE IF NOT EXISTS apps (name TEXT PRIMARY KEY, title TEXT, summary TEXT, icon TEXT,
    cats TEXT, keywords TEXT, shots INTEGER, extra TEXT);
CREATE TABLE IF NOT EXISTS pop (name TEXT PRIMARY KEY, pop REAL);
CREATE TABLE IF NOT EXISTS aur (name TEXT PRIMARY KEY, version TEXT, summary TEXT, url TEXT,
    votes INTEGER, modified INTEGER, extra TEXT, pop REAL);
"""


def say(**fields):
    print(json.dumps(fields), flush=True)


def run(cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def connect():
    CACHE.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(DB, timeout=15, isolation_level=None)
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("PRAGMA synchronous=NORMAL")
    if db.execute("PRAGMA user_version").fetchone()[0] != SCHEMA:
        for (table,) in db.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall():
            db.execute(f'DROP TABLE "{table}"')
        db.execute(f"PRAGMA user_version={SCHEMA}")
    db.executescript(TABLES)
    return db


def meta(db, key, default=""):
    row = db.execute("SELECT value FROM meta WHERE key=?", (key,)).fetchone()
    return row[0] if row else default


def set_meta(db, key, value):
    db.execute("INSERT OR REPLACE INTO meta VALUES (?, ?)", (key, str(value)))


def stamp(paths):
    """Changes whenever one of the files does."""
    return "|".join(f"{p}:{p.stat().st_mtime_ns}" for p in paths)


def fetch(url, timeout=25):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": AGENT}), timeout=timeout)


# ---- the pacman repositories ---------------------------------------------

def sync_dbs():
    folder = Path(run(["pacman-conf", "DBPath"]).strip() or "/var/lib/pacman") / "sync"
    repos = run(["pacman-conf", "--repo-list"]).split() or ["core", "extra", "multilib"]
    return [(repo, folder / f"{repo}.db") for repo in repos if (folder / f"{repo}.db").exists()]


def read_desc(text):
    """pacman's "%KEY%" + lines format, as {key: [lines]}."""
    fields, key = {}, None
    for line in text.split("\n"):
        if len(line) > 2 and line[0] == "%" and line[-1] == "%":
            key = line[1:-1]
            fields[key] = []
        elif line and key:
            fields[key].append(line)
    return fields


def number(fields, key):
    try:
        return int(fields.get(key, ["0"])[0])
    except (ValueError, IndexError):
        return 0


def load_official(db, dbs):
    rows, seen, needs = [], set(), []
    for repo, path in dbs:
        with tarfile.open(path) as tar:
            for member in tar:
                if not member.isfile() or not member.name.endswith("/desc"):
                    continue
                f = read_desc(tar.extractfile(member).read().decode("utf-8", "replace"))
                name = (f.get("NAME") or [""])[0]
                if not name or name in seen:   # the first repository wins, as with pacman
                    continue
                seen.add(name)
                needs += [(name, re.split("[<>=]", d)[0]) for d in f.get("DEPENDS") or []]
                rows.append([name, repo, (f.get("ARCH") or ["x86_64"])[0], (f.get("VERSION") or [""])[0],
                             " ".join(f.get("DESC") or []), (f.get("URL") or [""])[0], number(f, "ISIZE"),
                             ", ".join(f.get("LICENSE") or []), number(f, "BUILDDATE"), 0])
    # How many other packages need each one. Most Arch machines have avahi,
    # and nearly nobody chose it: this is what tells a library from an app.
    # A package's own add-ons (firefox-i18n-de needs firefox) do not count.
    needed = {}
    for package, need in needs:
        if not package.startswith(need + "-"):
            needed[need] = needed.get(need, 0) + 1
    for row in rows:
        row[9] = needed.get(row[0], 0)
    db.execute("BEGIN")
    db.execute("DELETE FROM official")
    db.executemany("INSERT INTO official VALUES (?,?,?,?,?,?,?,?,?,?)", rows)
    db.execute("COMMIT")


# ---- the app catalogue (AppStream) ---------------------------------------

def catalogue_files():
    for base in CATALOGUES:
        files = sorted((base / "xml").glob("*.xml.gz")) if (base / "xml").is_dir() else []
        if files:
            return base, files
    return None, []


def plain(element):
    return " ".join("".join(element.itertext()).split())


def own(component, tag):
    """The untranslated child of that name."""
    for e in component.findall(tag):
        if LANG not in e.attrib:
            return e
    return None


def describe(element):
    blocks = []
    for e in (element if element is not None else []):
        if LANG in e.attrib:
            continue
        if e.tag == "p":
            blocks.append(plain(e))
        elif e.tag in ("ul", "ol"):
            items = ["• " + plain(li) for li in e if li.tag == "li" and LANG not in li.attrib]
            blocks.append("\n".join(items))
    return "\n\n".join(b for b in blocks if b)


def icon_of(component, base, origin):
    best, width, stock = "", 0, ""
    for e in component.findall("icon"):
        if e.get("type") == "cached" and e.text:
            w = int(e.get("width") or 0)
            path = base / "icons" / origin / f"{w}x{e.get('height') or w}" / e.text
            if width < w <= 128 and path.exists():
                best, width = str(path), w
        elif e.get("type") == "stock" and e.text:
            stock = e.text
    return best or stock


def read_component(c, base, origin):
    name = own(c, "name")
    summary = own(c, "summary")
    cats = {e.text for e in c.findall("categories/category") if e.text}
    shots = []
    for shot in c.findall("screenshots/screenshot"):
        image = next((i for i in shot.findall("image") if i.get("type") == "source" and LANG not in i.attrib), None)
        if image is not None and image.text and image.text.startswith("http"):
            shots.insert(0, image.text) if shot.get("type") == "default" else shots.append(image.text)
    links = {u.get("type"): (u.text or "").strip() for u in c.findall("url")}
    developer = c.find("developer")
    developer = own(developer, "name") if developer is not None else own(c, "developer_name")
    keywords = own(c, "keywords")
    return {
        "id": (c.findtext("id") or ""),
        "kind": c.get("type") or "",
        "title": plain(name) if name is not None else "",
        "summary": plain(summary) if summary is not None else "",
        "desc": describe(own(c, "description")),
        "icon": icon_of(c, base, origin),
        "cats": {key for key, _, gathers in CATEGORIES if cats & gathers},
        "keywords": {plain(k) for k in (keywords if keywords is not None else []) if LANG not in k.attrib},
        "shots": shots,
        "homepage": links.get("homepage", ""),
        "source": links.get("vcs-browser", ""),
        "developer": plain(developer) if developer is not None else "",
    }


def usable_icons(paths):
    """The catalogue's icons are JPEG XL, which Qt does not read without an
    extra plugin: PNG copies are kept beside the catalogue. {icon: copy}."""
    ICONS.mkdir(parents=True, exist_ok=True)
    copies, todo = {}, []
    for path in paths:
        source = Path(path)
        if source.suffix.lower() in (".png", ".svg", ".jpg"):
            copies[path] = path
            continue
        copy = ICONS / (source.stem + ".png")
        copies[path] = str(copy)
        if not copy.exists() or copy.stat().st_mtime < source.stat().st_mtime:
            todo.append(path)

    def convert(part):
        try:
            subprocess.run(["magick", "mogrify", "-path", str(ICONS), "-format", "png"] + part,
                           capture_output=True, timeout=300)
        except (OSError, subprocess.TimeoutExpired):
            pass
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(convert, [todo[at:at + 150] for at in range(0, len(todo), 150)]))
    wanted = set(copies.values())
    for old in ICONS.iterdir():
        if str(old) not in wanted:
            old.unlink(missing_ok=True)
    return {path: copy if Path(copy).exists() else "" for path, copy in copies.items()}


def last_part(component_id):
    """"gimp" of org.gimp.GIMP or of gimp.desktop."""
    return component_id.lower().removesuffix(".desktop").split(".")[-1]


def shared_start(titles):
    """"LibreOffice" for LibreOffice Writer, Calc, Draw...; "" when there is none worth having."""
    first = titles[0].split()
    count = 0
    for i, word in enumerate(first):
        if all(len(t.split()) > i and t.split()[i] == word for t in titles):
            count = i + 1
        else:
            break
    start = " ".join(first[:count])
    return start if len(start) >= 4 else ""


def load_apps(db, base, files):
    packages = {}
    for path in files:
        origin, root = "", None
        with gzip.open(path) as stream:
            for event, element in ET.iterparse(stream, events=("start", "end")):
                if root is None:
                    root = element
                    origin = element.get("origin") or ""
                elif event == "end" and element.tag == "component":
                    package = element.findtext("pkgname")
                    if package and element.get("type") == "desktop-application":
                        packages.setdefault(package, []).append(read_component(element, base, origin))
                    root.clear()
    rows = []
    for package, found in packages.items():
        # a package can hold several apps: the one named after it speaks for
        # them, or else what their names share
        named = next((c for c in found if package in (c["title"].lower(), last_part(c["id"]))), None)
        main = named or found[0]
        title, summary, desc = main["title"], main["summary"], main["desc"]
        if len(found) > 1 and not named:
            start = shared_start([c["title"] for c in found if c["title"]] or [package])
            whole = next((c for c in found if c["title"] == start), None)
            if whole:   # one of them is the suite itself
                main = whole
                title, summary, desc = main["title"], main["summary"], main["desc"]
            elif start != main["title"]:   # what one app says of itself is not about the package
                title, summary, desc = start or package, "", ""
        cats = set().union(*(c["cats"] for c in found))
        keywords = set().union(*(c["keywords"] for c in found)) | {c["title"] for c in found}
        shots = [url for c in [main] + [c for c in found if c is not main] for url in c["shots"]][:6]
        extra = {
            "desc": desc,
            "shots": shots,
            "homepage": main["homepage"],
            "source": main["source"],
            "developer": main["developer"],
            "holds": [c["title"] for c in found] if len(found) > 1 else [],
        }
        rows.append([package, title, summary, main["icon"] or next((c["icon"] for c in found if c["icon"]), ""),
                     "|" + "|".join(sorted(cats)) + "|" if cats else "", " ".join(sorted(keywords)),
                     len(shots), json.dumps(extra)])
    copies = usable_icons({row[3] for row in rows if row[3].startswith("/")})
    for row in rows:
        row[3] = copies.get(row[3], row[3])   # a path, or the name of an icon of the icon theme
    db.execute("BEGIN")
    db.execute("DELETE FROM apps")
    db.executemany("INSERT INTO apps VALUES (?,?,?,?,?,?,?,?)", rows)
    db.execute("COMMIT")


# ---- popularity and the AUR (network) ------------------------------------

def load_pop(db):
    rows, offset = [], 0
    while True:
        with fetch(POP_URL.format(offset)) as response:
            page = json.load(response).get("packagePopularities", [])
        rows += [(p["name"], float(p["popularity"])) for p in page]
        offset += len(page)
        if len(page) < 10000 or offset > 200000:
            break
    if not rows:
        raise ValueError("no popularity figures")
    db.execute("BEGIN")
    db.execute("DELETE FROM pop")
    db.executemany("INSERT OR REPLACE INTO pop VALUES (?,?)", rows)
    db.execute("COMMIT")


def load_aur(db):
    rows = []
    with fetch(AUR_URL, timeout=60) as response, gzip.GzipFile(fileobj=response) as stream:
        for raw in stream:   # one package a line
            line = raw.strip().rstrip(b",")
            if not line.startswith(b"{"):
                continue
            p = json.loads(line)
            extra = {"maintainer": p.get("Maintainer") or "", "flagged": p.get("OutOfDate") or 0,
                     "first": p.get("FirstSubmitted") or 0, "base": p.get("PackageBase") or p["Name"],
                     "aurpop": round(p.get("Popularity") or 0, 2)}
            rows.append((p["Name"], p.get("Version") or "", p.get("Description") or "", p.get("URL") or "",
                         p.get("NumVotes") or 0, p.get("LastModified") or 0, json.dumps(extra), 0))
    if len(rows) < 1000:
        raise ValueError("the AUR list came back nearly empty")
    db.execute("BEGIN")
    db.execute("DELETE FROM aur")
    db.executemany("INSERT OR REPLACE INTO aur VALUES (?,?,?,?,?,?,?,?)", rows)
    db.execute("COMMIT")


# ---- folding it together -------------------------------------------------

def fold(db, popularity=False):
    """Make what the list reads: "pkg", the repositories' packages with what
    the catalogue and the popularity figures say about them, and "everything",
    which is those and the AUR's. One transaction: a reader sees the old ones
    until the new ones are whole.

    "score" is the share of Arch machines with the package, for ranking a
    search. "browse" orders the lists of popular apps: that share marked down
    for packages others need and for apps without a screenshot, and for the
    AUR its votes (the share there is led by libraries that were dropped from
    the repositories)."""
    db.execute("BEGIN")
    db.execute("DROP VIEW IF EXISTS everything")
    db.execute("DROP TABLE IF EXISTS pkg")
    db.execute("""
        CREATE TABLE pkg AS
        SELECT o.name AS name, o.repo AS repo, o.arch AS arch, o.version AS version,
               COALESCE(NULLIF(a.summary, ''), o.summary) AS summary, o.url AS url, o.size AS size,
               o.license AS license, o.built AS built, COALESCE(a.title, '') AS title,
               a.name IS NOT NULL AS app, COALESCE(a.icon, '') AS icon, COALESCE(a.cats, '') AS cats,
               COALESCE(a.keywords, '') AS keywords, COALESCE(a.extra, '') AS extra,
               COALESCE(p.pop, 0) AS pop, 0 AS votes, COALESCE(p.pop, 0) AS score, o.needed AS needed,
               COALESCE(p.pop, 0) / (1 + o.needed / 6.0) * CASE WHEN a.shots > 0 THEN 1 ELSE 0.75 END AS browse
        FROM official o LEFT JOIN apps a ON a.name = o.name LEFT JOIN pop p ON p.name = o.name""")
    db.execute("CREATE INDEX pkg_name ON pkg (name)")
    db.execute("DELETE FROM aur WHERE name IN (SELECT name FROM official)")
    if popularity:
        db.execute("UPDATE aur SET pop = COALESCE((SELECT pop FROM pop WHERE pop.name = aur.name), 0)")
    db.execute("""
        CREATE VIEW everything AS
        SELECT name, repo, arch, version, summary, url, size, license, built, title, app, icon, cats, keywords,
               extra, pop, votes, score, needed, browse FROM pkg
        UNION ALL
        SELECT name, 'aur', '', version, summary, url, 0, '', modified, '', 0, '', '', '',
               extra, pop, votes, pop + MIN(votes, 5000) / 1000000.0, 0, votes FROM aur""")
    counts = {"all": db.execute("SELECT COUNT(*) FROM pkg WHERE app").fetchone()[0],
              "aur": db.execute("SELECT COUNT(*) FROM aur").fetchone()[0],
              "official": db.execute("SELECT COUNT(*) FROM pkg").fetchone()[0]}
    for key, _, _ in CATEGORIES:
        counts[key] = db.execute("SELECT COUNT(*) FROM pkg WHERE app AND cats LIKE ?", (f"%|{key}|%",)).fetchone()[0]
    set_meta(db, "counts", json.dumps(counts))
    db.execute("COMMIT")


def cmd_refresh(force):
    CACHE.mkdir(parents=True, exist_ok=True)
    lock = open(CACHE / "lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:   # another one is at it
        say(done=True, changed=False)
        return
    db = connect()
    now = int(time.time())
    changed = False

    dbs = sync_dbs()
    mark = stamp([path for _, path in dbs])
    if force or meta(db, "official") != mark:
        say(stage="reading the package lists")
        load_official(db, dbs)
        set_meta(db, "official", mark)
        changed = True

    base, files = catalogue_files()
    mark = stamp(files)
    if force or meta(db, "apps", "never") != mark:
        say(stage="reading the app catalogue")
        load_apps(db, base, files)
        set_meta(db, "apps", mark)
        changed = True

    exists = db.execute("SELECT 1 FROM sqlite_master WHERE name = 'pkg'").fetchone()
    if changed or not exists:
        fold(db)
        say(ready=True)

    later = False
    for key, age, load, what in (("pop_at", POP_AGE, load_pop, "fetching popularity figures"),
                                 ("aur_at", AUR_AGE, load_aur, "fetching the AUR's package list")):
        if not force and now - int(meta(db, key, "0")) < age:
            continue
        say(stage=what)
        try:
            load(db)
            set_meta(db, key, now)
            later = True
        except (OSError, ValueError, KeyError, urllib.error.URLError) as problem:
            if db.in_transaction:
                db.execute("ROLLBACK")
            say(stage=what, failed=str(problem))
    if later:
        fold(db, popularity=True)

    # pictures nobody has looked at for a season
    if SHOTS.is_dir():
        for picture in SHOTS.iterdir():
            if now - picture.stat().st_atime > SHOT_AGE and now - picture.stat().st_mtime > SHOT_AGE:
                picture.unlink(missing_ok=True)
    say(done=True, changed=changed or later)


# ---- what is installed ---------------------------------------------------

def local_folder():
    return Path(run(["pacman-conf", "DBPath"]).strip() or "/var/lib/pacman") / "local"


def installed_versions(folder):
    """{name: version}, from the names of pacman's folders: no file is opened."""
    found = {}
    try:
        for entry in os.listdir(folder):
            parts = entry.rsplit("-", 2)
            if len(parts) == 3:
                found[parts[0]] = parts[1] + "-" + parts[2]
    except OSError:
        pass
    return found


def chosen_packages(folder):
    """The packages asked for by name (not pulled in by another), newest first."""
    found = []
    for entry in os.scandir(folder):
        try:
            f = read_desc(Path(entry.path, "desc").read_text(errors="replace"))
        except OSError:
            continue
        if number(f, "REASON") == 0 and f.get("NAME"):
            found.append({"name": f["NAME"][0], "version": (f.get("VERSION") or [""])[0],
                          "summary": " ".join(f.get("DESC") or []), "url": (f.get("URL") or [""])[0],
                          "size": number(f, "SIZE"), "date": number(f, "INSTALLDATE")})
    return sorted(found, key=lambda p: -p["date"])


# ---- the list ------------------------------------------------------------

COLUMNS = ("name, repo, arch, version, summary, url, size, license, built, title, app, icon, cats, "
           "extra, pop, votes, score, needed")


def like(text, start="%", end="%"):
    return start + text.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + end


def quality(row, words, phrase, dashed):
    """How well a row answers the words typed: its name beats its description."""
    name, title = row["name"].lower(), row["title"].lower()
    if name in (phrase, dashed):
        return 1000
    if title == phrase:   # several apps are called "Terminal"
        return 30
    pieces = set(re.split(r"[-_.+ ]", name)) | set(title.split())
    if all(w in pieces for w in words):
        return 14
    if name.startswith(dashed) or title.startswith(phrase):
        return 12
    if all(any(piece.startswith(w) for piece in pieces) for w in words):
        return 9
    if all(w in name or w in title for w in words):
        return 4
    return 0


def links_of(row, extra):
    url = row["url"] or ""
    home = extra.get("homepage") or url
    source = extra.get("source") or (home if FORGES.match(home) else url if FORGES.match(url) else "")
    links = []
    if home and home != source:
        links.append(["Website", home])
    if source:
        links.append(["Source", source])
    if row["repo"] == "aur":
        links.append(["Package", f"https://aur.archlinux.org/packages/{row['name']}"])
        links.append(["PKGBUILD", f"https://aur.archlinux.org/cgit/aur.git/tree/PKGBUILD?h={extra.get('base') or row['name']}"])
    elif row["repo"] in ("core", "extra", "multilib"):
        links.append(["Package", f"https://archlinux.org/packages/{row['repo']}/{row['arch']}/{row['name']}/"])
    return [link for link in links if link[1].startswith(("http://", "https://"))]


def present(row, installed):
    try:
        extra = json.loads(row["extra"]) if row["extra"] else {}
    except ValueError:
        extra = {}
    labels = dict((key, label) for key, label, _ in CATEGORIES)
    shots = len(extra.get("shots") or [])
    return {
        "name": row["name"], "repo": row["repo"], "version": row["version"],
        "title": row["title"] or row["name"], "summary": row["summary"] or "",
        "icon": row["icon"], "app": bool(row["app"]), "pop": round(row["pop"], 1), "votes": row["votes"],
        "installed": installed.get(row["name"], ""),
        "cats": [labels[c] for c in row["cats"].strip("|").split("|") if c in labels],
        "desc": extra.get("desc", ""), "holds": extra.get("holds", []),
        "shots": shots, "card": shots == 0 and bool(GITHUB.match(row["url"] or "")),
        "links": links_of(row, extra), "size": row["size"], "license": row["license"], "built": row["built"],
        "developer": extra.get("developer", ""), "maintainer": extra.get("maintainer", ""),
        "flagged": extra.get("flagged", 0), "first": extra.get("first", 0),
    }


def search(db, cat, query, limit=120):
    words = query.lower().split()
    where, values = [], []
    if cat == "aur":
        where.append("repo = 'aur'")
    elif cat != "all":
        where.append("app AND cats LIKE ?")
        values.append(f"%|{cat}|%")
    elif not words:
        where.append("app")
    for w in words:
        where.append("(name LIKE ? ESCAPE '\\' OR title LIKE ? ESCAPE '\\' OR summary LIKE ? ESCAPE '\\'"
                     " OR keywords LIKE ? ESCAPE '\\')")
        values += [like(w)] * 4
    sql = f"SELECT {COLUMNS} FROM everything" + (" WHERE " + " AND ".join(where) if where else "")
    if not words:
        return db.execute(sql + " ORDER BY browse DESC, name LIMIT ?", values + [limit]).fetchall()
    # the likeliest few hundred, then put in order with more care
    phrase, dashed = " ".join(words), "-".join(words)
    sql += (" ORDER BY CASE WHEN name = ? OR title LIKE ? ESCAPE '\\' THEN 0"
            " WHEN name LIKE ? ESCAPE '\\' OR title LIKE ? ESCAPE '\\' THEN 1 ELSE 2 END, score DESC LIMIT 600")
    rows = db.execute(sql, values + [dashed, like(phrase, "", ""), like(dashed), like(phrase)]).fetchall()

    def worth(row):
        liked = 6 * math.log10(1 + 10 * row["score"])
        if row["app"]:
            liked += 8
        elif row["needed"]:   # had by many because something else needs it
            liked = max(0, liked - 6)
        return quality(row, words, phrase, dashed) + liked
    return sorted(rows, key=worth, reverse=True)[:limit]


def installed_list(db, folder, installed, query, limit=200):
    words = query.lower().split()
    chosen = [p for p in chosen_packages(folder)
              if all(w in p["name"].lower() or w in p["summary"].lower() for w in words)][:limit]
    known = {}
    names = [p["name"] for p in chosen]
    for at in range(0, len(names), 400):
        part = names[at:at + 400]
        for row in db.execute(f"SELECT {COLUMNS} FROM everything WHERE name IN ({','.join('?' * len(part))})", part):
            known[row["name"]] = row
    rows = []
    for p in chosen:
        if p["name"] in known:
            rows.append(present(known[p["name"]], installed))
        else:   # built here, or gone from the repositories
            rows.append({"name": p["name"], "repo": "local", "version": p["version"], "title": p["name"],
                         "summary": p["summary"], "icon": "", "app": False, "pop": 0, "votes": 0,
                         "installed": p["version"], "cats": [], "desc": "", "holds": [], "shots": 0, "card": False,
                         "links": [["Website", p["url"]]] if p["url"].startswith("http") else [],
                         "size": p["size"], "license": "", "built": 0, "developer": "", "maintainer": "",
                         "flagged": 0, "first": 0})
        rows[-1]["since"] = p["date"]
    return rows


def helper():
    for name in ("yay", "paru"):
        if any(os.access(Path(folder) / name, os.X_OK) for folder in os.environ.get("PATH", "").split(":") if folder):
            return name
    return "pacman"


def cmd_list(cat, query, tag):
    out = {"tag": tag, "rows": [], "cats": [], "status": {"building": True}}
    if DB.exists():
        db = sqlite3.connect(DB, timeout=15)
        db.row_factory = sqlite3.Row
        if db.execute("SELECT 1 FROM sqlite_master WHERE name = 'pkg'").fetchone():
            folder = local_folder()
            installed = installed_versions(folder)
            counts = json.loads(meta(db, "counts", "{}"))
            if cat == "installed":
                out["rows"] = installed_list(db, folder, installed, query)
            else:
                out["rows"] = [present(row, installed) for row in search(db, cat, query)]
            out["cats"] = ([{"key": "all", "label": "All", "count": counts.get("all", 0)}]
                           + [{"key": key, "label": label, "count": counts.get(key, 0)}
                              for key, label, _ in CATEGORIES if counts.get(key)]
                           + [{"key": "aur", "label": "AUR", "count": counts.get("aur", 0)},
                              {"key": "installed", "label": "Installed", "count": -1}])
            now = time.time()
            out["status"] = {
                "building": False,
                "apps": counts.get("all", 0), "official": counts.get("official", 0), "aur": counts.get("aur", 0),
                "aurDays": int((now - int(meta(db, "aur_at", "0"))) / DAY) if counts.get("aur") else -1,
                "popularity": bool(int(meta(db, "pop_at", "0"))),
                "catalogue": counts.get("all", 0) > 0, "cataloguePackage": CATALOGUE_PACKAGE,
                "helper": helper(),
            }
    print(json.dumps(out))


# ---- pictures ------------------------------------------------------------

KINDS = ((b"\x89PNG\r\n\x1a\n", "png"), (b"\xff\xd8\xff", "jpg"), (b"GIF8", "gif"))


def picture(url):
    """Fetch one picture into the cache; its path, or "" when it is not one."""
    if not url.startswith(("http://", "https://")):
        return ""
    stem = hashlib.sha1(url.encode()).hexdigest()
    for old in SHOTS.glob(stem + ".*"):
        return str(old)
    try:
        with fetch(url, timeout=15) as response:
            data = response.read(SHOT_LIMIT + 1)
    except (OSError, ValueError, urllib.error.URLError):
        return ""
    kind = next((ext for magic, ext in KINDS if data.startswith(magic)), "")
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        kind = "webp"
    if not kind or len(data) > SHOT_LIMIT:
        return ""
    path = SHOTS / f"{stem}.{kind}"
    part = SHOTS / f"{stem}.part{os.getpid()}"
    part.write_bytes(data)
    part.replace(path)
    return str(path)


def cmd_shots(name):
    SHOTS.mkdir(parents=True, exist_ok=True)
    urls, card = [], False
    if DB.exists():
        db = sqlite3.connect(DB, timeout=15)
        row = db.execute("SELECT url, extra FROM everything WHERE name = ?", (name,)).fetchone()
        if row:
            try:
                urls = (json.loads(row[1]).get("shots") or [])[:5] if row[1] else []
            except ValueError:
                urls = []
            repo = GITHUB.match(row[0] or "")
            if not urls and repo:   # no screenshots: the repository's own card says a little
                urls, card = [f"https://opengraph.githubassets.com/1/{repo.group(1)}/{repo.group(2)}"], True
    with ThreadPoolExecutor(4) as pool:
        jobs = {pool.submit(picture, url): n for n, url in enumerate(urls)}
        for job in as_completed(jobs):
            if job.result():
                say(name=name, n=jobs[job], path=job.result(), card=card)
    say(name=name, done=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["refresh", "list", "shots"])
    parser.add_argument("name", nargs="?", default="")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--cat", default="all")
    parser.add_argument("--query", default="")
    parser.add_argument("--tag", default="")
    args = parser.parse_args()
    if args.command == "refresh":
        cmd_refresh(args.force)
    elif args.command == "list":
        cmd_list(args.cat, args.query, args.tag)
    else:
        cmd_shots(args.name)


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:   # the reader has gone
        os._exit(0)
