// Reusable metric mortar/edge detail. Millimetre-scale virtual height, no
// geometric displacement, no additional texture read or altered walk support.
vec3 walkway_relief_normal(vec3 n,vec3 deriv_x,vec3 deriv_y,float hx,float hy,float coverage){
 vec3 gx=cross(deriv_y,n),gy=cross(n,deriv_x);
 float det=dot(deriv_x,gx);
 vec3 grad=(gx*hx+gy*hy)/max(abs(det),1e-8)*sign(det);
 // Bound local normals even at a grazing limb of a triangle.
 float bound=max(1.,length(grad)/.34);
 return normalize(n-grad*(coverage/bound));
}
float walkway_id(vec2 cell){
 vec3 v=fract(cell.xyx*vec3(.1031,.11369,.13787));
 v+=dot(v,v.yzx+19.19);
 return fract((v.x+v.y)*v.z);
}
