// Midtexture gunfire (toggle sqai_midtex): the middle texture of a two-sided line (grates, bars, fences)
// stops bullets where it is drawn and lets them through its see-through gaps.
// Bullets (every HDBulletActor, any shooter) and TryShoot (every HD gunner's "is my shot clear" check) both use it.
// Masks are built the way the engine builds the texture: TEXTURES text definitions (patches, flips, turns, offsets),
// TEXTURE1/TEXTURE2 + PNAMES, or a picture lump (Doom format, PNG: at least half opaque = drawn, JPEG, raw flat);
// a texture we can't read stays see-through, like vanilla.

class SquadMidMask{
	TextureID tex;
	int w,h;
	bool ok;
	int lo,to; //picture's own left/top offsets (UseOffsets)
	array<uint8> px; //1 = drawn pixel
}

class SquadMidTex:EventHandler{
	const MIDPEN=16; //map units of solid a bullet must punch through at a drawn pixel (stops pistol/SMG/shotgun, not rifles)
	array<SquadMidMask> masks;
	array<int> stamp;
	int stampn;
	int midlines; //two-sided lines with a middle texture at map start (0 = nothing to check)
	line hitl;int hits; //MidCross result: line and side hit

	override void WorldLoaded(WorldEvent e){
		midlines=0;
		for(int i=0;i<level.lines.size();i++){
			line l=level.lines[i];
			if(!(l.flags&line.ML_TWOSIDED)||!l.backsector)continue;
			for(int s=0;s<2;s++){
				TextureID t=l.sidedef[s].GetTexture(side.mid);
				if(t.IsValid()&&!t.IsNull()){midlines++;Mask(t);}
			}
		}
		stamp.clear();
		stamp.resize(level.lines.size());
		stampn=0;
	}

	static SquadMidTex Get(){
		if(!sqai_midtex)return null;
		let h=SquadMidTex(EventHandler.Find("SquadMidTex"));
		if(!h||!h.midlines)return null;
		return h;
	}

	// ---- texture masks ----
	static int U16(string s,int o){return s.ByteAt(o)|(s.ByteAt(o+1)<<8);}
	static int S16(string s,int o){int v=U16(s,o);return v>=32768?v-65536:v;}
	static int U32(string s,int o){return U16(s,o)|(U16(s,o+2)<<16);}
	static string Name8(string s,int o){
		string n="";
		for(int i=0;i<8;i++){int c=s.ByteAt(o+i);if(!c)break;n.AppendCharacter(c);}
		return n.MakeUpper();
	}

	SquadMidMask Mask(TextureID t){
		for(int i=0;i<masks.size();i++)if(masks[i].tex==t)return masks[i];
		let m=new("SquadMidMask");
		m.tex=t;
		[m.w,m.h]=TexMan.GetSize(t);
		masks.push(m);
		if(m.w<1||m.h<1||m.w*m.h>4194304)return m;
		if(t==TexMan.CheckForTexture("HDWINDOW",TexMan.Type_Any))return m; //HD's dirty glass: HD's own window code handles it
		if(!srcready)SrcInit();
		let src=Resolve(TexMan.GetName(t),K_WALL,0);
		if(!src||!src.ok||src.w!=m.w||src.h!=m.h)return m; //not what the engine draws
		m.px.Copy(src.px);
		m.ok=true;
		return m;
	}

	// ---- where a texture's pixels come from: TEXTURES text definitions, TEXTURE1/TEXTURE2 entries, picture lumps ----
	// Like the engine: newest file wins; inside one file sprites < patches < TEXTUREx < flats < textures/ < loose lumps < TEXTURES;
	// a lookup takes its own kind first (wall texture, patch, sprite, graphic), then anything by that name.
	enum EKind{K_WALL,K_SPRITE,K_GRAPHIC,K_FLAT,K_PATCH}
	bool srcready;
	array<string> tdn;array<int> tdkind,tdw,tdh,tdnull,tdlo,tdto,tdcont,tdp0,tdpn; //TEXTURES definitions
	array<string> tpn;array<int> tpkind,tpx,tpy,tpop,tpuse; //their patches (tpop: bit 4 = flip x, low 2 bits = turns right)
	array<string> txn;array<int> txlump,txoff,txcont; //TEXTURE1/TEXTURE2 entries
	array<string> rck;array<SquadMidMask> rcm; //resolved sources
	int bsc,bty,bix; //Pick: best score, source type, index

