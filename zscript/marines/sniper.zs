// Squad Tactics: sniper marine (summon SniperMarine). HD's operator code runs it (wep HDMW_BOSS, gunloaded = rounds in the boss rifle, 10);
// build.py hooks the weapon mode, reload dispatch, sprite (Allied Marines AL17) and translation (black).
// Laser sight: while aiming, a red beam from the rifle to where it points and a dot where it lands. It settles on the target,
// stays on it sqai_snlocknear s (15 m or closer) to sqai_snlock s (100 m or more), fires one 7.76 round and works the bolt. Within sqai_snclose m: quick hip shots, laser still on
// (it shows where the shot goes, spread included).
// Guards a post: holds its spot while it sees the target, never chases; smoke and a sprint to a new post when the target closes in.
// Map start: closer than sqai_sndist m to a player, or no open wedge (every line in sqai_snarc degrees side by side reaches sqai_snview m) = another marine of the mix.
class SniperMarine:HDOperator{
	mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase; //attack first on sight (quickreact.zs)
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
	int snmix; //which spawn's marine mix it came from (SquadMarineCapHandler.MixPick)
	bool squadselfroll; //rolled selfish at spawn
	override bool SquadLoner(){return squadselfroll&&!squadzerkend;}
	override void beginplay(){
		squadselfish=squadselfroll=SquadAI.Roll(sqai_snselfish); //no teamwork
		super.beginplay();
		if(sqai_smoke&&sqai_snsmoke){SquadPocket("SquadSmokeGrenadeAmmo",2,true);squadsmokecarrier=true;} //2 smokes, no frags (marinesmoke.zs SquadSmokeSniper)
		else SquadStockFrags();
		snchecked=level.maptime>3; //summoned / spawned mid-map: stays where it is
		let h=SquadMarineCapHandler(EventHandler.Find("SquadMarineCapHandler"));if(h){snmix=h.snmix;h.snmix=0;}
	}
	override void Tick(){
		if(!snchecked&&getage()>=1&&!isfrozen()){
			SnSpotCheck();
			if(bdestroyed)return;
		}
		super.Tick();
		if(!snposton&&getage()>=2){snpost=pos;snposton=true;}
		if(snlaser){
			if(health<1||!(InStateSequence(curstate,ResolveState("snipe"))||InStateSequence(curstate,ResolveState("snipefire"))||InStateSequence(curstate,ResolveState("snipehip"))||SnRunning()))snlaser=false;
			else if(!isfrozen())SnDraw();
		}
		if(!snlaser&&snbeam.size())SnBeamOff();
		SnRunTick();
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
		return String.Format("%.1f m from you (needs %.0f), widest open wedge %d degrees at %.0f m+ (needs %.0f, longest line %.1f m), from a %s spawn",sndist/HDCONST_ONEMETRE,double(sqai_sndist),snopen,double(sqai_snview),double(sqai_snarc),snlong/HDCONST_ONEMETRE,snmix==1?"Chaingunner":snmix==4?"Shotgun Guy":snmix==5?"Imp":"Zombieman");
	}
	//walks (checks only, no line specials) from 'from' to 'to' in short steps: step height and drop limits like a real walk
	bool SnWalk(vector3 from,vector2 to){
		SetOrigin(from,false);FindFloorCeiling();
		vector2 d=to-from.xy;
		int steps=max(1,int(ceil(d.length()/16)));
		for(int i=1;i<=steps;i++){
			vector2 nx=from.xy+d*(double(i)/steps);
			if(!SquadCheckWalls(nx))return false;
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
				f.angle=spawnangle;f.bambush=bambush;if(bdormant)f.Deactivate(null);f.special=special;for(int k=0;k<5;k++)f.args[k]=args[k];
				f.ChangeTid(tid);f.spawnpoint=spawnpoint;f.spawnangle=spawnangle;f.spawnflags=spawnflags;
			}
			snmix=SquadMarineCapHandler.MixOf(a);
			bambush=a.bambush;if(a.bdormant)Deactivate(null);else Activate(null);special=a.special;for(int k=0;k<5;k++)args[k]=a.args[k];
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
		name n=SquadMarineCapHandler.MixPick(snmix,false,false);
		if(n=='')n=snmix==1?'VulcanetteMarine':'ZM66Marine';
		return n;
	}
	void SnFallback(string s,string why){
		name n=SnMixPick();
		SquadAILog.Mob(self,String.Format("%s: becomes %s, %s",s,""..n,why));
		class<actor> c=n;
		SquadMarineCapHandler.Swap(self,c,NO_REPLACE);
	}
	//where on its target it aims: chest, or the first of head, either side and legs its gun line reaches when cover hides the chest
	int snaimk,snsettle,snwait; //which one; tics spent settling on; tics the shot has waited for a clear line
	vector3 SnAimOff(int k){
		double h=target.height;
		if(k==1)return (0,0,h*0.9);
		if(k==4)return (0,0,h*0.2);
		if(k<1)return (0,0,h*0.6);
		vector2 d=level.Vec2Diff(pos.xy,target.pos.xy);
		if(d==(0,0))return (0,0,h*0.6);
		d=d.unit()*target.radius*(k==2?0.6:-0.6);
		return (d.y,-d.x,h*0.6);
	}
	int SnLineTo(int k){return SquadLineFrom(pos+SquadGunPos(),target.pos+SnAimOff(k),target,0.25*HDCONST_ONEMETRE);}
	//0 its gun line is clear (snaimk may have moved to a spot that is), 1 a teammate in it, 2 only wall
	int SnLine(){
		int r=SnLineTo(snaimk);
		if(r<2)return r;
		for(int k=0;k<5;k++)if(k!=snaimk&&!SnLineTo(k)){snaimk=k;return 0;}
		return 2;
	}
	//angle + pitch from eye height to where it aims
	vector2 SnWant(){
		vector3 d=level.Vec3Diff(pos+(0,0,gunheight),snspot+SnAimOff(snaimk));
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
			if(nv&&nv.worn)boost=nv.squadthermon?0.:2.5;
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
			b.Shine(((0.1+0.6*fw)*boost+0.6*boost*snsmk.At(mid))*SquadSnBeam.Flick(i));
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
	//Aims through its own smoke (grey, smoke.zs), nobody else's: only for the careful shot, and that aim takes sqai_snthruadd s longer.
	//To start one it has to be looking the right way: you within SNTHRUDEG degrees of where it last knew you
	const SNTHRUDEG=10;
	bool snthru; //its own smoke was in the way during this aim
	bool SnScope(bool aiming=false){
		if(!sqai_snthru||!target||abs(wep)!=HDMW_BOSS||gunloaded<1||SquadNoMain()||squadraised||squadzerkend||distance3d(target)<sqai_snclose*HDCONST_ONEMETRE)return false;
		if(aiming)return true;
		vector2 v=level.Vec2Diff(pos.xy,lasttargetpos.xy);
		return absangle(AngleTo(target),VectorAngle(v.x,v.y))<=SNTHRUDEG;
	}
	void SnStart(){
		snthru=false;snaimk=0;snsettle=0;snwait=0;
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
	//seconds the laser is held on you before the shot: sqai_snlocknear up to 15 m, halfway to sqai_snlock at 30 m, all of it at 100 m
	double SnLockTime(){
		double d=target?distance3d(target)/HDCONST_ONEMETRE:100;
		double k=d<=30?0.5*max(0,d-15)/15:0.5+0.5*min(70,d-30)/70;
		double near=SquadLatComp.Snlocknear(target);
		return near+(SquadLatComp.Snlock(target)-near)*k+(snthru?sqai_snthruadd:0.);
	}
	void SnTick(){
		if(!target||target.health<1){snlaser=false;setstatelabel("see");return;}
		if(!SquadSeesBlurred(target,SnScope(true))){
			if(++snlost>17){
				SquadAILog.Every(self,"snlost",3,String.Format("sniper: lost sight of you %s%s",snlocked?String.Format("%.1f s into the hold",snlocktics/double(TICRATE)):"while lining up",SquadBlurred(target)?" (blurred)":""));
				snlaser=false;setstatelabel("see");
			} //out of view 0.5 s: lock starts over
			return;
		}
		snlost=0;
		lasttargetpos=snspot=target.pos;
		squadsmksaw=snquiet=level.time;
		if(!snthru&&SquadSmoke.Blocks(self,target)){snthru=true;SquadAILog.Every(self,"snthru",5,String.Format("sniper: aims at you through its own smoke, %.2f s longer",sqai_snthruadd));}
		if(!snlocked&&SnClosing()){snmvchk=0;snlaser=false;setstatelabel("see");return;} //moves first
		if(sqai_snclose>0&&distance3d(target)<sqai_snclose*HDCONST_ONEMETRE){setstatelabel("snipehip");return;}
		vector2 w=SnWant();
		double da=deltaangle(snang,w.x),dp=w.y-snpitch;
		if(snlocked){snang+=da*0.35;snpitch+=dp*0.35;} //follows a moving target a little behind
		else{ //settles on in about half a second; the longer it takes the faster it catches up, so running across only buys time
			double more=0.01*max(0,++snsettle-10);
			snang+=da*0.12+clamp(da,-0.15-more,0.15+more);snpitch+=dp*0.12+clamp(dp,-0.1-more,0.1+more);
		}
		if(!snlocked&&abs(deltaangle(snang,w.x))<0.4&&abs(w.y-snpitch)<0.4){snlocked=true;snlocktics=0;SquadAILog.Every(self,"snlock",5,String.Format("sniper: locked on at %.0f m, fires in %.1f s",distance3d(target)/HDCONST_ONEMETRE,SnLockTime()));}
		angle=snang;
		int need=int(SnLockTime()*TICRATE);
		if(snlocked)snlocktics++;
		bool due=snlocked&&snlocktics>=need;
		if(!due&&level.time%5)return;
		int was=snaimk,r=SnLine();
		if(!due)return;
		if(snaimk!=was){snlocktics=need-6;return;} //swings to it first
		if(!r){setstatelabel("snipefire");return;}
		SquadAILog.Every(self,"snwait",5,r==1?"sniper: a teammate is in its line, waits":"sniper: only cover in its line, holds fire");
		if(++snwait>TICRATE){snlaser=false;setstatelabel("see");} //still blocked after 1 s: looks for another spot, then aims anew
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
		if(SquadSeesBlurred(target))snspot=target.pos; //out of sight (wall, smoke, gas, darkness, blurred): swings to the last glimpse only
		vector2 w=SnWant();
		snang+=clamp(deltaangle(snang,w.x+snhipa),-turn,turn);
		snpitch+=clamp(w.y+snhipp-snpitch,-turn,turn);
		angle=snang;
	}
	//Quick shot on the run: sprinting to a new post with you in sight within sqai_snrunm m, it swings the rifle round and fires.
	//Rolled anew every second of the sprint (sqai_snrunchance): won = fires once its line is clear in that second.
	//The walk goes on at full pace all through (pinged every tic) and the bolt is worked while running
	bool snrunshot; //won this second's roll, not fired yet
	int snrunroll,snrunchk,snboltat; //next roll; next look; the bolt opens then
	bool SnRunning(){return InStateSequence(curstate,ResolveState("sniperun"));}
	bool SnRunSees(){return target&&target.health>0&&SquadSees(target)&&SquadLineFrom(pos+SquadGunPos(),target.pos+(0,0,target.height*0.6),target)==0;}
	bool SnRunReady(){
		if(level.time>=snrunroll){snrunroll=level.time+TICRATE;snrunshot=SquadAI.Roll(sqai_snrunchance);}
		if(!snrunshot||level.time<snrunchk||squadsmokeat||!SnCanSnipe()||abs(pos.z-floorz)>1)return false;
		let w=squadrw;if(!w||w.status!=1||w.trip||w.doorwait||w.jgo)return false; //at a door, switch, jump or ladder: that first
		snrunchk=level.time+3;
		return target&&distance3d(target)<=sqai_snrunm*HDCONST_ONEMETRE&&SquadSeesBlurred(target)&&SnRunSees();
	}
	void SnRunStart(){ //from the hip: a wide throw-off picked now, the laser shows it
		SnHipStart();
		snhipa=frandom(-sqai_snrunoff,sqai_snrunoff);snhipp=frandom(-sqai_snrunoff,sqai_snrunoff);
	}
	void SnRunAim(double turn){
		if(snmv==1)SquadRwStep(SRW_ENGI,snto,SnPace(sqai_snsprint)); //keeps running
		squadworkat=level.time;
		if(!SnRunSees()){snlaser=false;snrunchk=level.time+10;setstatelabel("see");return;} //out of sight, or someone in the line: just runs on
		SnHipAim(turn);
	}
	void SnRunFire(){
		if(snmv==1)SquadRwStep(SRW_ENGI,snto,SnPace(sqai_snsprint));
		if(gunloaded<1||!target)return;
		SquadAILog.Mob(self,String.Format("sniper: quick shot on the run at %.0f m",distance3d(target)/HDCONST_ONEMETRE));
		snrunshot=false;snboltat=level.time+8;
		SnFire(true);
	}
	void SnRunTick(){
		if(squadrw&&squadrwby==SRW_ENGI)squadrw.face=!SnRunning(); //the walk doesn't turn it back while it aims
		if(isfrozen())return;
		if((snmv==1||snmv==3)&&health>0){let rs=FindState("roam");if(rs&&InStateSequence(curstate,rs))SetStateLabel("see");} //sprinting: never stops to look round (HD's unseen-target search)
		if(snmv==1&&health>0&&InStateSequence(curstate,ResolveState("reloadboss"))){ //reloads on the run
			int r=SquadRwStep(SRW_ENGI,snto,SnPace(sqai_snsprint));
			if(!r||r==4)SquadRwGo(SRW_ENGI,snto,SnPace(sqai_snsprint)); //the reload dropped its walk
		}
		if(!snboltat)return;
		if(health<1){snboltat=0;return;}
		if(level.time==snboltat){
			A_StartSound("weapons/boltback",8);
			A_SpawnItemEx("HDSpent7mm",0,-4,gunheight-4,frandom(-1,1),frandom(-4,-2),frandom(2,4),0,SXF_NOCHECKPOSITION);
		}else if(level.time>=snboltat+10){snboltat=0;A_StartSound("weapons/boltfwd",8);}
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
	//Guards a post, the spot it spawned at: never chases, hunts, flanks or searches. Without you in sight it changes places within
	//sqai_snpost m of it now and then. You close in within sqai_snsmokerange m: smoke between you (if it has one ready) and a sprint
	//to a new spot farther off, which is its post from then on. Nowhere to go = stands and shoots
	vector3 snpost;bool snposton;
	int snmv,snmvat,snmvnext,snmvchk; //0 on its spot, 1 sprinting to a new post, 2 changing places, 3 back to its post; started; none before; next look
	vector2 snto;int snquiet,snroamat; //where to; last tic it saw you; next change of places
	const SNREST=3; //s at a new post before it moves again
	override bool SquadStaysPut(){return sqai_snpost>0&&snposton&&health>0&&!squadraised&&!SquadZed()&&!squadzerkend&&!squadkami;}
	void SnMoveStop(string why){
		if(!snmv)return;
		SquadAILog.Mob(self,"sniper: "..(snmv==1?"move to a new post":snmv==2?"change of places":"way back to its post").." ends, "..why);
		SquadRwEnd(SRW_ENGI);
		if(snmv==1){snpost=pos;snmvnext=level.time+SNREST*TICRATE;}
		snmv=0;snroamat=level.time+SquadAI.Secs(8,15);
		SquadReanchor();
	}
	bool SnClosing(){ //you come at it, in its sight
		if(!SquadStaysPut()||snmv==1||level.time<snmvnext||level.time<snmvchk||!SquadFoe(target)||target.health<1)return false;
		snmvchk=level.time+5;
		if(SquadSmokeCloser(sqai_snsmokerange)>=0)return true;
		return distance2d(target)<min(sqai_snclose,sqai_snsmokerange)*HDCONST_ONEMETRE&&SquadSees(target);
	}
	//best spot by walking within maxw. flee: farther from you, never past you on the way, with a view of where you are if there is one.
	//else within sqai_snpost m of its post, with a view of where it last knew you
	bool SnPick(double maxw,bool flee){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done||!target)return false;
		array<int> ps;array<double> ds;
		if(h.Reach(pos.xy,maxw,ps,ds)<0||!ps.size())return false;
		double m=HDCONST_ONEMETRE;
		vector3 at=flee?target.pos:lasttargetpos,eye=at+(0,0,target.height*0.85);
		double d=level.Vec2Diff(pos.xy,at.xy).length(),best=-1e9;int bp=-1;
		int step=max(1,ps.size()/150);
		for(int i=random(0,step-1);i<ps.size();i+=step){
			int p=ps[i];vector2 v=(h.px[p],h.py[p]);
			double far=level.Vec2Diff(v,at.xy).length();
			if(ds[i]<(flee?8:3)*m)continue;
			if(flee?far<d+5*m||h.ReachNear(p,at.xy,d*0.7):far<sqai_snsmokerange*m||level.Vec2Diff(v,snpost.xy).length()>sqai_snpost*m)continue;
			double z=level.PointInSector(v).floorplane.ZAtPoint(v);
			double sc=flee?min(far/m,40)-ds[i]/m*0.4:frandom(0,8);
			if(sc+12<=best)continue;
			if(SquadPointSeen(eye,(v,z+height*0.85),target))sc+=12;
			if(sc<=best||SquadSpotBad((v,z)))continue;
			if(!flee&&z<pos.z-maxstepheight&&!h.SameWay(h.Near(pos.xy),p,sqai_rtjump&&SquadRtJumps()))continue; //down a ledge with no way back up to its post
			bool fits=SquadFitsAt((v,z));
			if(!fits)continue;
			best=sc;snto=v;bp=p;
		}
		if(bp<0)return false;
		if(flee){ //the way there, for its smoke
			array<int> w;for(int p=bp;p>=0;p=h.rpar[p])w.push(p);
			snwx.clear();snwy.clear();snwd.clear();
			vector2 a=pos.xy;
			for(int i=w.size()-2;i>=0;i--){vector2 b=(h.px[w[i]],h.py[w[i]]);SquadWayPush(snwx,snwy,snwd,a,b);a=b;} //the first patch is the one it stands on
		}
		return true;
	}
	array<double> snwx,snwy,snwd; //the way to its new post, 1 m apart; walked so far
	//over the way it is about to run: where the cloud hides it from you for most of the run and its first 3 s there, each metre at
	//the time it gets to it (the can pops about 2 s after the throw), right on the way before a little to your side of it
	bool SnThrowSmoke(){
		if(!sqai_snsmoke||!SquadSmokeOK(true)||!SquadSees(target)||!snwd.size())return false;
		double m=HDCONST_ONEMETRE;
		if(!SquadSmokeOver(snwx,snwy,snwd,max(1.,sqai_snsprint*m),2.,3,HDMobBase(self),target,SquadEyeOf(target),OVER_SNIPER))return false;
		SquadAILog.Mob(self,String.Format("sniper: smoke over its way, %.0f m off, should hide %d of %d m in your view",level.Vec2Diff(pos.xy,squadovat).length()/m,squadovhid,squadovof));
		return SquadSmokeAim(squadovat,4,10);
	}
	double SnPace(double ms){return ms*HDCONST_ONEMETRE/TICRATE/max(speed*0.29,1.);} //m/s as the route walk's pace
	void SnMoveStart(int kind,string what){
		SquadDropPlans(DRP_FALLBACK,"sniper move");
		snlaser=false;snmv=kind;snmvat=level.time;
		snrunshot=false;snrunroll=0;
		SquadAILog.Mob(self,String.Format("sniper: %s, %.0f m off",what,level.Vec2Diff(pos.xy,snto).length()/HDCONST_ONEMETRE));
	}
	override bool SquadOwnPlan(int flags,double speedmult){
		if(!SquadStaysPut()){SnMoveStop("other plan");return false;}
		int now=level.time;double m=HDCONST_ONEMETRE;
		if(SquadLadBusy()){
			if(snmv&&SquadRwOf(SRW_ENGI)&&squadrw.jgo)SquadRwStep(SRW_ENGI,snto); //a ladder on its way: the ladder code moves it
			else SnMoveStop("other plan");
			return false;
		}
		if(squadbustph||squadwph||squadnadeat){SnMoveStop("other plan");return false;}
		bool sees=SnSees();
		if(sees){snquiet=now;snroamat=now+SquadAI.Secs(8,15);if(snmv>1)SnMoveStop("sees you");}
		if(SnClosing()){
			if(SnPick(40*m,true)){
				SnMoveStop("you close in");
				SnMoveStart(1,String.Format("you closed in to %.1f m: sprints to a new post",distance2d(target)/m));
				if(SnThrowSmoke())return true;
			}else{snmvnext=now+TICRATE;SquadAILog.Every(self,"snstay",10,"sniper: you close in, nowhere to go, stands and shoots");}
		}
		if(!snmv&&!sees&&now-snquiet>=3*TICRATE){
			snpost=SquadPostClear(snpost);
			double off=level.Vec2Diff(pos.xy,snpost.xy).length();
			if(off>sqai_snpost*m){
				if(level.Vec2Diff(lasttargetpos.xy,snpost.xy).length()<sqai_snsmokerange*m)snpost=pos; //you are there now: stays here instead
				else{snto=snpost.xy;SnMoveStart(3,"back to its post");}
			}else if(!snroamat)snroamat=now+SquadAI.Secs(8,15);
			else if(now>=snroamat){
				if(SnPick(sqai_snpost*2*m,false))SnMoveStart(2,"changes places");
				else snroamat=now+SquadAI.Secs(8,15);
			}
		}
		if(!snmv)return false;
		if(!squadsmokefriendly&&snmv==1)squadsmokefriendly=SquadSmokePlanCloud(HDMobBase(self),snmvat); //its own screen
		double pace=SnPace(snmv==2?2.:sqai_snsprint);
		squadrlskip=max(squadrlskip,now+TICRATE*3);
		int r=now-snmvat>TICRATE*30?-1:SquadRwStep(SRW_ENGI,snto,pace);
		if(!r||r==4){SquadRwGo(SRW_ENGI,snto,pace);r=1;}
		else if(r==3){SquadRwAgain();r=1;}
		if(r==1){
			if(snmv==1&&SnRunReady()){SnRunStart();setstatelabel("sniperun");return true;}
			SquadWorkChase(flags,speedmult);return true;
		}
		if(r<0&&snmv==3)snpost=pos;
		SnMoveStop(r<0?"can't get there":"there");
		return false;
	}
	//exceptions to the shared decision list (quickreact.zs SquadChaseBody)
	override bool SquadSkips(int step){
		switch(step){
		case SKP_URGE:return level.time<snnext; //bolt still cycling
		case SKP_ZERK:case SKP_KAMIFRAG:case SKP_EXEC:case SKP_PUNCH:case SKP_HERPBOOM:case SKP_REGROUP:case SKP_CAMPNADE:case SKP_RUSH:case SKP_SCAVENGING:return true;
		case SKP_SMOKEFACE:return !targetinsight&&SnSees(); //aims through its own smoke instead of blind shots
		case SKP_FLANK:case SKP_FIREPOS:return SquadStaysPut();
		}
		return false;
	}
	bool SnSees(){return target&&target.health>0&&SquadSeesBlurred(target,SnScope());}
	override int SquadOwnMode(out statelabel meleestate,out statelabel missilestate,out int flags,out double speedmult){
		bool sees=SnSees();
		snholding=sees&&!SquadHolding();
		if(!SquadAllDry())meleestate="squadnomelee"; //no punching while any ammo is left
		if(SquadStaysPut()){
			squadrushtil=0;squadhitat=0;
			if(squadsrph)SquadSrStop(5);
			if(squadfl)SquadFlStop();
			if(squadfpon)SquadFpStop(0);
			if(!squadwndstate&&!squadfb)squadtc=0;
			return SOWN_HOLD;
		}
		return sees?SOWN_HOLD:0; //sees you: stays on its spot
	}
	override bool SquadOwnShot(out statelabel missilestate,bool early){
		if(SnCanSnipe()&&SnSees()&&(!early||CanDoMissile(true,distance3d(target),missilestate))){
			lasttargetpos=target.pos;
			wep=HDMW_BOSS;
			setstatelabel("snipe");
			return true;
		}
		if(!early&&abs(wep)==HDMW_BOSS&&gunloaded>0&&!SquadNoMain())missilestate=null; //rifle: own rhythm above, no HD shot pick (bolt still cycling)
		return false;
	}
	override void SquadOwnHunt(){SquadReanchor();}
	//hip shot at a spot it can't see (covering fire)
	override bool SquadBlindShot(statelabel missilestate){
		if(abs(wep)!=HDMW_BOSS||SquadNoMain())return super.SquadBlindShot(missilestate); //pistol
		if(!SnCanSnipe())return false;
		snspot=lasttargetpos;snaimk=0;
		wep=HDMW_BOSS;
		setstatelabel("snipehip");
		return true;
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
	sniperun: //on the run to a new post: legs keep going, one shot from the hip, never raises the rifle to aim
		#### AAABBBCCC 1 SnRunAim(20); //about a third of a second in all
		#### DDD 1 SnRunAim(90);
		#### F 2 bright light("SHOT") SnRunFire();
		#### A 0{snlaser=false;}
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
	const GAIN=5.4; //thin beam: one colour this strong is as easy to see as a white one
	void Shine(double a){alpha=clamp(a*GAIN,0.,1.);}
	default{
		+nointeraction +noblockmap +notonautomap +bright
		renderstyle "translucent";alpha 0.55;radius 1;height 1;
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
