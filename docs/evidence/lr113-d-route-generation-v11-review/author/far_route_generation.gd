extends RefCounted
## Detached LR-113-D v1.1: far-route seed and per-site logical generation.
## No stock caller is attached. Only the future graph owner can say when an
## in-place edit or reseed begins, and must invalidate BEFORE making it.
## A null result is HOLD; a valid stock-style route may be an empty array.

const MAX_NODES := 128
const MAX_ARCS := 512
const SITE_IDS := ["bogiston","chashmasor"]

var _generations: Dictionary = {}

func _same_topology(record: Dictionary,data: Dictionary) -> bool:
	return is_same(record.source,data) and is_same(record.nodes,data.get("nodes")) and is_same(record.edges,data.get("edges"))

func _retire(record: Dictionary) -> void:
	record.retired=true
	record.snapshot=null
	record.cache=null

func declare_generation(site_id: String,previous: Variant,data: Dictionary,reseed: bool=false) -> Variant:
	# A new capability is issued only here; a stable repeated declaration
	# by the current capability does not freeze, copy or prepare again.
	if not site_id in SITE_IDS:
		return null
	var prior: Variant=_generations.get(site_id)
	if prior==null:
		if previous!=null or reseed:
			return null
	else:
		if not is_same(previous,prior.token):
			return null
		if not reseed and _same_topology(prior,data):
			if prior.retired:
				return null
			return prior.token
		_retire(prior)
	var token:=RefCounted.new()
	_generations[site_id]={"token":token,"source":data,"nodes":data.get("nodes"),"edges":data.get("edges"),
		"retired":false,"snapshot":null,"cache":null}
	return token

func invalidate_generation(site_id: String,generation: Variant) -> bool:
	# Keep a tombstone only as the last transition reference; its token
	# cannot read or prepare. Do not restore a prior prepared snapshot.
	var record: Variant=_generations.get(site_id)
	if record==null or record.retired or not is_same(generation,record.token):
		return false
	_retire(record)
	return true

func _current_generation(site_id: String,generation: Variant,data: Dictionary) -> Variant:
	var record: Variant=_generations.get(site_id)
	if record==null or record.retired or not is_same(generation,record.token):
		return null
	# Check the provided capability first: stale or foreign callers may
	# not retire the current site's valid buffer using their old graph.
	if not _same_topology(record,data):
		_retire(record)
		return null
	return record

static func freeze_graph_copy(data: Dictionary) -> Variant:
	# Copy only navigation geometry. Never mark the caller's game dictionary
	# or adjacency arrays read-only. Their generation stays with the caller.
	var source_nodes: Variant = data.get("nodes")
	var source_edges: Variant = data.get("edges")
	if not source_nodes is Dictionary or not source_edges is Dictionary:
		return null
	if source_nodes.is_empty() or source_nodes.size()>MAX_NODES or source_nodes.size()!=source_edges.size():
		return null
	var nodes := {}
	var edges := {}
	var arcs := 0
	for key: Variant in source_nodes:
		var linked: Variant = source_edges.get(key)
		if not linked is Array:
			return null
		arcs+=linked.size()
		if arcs>MAX_ARCS:
			return null
		var copied: Array = []
		for neighbor: Variant in linked:
			copied.append(neighbor)
		copied.make_read_only()
		nodes[key]=source_nodes[key]
		edges[key]=copied
	nodes.make_read_only()
	edges.make_read_only()
	var result := {"nodes":nodes,"edges":edges}
	result.make_read_only()
	return result

func _valid_readonly_graph(data: Dictionary) -> bool:
	if not data.is_read_only():
		return false
	var nodes: Variant = data.get("nodes")
	var edges: Variant = data.get("edges")
	if not nodes is Dictionary or not edges is Dictionary:
		return false
	if not nodes.is_read_only() or not edges.is_read_only() or nodes.is_empty() or nodes.size()>MAX_NODES \
			or edges.size()!=nodes.size():
		return false
	var arcs := 0
	for raw_id: Variant in nodes:
		if not raw_id is String or raw_id.is_empty():
			return false
		var point: Variant = nodes[raw_id]
		var linked: Variant = edges.get(raw_id)
		if not point is Vector3 or not point.is_finite() or not linked is Array or not linked.is_read_only():
			return false
		arcs+=linked.size()
		if arcs>MAX_ARCS:
			return false
		var seen := {}
		for other: Variant in linked:
			if not other is String or other==raw_id or not nodes.has(other) or seen.has(other):
				return false
			seen[other]=true
	for a: String in nodes:
		for b: String in edges[a]:
			if not a in edges[b]:
				return false
	return true