	void SrcInit(){
		srcready=true;
		int l=-1;
		while((l=Wads.FindLump("TEXTURES",l+1))>=0)ParseDefs(l,0);
		for(int k=0;k<2;k++){
			l=-1;
			while((l=Wads.FindLump(k?"TEXTURE2":"TEXTURE1",l+1))>=0){
				string s=Wads.ReadLump(l);
				int n=s.length()>=4?U32(s,0):0;
				if(n<1||4+n*4>int(s.length()))continue;
				int c=Wads.GetLumpContainer(l);
				for(int j=0;j<n;j++){
					int o=U32(s,4+j*4);
					if(o<0||o+22>int(s.length()))continue;
					txn.push(Name8(s,o));txlump.push(l);txoff.push(o);txcont.push(c);
				}
			}
		}
	}

	void ParseDefs(int lump,int depth){
		if(depth>8)return;
		let lx=new("SquadTexLex");
		lx.s=Wads.ReadLump(lump);
		int cont=Wads.GetLumpContainer(lump);
		while(lx.Next()){
			string k=lx.q?"":lx.tok.MakeLower();
			if(k=="#include"){
				if(lx.Next()){int il=Wads.CheckNumForFullName(lx.tok);if(il>=0)ParseDefs(il,depth+1);}
				continue;
			}
			int kind=-1;
			if(k=="texture"||k=="walltexture")kind=K_WALL;
			else if(k=="sprite")kind=K_SPRITE;
			else if(k=="graphic")kind=K_GRAPHIC;
			else if(k=="flat")kind=K_FLAT;
			else if(k=="{"){lx.SkipBlock();continue;}
			if(kind<0)continue;
			if(!lx.Next())break;
			if(!lx.q&&lx.tok.MakeLower()=="optional"&&!lx.Next())break;
			string nm=lx.tok.MakeUpper();
			lx.Next();lx.Next();int w=lx.tok.ToInt();
			lx.Next();lx.Next();int h=lx.tok.ToInt();
			int di=tdn.size();
			tdn.push(nm);tdkind.push(kind);tdw.push(w);tdh.push(h);tdnull.push(0);tdlo.push(0);tdto.push(0);
			tdcont.push(cont);tdp0.push(tpn.size());tdpn.push(0);
			if(!lx.Peek("{"))continue;
			lx.Next();
			while(lx.Next()&&(lx.q||lx.tok!="}")){
				string b=lx.q?"":lx.tok.MakeLower();
				if(b=="nulltexture")tdnull[di]=1;
				else if(b=="offset"){lx.Next();tdlo[di]=lx.tok.ToInt();lx.Next();lx.Next();tdto[di]=lx.tok.ToInt();}
				else if(b=="patch"||b=="graphic"||b=="sprite"){
					int pk=b=="patch"?K_PATCH:b=="sprite"?K_SPRITE:K_GRAPHIC;
					lx.Next();string pn=lx.tok;
					lx.Next();lx.Next();int px=lx.tok.ToInt();
					lx.Next();lx.Next();int py=lx.tok.ToInt();
					int rot=0,fx=0,fy=0,use=0;
					if(lx.Peek("{")){
						lx.Next();
						while(lx.Next()&&(lx.q||lx.tok!="}")){
							string pb=lx.q?"":lx.tok.MakeLower();
							if(pb=="flipx")fx=1;
							else if(pb=="flipy")fy=1;
							else if(pb=="useoffsets")use=1;
							else if(pb=="rotate"){
								lx.Next();
								int r=(lx.tok.ToInt()+90)%360-90; //engine: 270 = -90
								rot=r==90?1:r==180?2:r==-90?3:0;
							}
						}
					}
					if(fy){rot=(rot+2)&3;fx^=1;} //engine: flip y = half turn + flip x
					if(fx)rot|=4;
					tpn.push(pn);tpkind.push(pk);tpx.push(px);tpy.push(py);tpop.push(rot);tpuse.push(use);
					tdpn[di]++;
				}
			}
		}
	}

	void Cand(int sc,int ty,int ix,bool later){
		if(sc>bsc||(later&&sc==bsc)){bsc=sc;bty=ty;bix=ix;}
	}

