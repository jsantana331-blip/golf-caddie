"""Build the searchable scorecards from a yardage-hub-data repository zip."""
import csv
import io
import json
import sys
import zipfile
from collections import defaultdict
from pathlib import Path


STATES = dict(pair.split(":", 1) for pair in (
    "AL:Alabama|AK:Alaska|AZ:Arizona|AR:Arkansas|CA:California|CO:Colorado|CT:Connecticut|"
    "DE:Delaware|DC:District of Columbia|FL:Florida|GA:Georgia|HI:Hawaii|ID:Idaho|IL:Illinois|"
    "IN:Indiana|IA:Iowa|KS:Kansas|KY:Kentucky|LA:Louisiana|ME:Maine|MD:Maryland|MA:Massachusetts|"
    "MI:Michigan|MN:Minnesota|MS:Mississippi|MO:Missouri|MT:Montana|NE:Nebraska|NV:Nevada|"
    "NH:New Hampshire|NJ:New Jersey|NM:New Mexico|NY:New York|NC:North Carolina|ND:North Dakota|"
    "OH:Ohio|OK:Oklahoma|OR:Oregon|PA:Pennsylvania|RI:Rhode Island|SC:South Carolina|SD:South Dakota|"
    "TN:Tennessee|TX:Texas|UT:Utah|VT:Vermont|VA:Virginia|WA:Washington|WV:West Virginia|"
    "WI:Wisconsin|WY:Wyoming|PR:Puerto Rico|GU:Guam|VI:Virgin Islands|AS:American Samoa|MP:Northern Mariana Islands"
).split("|"))


def rows(archive, path):
    if path not in archive.namelist():
        return
    with archive.open(path) as binary:
        yield from csv.DictReader(io.TextIOWrapper(binary, encoding="utf-8-sig"))


def build(archive):
    cards = []
    for path in sorted(archive.namelist()):
        if not path.endswith("/courses.csv"):
            continue
        folder = path.rsplit("/", 1)[0] + "/"
        pars = {(r["course_id"], r["number"]): r["par"]
                for r in rows(archive, folder + "holes.csv")}
        holes = defaultdict(dict)
        for r in rows(archive, folder + "tee_holes.csv"):
            course, hole = r["course_id"], r["hole_number"]
            par = r["par"] or pars.get((course, hole), "")
            if par in {"3", "4", "5", "6"} and r["yards"].isdigit() and int(r["yards"]) > 0:
                holes[course, r["tee_key"]][int(hole)] = [int(par), int(r["yards"])]
        tees = defaultdict(list)
        for r in rows(archive, folder + "tees.csv"):
            card = holes[r["course_id"], r["tee_key"]]
            if sorted(card) != list(range(1, 19)) or not r["name"]:
                continue
            ordered = [card[n] for n in range(1, 19)]
            total = sum(yards for _, yards in ordered)
            if r["total_yardage"] and str(total) != r["total_yardage"]:
                continue
            tees[r["course_id"]].append(dict(id=r["tee_key"], name=r["name"], totalYards=total, holes=ordered))
        for r in rows(archive, path):
            if r["status"] != "active" or r["kind"] == "facility" or not r["name"] or not tees[r["id"]]:
                continue
            if r["holes_count"] not in ("", "18"):
                continue
            if r["state"] == "KY" and r["name"] in ("Long Run Golf Course", "Nevel Meade Golf Course"):
                continue
            cards.append(dict(id="yh-" + r["id"], course=r["name"], club=r["club_name"], state=STATES.get(r["state"], r["state"]),
                              location=", ".join(filter(None, (r["city"], r["state"]))), tees=tees[r["id"]]))
    return sorted(cards, key=lambda c: (c["course"].casefold(), c["location"], c["id"]))


if __name__ == "__main__":
    with zipfile.ZipFile(sys.argv[1]) as archive:
        cards = build(archive)
    output = Path(__file__).resolve().parents[1] / "data/courses/search.json"
    output.write_text("[\n" + ",\n".join(json.dumps(c, separators=(",", ":")) for c in cards) + "\n]\n", encoding="utf-8")
    print(f"{len(cards)} courses, {sum(len(c['tees']) for c in cards)} tees")
