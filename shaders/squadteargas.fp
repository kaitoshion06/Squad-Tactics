// Tear gas on your own eyes (Squad Tactics, misc/teargas.zs). u_dose 0-1 (eased), u_time seconds.
// Light: watery blur and shimmer at the edges, a little red. Medium: the blur creeps inward, darker.
// Heavy: the whole view blurry and dark, eyelids squeeze in from top and bottom in slow squints with short harder
// blinks, at most 35% of the height each: a slit in the middle always stays open.
void main(){
	float d=clamp(u_dose,0.0,1.0);
	vec2 uv=TexCoord;
	vec2 c=uv-0.5;
	float r=length(c*vec2(1.5,1.0));
	float edge=smoothstep(0.62-0.5*d,1.0-0.35*d,r); // tears pool at the edges first
	// watery shimmer: the picture swims where the tears are
	uv+=vec2(sin(uv.y*38.0+u_time*2.3)+0.5*sin(uv.y*71.0-u_time*3.1),cos(uv.x*33.0+u_time*1.9))*0.0035*(0.4+d)*edge;
	// blur: a ring of taps, wider with dose and toward the edges
	float br=(0.003+0.016*d)*(0.2+edge)+0.008*d*d;
	vec3 sum=texture(InputTexture,uv).rgb*2.0;
	for(int i=0;i<12;i++){
		float a=float(i)*0.5236+u_time*0.4;
		float k=(i%2==0)?1.0:0.55;
		sum+=texture(InputTexture,uv+vec2(cos(a),sin(a))*br*k).rgb;
	}
	vec3 col=sum/14.0;
	// sting: redder, darker
	float red=0.25*d+0.15*edge*(0.3+d);
	col*=vec3(1.0+red*0.4,1.0-red*0.35,1.0-red*0.45);
	col*=1.0-0.45*d*d-0.3*edge*d;
	// eyelids (heavy only)
	float h=smoothstep(0.55,1.0,d);
	float squint=0.5+0.5*sin(u_time*0.9);
	float blink=pow(max(0.0,sin(u_time*1.7+1.3)),24.0);
	float lid=min(0.35,h*(0.12+0.14*squint+0.12*blink));
	float y=uv.y;
	float shut=smoothstep(lid-0.06,lid+0.005,y)*smoothstep(lid-0.06,lid+0.005,1.0-y); // 1 = open
	col=mix(vec3(0.05,0.01,0.01),col,shut);
	FragColor=vec4(col,1.0);
}