	//mask of whatever the engine finds under this name for this kind of lookup; null = nothing by that name
	SquadMidMask Resolve(string nm,int kind,int depth){
		if(depth>8)return null;
		string key=String.Format("%d:%s",kind,nm.MakeUpper());
		for(int i=0;i<rck.size();i++)if(rck[i]==key)return rcm[i];
		int ri=rck.size();
		rck.push(key);rcm.push(null); //a texture made of itself ends here
		SquadMidMask m=null;
		if(nm.IndexOf("/")>=0){
			int l=Wads.CheckNumForFullName(nm);
			if(l>=0)m=Picture(l,false);
			rcm[ri]=m;
			return m;
		}
		nm=nm.MakeUpper();
		static const int LNS[]={Wads.ns_sprites,Wads.ns_patches,Wads.ns_flats,Wads.ns_newtextures,Wads.ns_graphics,Wads.ns_global};
		static const int LRANK[]={0,1,3,4,5,5};
		static const int LKIND[]={K_SPRITE,K_PATCH,K_FLAT,K_WALL,K_GRAPHIC,K_GRAPHIC};
		for(int pass=0;pass<2;pass++){
			bsc=-1;bty=0;bix=-1;
			for(int i=0;i<LNS.size();i++){
				if(!pass&&LKIND[i]!=kind)continue;
				int l=Wads.CheckNumForName(nm,LNS[i]);
				if(l>=0)Cand(Wads.GetLumpContainer(l)*8+LRANK[i],LNS[i]==Wads.ns_flats?2:1,l,false);
			}
			if(pass||kind==K_WALL)for(int i=0;i<txn.size();i++)if(txn[i]==nm)Cand(txcont[i]*8+2,3,i,false);
			for(int i=0;i<tdn.size();i++)if(tdn[i]==nm&&(pass||tdkind[i]==kind))Cand(tdcont[i]*8+6,4,i,true);
			if(bix>=0)break;
		}
		int ty=bty,ix=bix;
		if(ix>=0){
			if(ty<=2)m=Picture(ix,ty==2);
			else if(ty==3)m=BuildTX(ix,depth);
			else m=BuildTD(ix,depth);
		}
		rcm[ri]=m;
		return m;
	}

	//one picture lump at its own size (Doom format, PNG, JPEG, raw flat); null = unreadable
	SquadMidMask Picture(int lump,bool flat){
		string s=Wads.ReadLump(lump);
		int len=s.length();
		let m=new("SquadMidMask");
		bool full=false;
		if(len>=24&&s.ByteAt(0)==0x89&&s.Mid(1,3)=="PNG"){
			m.w=SquadPNG.BE32(s,16);m.h=SquadPNG.BE32(s,20);
			[m.lo,m.to]=SquadPNG.Grab(s);
		}else if(len>=4&&s.ByteAt(0)==0xFF&&s.ByteAt(1)==0xD8){
			[m.w,m.h]=JpegSize(s); //no alpha in a JPEG: every pixel drawn
			full=true;
		}else if(flat){
			int fs=int(sqrt(len));
			if(fs*fs!=len)return null;
			m.w=fs;m.h=fs;full=true;
		}else if(len>=8){
			m.w=U16(s,0);m.h=U16(s,2);m.lo=S16(s,4);m.to=S16(s,6);
		}
		if(m.w<1||m.h<1||m.w>65535||m.h>65535||m.w*m.h>4194304)return null;
		m.px.resize(m.w*m.h);
		if(full){for(int i=0;i<m.px.size();i++)m.px[i]=1;m.ok=true;}
		else m.ok=Draw(m,s,0,0);
		return m.ok?m:null;
	}

	static int, int JpegSize(string s){
		int o=2,len=s.length();
		while(o+9<len){
			if(s.ByteAt(o)!=0xFF){o++;continue;}
			int mk=s.ByteAt(o+1);
			if(mk==0xFF){o++;continue;}
			int sl=(s.ByteAt(o+2)<<8)|s.ByteAt(o+3);
			if(mk>=0xC0&&mk<=0xCF&&mk!=0xC4&&mk!=0xC8&&mk!=0xCC)
				return (s.ByteAt(o+7)<<8)|s.ByteAt(o+8),(s.ByteAt(o+5)<<8)|s.ByteAt(o+6);
			if(mk==0xD8||(mk>=0xD0&&mk<=0xD7)){o+=2;continue;}
			o+=2+sl;
		}
		return 0,0;
	}

	//TEXTURE1/TEXTURE2 entry: patches from the same file's PNAMES
	SquadMidMask BuildTX(int i,int depth){
		string bs=Wads.ReadLump(txlump[i]);
		int bo=txoff[i];
		let m=new("SquadMidMask");
		m.w=U16(bs,bo+12);m.h=U16(bs,bo+14);
		if(m.w<1||m.h<1||m.w*m.h>4194304)return null;
		m.px.resize(m.w*m.h);
		int pn=Wads.CheckNumForName("PNAMES",Wads.ns_global,txcont[i]);
		if(pn<0)pn=Wads.FindLump("PNAMES");
		if(pn<0)return null;
		string pns=Wads.ReadLump(pn);
		int np=pns.length()>=4?U32(pns,0):0;
		int pc=U16(bs,bo+20);
		if(bo+22+pc*10>int(bs.length()))return null;
		m.ok=true;
		for(int k=0;k<pc;k++){
			int po=bo+22+k*10;
			int pi=U16(bs,po+4);
			if(pi>=np||4+pi*8+8>int(pns.length())){m.ok=false;break;}
			let src=Resolve(Name8(pns,4+pi*8),K_PATCH,depth+1);
			if(!src){m.ok=false;break;}
			Blit(m,src,S16(bs,po),S16(bs,po+2),0);
		}
		return m;
	}

