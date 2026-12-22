// Squad Tactics: sniper marine (summon SniperMarine). HD's operator code runs it (wep HDMW_BOSS, gunloaded = rounds in the boss rifle, 10);
// build.py hooks the weapon mode, reload dispatch, sprite (Allied Marines AL17) and translation (black).
// Laser sight: while aiming, a red beam from the rifle to where it points and a dot where it lands. It settles on the target,
// stays on it sqai_snlock s (scaled by distance: 0.6 s under 15 m, 1.35 s at 30 m, 1.6 s at 100 m or more), fires one 7.76 round and works the bolt. Within sqai_snclose m: quick hip shots, laser still on
// (it shows where the shot goes, spread included).
// Holds its spot while it sees the target (no rush, flank, covering fire, firing positions).
// Map start: closer than sqai_sndist m to a player, or no open wedge (every line in sqai_snarc degrees side by side reaches sqai_snview m) = another marine of the mix.
class SniperMarine:HDOperator{
	mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap; //attack first on sight (quickreact.zs)
	default{maxdropoffheight 48; //HD wall climb limit (CheckClimb reads the default)
		health 100; //real health + painchance rolled at spawn from the menu (SquadStats, quickreact.zs)
		painchance 120;
		//$Category "Monsters/Hideous Destructor/Operators"
		//$Title "Sniper Marine"
		//$Sprite "PLAYA1"
		-friendly
		-activatepcross
		hdoperator.user_weapon HDMW_BOSS;
	}
	double snang,snpitch; //where the laser points (from eye height, like the shot)
	bool snlaser; //laser on
	bool snlocked; //laser has settled on the target
	int snlocktics; //tics held on the target
	int snlost; //tics the target has been out of view while aiming
	vector3 snspot; //where it aims: the target, or where it last glimpsed a blurred one
	int snnext; //no new aim before then
	int snshotat; //last shot, aimed or hip (tests)
	int snaimat,snhipat; //last aimed / hip shot (AI log)
	bool snholding; //stays on its spot because it sees you (AI log)
	bool snchecked; //spawn spot checked (map-start spawns only)
	int snopen; //widest open wedge found at the spawn check (degrees)
	double snlong; //longest line
	double sndist; //distance to the nearest player at the spawn check
	bool sncg; //came from a Chaingunner spawn
	override void beginplay(){
		super.beginplay();
		if(sqai_smoke&&sqai_snsmoke){SquadPocket("SquadSmokeGrenadeAmmo",2,true);squadsmokecarrier=true;} //2 smokes, no frags (marinesmoke.zs SquadSmokeSniper)
		else SquadStockFrags();
		snchecked=level.maptime>3; //summoned / spawned mid-map: stays where it is
		let h=SquadMarineCapHandler(EventHandler.Find("SquadMarineCapHandler"));if(h){sncg=h.sncg;h.sncg=false;}
	}
	override void Tick(){
		if(!snchecked&&getage()>=1&&!isfrozen()){
			SnSpotCheck();
			if(bdestroyed)return;
		}
		super.Tick();
		if(snlaser){
			if(health<1||!(InStateSequence(curstate,ResolveState("snipe"))||InStateSequence(curstate,ResolveState("snipefire"))||InStateSequence(curstate,ResolveState("snipehip"))))snlaser=false;
			else if(!isfrozen())SnDraw();
		}
		if(!snlaser&&snbeam.size())SnBeamOff();
	}
	//map-start spot: far from every player and a long open view. Bad spot: a better one within sqai_snmove m it can walk to,
	//else another Zombieman / Shotgun Guy / Chaingunner spawn on the map that has one takes the sniper (sqai_snhand);
	//else (or over sqai_capsniper per sqai_capper enemies) swapped for another marine of the mix it came from
	void SnSpotCheck(){
		snchecked=true;
		let h=SquadMarineCapHandler(EventHandler.Find("SquadMarineCapHandler"));
		double m=HDCONST_ONEMETRE;
		vector3 home=pos;
		bool ok=SnSpotOK();
		string why=SnWhy();
		if(h&&h.snkept>=SquadMarineCapHandler.SnCap()){SnFallback(String.Format("sniper limit reached (%d for %d enemies)",SquadMarineCapHandler.SnCap(),level.total_monsters),why);return;}
		if(ok){if(h)h.snkept++;SquadAILog.Mob(self,"sniper spawn spot kept: "..why);return;}
		if(SnSearch()){if(h)h.snkept++;SquadAILog.Mob(self,String.Format("sniper moved %.1f m to a better spot: %s",(pos.xy-home.xy).length()/m,SnWhy()));return;}
		if(sqai_snhand&&SnHandOff(home,why))return;
		SetOrigin(home,false);FindFloorCeiling();
		SnSpotOK();
		SnFallback(String.Format("sniper spawn spot failed (%s), no better spot within %.0f m%s",sndist<sqai_sndist*m?(snopen<sqai_snarc?"too close and no open view":"too close"):"no open view",double(sqai_snmove),sqai_snhand?" or anywhere else on the map":""),why);
	}
	//widest open wedge at the current spot: lines every 5 degrees all the way round, widest run of side-by-side lines that
	//all reach sqai_snview m; also the nearest player. True = passes both rules.
	double snface; //middle of the widest wedge
	bool SnSpotOK(){
		double d,l,f;int o;
		bool ok=SpotTest(self,gunheight,d,o,l,f);
		sndist=d;snopen=o;snlong=l;snface=f;
		return ok;
	}
	//the spot check from any actor's spot (eye height gh): nearest player, widest open wedge, longest line, wedge middle
	static bool SpotTest(actor a,double gh,out double dist,out int open,out double longl,out double face){
		double m=HDCONST_ONEMETRE,far=sqai_snview*m;
		dist=1e9;
		for(int i=0;i<MAXPLAYERS;i++)if(playeringame[i]&&players[i].mo)dist=min(dist,a.distance3d(players[i].mo));
		open=0;longl=0;face=a.angle;
		FLineTraceData t;
		bool op[72];int nop=0;
		//quick reject: a wedge 15 degrees or wider always holds one of the lines every 15 degrees
		bool pre=sqai_snarc>=15;
		if(pre){
			for(int i=0;i<72;i+=3){a.LineTrace(i*5,8192,0,TRF_THRUACTORS,gh,data:t);longl=max(longl,t.Distance);if(t.Distance>=far){pre=false;break;}}
			if(pre)return false;
		}
		for(int i=0;i<72;i++){
			a.LineTrace(i*5,8192,0,TRF_THRUACTORS,gh,data:t);
			longl=max(longl,t.Distance);
			op[i]=t.Distance>=far;if(op[i])nop++;
		}
		if(nop==72)open=360;
		else for(int i=0;i<72;i++){
			if(!op[i]||op[(i+71)%72])continue; //start of a run
			int n=0;while(op[(i+n)%72])n++;
			if((n-1)*5>open){open=(n-1)*5;face=(i+(n-1)*0.5)*5;}
		}
		return dist>=sqai_sndist*m&&nop>0&&open>=sqai_snarc;
	}
	string SnWhy(){
		return String.Format("%.1f m from you (needs %.0f), widest open wedge %d degrees at %.0f m+ (needs %.0f, longest line %.1f m), from a %s spawn",sndist/HDCONST_ONEMETRE,double(sqai_sndist),snopen,double(sqai_snview),double(sqai_snarc),snlong/HDCONST_ONEMETRE,sncg?"Chaingunner":"Zombieman/Shotgun Guy");
	}
	//walks (checks only, no line specials) from 'from' to 'to' in short steps: step height and drop limits like a real walk
	bool SnWalk(vector3 from,vector2 to){
		SetOrigin(from,false);FindFloorCeiling();
		vector2 d=to-from.xy;
		int steps=max(1,int(ceil(d.length()/16)));
		for(int i=1;i<=steps;i++){
			vector2 nx=from.xy+d*(double(i)/steps);
			if(!CheckMove(nx,PCM_NOACTORS))return false;
			SetOrigin((nx,pos.z),false);FindFloorCeiling();SetZ(floorz);
		}
		return ceilingz-floorz>=height&&TestMobjLocation();
	}
	//best spot within sqai_snmove m (rings every 2 m): widest wedge, ties to the shortest move. Stays there if found.
	bool SnSearch(){
		if(sqai_snmove<=0)return false;
		double m=HDCONST_ONEMETRE,step=2*m,maxr=sqai_snmove*m;
		vector3 home=pos,bp;double bw=-1,bface;
		for(double r=step;r<=maxr+1;r+=step){
			int n=max(8,int(2*3.14159*r/step));
			for(int k=0;k<n;k++){
				if(!SnWalk(home,home.xy+AngleToVector(k*360./n,r)))continue;
				if(!SnSpotOK())continue;
				if(snopen>bw){bw=snopen;bp=pos;bface=snface;}
			}
		}
		if(bw<0){SetOrigin(home,false);FindFloorCeiling();return false;}
		SetOrigin(bp,false);FindFloorCeiling();
		SnSpotOK();angle=bface;spawnpoint=pos;
		return true;
	}
	//another map-start zombie / chaingunner with a good spot (its own or within sqai_snmove m) takes the sniper; this one's
	//spawn becomes a normal marine of its mix
	bool SnHandOff(vector3 home,string why){
		let h=SquadMarineCapHandler(EventHandler.Find("SquadMarineCapHandler"));
		if(!h)return false;
		double m=HDCONST_ONEMETRE,mind=(sqai_sndist-sqai_snmove)*m;
		array<actor> c;
		let it=ThinkerIterator.Create("Actor");actor a;
		while(a=actor(it.Next())){
			if(!a.bismonster||!a.bcountkill||a.bfriendly||a.player||a.health<1||a==self)continue;
			if(SquadLadder.IsMarine(a))continue;
			if(!(a is "ZombieStormtrooper"||a is "UndeadHomeboy"||a is "ZombieShotgunner"||a is "VulcanetteZombie"||a is "UndeadRifleman"))continue;
			if(h.snbad.find(a)<h.snbad.size())continue;
			bool skip=false;
			for(int i=0;i<MAXPLAYERS;i++)if(playeringame[i]&&players[i].mo&&(players[i].mo.distance3d(a)<mind||players[i].mo.CheckSight(a)))skip=true;
			if(!skip)c.push(a);
		}
		while(c.size()){
			int i=random(0,c.size()-1);a=c[i];c.delete(i);
			SetOrigin(a.pos,false);FindFloorCeiling();
			bool moved=false;
			if(!SnSpotOK()){if(!SnSearch()){h.snbad.push(a);continue;}moved=true;}
			else angle=a.angle;
			//take over a: this spawn gets a normal marine, the sniper stands in for a
			name n=SnMixPick();
			let f=actor.Spawn(n,home,NO_REPLACE);
			if(f){
				f.angle=spawnangle;f.bambush=bambush;f.bdormant=bdormant;f.special=special;for(int k=0;k<5;k++)f.args[k]=args[k];
				f.ChangeTid(tid);f.spawnpoint=spawnpoint;f.spawnangle=spawnangle;f.spawnflags=spawnflags;
			}
			sncg=a is "VulcanetteZombie"||a is "UndeadRifleman";
			bambush=a.bambush;bdormant=a.bdormant;special=a.special;for(int k=0;k<5;k++)args[k]=a.args[k];
			ChangeTid(a.tid);spawnpoint=moved?pos:a.spawnpoint;spawnangle=a.spawnangle;spawnflags=a.spawnflags;
			string an=a.GetClassName();
			a.ClearCounters();a.Destroy();
			h.snkept++;
			SquadAILog.Mob(self,String.Format("sniper handed over: its own spot failed (%s), its spawn there became %s; it took the place of the %s%s: %s",why,""..n,an,moved?" (moved to a better spot near it)":"",SnWhy()));
			return true;
		}
		return false;
	}
	name SnMixPick(){
		name n=sncg?SquadMarineCapHandler.CgPick(false,false):SquadAdapt.Pick(sqai_mixzm66,sqai_mixsmg,sqai_mixsg,sqai_mixvulc,sqai_mixrocket,sqai_mixthunder);
		if(n=='')n=sncg?'VulcanetteMarine':'ZM66Marine';
		return n;
	}
	void SnFallback(string s,string why){
		name n=SnMixPick();
		SquadAILog.Mob(self,String.Format("%s: becomes %s, %s",s,""..n,why));
		class<actor> c=n;
		SquadMarineCapHandler.Swap(self,c,NO_REPLACE);
	}
	//angle + pitch from eye height to the target's chest
	vector2 SnWant(){
		vector3 d=level.Vec3Diff(pos+(0,0,gunheight),snspot+(0,0,target.height*0.6));
		return (VectorAngle(d.x,d.y),-VectorAngle(d.xy.length(),d.z));
	}
	bool SnCanSnipe(){
		return abs(wep)==HDMW_BOSS&&gunloaded>0&&!SquadNoMain()&&!squadraised&&!squadzerkend&&level.time>=snnext;
	}
	//beam: a row of thin solid segments (model SquadSnBeam) from the rifle to where the aim line ends, lit like a red laser
	//in dusty air: faint from the side, bright looking back along it (forward scatter), slight dust shimmer; glowing dot
	//with a small red light where it lands; brighter through night vision goggles, unseen in thermal
	array<SquadSnBeam> snbeam;
	SquadSnDot sndot;
	SquadSmokeSpans snsmk; //where the beam crosses smoke: brighter pieces + glow there (lasersight.zs, drawing only)
	void SnBeamOff(){
		for(int i=0;i<snbeam.size();i++)if(snbeam[i])snbeam[i].destroy();
		snbeam.clear();
		if(sndot)sndot.destroy();
	}
	void SnDraw(){
		FLineTraceData t;
		LineTrace(snang,16384,snpitch,0,gunheight,data:t);
		vector3 g=pos+SquadGunPos();
		vector3 d=level.Vec3Diff(g,t.HitLocation);
		double l=d.length();
		if(l<4){SnBeamOff();return;}
		vector3 u=d/l;
		//viewer: night vision = brighter, thermal = no laser
		actor cam=players[consoleplayer].camera;
		double boost=1.;
		vector3 eye=g;
		if(cam){
			eye=SquadSnBeam.CamEye(cam);
			let nv=PortableLiteAmp(cam.FindInventory("PortableLiteAmp"));
			if(nv&&nv.worn)boost=nv.squadthermal?0.:2.5;
		}
		let lc=SquadSnBeam.LayoutCam(g,target); //piece layout: same on every co-op machine
		//colour: the viewer's sqai_sncolor (drawing only; Custom/Rainbow = canvas skin SQLCAN16, painted by SquadLaserHandler)
		int pick=clamp(CVar.GetCVar('sqai_sncolor',players[consoleplayer]).GetInt(),0,SquadLaserDot.RAINBOW);
		int rgb=pick==SquadLaserDot.RAINBOW?SquadLaserDot.Hue(level.maptime):CVar.GetCVar('sqai_sncustom',players[consoleplayer]).GetInt();
		int cc,cg,co,cb;[cc,cg,co,cb]=SquadLaserDot.Cols(pick,rgb);
		int bfr=pick<SquadLaserDot.CUSTOM?pick:SquadLaserDot.SNIPERFRAME;
		vector3 leye=lc?SquadSnBeam.CamEye(lc):g;
		double ba=atan2(u.y,u.x),bp=-asin(clamp(u.z,-1,1));
		//pieces sized by their distance from the viewer's eye (length 15%, thickness 0.15% of it), so the beam looks
		//the same thin line near and far; then all stretched a little to end exactly at the dot
		double bl=l-1.5;
		array<double> segs;
		double sum=0;
		while(sum<bl&&segs.size()<SquadSnBeam.MAXPIECES){
			double sl=max(0.5,SquadSnBeam.LENFAC*level.Vec3Diff(leye,level.Vec3Offset(g,u*sum)).length());
			if(segs.size()==SquadSnBeam.MAXPIECES-1)sl=max(sl,bl-sum); //out of pieces: the last one runs to the end
			segs.push(sl);sum+=sl;
		}
		double fit=sum>0?bl/sum:1.;
		int n=segs.size();
		while(snbeam.size()>n){int k=snbeam.size()-1;if(snbeam[k])snbeam[k].destroy();snbeam.delete(k);}
		double s0=0;
		if(!snsmk)snsmk=new("SquadSmokeSpans");
		if(boost>0)snsmk.Find(g,u,l);else snsmk.Clear();
		for(int i=0;i<n;i++){
			double sl=segs[i]*fit;
			double mid=s0+sl*0.5;
			vector3 p=level.Vec3Offset(g,u*mid);
			s0+=sl;
			let b=i<snbeam.size()?snbeam[i]:null;
			if(!b){
				b=SquadSnBeam(spawn("SquadSnBeam",p,ALLOW_REPLACE));
				if(i<snbeam.size())snbeam[i]=b;else snbeam.push(b);
			}else b.SetOrigin(p,true);
			b.angle=ba;b.pitch=bp;b.frame=bfr;
			b.scale=(sl,sl)/SquadSnBeam.MODELLEN;
			vector3 tc=level.Vec3Diff(p,eye);
			double tl=tc.length(),fw=tl>1?max(0.,(u dot tc)/tl):0.;
			fw*=fw;fw*=fw;fw*=fw; //^8: only close to looking straight down the beam
			b.alpha=min(1.,((0.1+0.6*fw)*boost+0.6*boost*snsmk.At(mid))*SquadSnBeam.Flick(i));
		}
		snsmk.Glow(g,t.HitLocation,g,t.HitLocation,eye,boost,cb);
		vector3 h=t.HitLocation-u*4;
		if(!sndot)sndot=SquadSnDot(spawn("SquadSnDot",h,ALLOW_REPLACE));
		else sndot.SetOrigin(h,true);
		sndot.col=cg;
		if(boost<=0)return;
		vector3 p=level.Vec3Diff(pos,g)+u*(l-1.5);
		double da=min(1.,boost);
		A_SpawnParticle(cc,SPF_FULLBRIGHT,2,1.5,0,p.x,p.y,p.z,startalphaf:da); //hot centre
		A_SpawnParticle(cg,SPF_FULLBRIGHT,2,5,0,p.x,p.y,p.z,startalphaf:0.35*da); //glow
		A_SpawnParticle(co,SPF_FULLBRIGHT,2,12,0,p.x,p.y,p.z,startalphaf:0.12*da); //halo
	}
	override void OnDestroy(){
		SnBeamOff();
		super.OnDestroy();
	}
	void SnStart(){
		if(!target||target.health<1){setstatelabel("see");return;}
		snspot=SquadBlurred(target)?lasttargetpos:target.pos;
		if(sqai_snclose>0&&distance3d(target)<sqai_snclose*HDCONST_ONEMETRE){setstatelabel("snipehip");return;}
		vector2 w=SnWant();
		snang=w.x+frandom(3,6)*randompick(-1,1); //starts off the target, drifts on
		snpitch=w.y+frandom(1.5,3)*randompick(-1,1);
		snlocked=false;snlocktics=0;snlost=0;
		snlaser=true;
		angle=snang;
	}
	//seconds the laser is held on you before the shot: closer is shorter, sqai_snlock scales the curve
	double SnLockTime(){
		double d=target?distance3d(target)/HDCONST_ONEMETRE:100;
		double base;
		if(d<=15)base=0.6;
		else if(d<=30)base=0.6+(1.35-0.6)*(d-15)/15;
		else if(d<=100)base=1.35+(1.6-1.35)*(d-30)/70;
		else base=1.6;
		return SquadLatComp.Snlock(target)*(base/1.5);
	}
	void SnTick(){
		if(!target||target.health<1){snlaser=false;setstatelabel("see");return;}
		if(!SquadSeesBlurred(target)){
			if(++snlost>17){snlaser=false;setstatelabel("see");} //out of view 0.5 s: lock starts over
			return;
		}
		snlost=0;
		lasttargetpos=snspot=target.pos;
		if(sqai_snclose>0&&distance3d(target)<sqai_snclose*HDCONST_ONEMETRE){setstatelabel("snipehip");return;}
		vector2 w=SnWant();
		double da=deltaangle(snang,w.x),dp=w.y-snpitch;
		if(snlocked){snang+=da*0.35;snpitch+=dp*0.35;} //follows a moving target a little behind
		else{snang+=da*0.12+clamp(da,-0.15,0.15);snpitch+=dp*0.12+clamp(dp,-0.1,0.1);} //settles on in about half a second
		if(!snlocked&&abs(deltaangle(snang,w.x))<0.4&&abs(w.y-snpitch)<0.4){snlocked=true;snlocktics=0;}
		angle=snang;
		if(snlocked&&++snlocktics>=int(SnLockTime()*TICRATE))setstatelabel("snipefire");
	}
	//close: swings the laser onto the target fast (up to turn degrees a tic), with the hip-shot spread already in it
	double snhipa,snhipp; //hip-shot spread, picked when the swing starts
	void SnHipStart(){
		if(!target||target.health<1){setstatelabel("see");return;}
		snhipa=frandom(-1.5,1.5);snhipp=frandom(-1.5,1.5);
		snang=angle;snpitch=pitch;
		snlocked=false;snlaser=true;
		SnHipAim(30);
	}
	void SnHipAim(double turn){
		if(!target)return;
		if(!SquadBlurred(target)||SquadSeesBlurred(target))snspot=target.pos; //blurred: swings to the last glimpse only
		vector2 w=SnWant();
		snang+=clamp(deltaangle(snang,w.x+snhipa),-turn,turn);
		snpitch+=clamp(w.y+snhipp-snpitch,-turn,turn);
		angle=snang;
	}
	void SnFire(bool hip){
		if(gunloaded<1||!target)return;
		lasttargetdist=distance3d(target); //SquadMuzzle aims the gun-side shot at this distance along the aim line
		angle=snang; //hip shots too: where the laser points
		pitch=snpitch;
		double inj=(spawnhealth()-health)*0.02+(lastinginjury>0?min(lastinginjury,10)*0.1:0); //hurt = shakier
		angle+=frandom(-inj,inj);pitch+=frandom(-inj,inj);
		gunloaded--;
		A_StartSound("weapons/bigrifle2",CHAN_WEAPON,CHANF_OVERLAP,pitch:1.1);
		A_AlertMonsters();
		HDBulletActor.FireBullet(self,"HDB_776",speedfactor:1.07);
		snshotat=level.time;
		if(hip)snhipat=level.time;else snaimat=level.time;
		snnext=level.time+30;
	}
	//top up from the fullest clip (HD's clip count: rounds = n % 100); the rest of the clip back in a pocket, an empty clip drops
	void SnLoadClip(){
		int n=SquadTakeMag("HD7mClip",1010);
		if(n<0)return;
		int r=n%100,take=min(r,gunmax-max(gunloaded,0));
		gunloaded=max(gunloaded,0)+take;
		r-=take;
		if(r>0)SquadPocket("HD7mClip",r*101);
		else HDMagAmmo.SpawnMag(self,"HD7mClip",0);
	}
	override void A_HDChase(
		statelabel meleestate,
		statelabel missilestate,
		int flags,
		double speedmult
	){
		if(squadgapfly||!SquadHolding()&&squadtc<2&&SquadClimbWall())return; //mid gap jump / wall climb
		SquadNextPlayer(); //co-op: lost its player = onto the next one in view (marinecover.zs)
		if(!target)for(int i=0;i<15;i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return; //reload states: no target = HD's chase goes idle mid-reload
		if(missilestate&&SquadFragFleeRun(flags,speedmult))return; //a live frag near it: runs from it first, every other plan waits
		if(SquadFumbleStep())return; //gun knocked out of its hands by a fall (marinegap.zs)
		if(SquadReloadChase())return; //reload started in the player's view: run to cover first (marinecover.zs)
		bool insight=false;
		if(!squadraised&&meleestate!=NULL){ //not reloading
			if(SquadDerpRunAt(flags,speedmult))return; //picked to go kick a DERP (marinederp.zs)
			if(SquadPinFlee(flags,speedmult))return; //heard a pin pulled past 8 m
			if(SquadHerpHide(flags,speedmult))return; //heard a player HERP and it sees it (marineherp.zs)
			if(SquadSmokeStep(meleestate,missilestate,flags,speedmult))return; //smoke grenade (marinesmoke.zs)
			if(SquadWounded(flags,speedmult))return; //wounded: flee/heal/stim (marinecover.zs)
			if(SquadLadderStep(SquadHolding()))return; //marine ladder (marinegap.zs)
			if(SquadTacReload())return; //quiet moment: tops the rifle up (marinecover.zs)
		if(SquadReactFirst(missilestate))return; //first sight hold
		insight=target&&target.health>0&&SquadSeesBlurred(target);
		if(!insight&&SquadHurtHunt(speedmult,false)){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;SquadReanchor();return;} //hurt target lost: hunt its last spot by route; a shut door on it gets the buster roll (marinebust.zs)
		if(!insight&&missilestate&&SquadTakeCover(missilestate,flags,speedmult))return; //only while it can't see you: never leaves a firing spot
			if(SquadSidestep(missilestate,flags,speedmult))return; //ally in the line of fire: step sideways first (quickreact.zs)
			if(insight&&SnCanSnipe()){
				lasttargetpos=target.pos;
				wep=HDMW_BOSS;
				setstatelabel("snipe");
				return;
			}
			if(abs(wep)==HDMW_BOSS&&gunloaded>0&&!SquadNoMain())missilestate=null; //rifle: own rhythm above, no HD shot pick (bolt still cycling)
			if(!SquadAllDry())meleestate="squadnomelee"; //no punching while any ammo is left
		}
		if(SquadGapJump(SquadHolding()))return; //gap jump (marinegap.zs)
		bool hold=SquadHolding()||insight; //sees you: stays on its spot
		snholding=insight&&!SquadHolding();
		if(!hold&&SquadSrMove(meleestate,missilestate,flags,speedmult))return; //search for you (marinesearch.zs)
		if(SquadRouteChase(speedmult,flags,!hold&&squadtc<2&&!SquadLadBusy())){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;SquadReanchor();return;} //out of sight, walls between: walk the route
		state before=curstate;
		super.A_HDChase(meleestate,missilestate,hold?flags|CHF_DONTMOVE:SquadLeash(flags),speedmult);
		squadwndknown=lasttargetpos; //HD's own chase moves it: not a fresh hearing
		if(hold)SquadHoldPose(before);
		else SquadHerpStep(); //no step into a heard HERP's view (marineherp.zs)
	}
	override void deathdrop(){
		if(getage()>=35&&!bhasdropped){ //the boss rifle with what it has left, round chambered if any
			let g=DropNewWeapon("BossRifle");
			if(g){
				int n=max(gunloaded,0);
				g.weaponstatus[BOSSS_MAG]=max(n-1,0);
				g.weaponstatus[BOSSS_CHAMBER]=n>0?2:0;
				g.weaponstatus[BOSSS_RECASTS]=0;
				g.weaponstatus[0]&=~BOSSF_RECAST;
				//its laser sight stays mounted on the rifle (lasersight.zs; the player can take it off)
				if(sqai_laser&&SquadAI.Roll(sqai_lasersniper))g.weaponstatus[HDWEP_MODFLAGS]|=SquadLaserSight.MOUNTED|SquadLaserSight.LIT;
			}
		}
		super.deathdrop(); //pistol
	}
	states{
	snipe:
		#### E 0 SnStart();
	snipeloop:
		#### E 1 SnTick();
		loop;
	snipehip: //close: quick hip shot, laser on
		#### E 1 SnHipStart();
		#### EEE 1 SnHipAim(30);
		#### EEEEEEE 1 SnHipAim(90);
		#### F 2 bright light("SHOT") SnFire(true);
		goto snipebolt;
	snipefire:
		#### F 2 bright light("SHOT") SnFire(false);
	snipebolt:
		#### E 6{snlaser=false;}
		#### E 0 A_JumpIf(gunloaded<1,"see");
		#### E 10{
			A_StartSound("weapons/boltback",8);
			A_SpawnItemEx("HDSpent7mm",0,-4,gunheight-4,frandom(-1,1),frandom(-4,-2),frandom(2,4),0,SXF_NOCHECKPOSITION);
		}
		#### E 8 A_StartSound("weapons/boltfwd",8);
		goto see;
	reloadboss: //bolt open, rounds stripped in from a clip, bolt shut
		#### A 4 A_StartSound("weapons/boltback",8);
		#### AB 4 A_HDChase(null,null,CHF_FLEE);
		#### C 6{
			A_StartSound("weapons/bossload",8,volume:0.7);
			SnLoadClip();
		}
		#### D 6 A_HDChase(null,null,CHF_FLEE);
		#### A 4 A_StartSound("weapons/boltfwd",8);
		---- A 0 setstatelabel("see");
	}
}
//one piece of the sniper's laser beam: a thin red box (models/sqbeam), bright, see-through
class SquadSnBeam:Actor{
	const MODELLEN=100.; //model length at scale 1, thickness 1 (build.py SNBEAM_MODELDEF Scale 100 1 1)
	const LENFAC=0.15; //piece length per unit of distance from the viewer; thickness is 1/100 of the length (~1.5 px at 1080p)
	const MAXPIECES=80;
	default{
		+nointeraction +noblockmap +notonautomap +bright
		renderstyle "add";alpha 0.55;radius 1;height 1;
	}
	//co-op runs the same game on every machine: how many pieces exist and their lengths must not depend on who sits at
	//this one, so in a netgame the layout is made for one player picked the same way everywhere (want if it is a player,
	//else the nearest player to at that isn't skip, else skip); alone it is your own view
	static actor LayoutCam(vector3 at,actor want=null,actor skip=null){
		if(!multiplayer)return players[consoleplayer].camera;
		if(want&&want.player&&want.health>0)return want;
		actor best=null;double bd=0;
		for(int i=0;i<MAXPLAYERS;i++){
			if(!playeringame[i])continue;
			let mo=players[i].mo;
			if(!mo||mo==skip)continue;
			double dd=level.Vec3Diff(at,mo.pos).length();
			if(!best||dd<bd){best=mo;bd=dd;}
		}
		return best?best:skip;
	}
	//eye spot of a camera (players: view height + HD's view offset)
	static vector3 CamEye(actor cam,bool vp=false){
		vector3 e=cam.pos+(0,0,cam.player?cam.player.viewz-cam.pos.z:cam.height*0.8);
		if(vp&&cam.viewpos)e+=cam.viewpos.offset;
		return e;
	}
	//0.8-1 flicker per piece and tic without the game's random numbers (draw-only values may differ between co-op machines,
	//random calls may not)
	static double Noise(int i){double x=sin(level.maptime*57.3+i*131.7)*43758.5453;return x-floor(x);} //0-1
	static double Flick(int i){return 0.8+0.2*Noise(i);}
	states{
	spawn:
		SQLB A -1 bright;
		stop;
	}
}
//small red light where the sniper's laser lands (tints the wall or whoever it is on)
class SquadSnDot:Actor{
	default{+nointeraction +noblockmap +notonautomap radius 1;height 1;}
	bool lit;int col,litcol; //light colour (set by the sniper each tic: the viewer's sqai_sncolor)
	//light on only when the viewer wants it (sqai_snlight, per player), drawing only
	override void Tick(){
		super.Tick();
		bool want=CVar.GetCVar('sqai_snlight',players[consoleplayer]).GetBool();
		if(!col)col=0xff1010; //not set yet: red
		if(want&&(!lit||litcol!=col)){A_AttachLight('sndot',DynamicLight.PointLight,col,10,10);litcol=col;}
		else if(!want&&lit)A_RemoveLight('sndot');
		lit=want;
	}
	states{
	spawn:
		TNT1 A -1;
		stop;
	}
}
