// Thermal goggles (Squad Tactics). u_glow 1 (default look): black world, brightness = heat. u_glow 0: the world is drawn evenly lit (no sector or dynamic light), so it becomes a dim, cold
// band with its shapes kept. Warm things carry a colour key from their heat translation (green 0, blue full, red = heat):
// those map to the hot end. Additive glows on top of them push the scene past 1.0 and read hot too.
// u_real 1 = sensor look: coarse pixels, soft blur, more grain, fixed column pattern (u_fpn = its strength, gone right
// after a calibration), darker edges.
// colours (sqai_thermpal): 0 iron, 1 gray (white hot), 2 blue
vec3 heat(float t){
	if(u_pal>1.5){  // blue: dark navy cold, blue, cyan, white hot
		if(t<0.3)return mix(vec3(0.0,0.01,0.05),vec3(0.02,0.1,0.42),t/0.3);
		if(t<0.6)return mix(vec3(0.02,0.1,0.42),vec3(0.1,0.55,0.95),(t-0.3)/0.3);
		if(t<0.85)return mix(vec3(0.1,0.55,0.95),vec3(0.65,0.92,1.0),(t-0.6)/0.25);
		return mix(vec3(0.65,0.92,1.0),vec3(1.0),(t-0.85)/0.15);
	}
	if(u_pal>0.5)return vec3(0.02+0.98*pow(t,0.9));  // gray: white hot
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
// heat value 0-1 of one scene sample
float tval(vec2 uv){
	vec3 c=texture(InputTexture,uv).rgb;
	float m=max(c.r,max(c.g,c.b));
	if(c.b>0.2&&c.g<0.03*c.b&&c.r>0.2*c.b){
		float h=clamp((c.r/c.b-0.25)/0.75,0.0,1.0);
		return 0.36+0.64*h;
	}
	if(m>1.02)return 0.45+0.55*clamp((m-1.0)/0.8,0.0,1.0);
	if(u_glow>0.5){
		// glow look: black world, brightness = heat (lit spots round fire and lamps glow)
		float g=max(dot(c,vec3(0.3,0.59,0.11)),m*0.6);
		return 1.0-exp(-g*u_gain*1.6);
	}
	float l=dot(min(c,vec3(1.0)),vec3(0.3,0.59,0.11));
	return 0.05+0.2*clamp(l*u_gain,0.0,1.0);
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
	return mix(1.8,0.6,smoothstep(0.05,0.5,hi-lo));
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
	float g=agc();
	if(u_real>0.5){
		// about 240 sensor lines, each sample a small blurred cross
		float cell=max(1.0,floor(sz.y/240.0));
		vec2 c0=(floor(TexCoord*sz/cell)+0.5)*cell;
		vec2 o=vec2(cell)/sz;
		vec2 uv=c0/sz;
		t=heatat(uv)*0.4+(tval(uv+vec2(o.x,0.0))+tval(uv-vec2(o.x,0.0))+tval(uv+vec2(0.0,o.y))+tval(uv-vec2(0.0,o.y)))*0.15;
		vec2 px=floor(TexCoord*sz/cell);
		// u_shut 1 = calibration shutter in front of the sensor: one flat temperature
		if(u_shut>0.5)t=0.3;
		t+=(grain(px,u_time)-0.5)*0.09*g;
		t+=(grain(vec2(px.x,0.0),-1.0)-0.5)*0.03*u_fpn;
		vec2 d=TexCoord-0.5;
		t*=1.0-dot(d,d)*0.7;
	}else{
		t=heatat(TexCoord);
		if(u_shut>0.5)t=0.3;
		vec2 px=floor(TexCoord*sz/2.0);
		t+=(grain(px,u_time)-0.5)*0.04*g;
	}
	FragColor=vec4(heat(clamp(t,0.0,1.0)),1.0);
}