	//TEXTURES definition
	SquadMidMask BuildTD(int i,int depth){
		let m=new("SquadMidMask");
		m.w=tdw[i];m.h=tdh[i];m.lo=tdlo[i];m.to=tdto[i];
		if(m.w<1||m.h<1){m.w=1;m.h=1;tdnull[i]=1;} //engine: a null texture
		if(m.w*m.h>4194304)return null;
		m.px.resize(m.w*m.h);
		m.ok=true;
		if(tdnull[i])return m;
		for(int k=tdp0[i];k<tdp0[i]+tdpn[i];k++){
			let src=Resolve(tpn[k],tpkind[k],depth+1);
			if(!src)continue; //engine drops unknown patches
			Blit(m,src,tpx[k]-(tpuse[k]?src.lo:0),tpy[k]-(tpuse[k]?src.to:0),tpop[k]);
		}
		return m;
	}

	//draws src's drawn pixels into d at ox,oy turned by op (engine's composite: flip x first, then turns right; top-left stays put)
	static void Blit(SquadMidMask d,SquadMidMask s,int ox,int oy,int op){
		int w=s.w,h=s.h;
		int fw=(op&1)?h:w,fh=(op&1)?w:h;
		for(int y=0;y<fh;y++){
			int ty=oy+y;
			if(ty<0||ty>=d.h)continue;
			for(int x=0;x<fw;x++){
				int tx=ox+x;
				if(tx<0||tx>=d.w)continue;
				int sx,sy;
				switch(op){
					case 0:sx=x;sy=y;break;
					case 1:sx=y;sy=h-1-x;break;
					case 2:sx=w-1-x;sy=h-1-y;break;
					case 3:sx=w-1-y;sy=x;break;
					case 4:sx=w-1-x;sy=y;break;
					case 5:sx=w-1-y;sy=h-1-x;break;
					case 6:sx=x;sy=h-1-y;break;
					default:sx=y;sy=x;break;
				}
				if(s.px[sy*w+sx])d.px[ty*d.w+tx]=1;
			}
		}
	}

	//draws one picture (Doom format or PNG) into the mask; false = can't read it
	static bool Draw(SquadMidMask m,string s,int ox,int oy){
		int len=s.length();
		if(len<8)return false;
		if(s.ByteAt(0)==0x89)return SquadPNG.Draw(m,s,ox,oy);
		int pw=U16(s,0),ph=U16(s,2);
		if(pw<1||ph<1||8+pw*4>len)return false;
		for(int x=0;x<pw;x++){
			int o=U32(s,8+x*4);
			int tx=ox+x;
			int top=-1;
			while(true){
				if(o>=len)return false;
				int td=s.ByteAt(o);
				if(td==255)break;
				if(o+3>len)return false;
				top=td<=top?top+td:td; //tall patches
				int ln=s.ByteAt(o+1);
				if(tx>=0&&tx<m.w){
					for(int j=0;j<ln;j++){
						int ty=oy+top+j;
						if(ty>=0&&ty<m.h)m.px[ty*m.w+tx]=1;
					}
				}
				o+=ln+4;
			}
		}
		return true;
	}

	// ---- crossing test ----
	static double Cr2(vector2 a,vector2 b){return a.x*b.y-a.y*b.x;}

