# Solo checkpoint

A first installation has no Continue button. The title enables it only for a
local, bounded, structurally valid, checksummed snapshot. Loading rechecks
field types, geometry, support, local streaming and exact vehicle identity;
failing the second check does not replace the file or enter at a different
spawn.

New Game selects Panj or Yozgand through the title. The confirmed command
archives the exact previous active file inside private game storage before
mounting. The old file is not replaced until the new playable scene passes
the same input/readiness fence and a new save is written atomically. Multiple
New Game operations do not overwrite previous archives. The client currently
exposes the most recent checkpoint through Continue, not an archive browser.
The old beach save, LAN rejoin receipt, phone data and market ledger remain
independent.

Periodic, background and title-return snapshots cover supported position,
view/posture, game clock and registered private vehicle identity/pose/seat,
headlights, condition, camera and driving state. Returning to a moving,
parked, or occupied car is validated independently against currently streamed
collision. Unrelated NPC and traffic state is rebuilt; a transient taxi or
unsupported/dead-end pose cannot replace the last safe snapshot. Distant
saved parked cars stay deferred until the player streams their neighborhood.

Native storage tests (use an isolated XDG_DATA_HOME):
`godot --headless --script res://qa/district_solo_checkpoint_test.gd`,
then the same command with `-- --verify-solo-process`.

Full scene validation with real imported resources and a separate, empty
XDG_DATA_HOME: `godot --headless --script res://qa/code38_solo_continue_world.gd -- --write-world`;
repeat the command with `--continue-world` and then `--new-world`. Fixture
calls the actual title controller and uses native ground/capsule collision.
Headless Godot cannot validate device presentation or performance.
