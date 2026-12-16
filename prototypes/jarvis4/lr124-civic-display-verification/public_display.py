#!/usr/bin/env python3
"""Downstream verification of detached civic display records. No service UI."""

import argparse
from dataclasses import dataclass
import hashlib
from html import escape
import json
import os
from pathlib import Path
import stat
import sys


SCHEMA = "orom.lr118.civic-snapshot-source-display/1"
FIXTURE_DIGEST = "86c4460c9ec8a706924c1173933c4fb5d117159b920f883d165c86cbebe4aab2"
FIXTURES = (Path(__file__).resolve().parents[3] / "docs" / "evidence" / "jarvis4" /
            "lr124-civic-display-verification" / "redacted-public-records.json")
AXES = ("epoch", "frame", "day", "tick", "minute")
LIMITS = ((1, 10**9), (1, 10**9), (0, 99999), (0, 10**9), (0, 1439))
FLAGS = (
    "native_current_observation", "simultaneous_native_capture", "live_freshness",
    "service_open_verified", "personnel_or_presence_verified", "child_enrollment_or_attendance_verified",
    "actual_clinic_action", "staffing_verified", "may_serve", "may_move", "may_issue_route",
    "may_assign", "may_dispatch", "may_save", "dispatch_or_payment", "j4_ui_changed",
)
PINS = {
    "school": ("lr106_debland_school", "chashmasor", "4372390aeeaf60e518c177fb1a784d3e3915adea",
               ("epoch", "frame", "day", "minute")),
    "clinic": ("lr106_chikal_suman_east_candidate", "bogiston", "76250215ba14d6366e1dc4acd991c27d796c0562",
               ("epoch", "frame", "tick", "minute")),
    "help": ("lr106_yoqand_public_help_candidate", "sarband", "1b85a8ad52a42084fe572db6d10177b890b8e184",
             ("frame", "day", "minute")),
}
SOURCE_READY = "detached_labels_only"
SOURCE_LATE = "hold_invalid_conflicting_or_changed_source_fixture"
SOURCE_HOLDS = {
    SOURCE_LATE, "hold_cross_capture_scope_or_shape_mismatch",
    "hold_invalid_or_unbound_batch", "hold_site_or_provenance_mismatch",
}
NAMES = {
    "school": "Мактаби намунавии Дебланд",
    "clinic": "Дармонгоҳи намунавии Суман",
    "help": "Мизи кӯмаки намунавии Ёҳғанд",
}
CLASSES = {
    "source_ready_reference_only": "Маълумоти намунавӣ барои хондан дастрас аст.",
    "outside_reference_window": "Берун аз вақти истинодии намуна.",
    "reported_fixture_closure": "Дар намуна аз баста будан хабар дода шудааст.",
    "unknown": "Вазъи хизмат тасдиқ нашудааст.",
    "weather_hold": "Маълумоти намунавӣ бо сабаби ҳаво боздошта шудааст.",
}
CLOSURES = {
    "no_fixture_notice_not_live": "Дар намуна огоҳии басташавӣ нест; ин далели кушода будан нест.",
    "reported_fixture_closure": "Огоҳӣ танҳо ба намуна дахл дорад.",
    "unknown": "Дар бораи басташавӣ маълумоти тасдиқшуда нест.",
    "not_supplied_by_source": "Манбаъ дар бораи баста будан маълумот надодааст.",
}
MESSAGES = {
    "empty": "Ҳоло ягон маълумоти намунавӣ барои намоиш нест.",
    "pending": "Намоиш мунтазири санҷиши маълумоти намунавӣ аст.",
    "reference_only": "Нишонаҳои намунавӣ барои хондан дастрасанд; фаъолияти хизмат тасдиқ нашудааст.",
    "source_hold": "Манбаъ намоишро боздошт. Нишонае барои намоиш нест.",
    "late_hold": "Маълумоти охирин дигар шуд. Нишонаҳои пешина нишон дода намешаванд.",
    "cancelled": "Намоиш бекор шуд. Нишонае барои намоиш нест.",
    "invalid": "Сохтори маълумоти намунавӣ мувофиқ нест. Нишонае барои намоиш нест.",
}
BANNER = "Танҳо маълумоти намунавӣ. Кушода будани хизмат, ҳузури корманд ё иҷозати амал тасдиқ нашудааст."
TITLE = "Хулосаи намунавии хизматҳо"
INK, PAPER = "#19352d", "#fffdf4"