	//nearest drawn midtexture pixel crossed going a->b (fraction 0-1, -1 = none, line/side in hitl/hits); skips lines in skip (bullet's passed lines)
	double MidCross(vector3 a,vector3 b,HDBulletActor skip){
		vector3 d=b-a;
		double len=d.xy.length();
		if(len<0.01)return -1;
		double best=2;
		stampn++;
		if(stampn>1000000000){stampn=1;for(int i=0;i<stamp.size();i++)stamp[i]=0;}
		int steps=int(len/128)+1;
		for(int i=0;i<=steps;i++){
			vector2 p=a.xy+d.xy*(double(i)/steps);
			let it=BlockLinesIterator.CreateFromPos((p,a.z),0,96);
			while(it.Next()){
				line l=it.CurLine;
				int li=l.Index();
				if(li<0||li>=stamp.size()||stamp[li]==stampn)continue;
				stamp[li]=stampn;
				if(!(l.flags&line.ML_TWOSIDED)||!l.backsector)continue;
				if(skip&&skip.tracelines.find(l)<skip.tracelines.size())continue;
				vector2 v1=l.v1.p,sv=l.delta;
				double den=Cr2(d.xy,sv);
				if(abs(den)<0.000001)continue;
				vector2 av=v1-a.xy;
				double t=Cr2(av,sv)/den;
				double u=Cr2(av,d.xy)/den;
				if(t<0||t>=best||u<0||u>1)continue;
				int s=level.PointOnLineSide(a.xy,l);
				side sd=l.sidedef[s];
				TextureID tex=sd.GetTexture(side.mid);
				if(!tex.IsValid()||tex.IsNull())continue;
				let m=Mask(tex);
				if(!m.ok)continue;
				vector2 pt=a.xy+d.xy*t;
				double z=a.z+d.z*t;
				sector fs=sd.sector,os=s?l.frontsector:l.backsector;
				double ff=fs.floorplane.ZAtPoint(pt),of=os.floorplane.ZAtPoint(pt);
				double fc=fs.ceilingplane.ZAtPoint(pt),oc=os.ceilingplane.ZAtPoint(pt);
				if(z<=max(ff,of)||z>=min(fc,oc))continue;
				vector2 ws=TexMan.GetScaledSize(tex);
				if(ws.x<=0||ws.y<=0)continue;
				double xs=sd.GetTextureXScale(side.mid),ys=sd.GetTextureYScale(side.mid);
				if(!xs)xs=1;if(!ys)ys=1;
				//texture runs from the side's own start vertex
				double dist=(pt-(s?l.v2.p:l.v1.p)).length();
				int px=int(floor((dist*xs+sd.GetTextureXOffset(side.mid))*m.w/ws.x))%m.w;
				if(px<0)px+=m.w;
				double top=(l.flags&line.ML_DONTPEGBOTTOM)?max(ff,of)+ws.y/ys:min(fc,oc);
				top+=sd.GetTextureYOffset(side.mid);
				int py=int(floor((top-z)*ys*m.h/ws.y));
				if((l.flags&line.ML_WRAP_MIDTEX)||(sd.flags&side.WALLF_WRAP_MIDTEX)){py%=m.h;if(py<0)py+=m.h;}
				else if(py<0||py>=m.h)continue;
				if(!m.px[py*m.w+px])continue;
				best=t;hitl=l;hits=s;
			}
		}
		return best<=1?best:-1;
	}

	//bullet step (bullet.zs): turns the tracer's result into a wall hit at the first drawn midtexture pixel
	static void Bullet(HDBulletActor bb,LineTracer blt,vector3 start){
		bb.squadmidline=null;
		bb.squadmidpen=0;
		let h=Get();
		if(!h)return;
		vector3 end=blt.results.HitPos;
		double f=h.MidCross(start,end,bb);
		line hl=h.hitl;int hs=h.hits;
		if(f<0)return;
		blt.results.HitType=TRACE_HitWall;
		blt.results.HitActor=null;
		blt.results.HitLine=hl;
		blt.results.Side=hs;
		blt.results.Tier=TIER_Middle;
		blt.results.HitSector=hs?hl.backsector:hl.frontsector;
		blt.results.HitTexture=hl.sidedef[hs].GetTexture(side.mid);
		blt.results.HitPos=start+(end-start)*f;
		blt.results.Distance=(end-start).length()*f;
		bb.squadmidline=hl;
		bb.squadmidpen=MIDPEN;
	}

	//TryShoot (mob_ai_static.zs): a drawn midtexture pixel on the shot line counts as a wall hit
	static void Shot(out FLineTraceData flt){
		if(flt.NumPortals>0)return;
		let h=Get();
		if(!h)return;
		vector3 end=flt.HitLocation;
		vector3 start=end-flt.HitDir*flt.Distance;
		double f=h.MidCross(start,end,null);
		line hl=h.hitl;int hs=h.hits;
		if(f<0)return;
		flt.HitType=TRACE_HitWall;
		flt.HitActor=null;
		flt.HitLine=hl;
		flt.LineSide=hs;
		flt.LinePart=side.mid;
		flt.HitLocation=start+(end-start)*f;
		flt.Distance*=f;
	}

	//Thunder Buster beam and its rangefinder, laser dot: Shot, with the sector and texture of the bars filled in too
	static void Beam(out FLineTraceData flt){
		double was=flt.Distance;
		Shot(flt);
		if(flt.Distance>=was||!flt.HitLine)return;
		flt.HitSector=flt.LineSide?flt.HitLine.backsector:flt.HitLine.frontsector;
		flt.HitTexture=flt.HitLine.sidedef[flt.LineSide].GetTexture(side.mid);
	}
	//guns whose shots the bars stop (pistol rounds, buckshot, the Thunder Buster); rifle rounds go through
	static bool Stops(Weapon w){return w&&(w is "HDHandgun"||w is "HDSMG"||w is "HDShotgun"||w is "ThunderBuster");}
}

extend class HDBulletActor{
	line squadmidline;
	int squadmidpen;
	bool SquadMidHit(line l){return l&&l==squadmidline;}
}

