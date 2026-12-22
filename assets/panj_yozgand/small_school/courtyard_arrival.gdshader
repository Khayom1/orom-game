shader_type spatial;
uniform sampler2D aggregate_tile : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	// A worn path, not a checker texture: consecutive cast rows with 3 existing lanes.
	vec2 p = UV;
	vec3 grit = texture(aggregate_tile, p * .66 + vec2(.17,.44)).rgb;
	vec2 turn = vec2(.8944*p.x+.4472*p.y,-.4472*p.x+.8944*p.y);
	vec3 cloud = texture(aggregate_tile, turn * .174 + vec2(.16,.47)).rgb;
	float g = grit.r - .5;
	float coarse = cloud.g - .5;
	float silt = grit.g - .5;
	float x = p.x - .15;
	float width = abs(p.y);
	vec2 f = fwidth(p);
	float row_distance = abs(fract(x/.87+.5)-.5)*.87;
	float side_distance = abs(width-.3467);
	float row_shadow = (1.-smoothstep(.008,.020+f.x,row_distance+silt*.013))*(1.-smoothstep(.066,.25,f.x));
	float side_shadow = (1.-smoothstep(.010,.022+f.y,side_distance+coarse*.010))*(1.-smoothstep(.052,.20,f.y));
	float joints = max(row_shadow,side_shadow);
	float worn_lip = (1.-smoothstep(.007,.016+f.x,abs(row_distance-.038)))*(1.-smoothstep(.045,.16,f.x));
	float walk = 1.-smoothstep(.22,.85,width+coarse*.24);
	float spread = smoothstep(.62,1.04,width+silt*.20+coarse*.17);
	vec3 mortar = vec3(.483,.454,.395)+vec3(g*.23+coarse*.07);
	vec3 cast = vec3(.598,.574,.516)+vec3(.23*g+.16*coarse+.07*silt);
	cast -= vec3(.045,.044,.039)*walk;
	cast += vec3(.028,.026,.018)*worn_lip;
	cast = mix(cast,mortar,joints*(.53+.17*cloud.r));
	vec3 dust = vec3(.585,.512,.408)+vec3(1.,.88,.74)*(g*.29+coarse*.14+silt*.09);
	float weather = smoothstep(.56,.81,.69*cloud.g+.31*grit.g);
	vec3 paint = mix(cast,dust,clamp(spread*.77+weather*.38,0.,.92));
	paint = clamp(paint,vec3(.025),vec3(.92));
	ALBEDO = OUTPUT_IS_SRGB ? paint : pow(paint,vec3(2.2));
	ROUGHNESS = mix(.90,.98,spread);
	SPECULAR = .16;
}
