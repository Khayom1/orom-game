extends "res://game/yozgand/district_shell_pages.gd"
## Original OROM neighborhood art on real road/roof outlines west of the old
## mosque crop. Base silhouettes, lanes and collision persist; detail pages
## load in the background. Local focus never changes resolution, gameplay or
## network state and no file I/O/generation is performed on the player thread.
const DATA:JSON=preload("res://game/yozgand/west-neighborhood.json")
const ENVELOPES:PackedScene=preload("res://assets/yozgand_west/base.scn")
const MANIFEST:JSON=preload("res://assets/yozgand_west/cells.json")
const DIRECTORY:="res://assets/yozgand_west/"
static func combined_roads(old:Array)->Array:
 # Keep already rendered sections and native route IDs intact. Append only
 # the previously missing geometry. All systems share the exact seam point.
 return old+DATA.data.roads

func setup(shell_material:Material,street_material:Material)->void:
 configure(ENVELOPES,MANIFEST.data.cells,DIRECTORY,shell_material,street_material)