class SquadTexLex{
	string s;
	int p;
	string tok;
	bool q; //tok was a quoted string
	bool Next(){
		int len=s.length();
		while(p<len){
			int c=s.ByteAt(p);
			if(c<=32){p++;continue;}
			if(c==47&&p+1<len&&s.ByteAt(p+1)==47){while(p<len&&s.ByteAt(p)!=10)p++;continue;}
			if(c==47&&p+1<len&&s.ByteAt(p+1)==42){p+=2;while(p+1<len&&!(s.ByteAt(p)==42&&s.ByteAt(p+1)==47))p++;p+=2;continue;}
			break;
		}
		if(p>=len)return false;
		int c=s.ByteAt(p);
		q=false;
		if(c==34){
			int e=p+1;
			while(e<len&&s.ByteAt(e)!=34)e++;
			tok=s.Mid(p+1,e-p-1);p=e+1;q=true;
			return true;
		}
		if(c==44||c==123||c==125){tok=s.Mid(p,1);p++;return true;}
		int e=p;
		while(e<len){
			int d=s.ByteAt(e);
			if(d<=32||d==44||d==123||d==125||d==34)break;
			if(d==47&&e+1<len&&(s.ByteAt(e+1)==47||s.ByteAt(e+1)==42))break;
			e++;
		}
		tok=s.Mid(p,e-p);p=e;
		return true;
	}
	bool Peek(string t){
		int op=p;string ot=tok;bool oq=q;
		bool r=Next()&&!q&&tok==t;
		p=op;tok=ot;q=oq;
		return r;
	}
	void SkipBlock(){
		int d=1;
		while(d>0&&Next()){if(!q&&tok=="{")d++;else if(!q&&tok=="}")d--;}
	}
}

// ---- PNG reader for the masks: only works out which pixels are drawn (alpha at least half) ----
class SquadHuff{
	array<int> cnt,sym;
}

class SquadPNG{
	array<uint8> zin; //zlib data (all IDAT chunks)
	int zp,bb,bc; //read position, bit buffer, bits in it
	bool bad;
	array<uint8> raw; //inflated rows
	int rn;
	array<int> lens;
	SquadHuff hl,hd,hc;

	static const int LBASE[]={3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258};
	static const int LEXT[]={0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0};
	static const int DBASE[]={1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577};
	static const int DEXT[]={0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13};
	static const int CLORD[]={16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15};
	static const int A7X[]={0,4,0,2,0,1,0};
	static const int A7Y[]={0,0,4,0,2,0,1};
	static const int A7DX[]={8,8,4,4,2,2,1};
	static const int A7DY[]={8,8,8,4,4,2,2};

	static int BE32(string s,int o){return (s.ByteAt(o)<<24)|(s.ByteAt(o+1)<<16)|(s.ByteAt(o+2)<<8)|s.ByteAt(o+3);}

	//grAb chunk: the picture's own offsets
	static int, int Grab(string s){
		int o=8,len=s.length();
		while(o+12<=len){
			int cl=BE32(s,o);
			if(cl<0||o+12+cl>len)break;
			if(s.Mid(o+4,4)=="grAb"&&cl>=8)return BE32(s,o+8),BE32(s,o+12);
			if(s.Mid(o+4,4)=="IDAT")break;
			o+=12+cl;
		}
		return 0,0;
	}

	static bool Draw(SquadMidMask m,string s,int ox,int oy){
		let d=new("SquadPNG");
		return d.Run(m,s,ox,oy);
	}

	int Bits(int n){
		while(bc<n){
			if(zp>=zin.size()){bad=true;return 0;}
			bb|=zin[zp]<<bc;
			zp++;bc+=8;
		}
		int v=bb&((1<<n)-1);
		bb>>=n;bc-=n;
		return v;
	}

	//canonical Huffman code from lens[off..off+n); false = over-full code
	bool Build(SquadHuff hf,int off,int n){
		hf.cnt.resize(16);
		for(int i=0;i<16;i++)hf.cnt[i]=0;
		for(int i=0;i<n;i++)hf.cnt[lens[off+i]]++;
		int left=1;
		for(int i=1;i<16;i++){left<<=1;left-=hf.cnt[i];if(left<0)return false;}
		int offs[16];
		offs[1]=0;
		for(int i=1;i<15;i++)offs[i+1]=offs[i]+hf.cnt[i];
		hf.sym.resize(n);
		for(int i=0;i<n;i++){int l=lens[off+i];if(l){hf.sym[offs[l]]=i;offs[l]++;}}
		return true;
	}

	int Decode(SquadHuff hf){
		int code=0,first=0,index=0;
		for(int l=1;l<16;l++){
			if(!bc){
				if(zp>=zin.size()){bad=true;return -1;}
				bb=zin[zp];zp++;bc=8;
			}
			code|=bb&1;bb>>=1;bc--;
			int c=hf.cnt[l];
			if(code-c<first)return hf.sym[index+code-first];
			index+=c;first+=c;first<<=1;code<<=1;
		}
		bad=true;
		return -1;
	}

