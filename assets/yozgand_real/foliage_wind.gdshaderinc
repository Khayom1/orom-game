// One world-coherent prevailing breeze across all batches. Instance position
// supplies phase, no script/timer and no change to the stored position or hull.
vec2 regional_breeze(mat4 pose,float seconds,float mobility,float max_metres){
 // Bark, roots and all fixed supports remain at the modelled rest position.
 if(mobility==0.0 || max_metres==0.0)return vec2(0.0);
 vec2 anchor=pose[3].xz;
 float phase=dot(anchor,vec2(.117,.181));
 float gust=.72*sin(seconds*1.31+phase)+.28*sin(seconds*2.79+phase*.61);
 vec2 world_offset=vec2(.936,.352)*(max_metres*mobility*gust);
 // Convert a world-metre displacement into the instance's (yaw/scale) local
 // frame, making the cap independent of artist-scaled trees.
 vec2 bx=pose[0].xz,bz=pose[2].xz;
 return vec2(dot(world_offset,bx)/max(dot(bx,bx),.01),dot(world_offset,bz)/max(dot(bz,bz),.01));
}
