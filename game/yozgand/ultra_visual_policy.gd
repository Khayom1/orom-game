extends RefCounted
## Native Mobile fidelity, applied once per explicit Ultra primary session,
## never an FPS-driven scaler. Directional atlas/filter are engine-global;
## record the normal project settings and restore on session retirement.
const SHADOW_ATLAS := "rendering/lights_and_shadows/directional_shadow/size"
const SHADOW_DEPTH_16 := "rendering/lights_and_shadows/directional_shadow/16_bits"
const SHADOW_FILTER := "rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"
const DEBANDING := "rendering/anti_aliasing/quality/use_debanding"
const ULTRA_ATLAS := 4096
const ULTRA_FILTER := RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
static var _leases:=0
var _applied := false
var atlas_pixels := 0

func setup(view:SubViewport,sun:DirectionalLight3D)->void:
	if _applied or not bool(view.get_meta(&"orom_ultra",false)):return
	_applied=true
	_leases+=1
	atlas_pixels=ULTRA_ATLAS
	RenderingServer.directional_shadow_atlas_set_size(ULTRA_ATLAS,false)
	RenderingServer.directional_soft_shadow_filter_set_quality(ULTRA_FILTER)
	# Both Material and Viewport flags are needed on Mobile.
	RenderingServer.material_set_use_debanding(true)
	view.use_debanding=true
	if is_instance_valid(sun):
		# With twice the old default Mobile shadow-map linear dimensions,
		# blend the four existing splits rather than snapping at each seam.
		# Same range and scene visibility; no shadow map per object.
		sun.directional_shadow_blend_splits=true
	apply_antialias(view)

static func apply_antialias(view:SubViewport)->void:
	if not bool(view.get_meta(&"orom_ultra",false)):return
	# At the existing hard allocation limit for huge windows, retain native
	# pixels and apply spatial AA rather than silently displaying jagged edges.
	# At 1080p Ultra, keep the original four geometry samples and no post blur.
	var aa:Viewport.ScreenSpaceAA=Viewport.SCREEN_SPACE_AA_SMAA if view.msaa_3d==Viewport.MSAA_DISABLED and RenderingServer.get_current_rendering_method()!="gl_compatibility" else Viewport.SCREEN_SPACE_AA_DISABLED
	if view.screen_space_aa!=aa:view.screen_space_aa=aa

func release()->void:
	if not _applied:return
	_applied=false;atlas_pixels=0
	_leases=maxi(0,_leases-1)
	if _leases>0:return
	RenderingServer.directional_shadow_atlas_set_size(int(ProjectSettings.get_setting_with_override(SHADOW_ATLAS)),bool(ProjectSettings.get_setting_with_override(SHADOW_DEPTH_16)))
	RenderingServer.directional_soft_shadow_filter_set_quality(int(ProjectSettings.get_setting_with_override(SHADOW_FILTER)) as RenderingServer.ShadowQuality)
	RenderingServer.material_set_use_debanding(bool(ProjectSettings.get_setting_with_override(DEBANDING)))
