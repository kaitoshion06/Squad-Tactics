// Squad Tactics marines and smoke (mixed in next to SquadNades): throwing their smoke grenade (while fleeing, to cover a
// fleeing teammate, before a rush) and what every marine does when smoke hides you from it (walk through, explosives, bursts)
class SquadSmokePlan{
	HDMobBase owner,mover; //the thrower and who is meant to move under the screen
	actor threat; //the sight the screen must block
	int why,start,giveup,holduntil;
	vector3 from,to,spot;
	SquadSmokeCloud cloud;
	bool moving,holding,covered; //covered: this plan's cloud has hidden the mover at least once
	vector2 lastp;double inview,hid; //an escape: metres run since the cloud came up that were open to the threat but for smoke, and those this cloud hid
}
extend class HDMobBase{
	int squadsmokedfor; //needy side: the flight a teammate already threw smoke for (SquadSmokeFlight)
	virtual int SquadSmokeFlight(){return 0;} //fleeing now: its flight's start (level.time), else 0
	virtual bool SquadSmokeSeen(){return false;} //its foe has it in view (players: on screen), smoke counted
	virtual vector3 SquadSmokeLeg(){return (0,0,0);} //current escape leg (xy, z: 0 none, 1 found, 2 a guess)
	virtual int SquadSmokeRoute(array<double> wx,array<double> wy,array<double> wd){return 0;} //the planned way of its flight, 1 m apart: 0 it has none, 1 here it is, -1 still being looked for
	virtual double SquadSmokePace(){return 1;} //how fast it flees, 1 = its run
	bool squadthru; //an engineer aiming through his own smoke right now (SquadSmoke.Hides)
	int SquadThruAdd(){return squadthru?int(0.65*TICRATE):0;} //that aim takes longer (A_StartAim, build.py)
	virtual void SquadEngiHit(Actor by,int shot){} //engineer: a player's shot hurt him (shot: when it was fired)
	virtual void SquadEngiLost(Actor by,vector3 at){} //engineer: a player destroyed one of his HERPs
	SquadSmokePlan squadsmokeplan; //screen this marine is throwing or is meant to use
	SquadSmokeCloud squadsmokefriendly; //a friendly screen this marine helped make: do not react to it as an unknown cloud
}
mixin class SquadSmokeUse{
	int squadsmokeat; //wind-up ends (level.time), 0 = none
	int squadsmokewhy; //1 fleeing, 2 covering a fleeing teammate, 3 before a rush
	vector3 squadsmokespot;double squadsmokeang; //where it lands, arc angle
	actor squadsmokeshown; //the can in its hand
	int squadsmokeflt; //level.time its current flight started
	int squadsmokecvchk,squadsmokecvf;actor squadsmokecvm; //covering side: next scan; teammate + flight it last rolled for
	int squadsmokethrew; //level.time a smoke can left its hand (AI log)
	int squadsmokenext; //sniper: no smoke before this (level.time), sqai_snsmokecd after each throw
	int squadsnsmkchk,squadsnsmkt;vector3 squadsnsmkp,squadsnsmkprev; //sniper: next check; your position (and the one before) sampled once a second
	int squadsmokeintenttil,squadsmokeintentnext;actor squadsmokeintentth; //flee smoke waiting for a concrete escape leg
	override int SquadSmokeFlight(){return health>0&&(squadwndstate==1||squadwndstate==6||squadfb)?max(1,squadsmokeflt):0;} //6: wounded, still running to build distance
	override bool SquadSmokeSeen(){
		if(!bfriendly)return SquadPlayerWatches();
		return SquadFoe(target)&&target.health>0&&target.CheckSight(self)&&!SquadSmoke.Blocks(target,self);
	}
	//may it throw now: carries one, hands free, feet on the ground, not on a ladder
	bool SquadSmokeOK(bool sniper=false){
		if(self is "VulcanetteMarine")return false; //no smoke for Vulcanette marines, even if one is put in their hands
		if((self is "SniperMarine")!=sniper||level.time<squadsmokenext)return false; //snipers only throw when you close in (SquadSmokeSniper)
		return sqai_smoke&&(sniper||sqai_smokeuse)&&health>0&&!SquadZed()&&!squadsmokeat&&!squadsmokeplan&&!squadnadeat&&!squadheld&&!squadkami&&!squadnadekickg
			&&!squadgapfly&&!SquadLadBusy()&&pos.z<=floorz+2&&!InStateSequence(curstate,ResolveState("squadgrab"))&&!InStateSequence(curstate,ResolveState("squadnadekick"))
			&&SquadHas("SquadSmokeGrenadeAmmo")>0;
	}
	static const string SQSMWHY[]={"","while fleeing","to cover a fleeing teammate","before a rush","as you close in on it","to cover himself"};
	override vector3 SquadSmokeLeg(){ //where the current flight is actually taking it
		actor th=squadwndfrom&&squadwndfrom.health>0?squadwndfrom:target;
		double now=th?level.Vec2Diff(pos.xy,th.pos.xy).length():0;
		if(SquadRwOf(SRW_COVER)||squadfb&&SquadRwOf(SRW_FALLBACK))return (0,0,0); //a planned way bends: SquadSmokeRoute
		if(squadfb)return (squadfbspot,1);
		if(squadhascover&&(!th||level.Vec2Diff(squadcover,th.pos.xy).length()>now+HDCONST_ONEMETRE))return (squadcover,1);
		if(th){
			vector2 dv=level.Vec2Diff(pos.xy,th.pos.xy);double d=dv.length();
			if(d>.01)return (pos.xy-dv.unit()*max(24*HDCONST_ONEMETRE,min(28*HDCONST_ONEMETRE,d)),2); //straight away, as the plain flee does: only a guess
		}
		return (0,0,0);
	}
	override double SquadSmokePace(){return squadfb?sqai_mrfbspeed*0.6:1;}
	//what is left of its planned way, up to 40 m: ends at the first jump, ladder, climb, teleporter, lift or shut door
	override int SquadSmokeRoute(array<double> wx,array<double> wy,array<double> wd){
		wx.clear();wy.clear();wd.clear();
		let w=SquadRwOf(SRW_COVER);if(!w&&squadfb)w=SquadRwOf(SRW_FALLBACK);
		if(!w||w.status<0||w.status==2)return 0;
		let h=SquadRouteHandler.Get();
		if(!h||!w.rt||w.rt.state!=2)return -1;
		let r=w.rt;vector2 a=pos.xy;
		for(int k=w.wi;k<r.wx.size();k++){
			int fl=r.wflag[k],li=r.wcross[k];
			if(fl&(SquadRouteHandler.LK_JUMP|SquadRouteHandler.LK_TELEOUT|SquadRouteHandler.LK_CLIMB))break;
			if(li>=0&&!(fl&SquadRouteHandler.LK_TELE)){
				let ln=level.lines[li];
				Sector ds=h.Moves(ln.frontsector)||!ln.backsector?ln.frontsector:ln.backsector;
				if(h.IsLift(ds)||!h.LineOpen(li,a))break;
			}
			vector2 b=(r.wx[k],r.wy[k]);
			SquadWayPush(wx,wy,wd,a,b);a=b;
			if(fl&(SquadRouteHandler.LK_JTAKE|SquadRouteHandler.LK_TELE)||wd[wd.size()-1]>40*HDCONST_ONEMETRE)break;
		}
		while(wd.size()&&wd[wd.size()-1]>40*HDCONST_ONEMETRE){wx.pop();wy.pop();wd.pop();}
		return 1;
	}
	//adds the straight piece from a to b, a point every metre; wd: metres walked so far (map units)
	static void SquadWayPush(array<double> wx,array<double> wy,array<double> wd,vector2 a,vector2 b){
		double l=level.Vec2Diff(a,b).length(),m=HDCONST_ONEMETRE,was=wd.size()?wd[wd.size()-1]:0;
		int n=max(1,int(ceil(l/m)));
		for(int i=1;i<=n;i++){vector2 v=a+(b-a)*(double(i)/n);wx.push(v.x);wy.push(v.y);wd.push(was+l*i/n);}
	}
	//Where to throw so the cloud hides who from eye along the way wx,wy,wd for most of it and stay s at its end, each metre at the time
	//who gets there. v: units a second, pop: seconds from who's next step till the can pops. Right on the way before a little to eye's side of it.
	//OVER_SNIPER may throw with nothing to hide; OVER_RUN not; OVER_STAY is for whoever stays put: any direction, 2-6 m off
	enum SquadOverKinds{OVER_SNIPER,OVER_RUN,OVER_STAY}
	vector2 squadovat;int squadovhid,squadovof; //the landing spot, metres (OVER_STAY: seconds) it hides, of how many
	bool SquadSmokeOver(array<double> wx,array<double> wy,array<double> wd,double v,double pop,int stay,HDMobBase who,actor th,vector3 eye,int kind,double rmin=2,double rmax=1000){
		squadovhid=squadovof=0;
		if(!wd.size())return false;
		double m=HDCONST_ONEMETRE;int last=wd.size()-1;
		array<double> px,py,pz,pt; //spots in its view once the can has popped
		for(int i=0;i<=last+stay;i++){
			int k=min(i,last);
			double ag=wd[k]/v+max(0,i-last)-pop;
			if(ag<=0)continue;
			double z=level.PointInSector((wx[k],wy[k])).floorplane.ZAtPoint((wx[k],wy[k]))+who.height*0.6;
			if(kind!=OVER_STAY&&!SquadPointSeen(eye,(wx[k],wy[k],z),th))continue;
			px.push(wx[k]);py.push(wy[k]);pz.push(z);pt.push(ag);
		}
		squadovof=px.size();
		if(kind!=OVER_SNIPER&&!px.size())return false;
		bool ring=kind==OVER_STAY;
		double best=-1e9;int cn=ring?60:(last/2+1)*3;
		for(int q=0;q<cn;q++){
			int i=ring?0:q/3*2,o=ring?0:q%3;
			vector2 c=(wx[i],wy[i]);
			if(ring)c=level.Vec2Offset(c,AngleToVector((q%12)*30,(2+q/12)*m));
			vector2 u=level.Vec2Diff(c,eye.xy);double l=u.length(),r=level.Vec2Diff(pos.xy,c).length();
			if(l<(o*2+2)*m||r<rmin*m-0.01||ring&&!level.IsPointInLevel((c,pos.z)))continue;
			c+=u/max(l,0.01)*(o*2*m);
			if(rmax<1000&&level.Vec2Diff(pos.xy,c).length()>rmax*m)continue;
			vector3 sp=(c,level.PointInSector(c).floorplane.ZAtPoint(c));
			double sc=ring?-0.05*(q/12):-o*0.5-abs(wd[i]-v*pop)/m*0.05; //nothing to hide: about where it is when the can pops
			if(sc+px.size()<=best||!SquadArcClear(sp))continue;
			vector2 pp=SquadSmokePopPoint(c,sp,squadlobang);
			vector3 pl=(pp,level.PointInSector(pp).floorplane.ZAtPoint(pp));
			int n=0;for(int k=0;k<px.size();k++)if(SquadSmoke.ForecastBlocks(eye,(px[k],py[k],pz[k]),pl,pt[k]))n++;
			if(kind!=OVER_SNIPER&&n<min(3,px.size()))continue; //not worth a can
			if(sc+n>best){best=sc+n;squadovat=c;squadovhid=n;}
		}
		return best>=-1e8;
	}
	//smoke for a flight, its own (why 1) or a teammate's (2): 1 winds up, 0 nothing useful, -1 its way is still being looked for
	int SquadSmokeEscape(HDMobBase who,actor th,int why,int windup){
		array<double> wx,wy,wd;
		int r=who.SquadSmokeRoute(wx,wy,wd);
		if(r<0)return -1;
		if(!r){
			vector3 leg=who.SquadSmokeLeg();
			return leg.z&&SquadSmokePlanLeg(who,th,why,windup,why==2?windup+70:70,false,leg.xy);
		}
		if(who.squadsmokeplan||self!=who&&squadsmokeplan)return 0;
		double v=max(who.speed,1)*0.29*who.SquadSmokePace()*TICRATE;
		bool ok=SquadSmokeOver(wx,wy,wd,v,(why==2?windup+70:70)/double(TICRATE),3,who,th,SquadEyeOf(th),OVER_RUN,why==2?4:2,why==2?30:1000);
		if(!ok||!SquadSmokeAim(squadovat,why,windup)){
			SquadAILog.Every(self,"nosmoke17",10,String.Format("no smoke over the way %s takes: %s",SquadAILog.Name(who),!wd.size()?"it starts with a door, lift, jump or ladder":!squadovof?"none of it is in view by then":String.Format("no throw hides enough of the %d m in view",squadovof)));
			return 0;
		}
		let sp=new("SquadSmokePlan");
		sp.owner=HDMobBase(self);sp.mover=who;sp.threat=th;sp.why=why;sp.start=level.time;sp.giveup=level.time+20*TICRATE;
		sp.from=who.pos;sp.to=(wx[wx.size()-1],wy[wy.size()-1],who.pos.z);sp.spot=squadsmokespot;
		who.squadsmokeplan=sp;HDMobBase(self).squadsmokeplan=sp;squadsmokeintentth=null;
		SquadAILog.Mob(self,String.Format("smoke over the way %s takes, %.0f m off, should hide %d of %d m in view (%.0f m of way, %.1f m/s)",SquadAILog.Name(who),level.Vec2Diff(pos.xy,squadovat).length()/HDCONST_ONEMETRE,squadovhid,squadovof,wd[wd.size()-1]/HDCONST_ONEMETRE,v/HDCONST_ONEMETRE));
		return 1;
	}
	SquadSmokeCloud SquadSmokePlanCloud(HDMobBase who,int start){
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));if(!h||!who)return null;
		SquadSmokeCloud got=null;
		for(int i=0;i<h.clouds.size();i++){
			SquadSmokeCloud c=h.clouds[i];
			if(!c||c.gas||!c.can||c.can.target!=who||c.age>level.time-start)continue; //made after this plan's throw, not an older screen
			if(!got||c.age<got.age)got=c;
		}
		return got;
	}
	bool SquadSmokePlanCloudLive(SquadSmokeCloud c){
		if(!c)return false;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(h)for(int i=0;i<h.clouds.size();i++)if(h.clouds[i]==c)return true;
		return false;
	}
	void SquadSmokePlanDrop(string why){
		let sp=squadsmokeplan;if(!sp)return;
		HDMobBase u=sp.mover,o=sp.owner;
		SquadAILog.Mob(self,String.Format("smoke screen %s ends: %s%s",SQSMWHY[sp.why],why,sp.cloud&&(sp.why==1||sp.why==2)?String.Format(", hid %.1f of %.1f m in view",sp.hid/HDCONST_ONEMETRE,sp.inview/HDCONST_ONEMETRE):""));
		if(u&&u.squadsmokeplan==sp)u.squadsmokeplan=null;
		if(o&&o.squadsmokeplan==sp)o.squadsmokeplan=null;
		squadsmokeplan=null;
		if(u&&u==HDMobBase(self)&&(sp.why==3||sp.why==4)){squadhascover=false;squadcovert=0;}
	}
	bool SquadSmokeKnown(){
		if(!squadsmokefriendly)return false;
		if(SquadSmokePlanCloudLive(squadsmokefriendly))return true;
		squadsmokefriendly=null;return false;
	}
	//where the can is when its two-second fuze runs out: at the aimed spot after landing, or still in the air on a
	//longer throw (it then drops straight down there, SquadSmokeGrenade.tick). The planner forecasts the plume there, not at the far aim point.
	vector2 SquadSmokePopPoint(vector2 xy,vector3 at,double ang){
		vector3 lv=SquadLobAt(at,ang);if(lv==(0,0,0))return xy;
		double g=GetDefaultByType("HDFragGrenade").gravity*level.gravity*0.00125;if(g<=0)return xy;
		double z0=pos.z+height-6,dz=z0-at.z-4,vz=lv.z;
		double disc=max(0.,vz*vz+2*g*dz),tl=(vz+sqrt(disc))/g;
		return tl<=70?xy:pos.xy+lv.xy*70;
	}
	//A throw is only worth starting if its plume will hide the exposed part of the mover's next leg while they cross it.
	//wait: the mover stays put until the real cloud covers them, then moves under it. Otherwise they keep moving now:
	//delay is the windup + flight + fuze before the plume starts, and only a covered suffix of the exposed leg counts.
	bool SquadSmokePlanLeg(HDMobBase mover,actor threat,int why,int windup,int delay,bool wait,vector2 dest){
		if(!mover||!threat||threat.health<1||mover.squadsmokeplan||self!=mover&&squadsmokeplan)return false;
		double m=HDCONST_ONEMETRE;vector2 a=mover.pos.xy,dv=level.Vec2Diff(a,dest);double pathd=dv.length();
		if(pathd<2*m){SquadAILog.Every(self,"nosmoke1",10,"no smoke screen: the next leg is under 2 m");return false;}
		double v=max(mover.speed*0.29,1.)*TICRATE*(why==1||why==2?mover.SquadSmokePace():1);
		vector3 eye=SquadEyeOf(threat);vector2 toward=level.Vec2Diff(dest,eye.xy);double reach=toward.length()-2*m;
		if(reach<2*m){SquadAILog.Every(self,"nosmoke2",10,String.Format("no smoke screen: the threat is too close to the next leg (%d,%d)",int(dest.x),int(dest.y)));return false;}
		toward=toward.unit();
		array<double> sxx,syy,sz;array<int> sg;
		for(int i=why==4?0:1;i<=8;i++){ //sniper: where it stands too, it only sets off once hidden there (a leg to the side doesn't share that line)
			double f=i/8.;
			vector2 p=a+dv*f;
			double z=level.PointInSector(p).floorplane.ZAtPoint(p)+mover.height*0.5;
			if(SquadLineFrom(eye,(p,z),mover)!=0)continue; //already shielded by geometry: smoke is not needed for this step
			double ag=wait?8.*TICRATE+(pathd*f)/v*TICRATE:(pathd*f)/v*TICRATE-delay;
			if(ag<=0)continue;
			sxx.push(p.x);syy.push(p.y);sz.push(z);sg.push(int(ag));
		}
		if(!sxx.size()){SquadAILog.Every(self,"nosmoke3",10,"no smoke screen: the next leg is already hidden or the cloud would arrive too late");return false;}
		vector2 best=(0,0);int bestscore=-1,bestany=0,canct=0;double bestoff=1e9;
		for(int row=0;row<3;row++){
			vector2 base=row==0?dest:row==1?(a+dest)*.5:a;
			for(int i=1;i<=6;i++){
				double off=2.*i*m;if(off>reach)break;
				vector2 xy=base+toward*off;
				if(level.Vec2Diff(xy,eye.xy).length()<2*m)continue;
				if((why==1||why==2)&&level.Vec2Diff(a,xy) dot dv>0)continue; //never put an escape screen ahead of the runner: drop it between the runner and the threat
				if(why==2){double dt=level.Vec2Diff(xy,pos.xy).length();if(dt<4*m||dt>30*m)continue;}
				vector3 at=(xy,level.PointInSector(xy).floorplane.ZAtPoint(xy));
				if(!SquadArcClear(at))continue; //no bank throws: not predictable through the long-roll model
				canct++;
				vector2 popxy=SquadSmokePopPoint(xy,at,squadlobang);
				vector3 plume=(popxy,level.PointInSector(popxy).floorplane.ZAtPoint(popxy));
				int score=0;bool begun=false,ok=true;
				for(int j=0;j<sxx.size();j++){
					bool hit=SquadSmoke.ForecastBlocks(eye,(sxx[j],syy[j],sz[j]),plume,sg[j]/double(TICRATE));
					if(wait){if(!hit){ok=false;break;}score++;}
					else if(hit){begun=true;score++;}else if(begun){ok=false;break;}
				}
				if(score>bestany)bestany=score;
				if(ok&&score>0&&(score>bestscore||score==bestscore&&off<bestoff)){best=xy;bestscore=score;bestoff=off;}
			}
		}
		if(bestscore<0){SquadAILog.Every(self,"nosmoke4",10,String.Format("no smoke screen: no throwable landing covered this leg (%d samples, %d throws, best %d)",sxx.size(),canct,bestany));return false;}
		if(!SquadSmokeAim(best,why,windup))return false;
		let sp=new("SquadSmokePlan");
		sp.owner=HDMobBase(self);sp.mover=mover;sp.threat=threat;sp.why=why;sp.start=level.time;sp.giveup=level.time+20*TICRATE;
		sp.from=mover.pos;sp.to=(dest,mover.pos.z);sp.spot=squadsmokespot;
		mover.squadsmokeplan=sp;HDMobBase(self).squadsmokeplan=sp;squadsmokeintentth=null;
		vector3 leg=mover.SquadSmokeLeg();
		SquadAILog.Mob(self,String.Format("smoke plan %s for %s: lands %.1f m ahead, %d exposed steps to cover, %s",SQSMWHY[why],SquadAILog.Name(mover),level.Vec2Diff(best,mover.pos.xy).length()/m,bestscore,wait?"waits for the cloud":leg.z>1?"straight away from the threat":"a straight run"));
		return true;
	}
	//winds up a throw at xy (floor height there) on a clear arc; false = no arc
	bool SquadSmokeAim(vector2 xy,int why,int tics){
		vector3 spot=(xy,level.PointInSector(xy).floorplane.ZAtPoint(xy));
		if(!SquadArcClear(spot)){SquadAILog.Mob(self,String.Format("wanted smoke %s, no arc to %d,%d,%d",SQSMWHY[why],int(spot.x),int(spot.y),int(spot.z)));return false;}
		squadsmokespot=spot;squadsmokeang=squadlobang;
		squadsmokeat=level.time+tics;squadsmokewhy=why;
		SquadShowSmoke(true,tics+5);
		A_StartSound("weapons/pocket",CHAN_WEAPON);
		return true;
	}
	void SquadShowSmoke(bool on,int tics=0){
		if(squadsmokeshown)squadsmokeshown.Destroy();
		if(!on)return;
		let f=SquadHeldFrag(spawn("SquadHeldSmoke",SquadHeldFrag.Hand(self)));
		if(f){f.master=self;f.follow=true;f.endtic=level.time+tics;}
		squadsmokeshown=f;
	}
	//A pending first-sight quick shot goes before smoke: called where smoke would act, so the shot is tried
	//first and SquadReactFirst starts the attack itself (true = it took this tic, hold or attack).
	bool SquadSmokeShotFirst(statelabel missilestate){
		if(!missilestate||squadforcehp)return false;
		return SquadReactFirst(missilestate);
	}
	//a screen for its own rush or sniper move is off once it is shot, wounded or wants to fall back: those come first
	bool SquadSmokePlanOff(){
		let sp=squadsmokeplan;if(!sp||sp.why!=3&&sp.why!=4||sp.mover!=HDMobBase(self))return false;
		string why=squadhurtat>sp.start?"shot at":squadwndstate||squadpanicrun?"wounded":squadfb||squadfbwantat&&level.time-squadfbwantat<TICRATE*3&&level.time>=squadfbnext&&SquadFbOk()?"falls back":"";
		if(why=="")return false;
		SquadSmokePlanDrop(why);
		return true;
	}
	//The committed screen's own ticks. Escape screens ride the existing flee movement and only verify that the real
	//cloud covers it. Rush and sniper screens wait at a safe spot, then walk only while the real cloud still covers.
	bool SquadSmokePlanStep(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		let sp=squadsmokeplan;if(!sp)return false;
		HDMobBase mover=sp.mover,owner=sp.owner;
		if(HDMobBase(self)!=mover){
			if(!mover||mover.health<1||mover.squadsmokeplan!=sp)squadsmokeplan=null;
			return false;
		}
		if(SquadSmokePlanOff())return false;
		if(!sp.cloud){
			if(level.time>sp.giveup){SquadSmokePlanDrop("no cloud appeared");return false;}
			if(!owner||owner.health<1){SquadSmokePlanDrop("thrower died");return false;}
			SquadSmokeCloud c=SquadSmokePlanCloud(owner,sp.start);
			if(!c){
				if(sp.why!=3&&sp.why!=4)return false;
				if(level.time>squadsmokethrew+4*TICRATE){SquadSmokePlanDrop("the can never popped");return false;} //2 s fuze: lost
				vel.xy=(0,0);state before=curstate; //the throw was planned from here: waits for the cloud where it stands, may shoot
				super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);
				SquadHoldPose(before);
				return true;
			}
			sp.cloud=c;sp.lastp=pos.xy;sp.giveup=level.time+16*TICRATE;
			owner.squadsmokefriendly=c;mover.squadsmokefriendly=c;
		}
		if(!SquadSmokePlanCloudLive(sp.cloud)){SquadSmokePlanDrop("cloud gone");return false;}
		actor th=sp.threat;
		if(!th||th.health<1){SquadSmokePlanDrop("threat gone");return false;}
		double m=HDCONST_ONEMETRE;
		vector3 eye=SquadEyeOf(th),body=pos+(0,0,height*0.5);
		bool cov=sp.cloud.Through(eye,level.Vec3Diff(eye,body),1.5*m)>=1.5*m;
		if(sp.why==1||sp.why==2){
			if(!SquadSmokeFlight()){SquadSmokePlanDrop(sp.covered?"the screen covered the flight":"arrived before the screen covered it");return false;}
			if(cov)sp.covered=true;
			double went=level.Vec2Diff(sp.lastp,pos.xy).length();sp.lastp=pos.xy;
			if(went>0&&SquadLineFrom(eye,body,self)==0){sp.inview+=went;if(cov)sp.hid+=went;}
			return false;
		}
		if(sp.why!=3&&sp.why!=4){SquadSmokePlanDrop("unknown use");return false;}
		if(!cov){
			if(sp.moving){SquadSmokePlanDrop("the screen stopped covering the move");return false;}
			if(level.time>sp.giveup){SquadSmokePlanDrop("the screen never covered the start");return false;}
			state before=curstate;
			super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);
			SquadHoldPose(before);
			return true;
		}
		sp.covered=true;sp.moving=true;
		double dist=level.Vec2Diff(pos.xy,sp.to.xy).length();
		if(sp.holding||sp.why==3&&dist<=radius+2*m){
			if(!sp.holding){sp.holding=true;sp.holduntil=level.time+4*TICRATE;sp.moving=false;}
			if(level.time>sp.holduntil){SquadSmokePlanDrop("held under the screen");return false;}
			state before=curstate;
			super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);
			SquadHoldPose(before);
			return true;
		}
		if(sp.why==4&&dist<=radius+2*m){SquadSmokePlanDrop("reached the new sniper position");return false;}
		squadcover=sp.to.xy;squadhascover=true;squadcovert=0;
		int r=SquadRunTo(flags,speedmult,meleestate,true);
		if(r==0){SquadSmokePlanDrop("the covered route was blocked");return false;}
		if(r==2){
			if(sp.why==4){SquadSmokePlanDrop("reached the new sniper position");return false;}
			sp.holding=true;sp.holduntil=level.time+4*TICRATE;sp.moving=false;
			state before=curstate;
			super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);
			SquadHoldPose(before);
			return true;
		}
		return true;
	}
	//every chase tic (before wounds/fall back): the wind-up, the active screen plan, the covering scan. true = it acted this tic
	bool SquadSmokeStep(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(squadsmokeat){
			//the shot is possible now: drop the wind-up (the can goes back in the pocket) and shoot. The pre-rush
			//smoke, the sniper's and the engineer's own toss keep their plan.
			if(squadsmokewhy<3&&SquadSmokeShotFirst(missilestate)){
				squadsmokeat=0;SquadShowSmoke(false);
				SquadSmokePlanDrop("first shot takes priority");
				SquadAILog.Mob(self,"smoke wind-up dropped: first shot takes priority");
				return true;
			}
			return SquadSmokeWind();
		}
		if(squadsmokeintentth&&!squadsmokeplan){
			actor th=squadsmokeintentth;
			if(level.time>squadsmokeintenttil||!SquadSmokeFlight()||!th||th.health<1){squadsmokeintentth=null;squadsmokeintenttil=0;}
			else if(level.time>=squadsmokeintentnext&&SquadSmokeOK()){
				int r=SquadSmokeEscape(HDMobBase(self),th,1,10);
				squadsmokeintentnext=level.time+(r<0?5:20);
				if(r>0)return SquadSmokeWind();
			}
		}
		if(squadsmokeplan&&!squadsmokeat&&SquadSmokePlanStep(meleestate,missilestate,flags,speedmult))return true;
		if(self is "SniperMarine"){if(SquadStaysPut())return false;if(level.time>=squadsnsmkchk){squadsnsmkchk=level.time+5;return SquadSmokeSniper();}return false;}
		if(missilestate&&level.time>=squadsmokecvchk){
			if(SquadSmokeShotFirst(missilestate))return true; //don't cover a teammate while its own first shot is ready
			squadsmokecvchk=level.time+10;if(SquadSmokeCover())return true;
		}
		return false;
	}
	bool SquadSmokeWind(){
		if(health<1||level.time>squadsmokeat+35){ //the chase stopped running (reload, a long pain): the can goes back in the pocket
			squadsmokeat=0;SquadShowSmoke(false);
			SquadSmokePlanDrop("wind-up stopped");
			return false;
		}
		if(level.time<squadsmokeat){
			frame=4;
			angle+=clamp(deltaangle(angle,VectorAngle(squadsmokespot.x-pos.x,squadsmokespot.y-pos.y)),-20,20);
			return true;
		}
		squadsmokeat=0;SquadShowSmoke(false);
		bool ok=SquadSmokeThrow();
		if(!ok)SquadSmokePlanDrop("throw failed");
		return false;
	}
	//the can leaves the hand: one spent, spoon off, sniper cooldown restarts, msg AI-logged. False = no can left
	bool SquadSmokeSpend(string msg){
		if(SquadTakeRounds("SquadSmokeGrenadeAmmo",1)<1)return false;
		A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
		squadsmokethrew=level.time;
		if(self is "SniperMarine")squadsmokenext=level.time+int(sqai_snsmokecd*TICRATE);
		SquadAILog.Mob(self,msg);
		return true;
	}
	bool SquadSmokeThrow(){
		vector3 spot=squadsmokespot;
		vector3 aimed=spot;
		spot.xy+=(frandom(-1,1),frandom(-1,1))*HDCONST_ONEMETRE*0.5; //not a perfect throw
		vector3 lv=SquadLobAt(spot,squadsmokeang);
		if(lv==(0,0,0)){spot=aimed;lv=SquadLobAt(spot,squadsmokeang);}
		if(lv==(0,0,0))lv=SquadLob(spot);
		if(lv==(0,0,0))return false;
		angle=VectorAngle(lv.x,lv.y);
		if(!SquadSmokeSpend(String.Format("throws smoke %s, lands %d,%d,%d",SQSMWHY[squadsmokewhy],int(squadsmokespot.x),int(squadsmokespot.y),int(squadsmokespot.z))))return false;
		A_StartSound("weapons/fragpinout",CHAN_WEAPON,CHANF_OVERLAP,attenuation:0.5);
		let gg=spawn("SquadSmokeGrenade",pos+(0,0,height-6),ALLOW_REPLACE);
		if(!gg)return false;
		gg.target=self;gg.angle=angle;gg.vel=lv; //no cooking: the can pops 2 s after the throw (SquadSmokeGrenade)
		return true;
	}
	//hurt mid wind-up: the can drops at its feet, spoon off, still pops (SquadNadeHurt)
	void SquadSmokeHurt(){
		if(!squadsmokeat){ //can thrown: its own rush or sniper move under it is off
			let sp=squadsmokeplan;if(sp&&(sp.why==3||sp.why==4)&&sp.mover==HDMobBase(self))SquadSmokePlanDrop("hurt");
			return;
		}
		squadsmokeat=0;
		SquadSmokePlanDrop("hurt mid-throw");
		vector3 at=squadsmokeshown?squadsmokeshown.pos:pos+(0,0,height*0.6);
		SquadShowSmoke(false);
		if(!SquadSmokeSpend("hurt mid smoke throw: drops the can at its feet"))return;
		let r=SquadSmokeRoller(spawn("SquadSmokeRoller",at,ALLOW_REPLACE));
		if(r){r.target=self;r.fuze=SquadSmokeGrenades.FUZE_START;r.tinted=true;r.colmode=SquadSmokeGrenades.MarineColour(self);r.vel=vel;if(r.colmode>1){r.tint=SquadSmokeGrenades.ColourOf(r.colmode,self);r.sniper=self;}}
	}
	bool SquadSmokeRushSpot(){
		double m=HDCONST_ONEMETRE;vector2 dv=level.Vec2Diff(pos.xy,lasttargetpos.xy);double d=dv.length();
		if(d<6*m)return false;
		vector2 unit=dv.unit();double adv=min(12*m,max(3*m,d*.35));adv=min(adv,d-3*m);
		if(adv<2*m)return false;
		for(int i=0;i<3;i++){
			double f=i==0?1.:i==1?.7:.45;vector2 q=pos.xy+unit*adv*f;
			if(!SquadSmokeWay(q))continue;
			if(SquadSmokePlanLeg(HDMobBase(self),target,3,20,0,true,q))return true;
		}
		return false;
	}
	//the straight walk to q, step by step: no wall, drop or climb anywhere on it
	bool SquadSmokeWay(vector2 q){
		vector3 p0=pos;double mdoh=maxdropoffheight,l=(q-p0.xy).length();maxdropoffheight=maxstepheight;
		int steps=max(1,int(ceil(l/(radius+8))));bool ok=true;vector2 p=p0.xy;
		for(int i=1;i<=steps&&ok;i++){
			vector2 np=p0.xy+(q-p0.xy)*(double(i)/steps);
			setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)));
			ok=SquadStepOk(np);p=np;
		}
		setxyz(p0);maxdropoffheight=mdoh;
		return ok;
	}
	bool SquadSmokeSniperSpot(){
		double m=HDCONST_ONEMETRE;vector2 away=level.Vec2Diff(target.pos.xy,pos.xy);
		away=away.length()>.01?away.unit():-AngleToVector(angle);
		double a0=atan2(away.y,away.x);
		for(int di=0;di<3;di++){
			double off=di==0?10*m:di==1?6*m:4*m;
			for(int ai=0;ai<5;ai++){
				int si=ai==0?0:(ai%2?1:-1);double as=si*((ai+1)/2)*30;
				vector2 q=pos.xy+AngleToVector(a0+as)*off;
				if(level.Vec2Diff(q,target.pos.xy).length()<distance2d(target)+2*m)continue;
				if(!SquadSmokeWay(q)||SquadCrushSpot(q))continue;
				if(SquadSmokePlanLeg(HDMobBase(self),target,4,10,0,true,q))return true;
			}
		}
		return false;
	}
	//its target in sight within range m and coming toward it: how far off it was a moment before, else -1
	double SquadSmokeCloser(double range){
		double m=HDCONST_ONEMETRE,d=Distance2D(target);
		if(level.time>=squadsnsmkt+TICRATE){squadsnsmkprev=squadsnsmkt?squadsnsmkp:target.pos;squadsnsmkp=target.pos;squadsnsmkt=level.time;}
		double was=level.Vec2Diff(pos.xy,squadsnsmkprev.xy).length();
		return d>=range*m||d>was-0.5*m||!checksight(target)||SquadSmoke.Blocks(self,target)?-1:was;
	}
	//0. sniper marines: only this one. It sees you within sqai_snsmokerange m, coming toward it (you moved 0.5 m+ closer to where
	//it stands now over the last 1-2 s: its own steps don't count): a screen for a move to another shooting spot,
	//sqai_snsmokecd before the second can. It does not throw if there is nowhere to relocate to.
	bool SquadSmokeSniper(){
		if(!sqai_snsmoke||!SquadFoe(target)||target.health<1)return false;
		double m=HDCONST_ONEMETRE,d=Distance2D(target);double was=SquadSmokeCloser(sqai_snsmokerange);
		if(was<0||!SquadSmokeOK(true))return false;
		if(!SquadSmokeSniperSpot()){SquadAILog.Every(self,"nosmoke5",10,"no smoke as you close in: no useful relocation spot");return false;}
		SquadAILog.Mob(self,String.Format("sniper: you closed in to %.1f m (%.1f m a moment before): smoke for a move, %d left after it",d/m,was/m,SquadHas("SquadSmokeGrenadeAmmo")-1));
		return true;
	}
	//1. a flight starts (wounded flee, panic, morale fall back): th sees it now and is sqai_smokemin m+ away = sqai_smokeflee in 10
	//the screen must cover the exposed part of its chosen escape while it actually passes it; no chosen leg yet = wait for one
	void SquadSmokeFlee(actor th){
		squadsmokeflt=level.time;
		if(!SquadSmokeOK()||!SquadFoe(th)||th.health<1)return;
		double m=HDCONST_ONEMETRE,d=Distance2D(th);
		string skip=d<sqai_smokemin*m?String.Format("%.1f m from it (under %.0f m)",d/m,sqai_smokemin):!th.CheckSight(self)?"it can't see the marine":SquadSmoke.Blocks(th,self)?"smoke already hides it":"";
		if(skip==""&&!SquadAI.Roll(sqai_smokeflee))skip=String.Format("rolled no (%.1f in 10)",sqai_smokeflee);
		if(skip!=""){SquadAILog.Every(self,"nosmoke6",10,"no smoke while fleeing: "..skip);return;}
		int r=SquadSmokeEscape(HDMobBase(self),th,1,10);
		if(r<1){
			squadsmokeintentth=th;squadsmokeintenttil=level.time+3*TICRATE;squadsmokeintentnext=level.time+(r<0?5:20);
			SquadAILog.Every(self,"nosmoke7",10,r<0?"no smoke while fleeing yet: waits for its way out":"no smoke while fleeing yet: no useful throw, tries again for 3 s");
		}
	}
	//2. a teammate in reach of its covering fire flees in your view: sqai_smokecover in 10 once per teammate per flight,
	//the screen covers its actual escape leg while it passes, 4-30 m from the thrower, one smoke per flight
	bool SquadSmokeCover(){
		if(sqai_cfrange<=0||squadwndstate||squadfb||squadrushtil||squadfl||!SquadFoe(target)||target.health<1||!SquadSmokeOK())return false;
		double m=HDCONST_ONEMETRE,r=sqai_cfrange*m;
		if(Distance2D(target)<sqai_smokemin*m)return false;
		let it=BlockThingsIterator.Create(self,r);
		while(it.Next()){
			let mm=HDMobBase(it.thing);
			if(!mm||mm==self||mm.health<1||mm.bfriendly!=bfriendly||!mm.SquadTeammate()||distance3d(mm)>r)continue;
			int f=mm.SquadSmokeFlight();
			if(!f||mm.squadsmokedfor==f||squadsmokecvm==mm&&squadsmokecvf==f)continue;
			if(mm.target!=target||!mm.SquadSmokeSeen()||!checksight(mm))continue;
			if(mm.squadsmokeplan)continue;
			array<double> wx,wy,wd;int rt=mm.SquadSmokeRoute(wx,wy,wd);
			vector3 leg=mm.SquadSmokeLeg();
			if(rt<0||!rt&&!leg.z)continue; //no way yet: looks again
			squadsmokecvm=mm;squadsmokecvf=f; //one roll per teammate per flight
			string who=SquadAILog.Name(mm);
			if(!SquadAI.Roll(sqai_smokecover)){SquadAILog.Every(self,"nosmoke8",10,String.Format("no smoke for fleeing teammate %s: rolled no (%.1f in 10)",who,sqai_smokecover));continue;}
			if(SquadSmokeEscape(mm,target,2,20)<1){SquadAILog.Every(self,"nosmoke9",10,"no smoke for fleeing teammate "..who..": no useful screen for its leg");continue;}
			mm.squadsmokedfor=f;
			SquadAILog.Mob(self,"smoke for fleeing teammate "..SquadAILog.Name(mm));
			return true;
		}
		return false;
	}
	//3. a rush starts (after a hit, Second Flesh heard): your last spot 10 m+ away = sqai_smokerush in 10: a screen for a
	//bounded advance to a covered holding spot toward it, where it then fights. One smoke per rushed spot for 10 s.
	void SquadSmokeRush(){
		if(!squadrushtil||squadbustrushtil==squadrushtil||!SquadFoe(target)||target.health<1||!SquadSmokeOK())return;
		double m=HDCONST_ONEMETRE;
		double d=level.Vec2Diff(pos.xy,lasttargetpos.xy).length();
		if(d<max(10.,sqai_smokemin)*m){SquadAILog.Every(self,"nosmoke10",10,String.Format("no smoke before its rush: your last spot %.1f m away (under %.0f m)",d/m,max(10.,sqai_smokemin)));return;}
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(h&&h.RushSmoked(lasttargetpos)){SquadAILog.Every(self,"nosmoke11",10,"no smoke before its rush: a teammate already smoked that spot");return;}
		if(!SquadAI.Roll(sqai_smokerush)){SquadAILog.Every(self,"nosmoke12",10,String.Format("no smoke before its rush: rolled no (%.1f in 10)",sqai_smokerush));return;}
		if(!SquadSmokeRushSpot()){SquadAILog.Every(self,"nosmoke13",10,"no smoke before its rush: no useful covered advance");return;}
		squadrushtil=0;
		if(h)h.RushMark(lasttargetpos);
	}

	//Smoke hides you from it (its line to you is open but 1.5 m+ of smoke on it) and it saw you within 5 s:
	//high/normal morale roll to walk through to your last spot (sqai_smokewalk0/1, again every 5 s); shaken/broken never step into
	//smoke (SquadSmokeShy) and use explosives at your last spot instead (sqai_smokeboom every 3 s); everyone sqai_smokeshot in 10 a second
	//bursts at it. You wounded (open wound or under half health) = every marine that knows it walks through after you (sqai_smokehunt)
	int squadsmksaw,squadsmkwsaw; //last saw you / last saw you while wounded (level.time)
	int squadsmkroll,squadsmkboom,squadsmkshot; //next walk / explosive / burst roll
	int squadsmkwalk; //0 none, 1 morale roll, 2 you are wounded, 3 the one marine that checks your last spot (marinesearch.zs)
	int squadsmkwalktil,squadsmkwalkend; //walk gives up then; why the last one ended (1 sees you, 2 at your last spot, 3 time up, 4 interrupted)
	bool squadsmkshy; //shaken/broken: holding at the edge of a cloud
	bool squadsmkblk; //smoke hid you from it last check (AI log: "loses you in the smoke" once per contact)
	void SquadSmkWalkStop(int why){if(squadsmkwalk){squadsmkwalk=0;squadsmkwalkend=why;}}
	bool SquadSmokeFace(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(target&&targetinsight){squadsmksaw=level.time;if(SquadSmoke.Wounded(target))squadsmkwsaw=level.time;}
		if(squadsmkwalk!=3&&SquadSmokeKnown()&&target&&!targetinsight&&SquadSmoke.Blocks(self,target))return false; //our own screen: not a mystery cloud to charge or bomb
		if(!squadsmkwalk&&!SquadSmoke.Any())return false;
		if(SquadZed()||!SquadFoe(target)||target.health<1||squadwndstate||squadfb){SquadSmkWalkStop(4);return false;}
		double m=HDCONST_ONEMETRE;
		if(squadsmkwalk){
			if(targetinsight){SquadSmkWalkStop(1);return false;}
			let sh=sqai_search&&squadsmkwalk!=2?SquadSearchHandler.Get():null;
			if(sh?sh.IsChecked(target,lasttargetpos,squadsrclue):level.Vec2Diff(pos.xy,lasttargetpos.xy).length()<2*m){SquadSmkWalkStop(2);return false;} //a searching one goes on till it stands on the spot
			if(level.time>=squadsmkwalktil){SquadSmkWalkStop(3);return false;}
			return SquadSmkWalkTic(meleestate,missilestate,flags,speedmult);
		}
		bool blk=!targetinsight&&checksight(target)&&SquadSmoke.Blocks(self,target);
		if(blk!=squadsmkblk){
			squadsmkblk=blk;
			if(blk&&level.time-squadsmksaw<=TICRATE*10)SquadAILog.Mob(self,String.Format("loses you in the smoke (saw you %.1f s ago, morale band %d)",(level.time-squadsmksaw)/35.,SquadMood()));
		}
		if(!blk)return false;
		bool hunt=sqai_smokehunt&&target.player&&SquadSmoke.Wounded(target)&&(level.time-squadsmkwsaw<=TICRATE*10||SquadSmokeWoundHit());
		bool heard=SquadSmokeHeard(),late=!hunt&&level.time-squadsmksaw>TICRATE*5; //late: only the noise you make still draws blind shots
		if(late&&!heard)return false;
		bool walker=!(self is "SniperMarine"||self is "BFGMarine"||SquadStaysPut()); //these hold their ground
		if(hunt&&walker)return SquadSmkWalkGo(2,meleestate,missilestate,flags,speedmult);
		int mood=SquadMood();
		let ssh=sqai_search?SquadSearchHandler.Get():null;let ssp=ssh?ssh.SmokeSpot(target,lasttargetpos):null; //one at a time into the smoke
		if(!late&&mood<=1&&walker&&level.time>=squadsmkroll&&!(ssp&&ssp.Busy(self))&&SquadSmkNear(target.pos+(0,0,target.height*0.5))){
			squadsmkroll=level.time+TICRATE*5;
			if(SquadAI.Roll(mood?sqai_smokewalk1:sqai_smokewalk0)){if(ssp)ssp.walker=self;return SquadSmkWalkGo(1,meleestate,missilestate,flags,speedmult);}
			SquadAILog.Mob(self,String.Format("won't walk into the smoke: rolled no (%.1f in 10, again in 5 s)",mood?sqai_smokewalk1:sqai_smokewalk0));
		}
		if(!late&&mood>=2&&level.time>=squadsmkboom){
			squadsmkboom=level.time+TICRATE*3;
			if(!SquadAI.Roll(sqai_smokeboom))SquadAILog.Every(self,"nosmoke14",10,String.Format("no explosive into the smoke: rolled no (%.1f in 10, again in 3 s)",sqai_smokeboom));
			else if(SquadSmokeBoom())return true;
		}
		if(level.time>=squadsmkshot&&!(self is "BFGMarine")){
			squadsmkshot=level.time+TICRATE;
			if(SquadAI.Roll(heard?max(sqai_smokeshot,sqai_smokeshothear):sqai_smokeshot)&&SquadCfLine()){ //covering fire's shot: at your last spot, sprayed round it
				A_FaceLastTargetPos(180,gunheight,lasttargetheight*0.7);
				A_ThrowOffAim(3);
				SquadAILog.Mob(self,heard?"bursts into the smoke at where it heard you":"bursts into the smoke at your last spot");
				SquadBlindShot(missilestate);
				return true;
			}
		}
		return false;
	}
	int squadsmkheard,squadsmkear; //last noise of yours it heard through the smoke; next listen
	//heard you in the last 2 s: a footstep, or a shot whose sound carries this far (which also tells it about where you are, as a footstep does)
	bool SquadSmokeHeard(){
		if(!target||!target.player)return false;
		squadsmkheard=max(squadsmkheard,squadstepat);
		let n=SquadNoise.Get();int pl=target.PlayerNumber();
		if(n&&level.time>=squadsmkear&&n.noted[pl]>squadsmkheard){
			squadsmkear=level.time+7;
			bool no=squadnsno;int nw=squadnsw; //HD's own look keeps its count
			int r=n.Hears(self,target,false,max(squadsmkheard,level.time-TICRATE*2)),i=n.heard;
			squadnsno=no;squadnsw=nw;
			if(r==1&&i>=0&&level.Vec2Diff((n.ex[i],n.ey[i]),(n.ox[i],n.oy[i])).length()<111){ //made where you stood, not a blast elsewhere
				squadsmkheard=n.et[i];
				lasttargetpos=(n.ox[i]+frandom(-1,1)*SQUAD_FOOT_JITTER,n.oy[i]+frandom(-1,1)*SQUAD_FOOT_JITTER,n.oz[i]);
			}
		}
		return squadsmkheard>0&&level.time-squadsmkheard<=TICRATE*2;
	}
	bool SquadSmkNear(vector3 at){return SquadSmoke.CanNear(pos,sqai_smokewalkm*HDCONST_ONEMETRE,(pos.xy,pos.z+height*0.85),at);} //close enough to the can hiding that spot to roll for walking in
	bool SquadSmokeWoundHit(){let h=SquadMoraleHandler.Get();return h&&h.pwoundmar&&level.time-h.pwoundmar<=TICRATE*20;} //a marine's hit wounded you lately
	bool SquadSmkWalkGo(int why,statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		squadsrsmkp=lasttargetpos;squadsmkwalk=why;squadsmkwalkend=0;squadsmkwalktil=level.time+TICRATE*20;
		SquadAILog.Mob(self,String.Format("walks into the smoke to your last spot %d,%d,%d (%.1f m)",int(lasttargetpos.x),int(lasttargetpos.y),int(lasttargetpos.z),level.Vec2Diff(pos.xy,lasttargetpos.xy).length()/HDCONST_ONEMETRE));
		squadholdtil=-1;squadtc=0;SquadFlStop();
		movepos.xy=lasttargetpos.xy;
		return SquadSmkWalkTic(meleestate,missilestate,flags,speedmult);
	}
	bool SquadSmkWalkTic(statelabel meleestate,statelabel missilestate,int flags,double speedmult){ //HD's chase at walking speed toward your last spot (as a rush steers, no sprint)
		if(level.time>=squadrushaim){squadrushaim=level.time+20;movepos.xy=lasttargetpos.xy;}
		vector3 was=lasttargetpos;
		super.A_HDChase(meleestate,missilestate,flags,speedmult);
		if(!targetinsight&&squadsmkwalk!=2)lasttargetpos=was; //HD lets the guess of an unseen spot drift each step: it would look beside it
		squadwndknown=lasttargetpos;
		return true;
	}
	//shaken/broken explosives at your last spot through the smoke: GL/rocket (the explosive follow-up shot), else a frag; 8 m+ away, teammates clear
	bool SquadSmokeBoom(){
		double m=HDCONST_ONEMETRE;vector3 spot=lasttargetpos;
		double d=level.Vec2Diff(pos.xy,spot.xy).length();
		if(d<8*m){SquadAILog.Every(self,"nosmoke15",10,String.Format("no explosive into the smoke: your last spot %.1f m away (under 8 m)",d/m));return false;}
		let op=HDOperator(self);
		if(op&&!squadboomat&&!(self is "ThunderMarine")&&(op.wep==HDOperator.HDMW_ROCKET?op.gunloaded>0:op.glloaded)&&!SquadBlastTeam(spot,sqai_teamgl*m)){
			squadboomat=level.time+10;
			SquadAILog.Mob(self,"explosive shot into the smoke at your last spot");
			return true;
		}
		string skip=squadnadeat?"already winding up a frag":SquadHas("HDFragGrenadeAmmo")<1?"no frags or loaded launcher":d>sqai_campmax*m?String.Format("your last spot %.1f m away (frag reach %.0f m)",d/m,sqai_campmax)
			:SquadBlastTeam(spot,sqai_teamfrag*m)?"a teammate is near your last spot":!SquadArcClear(spot,true)?"no frag arc to your last spot":"";
		if(skip!=""){SquadAILog.Every(self,"nosmoke16",10,"no explosive into the smoke: "..skip);return false;}
		SquadAILog.Mob(self,"frag into the smoke at your last spot");
		return SquadNadeWind(spot);
	}
	//shaken/broken (not fleeing, not hunting you wounded): its next step would be into a cloud = holds where it is
	bool SquadSmokeShy(){
		squadsmkshy=false;
		if(SquadSmokeKnown())return false; //our own screen: never hold back from using it
		if(squadsmkwalk||squadwndstate||squadfb||!SquadSmoke.Any()||SquadMood()<2)return false;
		double m=HDCONST_ONEMETRE;
		if(SquadSmoke.InCloud(pos+(0,0,m)))return false; //already inside: let it walk out
		for(int i=0;i<2;i++){
			vector2 dv=i?level.Vec2Diff(pos.xy,targetinsight&&target?target.pos.xy:lasttargetpos.xy):vel.xy;
			double l=dv.length();
			if(l<(i?m:0.3)||i&&squadsrph)continue; //searching or done with it: not on its way to your last spot
			vector2 xy=pos.xy+dv/l*1.5*m;
			if(SquadSmoke.InCloud((xy,pos.z+m))){squadsmkshy=true;return true;}
		}
		return false;
	}
}
class SquadHeldSmoke:SquadHeldFrag{states{spawn:SQSG A -1;stop;}} //the smoke can in a marine's hand
