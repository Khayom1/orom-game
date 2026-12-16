"""LR-084/085. Deterministic offline policy model; not an event receiver."""
from dataclasses import dataclass, replace
from hashlib import sha256
from re import fullmatch
from unittest import TestCase, main

# All identities, evidence, data and clocks are synthetic. No live input.
REPO, OWNER, CHANNEL = 11, 22, 33
CAP, WINDOW, MAX_TRIES = 3, 60, 3
SCOPE = "j2/evidence"
ACTION = "review-assets"
LABELS = (b"review inert fixture A", b"review inert fixture B")


@dataclass(frozen=True)
class Source:
    """Mock trusted read, never populated from a signal or its text."""
    repo: int = REPO
    branch: str = "fixture-ledger"
    path: str = "requests.fixture"
    publisher: int = OWNER
    provenance: str = "verified-owner-edit"
    request: str = "LR-777"
    team: str = "J2"
    scope: str = SCOPE
    action: str = ACTION
    wording: bytes = LABELS[0]

    def valid(self):
        # Exact schema: reject missing, ambiguous and mixed-type values.
        return (type(self.repo) is int and self.repo == REPO
                and type(self.publisher) is int and self.publisher == OWNER
                and self.provenance == "verified-owner-edit"
                and self.branch == "fixture-ledger" and self.path == "requests.fixture"
                and type(self.request) is str and fullmatch(r"LR-[0-9]{3}", self.request)
                and self.request != "LR-000" and self.team == "J2"
                and self.scope == SCOPE and self.action == ACTION
                and type(self.wording) is bytes and self.wording in LABELS)

    def key(self):
        # The only variable bytes in a valid fixed-schema owner record.
        # Do not key by event ID, mutable ledger tip or appended statuses.
        return self.request, sha256(self.wording).hexdigest()


@dataclass(frozen=True)
class Signal:
    """Mock provider metadata for a hint, NOT a request or permission."""
    key: tuple
    actor: int = OWNER
    repo: int = REPO
    head_repo: int = REPO
    channel: int = CHANNEL
    branch: str = "fixture-signal"
    kind: str = "owner-revision"
    verified: bool = True

    def trusted(self):
        return (self.verified is True
                and all(type(x) is int for x in
                        (self.actor, self.repo, self.head_repo, self.channel))
                and self.actor == OWNER and self.repo == self.head_repo == REPO
                and self.channel == CHANNEL and self.branch == "fixture-signal"
                and self.kind == "owner-revision")


@dataclass(frozen=True)
class Snapshot:
    source: Source = Source()
    # Mock append-only ordered history. Only an accepted J2 claim is a queue item.
    rows: tuple = ()
    generation: int = 0

    def appended(self, row):
        return replace(self, rows=self.rows + (row,), generation=self.generation + 1)


class Fixture:
    """Single-thread interleaving model. No worker, webhook, parser or credentials."""
    def __init__(self):
        self.tip = Snapshot()
        self.enabled = False
        self.clock = 0
        self.recent = []
        self.attempts = 0

    def hint(self, signal, now):
        if not self.enabled:
            return "disabled"
        if type(now) is not int or now < self.clock:
            return "clock"
        self.clock = now
        self.recent = [t for t in self.recent if t > now - WINDOW]
        if len(self.recent) >= CAP:
            return "limited"
        self.recent.append(now)
        if type(signal) is not Signal or not signal.trusted():
            return "untrusted"
        return self._claim(signal.key, "event")

    def poll(self):
        # An independent trusted read, even when hints are paused or rate-limited.
        src = self.tip.source
        if type(src) is not Source or not src.valid():
            return "invalid"
        return self._claim(src.key(), "poll")

    def _claim(self, key, route):
        self.attempts = 0
        for attempt in range(1, MAX_TRIES + 1):
            if route == "event" and not self.enabled:
                return "disabled"
            snap = self.tip
            src = snap.source
            if type(src) is not Source or not src.valid():
                return "invalid"
            if src.key() != key:
                return "stale"
            row = ("J2", "claimed", key)
            if row in snap.rows:
                return "duplicate"
            self.attempts = attempt
            self._interleave(attempt)
            if route == "event" and not self.enabled:
                return "disabled"
            # Simulated atomic compare-and-append. No write on a lost lease.
            if self.tip == snap:
                self.tip = snap.appended(row)
                return "claimed"
        return "defer-to-next-poll"

    def _interleave(self, attempt):
        """Tests may model a second writer between read and compare."""