	//inflates zin (zlib) into raw; must give exactly expect bytes
	bool Inflate(int expect){
		raw.resize(expect);
		rn=0;zp=2;bb=0;bc=0;
		hl=new("SquadHuff");hd=new("SquadHuff");hc=new("SquadHuff");
		lens.resize(320);
		int last=0;
		while(!last&&!bad){
			last=Bits(1);
			int btype=Bits(2);
			if(bad)return false;
			if(btype==0){
				bb=0;bc=0; //to the byte boundary
				if(zp+4>zin.size())return false;
				int n=zin[zp]|(zin[zp+1]<<8);
				if((n^(zin[zp+2]|(zin[zp+3]<<8)))!=0xFFFF)return false;
				zp+=4;
				if(zp+n>zin.size()||rn+n>expect)return false;
				for(int i=0;i<n;i++){raw[rn]=zin[zp];rn++;zp++;}
				continue;
			}
			if(btype==1){
				for(int i=0;i<288;i++)lens[i]=i<144?8:i<256?9:i<280?7:8;
				for(int i=0;i<30;i++)lens[288+i]=5;
				Build(hl,0,288);Build(hd,288,30);
			}else if(btype==2){
				int nlit=Bits(5)+257,ndist=Bits(5)+1,ncl=Bits(4)+4;
				if(nlit>286||ndist>30)return false;
				for(int i=0;i<19;i++)lens[i]=0;
				for(int i=0;i<ncl;i++)lens[CLORD[i]]=Bits(3);
				if(bad||!Build(hc,0,19))return false;
				array<int> ll;
				ll.resize(nlit+ndist);
				int i=0;
				while(i<nlit+ndist){
					int sy=Decode(hc);
					if(sy<0)return false;
					if(sy<16){ll[i]=sy;i++;continue;}
					int rep,val=0;
					if(sy==16){if(!i)return false;val=ll[i-1];rep=3+Bits(2);}
					else if(sy==17)rep=3+Bits(3);
					else rep=11+Bits(7);
					if(bad||i+rep>nlit+ndist)return false;
					for(int k=0;k<rep;k++){ll[i]=val;i++;}
				}
				if(!ll[256])return false; //no end-of-block code
				for(int k=0;k<nlit+ndist;k++)lens[k]=ll[k];
				if(!Build(hl,0,nlit)||!Build(hd,nlit,ndist))return false;
			}else return false;
			while(true){
				int sy=Decode(hl);
				if(sy<0)return false;
				if(sy<256){
					if(rn>=expect)return false;
					raw[rn]=sy;rn++;
					continue;
				}
				if(sy==256)break;
				sy-=257;
				if(sy>=29)return false;
				int n=LBASE[sy]+Bits(LEXT[sy]);
				int ds=Decode(hd);
				if(ds<0||ds>=30)return false;
				int dist=DBASE[ds]+Bits(DEXT[ds]);
				if(bad||dist>rn||rn+n>expect)return false;
				for(int k=0;k<n;k++){raw[rn]=raw[rn-dist];rn++;}
			}
		}
		return !bad&&rn==expect;
	}

