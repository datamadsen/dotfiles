#!/usr/bin/env python3
"""Fastmail calendar events for the Quickshell calendar popup.

  events.py YYYY-MM     print that month's events (and the days around it that
                        the month grid shows) as one JSON object

Reads the account from ~/.config/fastmail-calendar/credentials: the Fastmail
address on the first line and an app password with calendar (CalDAV) access on
the second. That file is deliberately outside the dotfiles repository.

Answers are cached per month for a few minutes, and a stale answer is used
when Fastmail cannot be reached.
"""
import base64
import datetime as dt
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import quote, urljoin

CREDENTIALS = Path("~/.config/fastmail-calendar/credentials").expanduser()
CACHE = Path(os.environ.get("XDG_CACHE_HOME", "~/.cache")).expanduser() / "quickshell-calendar"
SERVER = "https://caldav.fastmail.com"
FRESH = 300  # seconds a cached month is used without asking again
NS = {"d": "DAV:", "c": "urn:ietf:params:xml:ns:caldav", "a": "http://apple.com/ns/ical/"}


class Problem(Exception):
    pass


def credentials():
    try:
        lines = [line.strip() for line in CREDENTIALS.read_text().splitlines() if line.strip()]
    except OSError:
        raise Problem("no credentials file")
    if len(lines) < 2:
        raise Problem("credentials file needs an address and a password")
    return lines[0], lines[1]


def request(method, url, user, password, body, depth):
    token = base64.b64encode(f"{user}:{password}".encode()).decode()
    req = urllib.request.Request(url, data=body.encode(), method=method, headers={
        "Authorization": "Basic " + token,
        "Content-Type": "application/xml; charset=utf-8",
        "Depth": depth,
        "User-Agent": "calendar-popup/1.0",
    })
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            return ET.fromstring(resp.read())
    except urllib.error.HTTPError as e:
        raise Problem("Fastmail refused the password" if e.code in (401, 403) else f"Fastmail answered {e.code}")
    except (OSError, ET.ParseError):
        raise Problem("Fastmail could not be reached")


def calendars(user, password):
    """[(url, name, colour)] of the account's event calendars."""
    home = f"{SERVER}/dav/calendars/user/{quote(user)}/"
    tree = request("PROPFIND", home, user, password, """<?xml version="1.0"?>
<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav" xmlns:a="http://apple.com/ns/ical/">
  <d:prop><d:resourcetype/><d:displayname/><a:calendar-color/><c:supported-calendar-component-set/></d:prop>
</d:propfind>""", "1")
    found = []
    for response in tree.findall("d:response", NS):
        if response.find(".//d:resourcetype/c:calendar", NS) is None:
            continue
        kinds = [comp.get("name") for comp in response.findall(".//c:supported-calendar-component-set/c:comp", NS)]
        if kinds and "VEVENT" not in kinds:
            continue
        name = response.findtext(".//d:displayname", "", NS)
        colour = (response.findtext(".//a:calendar-color", "", NS) or "")[:7]
        found.append((urljoin(home, response.findtext("d:href", "", NS)), name, colour))
    return found


def unfold(text):
    return re.sub(r"\r?\n[ \t]", "", text).splitlines()


def unescape(value):
    return re.sub(r"\\([,;\\nN])", lambda m: "\n" if m.group(1) in "nN" else m.group(1), value)


def moment(params, value):
    """An iCalendar date or date-time -> (date or local datetime, all_day)."""
    if "VALUE=DATE" in params or re.fullmatch(r"\d{8}", value):
        return dt.datetime.strptime(value[:8], "%Y%m%d").date(), True
    stamp = dt.datetime.strptime(value[:15], "%Y%m%dT%H%M%S")
    if value.endswith("Z"):
        stamp = stamp.replace(tzinfo=dt.timezone.utc).astimezone()
    else:
        stamp = stamp.astimezone()  # floating time: taken as local
    return stamp, False