class Rejected(ValueError):
    """No value from a rejected record is included in the error."""


def require(ok):
    if not ok:
        raise Rejected("unsupported public display record")


def fields(value, expected):
    require(type(value) is dict and set(value) == set(expected))


def fixed(actual, expected):
    require(type(actual) is type(expected) and actual == expected)


@dataclass(frozen=True)
class LabelRow:
    kind: str
    display_class: str
    closure_state: str


@dataclass(frozen=True)
class PublicRecord:
    status: str
    scope_axes: tuple
    rows: tuple


@dataclass(frozen=True)
class View:
    status: str = "empty"
    rows: tuple = ()


def _label_row(row):
    fields(row, ("kind", "site", "village", "pinned_public_source", "display_class", "closure_state",
                 "matching_upstream_axes", "axes_only_from_detached_envelope"))
    kind = row["kind"]
    require(type(kind) is str and kind in PINS)
    site, village, pin, axes = PINS[kind]
    for key, expected in {
        "site": site, "village": village, "pinned_public_source": pin, "matching_upstream_axes": list(axes),
        "axes_only_from_detached_envelope": [item for item in AXES if item not in axes],
    }.items():
        fixed(row[key], expected)
    label, closure = row["display_class"], row["closure_state"]
    require(type(label) is str and label in CLASSES and type(closure) is str and closure in CLOSURES)
    if kind == "clinic":
        require(closure == "not_supplied_by_source" and label != "reported_fixture_closure")
    else:
        require(closure != "not_supplied_by_source")
    if label == "reported_fixture_closure":
        require(closure == "reported_fixture_closure")
    return LabelRow(kind, label, closure)


def validate(record):
    """Read exact exported schema only; do not interpret upstream captures."""
    fields(record, ("schema", "status", "only_detached_reference", "effect_flags", "rows",
                    "evidence_label_display_eligible", "common_upstream_axes", "fixture_scope"))
    fixed(record["schema"], SCHEMA)
    fixed(record["only_detached_reference"], True)
    flags = record["effect_flags"]
    fields(flags, FLAGS)
    require(all(flags[key] is False for key in FLAGS))
    status = record["status"]
    require(type(status) is str and (status == SOURCE_READY or status in SOURCE_HOLDS))
    if status != SOURCE_READY:
        fixed(record["evidence_label_display_eligible"], False)
        fixed(record["common_upstream_axes"], [])
        fixed(record["fixture_scope"], None)
        fixed(record["rows"], [])
        return PublicRecord(status, (), ())
    fixed(record["evidence_label_display_eligible"], True)
    fixed(record["common_upstream_axes"], ["frame", "minute"])
    scope = record["fixture_scope"]
    fields(scope, (*AXES, "not_upstream_live_proof"))
    fixed(scope["not_upstream_live_proof"], True)
    stamp = tuple(scope[key] for key in AXES)
    require(all(type(v) is int and low <= v <= high for v, (low, high) in zip(stamp, LIMITS)))
    require(type(record["rows"]) is list and len(record["rows"]) == len(PINS))
    rows = tuple(_label_row(row) for row in record["rows"])
    require(tuple(row.kind for row in rows) == tuple(PINS))
    return PublicRecord(status, stamp, rows)


def _clean_view(view):
    if type(view) is not View or type(view.status) is not str or view.status not in MESSAGES:
        return View("invalid")
    if view.status != "reference_only":
        return View(view.status)
    if type(view.rows) is not tuple or len(view.rows) != len(PINS):
        return View("invalid")
    for row, kind in zip(view.rows, PINS):
        if (type(row) is not LabelRow or type(row.kind) is not str or row.kind != kind
                or type(row.display_class) is not str or row.display_class not in CLASSES
                or type(row.closure_state) is not str or row.closure_state not in CLOSURES):
            return View("invalid")
        if (kind == "clinic") != (row.closure_state == "not_supplied_by_source"):
            return View("invalid")
        if row.display_class == "reported_fixture_closure" and row.closure_state != "reported_fixture_closure":
            return View("invalid")
    return view


