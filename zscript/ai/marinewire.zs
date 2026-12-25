// Squad Tactics: marines set tripwires the way you do (sqai_tripwire). HD's own GumAndString on one wall, a walk across
// with the string, HD's TrippingFrag on the other wall, one frag used: you see the string, walk carefully past it or deal
// with the frag as with your own wires. Only across a gap under WIRE_W wall to wall (doorway, narrow corridor).
// When: running away from you through a narrow spot (you 8 m+ behind, out of its sight 2 s+; hurt or panicked, or falling back
// shaken/broken: a door within sqai_tripdoorr first, wired on its far side), after shutting a door behind it (its own side), or
// waiting in cover (on the way you would come in). Needs you seen in the last 20 s but not now and a frag left (no frags: a tear
// gas can, HD's tripwire with the can on the wall); sqai_tripset in 10 (+ sqai_mrtripadd2/3 shaken/broken) per chance,
// sqai_tripmax set at once. Seeing you stops it.
// Knowing a wire: its setter knows it; any other marine (either side) rolls once each time it comes into view (string or frag
// within sqai_tripsee m, clear line): sqai_tripmiss in 10 misses it. Marines that know it: SquadWireBlock posts along it stop
// them, routes take a hop over it (jumping marines, headroom) or go round, chasing marines hop it, no stand spot within
// sqai_tripclear m of its frag (gas: the cloud size) with a clear line, standing there = steps out. The rest trip it.
extend class HDMobBase{
	const WIRE_W=144; //widest gap, wall to wall
	const WIRE_Z=12; //string height above the floor (a careful player gets past under 24)
	const WIRE_PRESS=20; //tics facing the wall before the gum / frag goes on
	const WIRE_WALK=TICRATE*3; //longest walk to a wall spot
	const WIRE_RUNGAP=8*HDCONST_ONEMETRE; //running away: you at least this far behind
	const WIRE_RUNHID=TICRATE*2; //running away: you out of its sight this long
	int squadwph; //0 none, 1 to the first wall, 2 gum going on, 3 across with the string, 4 frag going on
	int squadwend; //last end: 1 set, 2 saw you, 3 string broken, 4 stuck, 5 interrupted
	int squadwt0,squadwchk,squadwseen,squadwcovat,squadwrunat;
	vector2 squadwpa,squadwpb,squadwsa,squadwsb,squadwcovpos,squadwrunpos,squadwfwd;double squadwz;
	bool squadwgas; //this wire gets the tear gas can (no frags left)
	vector2 squadwout,squadwstpos;int squadwstat; //stepping clear of a known frag (squadwph 10): to there; standing-still check
	SquadWire squadwhopw;int squadwhopt; //hopping that wire till then (its posts let it through)
	Actor squadwgum;
	int squadwdln,squadwdtil,squadwdtry;vector2 squadwddest;double squadwdlen; //door run (wounded/panic flee): door line+1, plan good till, last roll; spot past it, walk to it
	const WIRE_DOORPAST=3*HDCONST_ONEMETRE; //door run: stops this far past the door
	virtual bool SquadWireBusy(){return true;} //another plan has its hands or legs (SquadCover)
	virtual bool SquadWireCover(){return false;} //waiting at cover (SquadCover)
	virtual int SquadWireFrags(){return 0;}
	virtual bool SquadWireTakeFrag(){return false;}
	virtual int SquadWireGasCans(){return 0;}
	virtual bool SquadWireTakeGas(){return false;}
	virtual bool SquadCanHop(){return false;} //same rule as its gap jumps (SquadGap)
	virtual void SquadWireMoved(vector2 v){} //stepped clear of a frag: its cover spot moves with it (SquadCover)
	virtual bool SquadWireFlying(){return true;} //mid gap jump or on a ladder (SquadCover)
	virtual void SquadWireLand(){} //hop under way: no slide on landing (SquadCover)
	static int SquadWireCount(){
		int n=0;let it=ThinkerIterator.Create("SquadWire",SquadWire.STATNUM);
		while(it.Next())n++;
		return n;
	}
	double SquadWireChance(){return sqai_tripset+SquadMoodV(0,"sqai_mrtripadd");} //shaken/broken add sqai_mrtripadd2/3
	bool SquadWireGate(){
		return sqai_tripwire&&health>0&&SquadTeammate()&&SquadBustPl(target)&&target.health>0&&!SquadIsDown(self)&&!squadbustph
			&&!SquadWireBusy()&&(SquadWireFrags()>0||SquadWireGasCans()>0)&&squadwseen&&level.time-squadwseen<=TICRATE*20&&SquadWireCount()<sqai_tripmax;
	}
	//every tic from SquadRushHandler's marine loop
	void SquadWireTick(){
		if(squadwph){SquadWireStep();return;}
		if(level.time<squadwchk||health<1)return;
		squadwchk=level.time+4;
		if(level.Vec2Diff(squadwstpos,pos.xy).length()>8){squadwstpos=pos.xy;squadwstat=level.time;}
		else if(level.time-squadwstat>=TICRATE&&SquadWireStepOut())return;
		if(!sqai_tripwire||!SquadBustPl(target))return;
		if(checksight(target)){squadwseen=level.time;return;}
		if(!SquadWireGate())return;
		if(SquadAwayRun())SquadWireRun();
		else if(SquadWireCover())SquadWireInCover();
	}
	//running away: the narrow spot it stands in, the string just behind it
	void SquadWireRun(){
		if(squadwdln&&level.time<squadwdtil)return; //heading for a door to wire: no narrow spot before it
		if(distance2d(target)<WIRE_RUNGAP||level.time-squadwseen<WIRE_RUNHID)return; //too close behind: keeps running, next narrow spot gets the chance
		vector2 d=vel.xy;
		if(d.length()<1)return;
		d=d.unit();
		if(level.time-squadwrunat<TICRATE*10&&level.Vec2Diff(squadwrunpos,pos.xy).length()<4*HDCONST_ONEMETRE)return; //same passage as its last chance
		if(!SquadWirePick(pos.xy-d*(radius+4),d,(-d.y,d.x),true))return;
		squadwrunat=level.time;squadwrunpos=pos.xy;
		if(!SquadAI.Roll(SquadWireChance()))return;
		SquadWireStart(1);
	}
	//waiting in cover: the first narrow spot on the straight way toward where it last knew you, 1.5-8 m out
	void SquadWireInCover(){
		if(level.time-squadwcovat<TICRATE*30&&level.Vec2Diff(squadwcovpos,pos.xy).length()<2*HDCONST_ONEMETRE)return; //one roll per cover spot
		if(!SquadAI.Known(lasttargetpos))return;
		squadwcovat=level.time;squadwcovpos=pos.xy;
		if(!SquadAI.Roll(SquadWireChance()))return;
		let h=SquadRouteHandler.Get();if(!h||!h.done)return;
		vector2 dv=level.Vec2Diff(pos.xy,lasttargetpos.xy);double l=dv.length();if(l<2*HDCONST_ONEMETRE)return;
		dv/=l;
		for(double k=1.5*HDCONST_ONEMETRE;k<=min(8*HDCONST_ONEMETRE,l-HDCONST_ONEMETRE);k+=16){
			vector2 c=pos.xy+dv*k;
			if(h.Walk(-1,-1,pos.xy,c,radius,true)<0)return; //the way bends: nothing straight ahead
			if(SquadWirePick(c,-dv,(-dv.y,dv.x),true)&&!SquadWireOpen(squadwpb,pos,SquadWireClearM(SquadWireFrags()<1))){SquadWireStart(3);return;} //its own cover spot clear of the frag
		}
	}
	//after shutting a door (SquadDoorShut): its own side, just in front of the door line
	void SquadWireDoor(Line ln){
		bool plan=squadwdln==ln.Index()+1&&level.time<squadwdtil; //the door it ran to for this: rolled already
		if(plan)squadwdln=0;
		if(!SquadBustPl(target)||checksight(target)||!SquadWireGate()||!plan&&!SquadAI.Roll(SquadWireChance()))return;
		if(level.PointOnLineSide(target.pos.xy,ln)==level.PointOnLineSide(pos.xy,ln))return; //you on its side: no wire
		vector2 nrm=(ln.delta.y,-ln.delta.x).unit(),mid=(ln.v1.p+ln.v2.p)*0.5; //front side: where it stands
		if(level.PointOnLineSide(pos.xy,ln))nrm=-nrm;
		for(int k=16;k<=40;k+=12)if(SquadWirePick(mid+nrm*(k+4),nrm,ln.delta.unit(),false)){SquadWireStart(2);return;}
	}
	//wounded/panic flee start: a won tripwire roll (one per run) looks for a door within sqai_tripdoorr of walking with you and it
	//on the near side, the way there never close to you; the spot WIRE_DOORPAST past it goes to squadwddest
	bool SquadWireDoorPick(actor th,bool fb=false){
		if(squadwdtry&&level.time-squadwdtry<TICRATE*10)return false;
		squadwdtry=level.time;squadwdln=0;
		if(!th||th!=target||sqai_tripdoorr<=0||!SquadBustPl(target)||!SquadWireGate()||!SquadAI.Roll(SquadWireChance()))return false;
		let h=SquadRouteHandler.Get();if(!h||!h.done)return false;
		double maxw=sqai_tripdoorr*HDCONST_ONEMETRE;
		array<int> ps;array<double> ds;
		if(h.Reach(pos.xy,maxw+WIRE_DOORPAST,ps,ds)<0)return false;
		double mydist=distance2d(th),best=1e9;int bl=-1;vector2 bv;vector3 p0=pos;
		for(int i=0;i<level.lines.size();i++){
			Line ln=level.lines[i];
			if(!ln.backsector||ln.backsector==ln.frontsector||!SquadDoorShut.Kind(ln))continue; //door sector behind, the room past it in front
			vector2 mid=(ln.v1.p+ln.v2.p)*0.5;
			if(level.Vec2Diff(pos.xy,mid).length()>maxw)continue;
			if(!level.PointOnLineSide(th.pos.xy,ln)||!level.PointOnLineSide(pos.xy,ln))continue; //you and it on the near side
			if(!SquadDoorShut.Reopens(ln.backsector,ln))continue;
			vector2 v=mid+(ln.delta.y,-ln.delta.x).unit()*WIRE_DOORPAST;
			int p=h.PatchAt(v.x,v.y),k=p>=0?ps.Find(p):ps.size();
			if(k>=ps.size()){ //a shut door stops the search (it opens on the walk itself): nearest reached patch just in front of it, then straight through
				p=-1;double bd=1e9;
				for(int j=0;j<ps.size();j++){
					vector2 q=(h.px[ps[j]],h.py[ps[j]]);
					if(!level.PointOnLineSide(q,ln)||level.PointInSector(q)==ln.backsector||level.Vec2Diff(q,mid).length()>3*HDCONST_ONEMETRE)continue;
					double dd=ds[j]+level.Vec2Diff(q,v).length();if(dd<bd){bd=dd;p=ps[j];k=j;}
				}
				if(p<0)continue;
			}
			double d=ds[k]+level.Vec2Diff((h.px[p],h.py[p]),v).length();
			if(d>maxw+WIRE_DOORPAST||d>=best||h.ReachNear(p,th.pos.xy,mydist*0.7))continue; //never past you
			setxyz((v,level.PointInSector(v).floorplane.ZAtPoint(v)));bool fits=TestMobjLocation();setxyz(p0);
			if(!fits||SquadCrushSpot(v))continue;
			best=d;bl=i;bv=v;
		}
		if(bl<0){SquadAILog.Mob(self,fb?"fall back: no door to wire":"running away: no door to wire");return false;}
		squadwdln=bl+1;squadwddest=bv;squadwdlen=best;squadwdtil=level.time+TICRATE*20;
		SquadAILog.Mob(self,String.Format("%s: heads for the door %.0f m off to wire it",fb?"fall back":"running away",best/HDCONST_ONEMETRE));
		return true;
	}
	//string through c across u (tried turned 20/40 degrees either way when turn): fwd = its own side. Sets the wall points and stand spots
	bool SquadWirePick(vector2 c,vector2 fwd,vector2 u,bool turn){
		let h=SquadRouteHandler.Get();if(!h||!h.done)return false;
		let wi=ThinkerIterator.Create("SquadWire",SquadWire.STATNUM);SquadWire w;
		while(w=SquadWire(wi.Next()))if(w.gum&&level.Vec2Diff(w.gum.pos.xy,c).length()<WIRE_W+64)return false; //a wire there already
		Sector s=level.PointInSector(c);double fz=s.floorplane.ZAtPoint(c);
		if(s.ceilingplane.ZAtPoint(c)-fz<HDCONST_ONEMETRE)return false;
		double best=1e9;vector2 ba,bb,bu;
		for(int i=0;i<(turn?5:1);i++){
			vector2 uu=Actor.RotateVector(u,((i+1)/2)*(i%2?20.:-20.));
			double da=SquadWireRay(c,fz+WIRE_Z,uu),db=SquadWireRay(c,fz+WIRE_Z,-uu);
			if(da<0||db<0||da+db>=best)continue;
			best=da+db;ba=c+uu*da;bb=c-uu*db;bu=uu;
		}
		if(best>WIRE_W||best<2*radius+12)return false;
		vector2 f=(bu.y,-bu.x);if((f dot fwd)<0)f=-f;
		vector2 sa=ba-bu*(radius+4)+f*(radius+12),sb=bb+bu*(radius+4)+f*(radius+12);
		if(level.Vec2Diff(pos.xy,sb).length()<level.Vec2Diff(pos.xy,sa).length()){vector2 t=sa;sa=sb;sb=t;t=ba;ba=bb;bb=t;} //nearer wall first
		if(SquadCrushSpot(sa)||SquadCrushSpot(sb)||h.Walk(-1,-1,pos.xy,sa,radius,true)<0||h.Walk(-1,-1,sa,sb,radius,true)<0)return false;
		squadwpa=ba;squadwpb=bb;squadwsa=sa;squadwsb=sb;squadwz=fz+WIRE_Z;squadwfwd=f;
		return true;
	}
	static double SquadWireRay(vector2 c,double z,vector2 u){
		let t=new("SquadWireTracer");
		if(!t.Trace((c,z),level.PointInSector(c),(u,0),WIRE_W,0,ignoreAllActors:true)||t.results.HitType!=TRACE_HitWall)return -1;
		if(t.results.HitLine.sidedef[1])return -1; //only a solid wall, never a step or ledge face with a floor or ceiling past it
		return t.results.Distance;
	}
	bool SquadWireStart(int kind){
		string ks=kind==1?"running away":kind==2?"behind the door it shut":"from cover";
		squadwgas=SquadWireFrags()<1; //frags first, the can only with none left
		if(squadwgas){
			string why=SquadWireGasSkip();
			if(why!=""){SquadAILog.Mob(self,String.Format("tripwire: no tear gas wire (%s): %s",ks,why));return false;}
		}
		squadwph=1;squadwt0=level.time;squadwgum=null;
		SquadAILog.Mob(self,String.Format("tripwire: sets one%s (%s), %.1f m across",squadwgas?" with tear gas":"",ks,(squadwpa-squadwpb).length()/HDCONST_ONEMETRE));
		return true;
	}
	//tear gas wire, the usual marine gas rules: no teammate within 15 m of the can on the far side (where you come from) or in the strip
	//the wind carries it along, no gas there already. Its own side counts as gone: it walks off
	string SquadWireGasSkip(){
		double m=HDCONST_ONEMETRE,len=max(4.,sqai_gassize)*m*1.3;
		vector3 spot=(squadwpb,squadwz);
		if(SquadGas.CloudAt(spot+(0,0,m))||SquadGas.CloudAt(((squadwpa+squadwpb)*0.5,squadwz+m)))return "tear gas there already";
		let gh=SquadGasHandler.Get();if(gh&&gh.Pending(spot.xy,6*m))return "tear gas there already";
		let sh=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		vector2 wd=AngleToVector(sh?sh.windang:0),wp=(wd.y,-wd.x);
		double wup=sqai_smokeold?3*m:max(3*m,len*SquadSmokeCloud.UPWIND);if(!sqai_smokeold)len*=1.-SquadSmokeCloud.UPWIND; //the gas spreads both ways
		let it=BlockThingsIterator.CreateFromPos(spot.x,spot.y,spot.z,0,max(15*m,max(len,wup)+5*m),false);
		while(it.Next()){
			let a=it.thing;
			if(a==self||a==target||a.health<1||!(a.bismonster&&a.bshootable&&a.bfriendly==bfriendly||bfriendly&&a.player)||!SquadGas.Breathes(a))continue;
			vector2 o=level.Vec2Diff(spot.xy,a.pos.xy);
			if(o.length()<15*m&&(o dot squadwfwd)<0)return "a teammate is within 15 m on the far side";
			double u=o dot wd,s=abs(o dot wp);
			if(u>-wup&&u<len&&s<4*m+abs(u)*0.15)return "the wind would carry it onto a teammate";
		}
		return "";
	}
	//---- knowing a wire (SquadWire.See), keeping clear of its frag, hopping it ----
	static double SquadWireClearM(bool gas){return (gas?max(4.,sqai_gassize):sqai_tripclear)*HDCONST_ONEMETRE;}
	//frag at f within d of spot with a clear line (a wall between counts as safe)
	static bool SquadWireOpen(vector2 f,vector3 spot,double d){
		if(d<=0)return false;
		Sector fs=level.PointInSector(f);vector3 a=(f,fs.floorplane.ZAtPoint(f)+WIRE_Z+4),b=spot+(0,0,32);
		vector3 dd=level.Vec3Diff(a,b);double l=dd.length();
		if(dd.xy.length()>=d||abs(dd.z)>d)return false;
		if(l<1)return true;
		let t=new("SquadWireTracer");
		return !t.Trace(a,fs,dd/l,l,0,ignoreAllActors:true)||t.results.Distance>=l-2;
	}
	//a spot it shouldn't stand or wait at: too near a frag/can it knows about
	bool SquadSpotBad(vector3 spot){return SquadCrushSpot(spot.xy)||SquadWireAvoid(spot);} //never picks this place to stop at: under a crusher or near a tripwire frag it knows
	bool SquadWireAvoid(vector3 spot){
		if(!sqai_tripwire||sqai_tripclear<=0&&!sqai_gas)return false;
		let it=ThinkerIterator.Create("SquadWire",SquadWire.STATNUM);SquadWire w;
		while(w=SquadWire(it.Next()))if(w.Live()&&w.Knows(self)&&SquadWireOpen(w.gum.tracer.pos.xy,spot,SquadWireClearM(w.gas)))return true;
		return false;
	}
	//standing still 1 s+ too near a known frag: walks out (squadwph 10), the nearest spot clear of every known one
	bool SquadWireStepOut(){
		if(squadwph||pos.z>floorz+1||!SquadWireMon()&&(SquadWireBusy()||SquadRtBusy()||SquadRwActive())||!SquadWireAvoid(pos))return false;
		let h=SquadRouteHandler.Get();if(!h||!h.done)return false;
		double best=1e9;vector2 bv;vector3 p0=pos;double a0=frandom(0,22.5);
		for(int i=0;i<16;i++){
			vector2 dir=AngleToVector(a0+i*22.5,1);
			for(double k=HDCONST_ONEMETRE;k<=max(sqai_tripclear,sqai_gas?max(4.,sqai_gassize):0)*HDCONST_ONEMETRE+2*HDCONST_ONEMETRE&&k<best;k+=radius*2){
				vector2 v=pos.xy+dir*k;
				if(h.Walk(-1,-1,pos.xy,v,radius,true)<0)break;
				vector3 sv=(v,level.PointInSector(v).floorplane.ZAtPoint(v));
				if(SquadSpotBad(sv))continue;
				setxyz(sv);bool fits=TestMobjLocation();setxyz(p0);
				if(!fits)continue;
				best=k;bv=v;
				vector2 v2=pos.xy+dir*(k+24); //a little past the edge: the walk stops a few units short
				if(h.Walk(-1,-1,pos.xy,v2,radius,true)>=0){setxyz((v2,level.PointInSector(v2).floorplane.ZAtPoint(v2)));if(TestMobjLocation())bv=v2;setxyz(p0);}
				break;
			}
		}
		squadwstat=level.time+TICRATE*2; //no new look for 2 s
		if(best>=1e9){SquadAILog.Mob(self,"tripwire: too near a frag it knows, no clear spot");return false;}
		squadwout=bv;squadwph=10;squadwt0=level.time;
		SquadWireMoved(bv);
		SquadAILog.Mob(self,String.Format("tripwire: steps %.1f m clear of a frag it knows",best/HDCONST_ONEMETRE));
		return true;
	}
	//hop over wire w it knows, heading dir: a short jump that keeps its feet over the string the whole way, landing past it
	bool SquadWireHop(SquadWire w,vector2 dir){
		if(!w||!w.posted||!w.Live()||!SquadCanHop()||pos.z>floorz+1||level.time<squadwhopt||squadwph||SquadWireFlying()||SquadRtBusy())return false;
		vector2 a=w.a,b=w.b,ab=b-a;double len=ab.length();if(len<1)return false;
		vector2 u=ab/len,n=(-u.y,u.x),rel=level.Vec2Diff(a,pos.xy);
		double s=rel dot n,along=rel dot u;
		if(s>0){n=-n;s=-s;}
		double dd=-s; //its centre to the string
		if(along<-radius||along>len+radius||(dir dot n)<0.2||dd>radius+WIRE_HOPFAR)return false; //not heading across it, or still far off
		double top=max(w.gum.pos.z,w.gum.tracer.pos.z+4)+3-floorz; //string's top above its feet
		vector2 xp=pos.xy+n*dd;
		double room=min(level.PointInSector(xp).ceilingplane.ZAtPoint(xp),ceilingz)-floorz;
		double g=max(GetGravity(),0.1);
		for(double pk0=top+4;pk0<=top+28;pk0+=3){ //lowest hop first (headroom: WIRE_HOPUP)
			double vz=sqrt(2*g*pk0);
			int tup=-1,tdn=-1,tland=-1;double z=0,v=vz,peak=0;
			for(int t=1;t<80;t++){
				z+=v;v-=g;peak=max(peak,z);
				if(tup<0&&z>top)tup=t;
				if(tup>=0&&z>top)tdn=t;
				if(z<=0){tland=t;break;}
			}
			if(tup<0||tland<0||peak+height>room)continue;
			double lo=(dd+radius+2)/tdn,hi=(dd-radius-1)/tup;
			if(lo>hi)continue;
			double vh=min((lo+hi)*0.5,12.);
			vector2 land=pos.xy+n*vh*tland;
			if(SquadRouteHandler.PtSeg(w.gum.pos.xy,pos.xy,land)<radius+WIRE_POSTGAP||SquadRouteHandler.PtSeg(w.gum.tracer.pos.xy,pos.xy,land)<radius+WIRE_POSTGAP)return false; //would come down on a post (landing on the frag sets it off): goes round
			let h=SquadRouteHandler.Get();
			if(h&&h.done&&h.Walk(-1,-1,pos.xy,land,radius,true)<0)continue;
			vector3 p0=pos;setxyz((land,level.PointInSector(land).floorplane.ZAtPoint(land)));bool fits=TestMobjLocation()&&abs(pos.z-p0.z)<=maxstepheight;setxyz(p0);
			if(!fits)continue;
			vel=(n*vh,vz);angle=VectorAngle(n.x,n.y);
			squadwhopw=w;squadwhopt=level.time+tland+6;
			SquadWireLand();
			SquadAILog.Mob(self,String.Format("tripwire: hops one (%.1f m up)",peak/HDCONST_ONEMETRE));
			return true;
		}
		return false;
	}
	const WIRE_POSTGAP=10; //its edge keeps this far off the gum and the frag the whole hop
	const WIRE_HOPFAR=40; //takes off with its edge at most this far from the string
	//HD's chase walked into the posts of a wire it knows (WIRE_BUMP patch on mob_ai.zs): hops it instead of turning away; still too
	//far off for the hop = keeps going straight at it
	int SquadWireBump(actor b,vector2 vecto){ //0 blocked, 1 keeps going, 2 hopping (the chase stops for this tic)
		let wb=SquadWireBlock(b);
		if(wb&&wb.w&&SquadWireMon())SquadWireStuck(wb.w);
		if(!wb||!wb.w||!wb.w.posted||vecto==(0,0)||!SquadCanHop()||!wb.w.Knows(self))return 0;
		vector2 u=vecto.unit();
		if(SquadWireHop(wb.w,u))return 2;
		vector2 d=wb.w.b-wb.w.a;double l=d.length();if(l<1)return 0;d/=l;
		return abs(level.Vec2Diff(wb.w.a,pos.xy) dot (-d.y,d.x))>radius+WIRE_HOPFAR&&SquadRouteHandler.WireRoom(wb.w)>=height+SquadRouteHandler.WIRE_HOPUP?1:0;
	}
	//---- other monsters (sqai_tripmonsters): every live HD monster but marines notices wires (SquadWire.See), the posts stop it, it steps
	//clear of a known frag in its chase (HAZ_CHASE hook on mob_ai.zs -> SquadMonHaz), never hops; flyers never notice or trip one, Babuins never notice one (too dumb) and trip it ----
	bool SquadWireFlyer(){return bnogravity||bfloat;}
	bool SquadWireMon(){return !(self is "Babuin")&&sqai_tripmonsters&&sqai_tripwire&&health>0&&bismonster&&!player&&!SquadTeammate()&&!SquadWireFlyer();}
	SquadWire squadwstkw;int squadwstk0,squadwstkl,squadmwfail; //bumping that wire's posts since / last bump; failed steps on its own walk
	//posts in its way again and again for 5 s (no other way round for it): forgets the wire, walks through and trips it
	void SquadWireStuck(SquadWire w){
		if(squadwstkw!=w||level.time-squadwstkl>TICRATE*8){squadwstkw=w;squadwstk0=level.time;if(w.Knows(self))SquadAILog.Mob(self,"tripwire: a wire it knows blocks its way, turns away");} //8 s: a step clear of its frag and the walk back in between still counts
		squadwstkl=level.time;
		if(level.time-squadwstk0<TICRATE*5||!w.Knows(self)||w.setter==self)return;
		int k=w.known.Find(self);if(k<w.known.size())w.known.Delete(k);
		w.through.Push(self); //never notices this one again
		squadwstkw=null;
		SquadAILog.Mob(self,"tripwire: stuck behind one 5 s, walks through");
	}
	//a step of its own walk toward to at chase pace; true = there (or blocked 5 times running)
	bool SquadMonWalk(vector2 to,double speedmult){
		vector2 d=level.Vec2Diff(pos.xy,to);double l=d.length();
		if(l<4){squadmwfail=0;return true;}
		double a=VectorAngle(d.x,d.y);angle+=clamp(deltaangle(angle,a),-30,30);
		if(TryMove(pos.xy+d/l*min(max(1,speed)*speedmult,l),false))squadmwfail=0;
		else if(++squadmwfail>=5){squadmwfail=0;return true;}
		return false;
	}
	//chase hook: 2 = it walks clear of a known frag (the chase skipped), 0 = its usual chase
	int SquadWireMonChase(double speedmult){
		if(squadwph==10){
			bool late=level.time-squadwt0>WIRE_WALK;
			if(late||SquadMonWalk(squadwout,speedmult)){
				squadwph=0;squadwstpos=pos.xy;squadwstat=level.time;
				SquadAILog.Mob(self,String.Format("tripwire: %s, %.1f m from its spot",late?"walk clear cut short after 3 s":"stepped clear",level.Vec2Diff(pos.xy,squadwout).length()/HDCONST_ONEMETRE));
				return 0;
			}
			return 2;
		}
		if(!SquadWireMon()||level.time<squadwchk)return 0;
		squadwchk=level.time+4;
		if(level.Vec2Diff(squadwstpos,pos.xy).length()>8){squadwstpos=pos.xy;squadwstat=level.time;return 0;}
		if(level.time-squadwstat>=TICRATE&&SquadWireStepOut())return 2;
		return 0;
	}
	//route walker: a wire it knows crossing its next radius+24 units: hops it now (an earlier take-off needs a lower hop)
	bool SquadWireAhead(vector2 dir){
		let it=ThinkerIterator.Create("SquadWire",SquadWire.STATNUM);SquadWire w;
		vector2 e=pos.xy+dir*(radius+24);
		while(w=SquadWire(it.Next()))if(w.posted&&w.Live()&&w.Knows(self)&&SquadRouteHandler.SegT(pos.xy,e,w.a,w.b)>=0)return SquadWireHop(w,dir);
		return false;
	}
	//routes: which wires it knows, whether it may hop them
	void SquadWireRoute(SquadRoute r){r.wside=bfriendly?2:1;r.who=self;r.hop=SquadCanHop();r.hoph=height;}
	void SquadWireStop(int why,string s){
		if(why!=1&&squadwgum)squadwgum.Destroy();
		squadwgum=null;squadwph=0;squadwend=why;vel.xy*=0.5;
		SquadAILog.Mob(self,"tripwire: "..s);
	}
	bool SquadWireWalk(vector2 to){
		vector2 d=level.Vec2Diff(pos.xy,to);double l=d.length();
		if(l<4){vel.xy=(0,0);return true;}
		vel.xy=d/l*min(max(speed,1)*0.29,l*0.3);
		angle+=clamp(deltaangle(angle,VectorAngle(d.x,d.y)),-20,20);
		return false;
	}
	bool SquadWireFace(vector2 at){vel.xy=(0,0);double a=VectorAngle(at.x-pos.x,at.y-pos.y);angle+=clamp(deltaangle(angle,a),-20,20);return abs(deltaangle(angle,a))<5;}
	void SquadWireStep(){
		if(squadwph==10){ //stepping clear of a frag
			if(health<1||SquadIsDown(self)||SquadWireWalk(squadwout)||level.time-squadwt0>WIRE_WALK){squadwph=0;vel.xy*=0.5;squadwstpos=pos.xy;squadwstat=level.time;}
			return;
		}
		if(!sqai_tripwire){SquadWireStop(5,"switched off");return;}
		if(health<1||SquadIsDown(self)||!SquadBustPl(target)||target.health<1||squadbustph){SquadWireStop(5,"interrupted");return;}
		if(checksight(target)){squadwseen=level.time;SquadWireStop(2,"stopped, sees you");return;}
		if(squadwph>=3&&!squadwgum){SquadWireStop(3,"string broken");return;}
		int t=level.time-squadwt0;
		if(squadwph==1){
			if(SquadWireWalk(squadwsa)){squadwph=2;squadwt0=level.time;}
			else if(t>WIRE_WALK)SquadWireStop(4,"stuck on the way to the wall");
		}else if(squadwph==2){
			SquadWireFace(squadwpa);
			if(t<WIRE_PRESS)return;
			vector2 u=(squadwpa-squadwpb).unit();
			let g=GumAndString(spawn("GumAndString",(squadwpa-u*0.6,squadwz),ALLOW_REPLACE));
			if(!g){SquadWireStop(5,"no gum");return;}
			g.target=self;g.master=self;g.angle=VectorAngle(u.x,u.y);
			g.A_StartSound("tripwire/gumsplat",CHAN_BODY);
			squadwgum=g;squadwph=3;squadwt0=level.time;
		}else if(squadwph==3){
			if(SquadWireWalk(squadwsb)){squadwph=4;squadwt0=level.time;}
			else if(t>WIRE_WALK)SquadWireStop(4,"stuck crossing");
		}else if(squadwph==4){
			SquadWireFace(squadwpb);
			if(t<WIRE_PRESS)return;
			if(squadwgas?!SquadWireTakeGas():!SquadWireTakeFrag()){SquadWireStop(5,squadwgas?"no tear gas left":"no frag left");return;}
			vector2 u=(squadwpb-squadwpa).unit();
			let f=spawn(squadwgas?"SquadTrippingGas":"TrippingFrag",(squadwpb-u*2,squadwz),ALLOW_REPLACE);
			if(!f){SquadWireStop(5,"no frag");return;}
			f.target=self;f.master=self;f.angle=VectorAngle(u.x,u.y);
			f.A_StartSound("tripwire/fragclick",CHAN_BODY);
			squadwgum.tracer=f;f.tracer=squadwgum;
			SquadWire.Make(GumAndString(squadwgum),bfriendly,self,squadwgas);
			SquadWireStop(1,"set");
		}
	}
}
class SquadWireTracer:LineTracer{
	override ETraceStatus TraceCallback(){
		if(results.HitType==TRACE_HitWall&&results.Tier==TIER_Middle&&results.HitLine.sidedef[1])return TRACE_Skip; //grate: not a wall to stick to
		return TRACE_Stop;
	}
}
//a marine wire's string hit by a flying monster (WIRE_FLY patch on wep_tripwires.zs): it passes over (sqai_tripmonsters)
extend class GumAndString{
	bool squadmarine;array<Actor> squadflew; //flyers that crossed it (logged once each)
	bool SquadFlyOver(Actor a){
		let m=HDMobBase(a);
		if(!(squadmarine&&sqai_tripmonsters&&tracer&&!master&&m&&!m.player&&m.bismonster&&m.SquadWireFlyer()))return false;
		if(squadflew.Find(a)>=squadflew.size()){squadflew.Push(a);SquadAILog.Mob(m,"tripwire: flies over a marine wire");}
		return true;
	}
}
//one marine wire: once set, posts along it that only its side's marines bump into; gone with the string
class SquadWire:Thinker{
	const STATNUM=Thinker.STAT_USER+8;
	GumAndString gum;bool fr,posted,gas;vector2 a,b;
	HDMobBase setter;array<HDMobBase> known,inview,through;int seeat; //who knows it; who was in view of it at the last look (rolled then)
	static void Make(GumAndString g,bool fr,HDMobBase by,bool gas){
		let w=new("SquadWire");w.ChangeStatNum(STATNUM);w.gum=g;w.fr=fr;w.setter=by;w.gas=gas;g.squadmarine=true;
	}
	bool Live(){return gum&&gum.tracer;}
	double Top(){return Live()?max(gum.pos.z,gum.tracer.pos.z+4):-1e9;} //the string's highest point
	bool Knows(HDMobBase m){return m&&(m==setter||known.Find(m)<known.size());}
	//about 4 times a second: marines coming into view of it (string or frag within sqai_tripsee m, clear line from the eyes) roll once
	//each time: sqai_tripmiss in 10 misses it, else it knows it for good. A wire set in front of a teammate: in view once finished
	void See(){
		double r=sqai_tripsee*HDCONST_ONEMETRE;
		array<HDMobBase> now;
		if(r>0){
			vector2 mid=(a+b)*0.5,ab=b-a;double half=ab.length()*0.5;
			vector3 fp=gum.tracer.pos+(0,0,4);
			let it=BlockThingsIterator.CreateFromPos(mid.x,mid.y,gum.pos.z,0,half+r,false);
			while(it.Next()){
				let m=HDMobBase(it.thing);
				if(!m||m.health<1||Knows(m)||now.Find(m)<now.size()||through.Find(m)<through.size())continue;
				bool mar=m.SquadTeammate();if(!mar&&!m.SquadWireMon())continue; //other monsters too (sqai_tripmonsters), never flyers
				vector3 eye=m.pos+(0,0,m.height*0.9);
				double t=clamp((level.Vec2Diff(a,m.pos.xy) dot ab)/max(ab dot ab,1),0,1);
				vector3 q=(a+ab*t,gum.pos.z+(fp.z-gum.pos.z)*t);
				if(!Sees(eye,q,r)&&!Sees(eye,fp,r))continue;
				now.push(m);
				if(inview.Find(m)<inview.size())continue; //in view since its last roll
				if(SquadAI.Roll(10-(mar?sqai_tripmiss:sqai_tripmissmon))){known.push(m);SquadAILog.Mob(m,mar?"tripwire: noticed one":"tripwire: notices it");}
				else SquadAILog.Mob(m,mar?"tripwire: missed one":"tripwire: misses it");
			}
		}
		inview.Move(now);
	}
	static bool Sees(vector3 eye,vector3 p,double r){
		vector3 d=level.Vec3Diff(eye,p);double l=d.length();
		if(d.xy.length()>r)return false;
		if(l<1)return true;
		let t=new("SquadWireTracer");
		return !t.Trace(eye,level.PointInSector(eye.xy),d/l,l,0,ignoreAllActors:true)||t.results.Distance>=l-2;
	}
	override void Tick(){
		if(!Live()){Destroy();return;}
		if(posted&&level.time>=seeat){seeat=level.time+9;See();}
		if(posted||!gum.trapisset)return;
		posted=true;a=gum.pos.xy;b=gum.tracer.pos.xy;
		vector2 d=b-a;double l=d.length();if(l<1)return;d/=l;
		for(double k=4;k<=l-4;k+=10){
			vector2 p=a+d*k;
			let s=SquadWireBlock(Actor.Spawn("SquadWireBlock",(p,level.PointInSector(p).floorplane.ZAtPoint(p))));
			if(s){s.w=self;s.made=level.time;}
		}
	}
}
class SquadWireBlock:Actor{
	SquadWire w;int made;
	default{
		+NOGRAVITY +NOTONAUTOMAP +DONTSPLASH +NOTELEPORT +NOBLOOD +NOTAUTOAIMED +CANNOTPUSH -SOLID
		radius 6;height 56;renderstyle "None";
	}
	override bool CanCollideWith(Actor other,bool passive){
		if(!w)return false;
		let m=HDMobBase(other);
		return m&&(m.SquadTeammate()||m.SquadWireMon())&&w.Knows(m)&&!(m.squadwhopw==w&&level.time<m.squadwhopt&&m.pos.z>w.Top()); //hopping it with its feet over the string: passes (a hop cut short stays blocked)
	}
	override void Tick(){
		if(!w||!w.Live()){Destroy();return;}
		if(bsolid)return;
		let it=BlockThingsIterator.Create(self,32);
		while(it.Next()){ //a teammate standing on the line: solid once it has stepped off
			let o=it.thing;
			if(o!=self&&CanCollideWith(o,true)&&level.Vec2Diff(pos.xy,o.pos.xy).length()<radius+o.radius&&o.pos.z<pos.z+height&&o.pos.z+o.height>pos.z)return;
		}
		bsolid=true;
	}
	states{spawn:TNT1 A -1;stop;}
}
//routes: wires the asker knows (no asker: wside 1 enemies', 2 friends', 0 any) are walked round, or hopped (WireLink 1, extra cost)
//by an asker that can jump where the string has headroom for its hop
extend class SquadRouteHandler{
	const WIRE_HOPCOST=32; //as a short gap jump: a walk round not much longer still wins
	const WIRE_HOPUP=48; //headroom over its height for the hop (a hop from where the walker takes off)
	transient array<double> wcx0,wcy0,wcx1,wcy1;transient array<bool> wchop;
	void WireLoad(SquadRoute r){
		wcx0.clear();wcy0.clear();wcx1.clear();wcy1.clear();wchop.clear();
		let it=ThinkerIterator.Create("SquadWire",SquadWire.STATNUM);SquadWire w;
		while(w=SquadWire(it.Next())){
			if(!w.posted||!w.Live())continue;
			if(r.who?!w.Knows(r.who):r.wside&&(r.wside==2)!=w.fr)continue;
			wcx0.push(w.a.x);wcy0.push(w.a.y);wcx1.push(w.b.x);wcy1.push(w.b.y);
			wchop.push(r.hop&&WireRoom(w)>=r.hoph+WIRE_HOPUP);
		}
	}
	//least headroom over the string (ceiling over its floor), sampled along it
	static double WireRoom(SquadWire w){
		double rm=1e9;vector2 d=w.b-w.a;
		for(int i=0;i<=4;i++){vector2 p=w.a+d*(i/4.);Sector s=level.PointInSector(p);rm=min(rm,s.ceilingplane.ZAtPoint(p)-s.floorplane.ZAtPoint(p));}
		return rm;
	}
	//link p->n crosses a wire: into a patch a wire runs through (only the goal's own), or the straight leg (from the asker's own spot
	//out of its start patch, to the goal spot into the goal patch) crosses one. 0 none, 1 only wires it can hop, 2 one it can't
	int WireLink(int p,int n,SquadRoute r){
		vector2 a=spar[p]<0&&svia[p]==-1?r.from:(px[p],py[p]),b=n==sgoal?r.to:(px[n],py[n]);
		double h=psz[n]*0.5+4;int got=0;
		for(int i=0;i<wcx0.size();i++){
			vector2 w0=(wcx0[i],wcy0[i]),w1=(wcx1[i],wcy1[i]);
			if(SegT(a,b,w0,w1)<0&&(n==sgoal||!SegBox(w0,w1,px[n]-h,py[n]-h,px[n]+h,py[n]+h)))continue;
			if(!wchop[i])return 2;
			got=1;
		}
		return got;
	}
	//a straight walk from a to b crosses a set wire who knows (null: any of side fr)
	static bool WireOnLine(vector2 a,vector2 b,bool fr,HDMobBase who=null){
		let it=ThinkerIterator.Create("SquadWire",SquadWire.STATNUM);SquadWire w;
		while(w=SquadWire(it.Next()))if(w.posted&&w.Live()&&(who?w.Knows(who):w.fr==fr)&&SegT(a,b,w.a,w.b)>=0)return true;
		return false;
	}
}