def parse(ics, calendar, colour):
    """The VEVENTs of one calendar-data blob as a list of dicts."""
    events, event = [], None
    for line in unfold(ics):
        if line == "BEGIN:VEVENT":
            event = {}
        elif line == "END:VEVENT":
            if event and "start" in event and event.get("status") != "CANCELLED":
                event.pop("status", None)
                event.update(calendar=calendar, colour=colour)
                events.append(event)
            event = None
        elif event is not None and ":" in line:
            head, value = line.split(":", 1)
            name, _, params = head.partition(";")
            if name == "SUMMARY":
                event["title"] = unescape(value)
            elif name == "LOCATION":
                event["location"] = unescape(value)
            elif name == "STATUS":
                event["status"] = value
            elif name in ("DTSTART", "DTEND"):
                try:
                    event["start" if name == "DTSTART" else "end"], event["all_day"] = moment(params, value)
                except ValueError:
                    pass
    return events


def fetch(first, last):
    """Events between two dates (inclusive), one entry per day an event touches."""
    user, password = credentials()
    span = f'start="{first:%Y%m%d}T000000Z" end="{last + dt.timedelta(days=2):%Y%m%d}T000000Z"'
    query = f"""<?xml version="1.0"?>
<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop><c:calendar-data><c:expand {span}/></c:calendar-data></d:prop>
  <c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT">
    <c:time-range {span}/>
  </c:comp-filter></c:comp-filter></c:filter>
</c:calendar-query>"""
    days = []
    for url, name, colour in calendars(user, password):
        tree = request("REPORT", url, user, password, query, "1")
        for data in tree.iterfind(".//c:calendar-data", NS):
            for event in parse(data.text or "", name, colour):
                days.extend(per_day(event, first, last))
    days.sort(key=lambda e: (e["date"], e["time"] or "", e["title"]))
    return days


def per_day(event, first, last):
    start, all_day = event["start"], event["all_day"]
    end = event.get("end")
    if all_day:
        day, final = start, (end - dt.timedelta(days=1)) if end and end > start else start
    else:
        day = start.date()
        final = end.date() if end else day
        if end and end.time() == dt.time(0) and final > day:
            final -= dt.timedelta(days=1)  # ends at midnight: not on the next day
    out = []
    while day <= final:
        if first <= day <= last:
            out.append({
                "date": day.isoformat(),
                # the start time on the first day; later days of a long event have none
                "time": None if all_day or day != start.date() else f"{start:%H:%M}",
                "until": None if all_day or not end or day != end.date() else f"{end:%H:%M}",
                "title": event.get("title") or "(no title)",
                "location": event.get("location", ""),
                "calendar": event["calendar"],
                "colour": event["colour"],
            })
        day += dt.timedelta(days=1)
    return out


def main():
    month = sys.argv[1] if len(sys.argv) > 1 else f"{dt.date.today():%Y-%m}"
    year, number = (int(part) for part in month.split("-"))
    # the popup's grid: six Monday-first weeks from the week holding the 1st
    first = dt.date(year, number, 1)
    first -= dt.timedelta(days=first.weekday())
    last = first + dt.timedelta(days=41)

    cache = CACHE / f"{month}.json"
    try:
        cached = json.loads(cache.read_text())
    except (OSError, ValueError):
        cached = None
    if cached and time.time() - cached.get("fetched", 0) < FRESH:
        print(json.dumps(cached))
        return

    try:
        answer = {"month": month, "fetched": time.time(), "events": fetch(first, last), "problem": ""}
    except Problem as problem:
        answer = dict(cached or {"month": month, "events": []}, problem=str(problem))
        print(json.dumps(answer))
        return
    try:
        CACHE.mkdir(parents=True, exist_ok=True)
        cache.touch(mode=0o600)
        cache.write_text(json.dumps(answer))
    except OSError:
        pass
    print(json.dumps(answer))


if __name__ == "__main__":
    main()
