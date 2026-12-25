// Thermal goggles (Squad Tactics). u_glow 1 (default look): black world, brightness = heat. u_glow 0: the world is drawn evenly lit (no sector or dynamic light), so it becomes a dim, cold
// band with its shapes kept. Warm things carry a colour key from their heat translation (green 0, blue full, red = heat):
// those map to the hot end. Additive glows on top of them push the scene past 1.0 and read hot too.
// u_real 1 = sensor look: coarse pixels, soft blur, more grain, fixed column pattern (u_fpn = its strength, gone right
// after a calibration), darker edges. u_s640 1 = the 640-class sensor (sqai_thermsensor 0): finer, softer, less grain,
// far heat fades and blurs by range (u_range = sqai_thermrange metres); 0 = the classic 240-line sensor.
// u_glow 0 is the real camera look: paint and small patterns fade almost flat (a wide soft blur of the world keeps the
// big shapes, most of the fine detail stays). Warm patches by fires and heat glints on shiny floors (thermwarm.zs)
// carry a second key (no red, blue full, green/blue 0.3-0.9 = strength): wall temperature at 0.3, warm at 0.9.
// colours (sqai_thermpal): 0 iron, 1 gray (white hot), 2 blue, 3 green, 4 sepia, 5 red hot (white hot, hottest red), 6 black hot
vec3 heat(float t){
	int p=int(u_pal+0.5);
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
// 640-class (u_s640 1): heat colours carry a range band 0-7 in green (0.012 per band, build.py SqHeat<heat>_<band>).
// Each band's distance in metres; air fades the heat toward the background and blurs it more with range.
const float BANDM[8]=float[8](5.0,15.0,27.0,42.0,62.0,87.0,125.0,180.0);
float g_bd;  // band of the last tval sample, -1 = no band (world, glows, classic colours)
float g_lb;  // flat look: the world's brightness blurred wide round this pixel (big shapes only)
const float WLO=0.04;
float g_whi;  // band width: bright walls (u_bright) 0.36 = black-blue to magenta; else 0.26 = dark blue to purple, down to
             // 0.14 while hot things fill the view (u_dim, eased in thermal.zs SquadThermalAgc)  // flat look: the cold band the world sits in
float rangefade(float d){
	if(u_range<=0.0)return 1.0;
	return max(0.3,pow(0.5,max(0.0,d-10.0)/max(1.0,u_range-10.0)));  // full to 10 m, half at u_range metres
}
// extra blur width in sensor cells: none under 15 m, 1 at 40 m, 2 at 80 m and on
float rangeblur(float bd){
	if(bd<0.0||u_range<=0.0)return 0.0;
	float d=BANDM[int(bd)];
	return clamp((d-15.0)/25.0,0.0,1.0)+clamp((d-40.0)/40.0,0.0,1.0);
}
// heat translation key; also in the dark, smoke is a black haze here (smoke.zs) that dims bodies but keeps the key
bool warmkey(vec3 c,float g){
	return c.b>0.01&&c.g<g*c.b&&c.r>0.2*c.b&&(c.b>0.2||c.r<1.05*c.b);
}
// heat value 0-1 of one scene sample
float tval(vec2 uv){
	vec3 c=texture(InputTexture,uv).rgb;
	float m=max(c.r,max(c.g,c.b));
	g_bd=-1.0;
	if(u_glow<0.5&&c.b>0.2&&c.r<0.04*c.b&&c.g>0.25*c.b&&c.g<0.95*c.b){
		float s=clamp((c.g/c.b-0.3)/0.6,0.0,1.0);
		return mix(WLO+g_whi*clamp(g_lb*u_gain,0.0,1.0),0.48,s);  // warm surface: wall temperature to a little warm
	}
	if(warmkey(c,u_s640>0.5?0.105:0.03)){
		float h=clamp((c.r/c.b-0.25)/0.75,0.0,1.0);
		float t=0.36+0.64*h;
		float q=c.g/c.b;
		if(u_s640>0.5&&q>0.006){
			g_bd=clamp(floor(q/0.012-0.5),0.0,7.0);
			t=mix(u_glow>0.5?0.08:0.15,t,rangefade(BANDM[int(g_bd)]));
		}
		return t;
	}
	if(m>1.02)return 0.45+0.55*clamp((m-1.0)/0.8,0.0,1.0);
	if(u_glow>0.5){
		// glow look: black world, brightness = heat (lit spots round fire and lamps glow)
		float g=max(dot(c,vec3(0.3,0.59,0.11)),m*0.6);
		return 1.0-exp(-g*u_gain*(1.0+0.4*clamp(u_sky,0.0,1.0))*1.6);
	}
	float l=dot(min(c,vec3(1.0)),vec3(0.3,0.59,0.11));
	l=g_lb+0.85*(l-g_lb);  // real cameras see temperature, not paint
	return WLO+g_whi*clamp(l*u_gain,0.0,1.0);
}
// flat look: the world's brightness at uv, -1 for warm things, glows and warm surfaces (left out of the blur)
float wlum(vec2 uv){
	vec3 c=texture(InputTexture,uv).rgb;
	if(max(c.r,max(c.g,c.b))>1.02)return -1.0;
	if(warmkey(c,0.105)||(c.b>0.2&&c.r<0.04*c.b&&c.g>0.25*c.b))return -1.0;
	return dot(c,vec3(0.3,0.59,0.11));
}
// wide soft blur for g_lb: the pixel plus two sparse rings (about 4 and 9 in 100 of the screen height)
void worldblur(vec2 uv,vec2 sz){
	g_lb=0.0;
	if(u_glow>0.5)return;
	float asp=sz.y/sz.x,sum=0.0,ws=0.0;
	float v=wlum(uv);
	if(v>=0.0){sum=v;ws=1.0;}
	for(int k=0;k<16;k++){
		float r=k<8?0.04:0.09,a=float(k)*0.785398+(k<8?0.0:0.392699);
		v=wlum(uv+vec2(cos(a)*r*asp,sin(a)*r));
		if(v<0.0)continue;
		float w=k<8?1.0:0.6;
		sum+=v*w;ws+=w;
	}
	g_lb=ws>0.0?sum/ws:0.2;
}
// scene contrast (sqai_thermagc): coldest and hottest of a 6 x 4 grid. A flat scene gets stronger grain, like a
// camera stretching its contrast; something hot in view gets less.
float agc(){
	if(u_agc<0.5)return 1.0;
	float lo=1.0,hi=0.0;
	for(int y=0;y<4;y++)for(int x=0;x<6;x++){
		float v=tval(vec2((float(x)+0.5)/6.0,(float(y)+0.5)/4.0));
		lo=min(lo,v);hi=max(hi,v);
	}
	return mix(1.3,0.7,smoothstep(0.05,0.5,hi-lo));
}
// heat at uv; while the view turns (sqai_thermsmear, u_tx/u_ty = picture shift per tic) the sensor still holds
// a fading bit of the last tics, so hot things leave a short trail behind them
float heatat(vec2 uv){
	float t=tval(uv);
	vec2 d=vec2(u_tx,u_ty);
	if(dot(d,d)<0.000001)return t;
	float w=1.0,sum=t;
	for(int k=1;k<4;k++){
		float wk=pow(0.5,float(k));
		sum+=tval(uv-d*float(k))*wk;
		w+=wk;
	}
	return max(t,sum/w);
}
void main(){
	vec2 sz=vec2(textureSize(InputTexture,0));
	float t;
	g_whi=u_bright>0.5?0.36:0.26*(1.0-0.45*clamp(u_dim,0.0,1.0));
	g_whi=min(0.36,g_whi*(1.0+0.4*clamp(u_sky,0.0,1.0)));  // cold sky in view lifts the world (thermal.zs SquadThermalSky)
	worldblur(TexCoord,sz);
	float g=agc();
	if(u_real>0.5&&u_s640>0.5){
		// 640-class: about 480 sensor lines, sharp optics (a slight soften on edges), hot things further
		// away spread wider (each sample spreads by its own range band), very little grain
		float cell=max(1.0,floor(sz.y/480.0));
		vec2 c0=(floor(TexCoord*sz/cell)+0.5)*cell;
		vec2 o=vec2(cell)/sz;
		vec2 uv=c0/sz;
		float sum=0.0,ws=0.0;
		for(int j=-3;j<=3;j++)for(int i=-3;i<=3;i++){
			float r2=float(i*i+j*j);
			if(r2>10.0)continue;
			vec2 su=uv+vec2(float(i),float(j))*o;
			float v=tval(su);
			float s=0.4+0.8*rangeblur(g_bd);
			if(i==0&&j==0)v=max(v,heatat(su));
			float w=exp(-r2/(2.0*s*s));
			sum+=v*w;ws+=w;
		}
		t=sum/ws;
		// detail enhancement like military cameras: edges sharpened against the mean 2 cells round
		float mn=(tval(uv+vec2(2.0*o.x,0.0))+tval(uv-vec2(2.0*o.x,0.0))+tval(uv+vec2(0.0,2.0*o.y))+tval(uv-vec2(0.0,2.0*o.y)))*0.25;
		t+=0.7*(t-mn);
		vec2 px=floor(TexCoord*sz/cell);
		if(u_shut>0.5)t=0.3;
		t+=(grain(px,u_time)-0.5)*0.006*g;
		t+=(grain(vec2(px.x,0.0),-1.0)-0.5)*0.003*u_fpn;
		vec2 d=TexCoord-0.5;
		t*=1.0-dot(d,d)*0.15;
	}else if(u_real>0.5){
		// about 240 sensor lines, each sample a small blurred cross
		float cell=max(1.0,floor(sz.y/240.0));
		vec2 c0=(floor(TexCoord*sz/cell)+0.5)*cell;
		vec2 o=vec2(cell)/sz;
		vec2 uv=c0/sz;
		t=heatat(uv)*0.4+(tval(uv+vec2(o.x,0.0))+tval(uv-vec2(o.x,0.0))+tval(uv+vec2(0.0,o.y))+tval(uv-vec2(0.0,o.y)))*0.15;
		vec2 px=floor(TexCoord*sz/cell);
		// u_shut 1 = calibration shutter in front of the sensor: one flat temperature
		if(u_shut>0.5)t=0.3;
		t+=(grain(px,u_time)-0.5)*0.035*g;
		t+=(grain(vec2(px.x,0.0),-1.0)-0.5)*0.012*u_fpn;
		vec2 d=TexCoord-0.5;
		t*=1.0-dot(d,d)*0.7;
	}else{
		t=heatat(TexCoord);
		if(u_shut>0.5)t=0.3;
		vec2 px=floor(TexCoord*sz/2.0);
		t+=(grain(px,u_time)-0.5)*0.01*g;
	}
	FragColor=vec4(heat(clamp(t,0.0,1.0)),1.0);
}
