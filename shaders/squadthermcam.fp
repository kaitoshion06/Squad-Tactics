// Thermal goggles on scope pictures (Squad Tactics): texture shader on the SQTC_/SQTR_ camera textures. Scopes see
// the world normally lit, so it is squeezed into the flat look's dim cold band; heat-keyed things (green 0, blue full,
// red = heat) map to the hot end like the screen shader. SQREAL = sensor look (coarse pixels, soft, grainy).
// colours (sqai_thermpal): 0 iron, 1 gray (white hot), 2 blue
vec3 heat(float t){
	if(float(SQPAL)>1.5){  // blue: dark navy cold, blue, cyan, white hot
		if(t<0.3)return mix(vec3(0.0,0.01,0.05),vec3(0.02,0.1,0.42),t/0.3);
		if(t<0.6)return mix(vec3(0.02,0.1,0.42),vec3(0.1,0.55,0.95),(t-0.3)/0.3);
		if(t<0.85)return mix(vec3(0.1,0.55,0.95),vec3(0.65,0.92,1.0),(t-0.6)/0.25);
		return mix(vec3(0.65,0.92,1.0),vec3(1.0),(t-0.85)/0.15);
	}
	if(float(SQPAL)>0.5)return vec3(0.02+0.98*pow(t,0.9));  // gray: white hot
	if(t<0.15)return mix(vec3(0.0,0.0,0.03),vec3(0.08,0.0,0.3),t/0.15);
	if(t<0.35)return mix(vec3(0.08,0.0,0.3),vec3(0.5,0.0,0.45),(t-0.15)/0.2);
	if(t<0.55)return mix(vec3(0.5,0.0,0.45),vec3(0.9,0.15,0.05),(t-0.35)/0.2);
	if(t<0.75)return mix(vec3(0.9,0.15,0.05),vec3(1.0,0.6,0.0),(t-0.55)/0.2);
	if(t<0.9)return mix(vec3(1.0,0.6,0.0),vec3(1.0,0.95,0.3),(t-0.75)/0.15);
	return mix(vec3(1.0,0.95,0.3),vec3(1.0),(t-0.9)/0.1);
}
// grain: an integer hash, fresh per cell and per tic (the old sin hash with a time shift slid one pattern across the screen)
float grain(vec2 p,float t){
	uint h=uint(int(p.x))*0x8da6b343u^uint(int(p.y))*0xd8163841u^uint(int(t))*0xcb1ab31fu;
	h^=h>>16;h*=0x7feb352du;h^=h>>15;h*=0x846ca68bu;h^=h>>16;
	return float(h>>8)*(1.0/16777216.0);
}
float tval(vec2 uv){
	vec3 c=getTexel(uv).rgb;
	if(c.b>0.06&&c.g<0.05*c.b&&c.r>0.2*c.b){
		float h=clamp((c.r/c.b-0.25)/0.75,0.0,1.0);
		return 0.36+0.64*h;
	}
	float l=dot(c,vec3(0.3,0.59,0.11));
	return 0.05+0.2*clamp(l*1.2,0.0,1.0);
}
// scene contrast: coldest and hottest of a 6 x 4 grid; a flat scene gets stronger grain, something hot in view less
float agc(){
	float lo=1.0,hi=0.0;
	for(int y=0;y<4;y++)for(int x=0;x<6;x++){
		float v=tval(vec2((float(x)+0.5)/6.0,(float(y)+0.5)/4.0));
		lo=min(lo,v);hi=max(hi,v);
	}
	return mix(1.8,0.6,smoothstep(0.05,0.5,hi-lo));
}
void SetupMaterial(inout Material mat){
	vec2 uv=vTexCoord.st;
	vec2 sz=vec2(textureSize(tex,0));
	float t;
#ifdef SQREAL
	float cell=max(1.0,floor(sz.y/180.0));
	vec2 px=floor(uv*sz/cell);
	vec2 c0=(px+0.5)*cell/sz;
	vec2 o=vec2(cell)/sz;
	t=tval(c0)*0.4+(tval(c0+vec2(o.x,0.0))+tval(c0-vec2(o.x,0.0))+tval(c0+vec2(0.0,o.y))+tval(c0-vec2(0.0,o.y)))*0.15;
	t+=(grain(px,floor(timer*35.0))-0.5)*0.09*agc();
	t+=(grain(vec2(px.x,0.0),-1.0)-0.5)*0.03;
#else
	t=tval(uv);
	vec2 px=floor(uv*sz/2.0);
	t+=(grain(px,floor(timer*35.0))-0.5)*0.04*agc();
#endif
	mat.Base=vec4(heat(clamp(t,0.0,1.0)),1.0);
	mat.Normal=ApplyNormalMap(uv);
}
