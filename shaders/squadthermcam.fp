// Thermal goggles on scope pictures (Squad Tactics): texture shader on the SQTC_/SQTR_ camera textures. Scopes see
// the world normally lit, so it is squeezed into the flat look's dim cold band; heat-keyed things (green 0, blue full,
// red = heat) map to the hot end like the screen shader. SQREAL = sensor look (coarse pixels, soft, grainy). Variants: C clean, R sensor, S 640 sensor, D 640 clean.
// colours (sqai_thermpal): 0 iron, 1 gray (white hot), 2 blue, 3 green, 4 sepia, 5 red hot (white hot, hottest red), 6 black hot
vec3 heat(float t){
	int p=int(float(SQPAL)+0.5);
	if(p==6)return vec3(0.6-0.57*pow(t,0.9));  // black hot: mid gray cold, black hot
	if(p==5){  // red hot: white hot, the hottest turn red
		vec3 g=vec3(0.02+0.98*pow(t,0.9));
		if(t<0.7)return g;
		if(t<0.85)return mix(g,vec3(0.75,0.08,0.08),(t-0.7)/0.15);
		return mix(vec3(0.75,0.08,0.08),vec3(1.0,0.4,0.35),(t-0.85)/0.15);
	}
	if(p==4){  // sepia: dark brown cold, amber, pale yellow hot
		if(t<0.5)return mix(vec3(0.1,0.04,0.0),vec3(0.45,0.27,0.05),t/0.5);
		if(t<0.85)return mix(vec3(0.45,0.27,0.05),vec3(0.68,0.57,0.27),(t-0.5)/0.35);
		return mix(vec3(0.68,0.57,0.27),vec3(1.0,0.96,0.85),(t-0.85)/0.15);
	}
	if(p==3){  // green: black green cold, bright lime hot
		if(t<0.5)return mix(vec3(0.0,0.05,0.0),vec3(0.03,0.28,0.03),t/0.5);
		if(t<0.85)return mix(vec3(0.03,0.28,0.03),vec3(0.14,0.62,0.15),(t-0.5)/0.35);
		return mix(vec3(0.14,0.62,0.15),vec3(0.55,1.0,0.5),(t-0.85)/0.15);
	}
	if(p==2){  // blue: dark navy cold, blue, cyan, white hot
		if(t<0.3)return mix(vec3(0.0,0.01,0.05),vec3(0.02,0.1,0.42),t/0.3);
		if(t<0.6)return mix(vec3(0.02,0.1,0.42),vec3(0.1,0.55,0.95),(t-0.3)/0.3);
		if(t<0.85)return mix(vec3(0.1,0.55,0.95),vec3(0.65,0.92,1.0),(t-0.6)/0.25);
		return mix(vec3(0.65,0.92,1.0),vec3(1.0),(t-0.85)/0.15);
	}
	if(p==1)return vec3(0.02+0.98*pow(t,0.9));  // gray: white hot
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
// SQ640 = 640-class sensor colours: a range band 0-7 in green (0.012 per band). Texture shaders get no uniforms, so the
// fade uses the default half-heat range (100 m); the scope's zoom puts more pixels on far things, so range blur is halved.
#ifdef SQ640
const float BANDM[8]=float[8](5.0,15.0,27.0,42.0,62.0,87.0,125.0,180.0);
#endif
float g_bd;
float tval(vec2 uv){
	vec3 c=getTexel(uv).rgb;
	g_bd=-1.0;
#ifdef SQ640
	if(c.b>0.03&&(c.b>0.06||c.r<1.05*c.b)&&c.g<0.105*c.b&&c.r>0.2*c.b){
#else
	if(c.b>0.03&&(c.b>0.06||c.r<1.05*c.b)&&c.g<0.05*c.b&&c.r>0.2*c.b){
#endif
		float h=clamp((c.r/c.b-0.25)/0.75,0.0,1.0);
		float t=0.36+0.64*h;
#ifdef SQ640
		float q=c.g/c.b;
		if(q>0.006){
			g_bd=clamp(floor(q/0.012-0.5),0.0,7.0);
			t=mix(0.15,t,max(0.3,pow(0.5,max(0.0,BANDM[int(g_bd)]-10.0)/90.0)));
		}
#endif
		return t;
	}
	float l=dot(c,vec3(0.3,0.59,0.11));
	return 0.05+0.36*clamp(l*1.2,0.0,1.0);
}
// scene contrast: coldest and hottest of a 6 x 4 grid; a flat scene gets stronger grain, something hot in view less
float agc(){
	float lo=1.0,hi=0.0;
	for(int y=0;y<4;y++)for(int x=0;x<6;x++){
		float v=tval(vec2((float(x)+0.5)/6.0,(float(y)+0.5)/4.0));
		lo=min(lo,v);hi=max(hi,v);
	}
	return mix(1.3,0.7,smoothstep(0.05,0.5,hi-lo));
}
void SetupMaterial(inout Material mat){
	vec2 uv=vTexCoord.st;
	vec2 sz=vec2(textureSize(tex,0));
	float t;
#if defined(SQREAL) && defined(SQ640)
	float cell=max(1.0,floor(sz.y/360.0));
	vec2 px=floor(uv*sz/cell);
	vec2 c0=(px+0.5)*cell/sz;
	vec2 o=vec2(cell)/sz;
	float sum=0.0,ws=0.0;
	for(int j=-3;j<=3;j++)for(int i=-3;i<=3;i++){
		float r2=float(i*i+j*j);
		if(r2>10.0)continue;
		float v=tval(c0+vec2(float(i),float(j))*o);
		float s=0.4;
		if(g_bd>=0.0){
			float d=BANDM[int(g_bd)];
			s+=0.4*(clamp((d-15.0)/25.0,0.0,1.0)+clamp((d-40.0)/40.0,0.0,1.0));
		}
		float w=exp(-r2/(2.0*s*s));
		sum+=v*w;ws+=w;
	}
	t=sum/ws;
	float mn=(tval(c0+vec2(2.0*o.x,0.0))+tval(c0-vec2(2.0*o.x,0.0))+tval(c0+vec2(0.0,2.0*o.y))+tval(c0-vec2(0.0,2.0*o.y)))*0.25;
	t+=0.7*(t-mn);  // detail enhancement: sharpened edges
	t+=(grain(px,floor(timer*35.0))-0.5)*0.006*agc();
	t+=(grain(vec2(px.x,0.0),-1.0)-0.5)*0.003;
#elif defined(SQREAL)
	float cell=max(1.0,floor(sz.y/180.0));
	vec2 px=floor(uv*sz/cell);
	vec2 c0=(px+0.5)*cell/sz;
	vec2 o=vec2(cell)/sz;
	t=tval(c0)*0.4+(tval(c0+vec2(o.x,0.0))+tval(c0-vec2(o.x,0.0))+tval(c0+vec2(0.0,o.y))+tval(c0-vec2(0.0,o.y)))*0.15;
	t+=(grain(px,floor(timer*35.0))-0.5)*0.035*agc();
	t+=(grain(vec2(px.x,0.0),-1.0)-0.5)*0.012;
#else
	t=tval(uv);
	vec2 px=floor(uv*sz/2.0);
	t+=(grain(px,floor(timer*35.0))-0.5)*0.01*agc();
#endif
	mat.Base=vec4(heat(clamp(t,0.0,1.0)),1.0);
	mat.Normal=ApplyNormalMap(uv);
}