func _build_buffers(data: Dictionary,generation: Variant) -> Variant:
	var begin_ids: Array[String]=[]
	var end_ids: Array[String]=[]
	var starts:=PackedVector3Array()
	var spans:=PackedVector3Array()
	var denominators:=PackedFloat64Array()
	var nodes: Dictionary=data.nodes
	var edges: Dictionary=data.edges
	for a: String in nodes:
		for b: String in edges[a]:
			if a>b: continue
			var start: Vector3 = nodes[a]
			var span: Vector3 = nodes[b]-start
			var denominator := maxf(.001,span.length_squared())
			if not span.is_finite() or not is_finite(denominator):
				return null
			begin_ids.append(a)
			end_ids.append(b)
			starts.append(start)
			spans.append(span)
			denominators.append(denominator)
	begin_ids.make_read_only()
	end_ids.make_read_only()
	var result: Dictionary={"token":generation,"graph":data,"count":begin_ids.size(),"begin_ids":begin_ids,
		"end_ids":end_ids,"starts":starts,"spans":spans,"denominators":denominators}
	result.make_read_only()
	return result

func _intact_buffers(record: Dictionary) -> bool:
	var cache: Variant=record.cache
	if not cache is Dictionary or not cache.is_read_only():
		return false
	var snapshot: Variant=record.snapshot
	if not snapshot is Dictionary or not snapshot.is_read_only():
		return false
	if not is_same(cache.get("token"),record.token) or not is_same(cache.get("graph"),snapshot):
		return false
	var count: Variant=cache.get("count")
	var begin_ids: Variant=cache.get("begin_ids")
	var end_ids: Variant=cache.get("end_ids")
	var starts: Variant=cache.get("starts")
	var spans: Variant=cache.get("spans")
	var denominators: Variant=cache.get("denominators")
	if not count is int or count<0 or count>MAX_ARCS/2 or not begin_ids is Array or not end_ids is Array:
		return false
	if not begin_ids.is_read_only() or not end_ids.is_read_only():
		return false
	if not starts is PackedVector3Array or not spans is PackedVector3Array or not denominators is PackedFloat64Array:
		return false
	return begin_ids.size()==count and end_ids.size()==count and starts.size()==count and spans.size()==count and denominators.size()==count

func prepare_generation(site_id: String,generation: Variant,data: Dictionary) -> bool:
	var record: Variant=_current_generation(site_id,generation,data)
	if record==null:
		return false
	if record.cache!=null:
		if _intact_buffers(record):
			return true
		_retire(record)
		return false
	var snapshot: Variant=freeze_graph_copy(data)
	if snapshot==null or not _valid_readonly_graph(snapshot):
		_retire(record)
		return false
	var cache: Variant=_build_buffers(snapshot,generation)
	if cache==null:
		_retire(record)
		return false
	record.snapshot=snapshot
	record.cache=cache
	return true

func route(site_id: String,generation: Variant,live_data: Dictionary,from: Vector3,goal_id: String) -> Variant:
	var record: Variant=_current_generation(site_id,generation,live_data)
	if record==null or record.cache==null:
		return null
	if not _intact_buffers(record):
		_retire(record)
		return null
	var data: Dictionary=record.snapshot
	var cache: Dictionary=record.cache
	var begin_ids: Array=cache.begin_ids
	var end_ids: Array=cache.end_ids
	var starts: PackedVector3Array=cache.starts
	var spans: PackedVector3Array=cache.spans
	var denominators: PackedFloat64Array=cache.denominators
	var result: Array[Vector3]=[]
	if not from.is_finite() or not data.nodes.has(goal_id): return result
	# Identical traversal and strict '<' ties; preserve the f64 clamp.
	var first:=""
	var second:=""
	var projection:=from
	var best:=INF
	for index: int in range(begin_ids.size()):
		var start: Vector3=starts[index]
		var span: Vector3=spans[index]
		var point:=start+span*clampf((from-start).dot(span)/denominators[index],0,1)
		var distance:=from.distance_squared_to(point)
		if distance<best: best=distance;first=begin_ids[index];second=end_ids[index];projection=point
	if first.is_empty(): return result
	var costs: Dictionary={first:projection.distance_to(data.nodes[first]),second:projection.distance_to(data.nodes[second])}
	var previous: Dictionary={}
	var pending: Array=[first,second]
	while not pending.is_empty():
		pending.sort_custom(func(a,b): return costs[a]<costs[b])
		var current: String=pending.pop_front()
		if current==goal_id: break
		for next: String in data.edges[current]:
			var cost: float=costs[current]+data.nodes[current].distance_to(data.nodes[next])
			if not costs.has(next) or cost<float(costs[next]):
				costs[next]=cost;previous[next]=current
				if next not in pending:pending.append(next)
	if not costs.has(goal_id):return result
	var cursor:=goal_id
	result.append(data.nodes[cursor])
	while previous.has(cursor):
		cursor=previous[cursor]
		result.push_front(data.nodes[cursor])
	if from.distance_to(projection)>.025: result.push_front(projection)
	while not result.is_empty() and result[0].distance_to(from)<.025: result.pop_front()
	return result
