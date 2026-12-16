extends RefCounted
## Exact locally correlated startup input authority. Never opens a file or touches a node.
const LEGACY := "legacy"
const REFUSED := "refused"
const HELD := "held"
const LOBBY_ONLY := "lobby_only"
const ADMITTED := "admitted"
const REVOKED := "revoked"
const DEFAULT_PATH := "user://OROM-world-v2.save"

var phase := LEGACY
var intent := ""
var slot := ""
var receipt_sha256 := ""
var ticket := 0
var capability := 0

static func numbered(path: String) -> bool:
	for index in range(1, 9):
		if path == "user://OROM-world-v2-slot-%02d.save" % index:
			return true
	return false

static func digest_valid(value: String) -> bool:
	if value.length() != 64:
		return false
	for i in range(value.length()):
		if not "0123456789abcdef".contains(value[i]):
			return false
	return true

func arm(mode: String, requested_ticket: int, path: String, preimage: String, owner: int) -> bool:
	if phase != LEGACY:
		return false
	phase = REFUSED # Invalid opt-in cannot silently run the legacy branch.
	if requested_ticket < 1 or owner == 0:
		return false
	if mode in ["lan_host", "lan_guest"]:
		if not path.is_empty() or not preimage.is_empty():
			return false
		phase = LOBBY_ONLY
	elif mode in ["new", "continue"]:
		if not digest_valid(preimage):
			return false
		if not numbered(path) and not (mode == "continue" and path == DEFAULT_PATH):
			return false
		phase = HELD
	else:
		return false
	intent = mode
	slot = path
	receipt_sha256 = preimage
	ticket = requested_ticket
	capability = owner
	return true

func exact_owner(supplied_ticket: int, owner: int) -> bool:
	return ticket > 0 and owner != 0 and supplied_ticket == ticket and owner == capability

func may_open(supplied_ticket: int, path: String, proof: String, owner: int, role: String,
		checkpoint: String, outcome: String, binding: bool, locked: bool, read_only: bool) -> bool:
	if phase != HELD or not exact_owner(supplied_ticket, owner) or path != slot or proof != receipt_sha256:
		return false
	if role != "offline" or not binding or not locked or not read_only:
		return false
	return (intent == "new" and checkpoint == "held" and outcome == "place_once") \
		or (intent == "continue" and checkpoint == "restored" and outcome == "checkpoint_restored")

func admit(supplied_ticket: int, path: String, proof: String, owner: int, role: String,
		checkpoint: String, outcome: String, binding: bool, locked: bool, read_only: bool) -> bool:
	if not may_open(supplied_ticket, path, proof, owner, role, checkpoint, outcome, binding, locked, read_only):
		return false
	phase = ADMITTED
	return true

func continued_binding(role: String, checkpoint: String, binding: bool, read_only: bool) -> bool:
	if phase != ADMITTED or role != "offline" or not binding or not read_only:
		return false
	return (intent == "new" and checkpoint == "held") or (intent == "continue" and checkpoint == "restored")

func invalidate() -> void:
	if phase != LEGACY:
		phase = REVOKED

func cancel(supplied_ticket: int, owner: int) -> bool:
	if phase in [LEGACY, REFUSED, REVOKED] or not exact_owner(supplied_ticket, owner):
		return false
	invalidate()
	return true

func managed() -> bool:
	return phase != LEGACY