	bool Run(SquadMidMask m,string s,int ox,int oy){
		int len=s.length();
		static const int SIG[]={137,80,78,71,13,10,26,10};
		if(len<8)return false;
		for(int i=0;i<8;i++)if(s.ByteAt(i)!=SIG[i])return false;
		int w=0,h=0,depth=0,ctype=-1,ilace=0;
		array<int> trn;
		int k0=-1,k1=-1,k2=-1;
		int o=8;
		while(o+12<=len){
			int cl=BE32(s,o);
			if(cl<0||o+12+cl>len)return false;
			string ty=s.Mid(o+4,4);
			int dp=o+8;
			if(ty=="IHDR"&&cl>=13){
				w=BE32(s,dp);h=BE32(s,dp+4);
				depth=s.ByteAt(dp+8);ctype=s.ByteAt(dp+9);ilace=s.ByteAt(dp+12);
				if(s.ByteAt(dp+10)||s.ByteAt(dp+11)||ilace>1)return false;
			}else if(ty=="tRNS"){
				if(ctype==3)for(int i=0;i<cl;i++)trn.push(s.ByteAt(dp+i));
				else if(ctype==0&&cl>=2)k0=(s.ByteAt(dp)<<8)|s.ByteAt(dp+1);
				else if(ctype==2&&cl>=6){
					k0=(s.ByteAt(dp)<<8)|s.ByteAt(dp+1);
					k1=(s.ByteAt(dp+2)<<8)|s.ByteAt(dp+3);
					k2=(s.ByteAt(dp+4)<<8)|s.ByteAt(dp+5);
				}
			}else if(ty=="IDAT"){
				for(int i=0;i<cl;i++)zin.push(s.ByteAt(dp+i));
			}else if(ty=="IEND")break;
			o+=12+cl;
		}
		if(w<1||h<1||w>65535||h>65535||w*h>4194304)return false;
		int ch;
		switch(ctype){
			case 0:ch=1;if(depth!=1&&depth!=2&&depth!=4&&depth!=8&&depth!=16)return false;break;
			case 3:ch=1;if(depth!=1&&depth!=2&&depth!=4&&depth!=8)return false;break;
			case 2:ch=3;if(depth!=8&&depth!=16)return false;break;
			case 4:ch=2;if(depth!=8&&depth!=16)return false;break;
			case 6:ch=4;if(depth!=8&&depth!=16)return false;break;
			default:return false;
		}
		//no transparency at all: every pixel is drawn
		if(ctype<4&&k0<0&&!trn.size()){
			for(int y=0;y<h;y++){
				int ty=oy+y;
				if(ty<0||ty>=m.h)continue;
				for(int x=0;x<w;x++){int tx=ox+x;if(tx>=0&&tx<m.w)m.px[ty*m.w+tx]=1;}
			}
			return true;
		}
		if(zin.size()<2||(zin[0]&15)!=8||((zin[0]<<8)|zin[1])%31!=0||(zin[1]&32)!=0)return false;
		int bpp=ch*depth;
		int fb=max(1,bpp/8);
		int np=ilace?7:1;
		int expect=0;
		for(int pa=0;pa<np;pa++){
			int pw=ilace?(w-A7X[pa]+A7DX[pa]-1)/A7DX[pa]:w;
			int ph=ilace?(h-A7Y[pa]+A7DY[pa]-1)/A7DY[pa]:h;
			if(pw>0&&ph>0)expect+=ph*(1+(pw*bpp+7)/8);
		}
		if(!Inflate(expect))return false;
		int p=0;
		int dmask=(1<<depth)-1;
		for(int pa=0;pa<np;pa++){
			int xs=0,ys=0,dx=1,dy=1;
			if(ilace){xs=A7X[pa];ys=A7Y[pa];dx=A7DX[pa];dy=A7DY[pa];}
			int pw=(w-xs+dx-1)/dx,ph=(h-ys+dy-1)/dy;
			if(pw<1||ph<1)continue;
			int rb=(pw*bpp+7)/8;
			for(int y=0;y<ph;y++){
				int ft=raw[p];
				int rs=p+1,ps=rs-rb-1; //this row, previous row
				if(ft>4)return false;
				if(ft)for(int i=0;i<rb;i++){
					int a=i>=fb?raw[rs+i-fb]:0;
					int b=y?raw[ps+i]:0;
					int v;
					if(ft==1)v=a;
					else if(ft==2)v=b;
					else if(ft==3)v=(a+b)>>1;
					else{
						int c=(y&&i>=fb)?raw[ps+i-fb]:0;
						int pp=a+b-c;
						int pa2=abs(pp-a),pb=abs(pp-b),pc=abs(pp-c);
						v=(pa2<=pb&&pa2<=pc)?a:pb<=pc?b:c;
					}
					raw[rs+i]=(raw[rs+i]+v)&255;
				}
				int ty=oy+ys+y*dy;
				if(ty>=0&&ty<m.h)for(int x=0;x<pw;x++){
					int tx=ox+xs+x*dx;
					if(tx<0||tx>=m.w)continue;
					int al;
					if(depth<8){
						int bp=x*depth;
						int v=(raw[rs+(bp>>3)]>>(8-depth-(bp&7)))&dmask;
						al=ctype==3?(v<trn.size()?trn[v]:255):(v==k0?0:255);
					}else if(depth==8){
						int q=rs+x*ch;
						if(ctype==6)al=raw[q+3];
						else if(ctype==4)al=raw[q+1];
						else if(ctype==3)al=raw[q]<trn.size()?trn[raw[q]]:255;
						else if(ctype==0)al=raw[q]==k0?0:255;
						else al=(raw[q]==k0&&raw[q+1]==k1&&raw[q+2]==k2)?0:255;
					}else{
						int q=rs+x*ch*2;
						if(ctype==6)al=raw[q+6];
						else if(ctype==4)al=raw[q+2];
						else if(ctype==0)al=((raw[q]<<8)|raw[q+1])==k0?0:255;
						else al=(((raw[q]<<8)|raw[q+1])==k0&&((raw[q+2]<<8)|raw[q+3])==k1&&((raw[q+4]<<8)|raw[q+5])==k2)?0:255;
					}
					if(al>=128)m.px[ty*m.w+tx]=1;
				}
				p+=rb+1;
			}
		}
		return true;
	}
}