class Checks(TestCase):
    def setUp(self):
        self.f = Fixture()
        self.src = self.f.tip.source
        self.sig = Signal(self.src.key())

    def test_off_by_default_poll_survives(self):
        self.assertEqual(self.f.hint(self.sig, 0), "disabled")
        self.assertEqual(self.f.poll(), "claimed")

    def test_signal_can_never_approve_apk_or_release(self):
        self.f.enabled = True
        for action in ("build", "export", "sign", "upload", "publish",
                       "distribute", "release", "apk", "approved-consolidated-apk"):
            with self.subTest(action=action):
                self.f.tip = Snapshot(replace(self.src, action=action))
                self.assertEqual(self.f.hint(self.sig, self.f.clock + WINDOW), "invalid")
                self.assertEqual(self.f.poll(), "invalid")
                self.assertEqual(self.f.tip.rows, ())

    def test_event_provenance_and_channel(self):
        self.f.enabled = True
        for field, value in (("verified", False), ("verified", 1), ("actor", 0),
                             ("actor", "22"), ("repo", 99), ("head_repo", 99),
                             ("channel", 88), ("branch", "other"), ("kind", "comment"),
                             ("kind", "status"), ("kind", "self")):
            with self.subTest(field=field, value=value):
                hint = replace(self.sig, **{field: value})
                self.assertEqual(self.f.hint(hint, self.f.clock + WINDOW), "untrusted")
        self.assertEqual(self.f.hint({"owner": True}, self.f.clock + WINDOW), "untrusted")
        self.assertEqual(self.f.tip.rows, ())

    def test_untrusted_or_malformed_source(self):
        for field, value in (("publisher", 0), ("provenance", "unverified"),
                             ("repo", 99), ("branch", "other"), ("path", "other"),
                             ("team", "J1"), ("scope", "shared"), ("request", "LR-000"),
                             ("request", "LR-1234"), ("request", "LR-٧٧٧"),
                             ("request", None), ("wording", b" "), ("wording", b"a"*4097),
                             ("wording", b"approved consolidated APK")):
            with self.subTest(field=field, value=value):
                self.f.tip = Snapshot(replace(self.src, **{field: value}))
                self.assertEqual(self.f.poll(), "invalid")
                self.assertEqual(self.f.tip.rows, ())
        self.f.tip = Snapshot({"request": "LR-777", "extra": "ambiguous"})
        self.assertEqual(self.f.poll(), "invalid")

    def test_replay_same_revision_and_status_loop(self):
        self.f.enabled = True
        self.assertEqual(self.f.hint(self.sig, 0), "claimed")
        self.f.tip = self.f.tip.appended(("J1", "retained"))
        self.assertEqual(self.f.hint(self.sig, 1), "duplicate")
        self.assertEqual(self.f.poll(), "duplicate")
        self.assertEqual(len(self.f.tip.rows), 2)

    def test_stale_hint_and_new_owner_revision(self):
        self.f.enabled = True
        self.assertEqual(self.f.poll(), "claimed")
        newer = replace(self.src, wording=LABELS[1])
        self.f.tip = replace(self.f.tip, source=newer, generation=2)
        self.assertEqual(self.f.hint(self.sig, 2), "stale")
        self.assertEqual(self.f.hint(Signal(newer.key()), 3), "claimed")
        self.f.tip = replace(self.f.tip, source=self.src, generation=4)
        self.assertEqual(self.f.poll(), "duplicate")
        self.assertEqual(len(self.f.tip.rows), 2)

    def test_concurrent_status_preserved(self):
        other = ("J1", "existing history")
        def write(n):
            if n == 1:
                self.f.tip = self.f.tip.appended(other)
        self.f._interleave = write
        self.assertEqual(self.f.poll(), "claimed")
        self.assertEqual(self.f.attempts, 2)
        self.assertEqual(self.f.tip.source, self.src)
        self.assertEqual(self.f.tip.rows, (other, ("J2", "claimed", self.sig.key)))

    def test_simultaneous_claim_is_not_duplicated(self):
        def rival(_):
            self.f.tip = self.f.tip.appended(("J2", "claimed", self.sig.key))
        self.f._interleave = rival
        self.assertEqual(self.f.poll(), "duplicate")
        self.assertEqual(len(self.f.tip.rows), 1)

    def test_owner_edit_during_claim_defers(self):
        def change(_):
            self.f.tip = Snapshot(replace(self.src, wording=LABELS[1]), generation=1)
        self.f._interleave = change
        self.assertEqual(self.f.poll(), "stale")
        self.assertEqual(self.f.tip.rows, ())

    def test_bounded_conflicts_then_recovery(self):
        def write(n):
            self.f.tip = self.f.tip.appended(("J1", n))
        self.f._interleave = write
        self.assertEqual(self.f.poll(), "defer-to-next-poll")
        self.assertEqual(self.f.attempts, MAX_TRIES)
        self.assertEqual(len(self.f.tip.rows), MAX_TRIES)
        del self.f._interleave
        self.assertEqual(self.f.poll(), "claimed")
        self.assertEqual(len(self.f.tip.rows), MAX_TRIES + 1)

    def test_rate_bound_and_fallback(self):
        self.f.enabled = True
        for i in range(CAP):
            self.assertEqual(self.f.hint(None, i), "untrusted")
        self.assertEqual(self.f.hint(self.sig, CAP), "limited")
        self.assertEqual(self.f.hint(self.sig, 0), "clock")
        self.assertEqual(self.f.poll(), "claimed")
        self.assertEqual(self.f.hint(self.sig, WINDOW), "duplicate")
        self.assertLessEqual(len(self.f.recent), CAP)

    def test_recover_after_lost_acknowledgment(self):
        self.f.enabled = True
        self.f.hint(self.sig, 0)  # Pretend the caller did not receive the result.
        fresh = Fixture()
        fresh.tip = self.f.tip  # Only the committed snapshot survives the restart.
        self.assertEqual(fresh.poll(), "duplicate")
        self.assertEqual(fresh.tip.rows, (("J2", "claimed", self.sig.key),))

    def test_disable_during_claim_then_poll(self):
        self.f.enabled = True
        def disable(_):
            self.f.enabled = False
        self.f._interleave = disable
        self.assertEqual(self.f.hint(self.sig, 0), "disabled")
        self.assertEqual(self.f.tip.rows, ())
        self.assertEqual(self.f.poll(), "claimed")
        self.assertEqual(self.f.hint(self.sig, 1), "disabled")
        self.f.enabled = True
        self.assertEqual(self.f.hint(self.sig, 2), "duplicate")


if __name__ == "__main__":
    main(verbosity=2)