class Presentation:
    """One-shot local presentation latch, not a provenance or live freshness claim."""

    def __init__(self):
        self._ticket = None
        self._initial = None
        self._view = View()

    @property
    def view(self):
        return self._view

    def begin(self, record):
        self._ticket = object()
        try:
            self._initial = validate(record)
        except Rejected:
            self._initial = None
        self._view = View("pending" if self._initial is not None else "invalid")
        return self._ticket

    def _consume(self):
        initial = self._initial
        self._ticket = None
        self._initial = None
        return initial

    def cancel(self, ticket):
        if self._ticket is None or ticket is not self._ticket:
            return False
        self._consume()
        self._view = View("cancelled")
        return True

    def finish(self, ticket, terminal):
        if self._ticket is None or ticket is not self._ticket:
            return False
        initial = self._consume()
        try:
            last = validate(terminal)
        except Rejected:
            last = None
        if initial is None or last is None:
            self._view = View("invalid")
        elif last.status == SOURCE_LATE or initial != last:
            self._view = View("late_hold")
        elif last.status in SOURCE_HOLDS:
            self._view = View("source_hold")
        else:
            self._view = View("reference_only", last.rows)
        return True


def public_output(view):
    view = _clean_view(view)
    return {
        "language": "tg",
        "presentation_status": view.status,
        "heading": TITLE,
        "notice": BANNER,
        "status_text": MESSAGES[view.status],
        "rows": [
            {"label": NAMES[r.kind], "status_text": CLASSES[r.display_class],
             "closure_text": CLOSURES[r.closure_state]} for r in view.rows
        ],
        "effect_flags": dict.fromkeys(FLAGS, False),
    }


def semantic_fragment(view):
    """An inert complete sample document for structural tests, not a live page."""
    out = public_output(view)
    heading, notice, status = (escape(out[key]) for key in ("heading", "notice", "status_text"))
    rows = ""
    if out["rows"]:
        items = []
        for row in out["rows"]:
            label, state, closure = (escape(row[key]) for key in ("label", "status_text", "closure_text"))
            items.append(f"<li><strong>{label}</strong><p>{state}</p><p>{closure}</p></li>")
        rows = '<section aria-labelledby="labels"><h2 id="labels">Нишонаҳои манбаъ</h2><ul>' + "".join(items) + "</ul></section>"
    return (
        '<!doctype html><html lang="tg"><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1">'
        f"<title>{heading}</title><style>body{{color:{INK};background:{PAPER};"
        "font:1rem/1.6 system-ui,sans-serif;margin:1rem;overflow-wrap:anywhere}main{max-width:45rem}</style></head>"
        f'<body><main aria-labelledby="title"><h1 id="title">{heading}</h1><p>{notice}</p>'
        f'<p id="status" role="status" aria-live="polite" aria-atomic="true">{status}</p>{rows}</main></body></html>'
    )


def load_fixtures():
    with os.fdopen(os.open(FIXTURES, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as stream:
        require(stat.S_ISREG(os.fstat(stream.fileno()).st_mode))
        raw = stream.read(16385)
    require(hashlib.sha256(raw).hexdigest() == FIXTURE_DIGEST)
    data = json.loads(raw.decode("utf-8"))
    return data["records"]


def run_case(case, records):
    boundary = Presentation()
    if case == "empty":
        return boundary.view
    initial = records["valid_reference"]
    ticket = boundary.begin(initial)
    if case == "cancelled":
        boundary.cancel(ticket)
        boundary.finish(ticket, initial)  # A retained callback is ignored.
    elif case == "stale-local":
        boundary.begin(initial)
        boundary.finish(ticket, initial)
    elif case == "late-hold":
        boundary.finish(ticket, records["late_hold"])
    else:
        boundary.finish(ticket, initial)
    return boundary.view


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", choices=["empty", "reference", "late-hold", "cancelled", "stale-local"], default="reference")
    parser.add_argument("--html", action="store_true", help="emit an inert semantic sample, not a page with controls")
    args = parser.parse_args(argv)
    try:
        view = run_case(args.case, load_fixtures())
    except (ValueError, OSError, KeyError):
        print("verified fixture projection unavailable", file=sys.stderr)
        return 1
    print(semantic_fragment(view) if args.html else json.dumps(public_output(view), ensure_ascii=False, sort_keys=True, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
