vec3 layered_normal(vec3 p,vec3 n,vec2 uv,vec2 signed_xy,float depth){
	vec3 dpx=dFdx(p),dpy=dFdy(p);
	vec2 dux=dFdx(uv),duy=dFdy(uv);
	vec3 cross_y=cross(dpy,n),cross_x=cross(n,dpx);
	vec3 tangent=cross_y*dux.x+cross_x*duy.x;
	vec3 bitangent=cross_y*dux.y+cross_x*duy.y;
	float scale=inversesqrt(max(max(dot(tangent,tangent),dot(bitangent,bitangent)),1e-12));
	vec2 slope=signed_xy*depth;
	return normalize(n+tangent*slope.x*scale+bitangent*slope.y*scale);
}
