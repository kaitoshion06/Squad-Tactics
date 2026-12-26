// Squad Tactics marine movement: gap jumps, fall fumble, marine ladders
mixin class SquadGap{ //every marine class mixes this in
	int squadgapcd; //gap jump allowed again at this level.time
	int squadgapseen; //squadgapcd the leash last saw (a new value = it jumped)
	SquadGapLand squadgapfly; //mid gap jump
	bool squadgaphold; //a jump found this tic was held off for a walking route (SquadWalkFirst): no other direction tried
	int squadgapsaw; //last chase tic it saw its target (no going down a ledge after it until 10 s unseen)
	//gap jump: at a ledge with a same-height floor across, jump it (widest gap: Vulcanette/Rocket/BFG 3.5 m, SMG/Chainsaw 6 m, rest 5 m), 5-8 s cooldown
	//true = mid-jump or just jumped: the caller skips the rest of its chase
	bool SquadGapJump(bool hold=false){
		if(squadgapfly||SquadRtOn()&&!SquadLadWaiting())return true; //mid-air / a route's jump, ladder or climb under way (SquadRtMove)
		if(SquadLadWaiting()||level.time<squadgapcd||health<1||pos.z>floorz||hold||SquadRouteBack())return false; //falling back / walking a route: no jumps toward you
		if(SquadClimbWall())return true;
		squadgaphold=false;
		if(target&&SquadGapTry(AngleTo(target)))return true;
		return !squadgaphold&&SquadGapTry(angle);
	}
	//wall climb, HD's CheckClimb made one go (HD's stops each tic the marine leaves its chase, e.g. to shoot when its head clears the edge; takes over HD's climb mid-wall):
	//heading for its target (out of sight or higher up), wall right ahead rising more than a step up to the class limit
	//(default maxdropoffheight, as HD: 64, Vulcanette/Rocket/BFG 48), room on top (the engine's move check at ledge height, as HD)
	bool SquadClimbWall(){
		let t=target;
		if(SquadStaysPut()||SquadRouteBack())return false; //guarding an area / falling back / walking a route: never climbs toward you on the way
		if(health<1||squadladph||!t||t.health<1||IsFriend(t)||absangle(angle,AngleTo(t))>70||(t.pos.z<=pos.z+maxstepheight&&CheckSight(t)))return false;
		double e,top;
		for(e=radius;e<=radius*HDCONST_SQRTTWO+1;e+=2){top=GetZAt(e);if(top>pos.z+maxstepheight)break;}
		if(top<=pos.z+maxstepheight||top>floorz+default.maxdropoffheight||ceilingz<top+height||GetZAt(e,flags:GZF_CEILING)<top+height)return false;
		vector2 land=pos.xy+AngleToVector(angle,e+radius+2);
		if(!level.IsPointInLevel((land,top+1))||abs(level.PointInSector(land).floorplane.ZAtPoint(land)-top)>maxstepheight)return false;
		double z0=pos.z;SetZ(top);bool ok=CheckMove(land);SetZ(z0);
		if(!ok||SquadCrushHandler.LandEarly(self,land,AngleToVector(angle))||SquadWalkFirst())return false; //a walking route to its target: walks it instead (marineroute.zs)
		let c=new("SquadWallClimb");c.mob=self;c.upz=top;c.land=land;squadgapfly=c;
		squadgapcd=level.time+TICRATE; //new value = the leash re-anchors on the ledge
		return true;
	}
	double SquadGapMax(){return ((self is "VulcanetteMarine"||self is "RocketMarine"||self is "BFGMarine")?sqai_gapheavy:(self is "SMGMarine"||self is "ChainsawMarine")?sqai_gaplight:sqai_gap)*HDCONST_ONEMETRE;}
	bool SquadGapTry(double a){
		double maxgap=SquadGapMax();
		if(maxgap<=0)return false;
		vector2 dir=AngleToVector(a);
		double z0=pos.z,edge=-1,far=-1,reach=1.5*HDCONST_ONEMETRE; //"at the ledge" = drop within 1.5 m of its centre
		for(double s=0;s<=reach+maxgap+4;s+=4){
			vector2 p=pos.xy+dir*s;
			if(!level.IsPointInLevel((p,z0)))return false;
			double fz=GetZAt(p.x,p.y,0,GZF_ABSOLUTEPOS|GZF_ABSOLUTEANG);
			if(fz>z0+8)return false; //wall or higher floor first
			if(GetZAt(p.x,p.y,0,GZF_ABSOLUTEPOS|GZF_ABSOLUTEANG|GZF_CEILING)<z0+height+24)return false; //no headroom for the arc
			if(edge<0){
				if(fz<z0-maxstepheight){edge=s;if(s>reach)return false;}
			}else if(fz>=z0-8){far=s;break;}
		}
		if(far<0||far-edge>maxgap)return false;
		double land=far+radius+4;
		vector2 lp=pos.xy+dir*land;
		for(double s=far;s<=far+radius*2+8;s+=4){ //whole landing spot at the same height
			vector2 p=pos.xy+dir*s;
			if(abs(GetZAt(p.x,p.y,0,GZF_ABSOLUTEPOS|GZF_ABSOLUTEANG)-z0)>8)return false;
		}
		FLineTraceData lt;
		if(LineTrace(a,land+radius,0,TRF_THRUACTORS,height*0.5,data:lt)&&lt.HitType==TRACE_HitWall)return false;
		if(!CheckPosition(lp)||SquadCrushHandler.LandEarly(self,lp,dir))return false;
		if(target&&Distance2D(target)-level.Vec2Diff(lp,target.pos.xy).length()<land*0.5)return false; //only real progress toward its target (sideways/away hops made it bounce across one gap)
		if(target?SquadWalkFirst():SquadWalkWay(lp,1)>=0){squadgaphold=true;return false;} //a walking route there: walks it instead / waits for the answer (marineroute.zs)
		angle=a;
		vel=(dir*land/12.,GetGravity()*6.); //12 tics in the air
		squadgapcd=level.time+SquadAI.Secs(sqai_gapcd0,sqai_gapcd1);
		squadgapfly=new("SquadGapLand");squadgapfly.mob=self;
		bnodropoff=false; //HD sets it on the ground (back on landing); with it even a mid-air move over a pit deeper than maxdropoffheight is blocked (shotgunner 48)
		if(!bdropoff){bdropoff=true;squadgapfly.undrop=true;}
		return true;
	}
	//---- fall fumble: a hurting landing can knock the main gun out of its hands at the player's odds (SquadFall);
	//it can pick it back up after 1.6 s. Someone else took it / can't reach it = pistol (operators with pistol rounds), else it scavenges like a dry marine.
	HDWeapon squadfum; //its gun on the floor
	int squadfumtil; //may pick it up from (level.time)
	bool squadfumbled,squadfumgone; //gone: main gun knocked out and not picked back up (on the floor or taken)
	override bool SquadNoMain(){return squadfumgone;}
	//HD's own death drop (the gun keeps its rounds), the marine's own state put back; returns the main gun.
	//keep: everything else stays on the floor (death), else it goes (fall: only the gun leaves its hands)
	HDWeapon SquadDropSplit(bool keep,bool any=false){ //any: the boss rifle counts as the gun too
		HDWeapon g=null;
		array<actor> had,extra;
		let it=BlockThingsIterator.Create(self,128);
		while(it.next())had.push(it.thing);
		bool sol=bsolid;int gl,wp,vm;
		let op=HDOperator(self);let sg=ZombieShotgunner(self);let vz=VulcanetteZombie(self);
		if(op){gl=op.gunloaded;wp=op.wep;}else if(sg){gl=sg.gunloaded;wp=sg.wep;}else if(vz)vm=vz.mags;
		deathdrop();
		bsolid=sol; //the shotgunner's drop calls A_NoBlocking
		if(op){op.gunloaded=gl;op.wep=wp;}else if(sg){sg.gunloaded=gl;sg.wep=wp;}else if(vz)vz.mags=vm;
		it=BlockThingsIterator.Create(self,128);
		while(it.next()){
			let mo=it.thing;
			if(had.find(mo)<had.size()||!(mo is "Inventory"||mo is "RandomSpawner")||(Inventory(mo)&&Inventory(mo).owner))continue;
			if(!g&&(mo is "ZM66AssaultRifle"||mo is "HDSMG"||mo is "Hunter"||mo is "Slayer"||mo is "HDRL"||mo is "ThunderBuster"||mo is "BFG9K"||mo is "Vulcanette"||any&&mo is "BossRifle"))g=HDWeapon(mo);
			else extra.push(mo);
		}
		if(!keep)for(int i=0;i<extra.size();i++)if(extra[i])extra[i].Destroy();
		return g;
	}
	//marinebecome.zs: the empty gun he still had slung falls at his feet, the loaded one stays in his hands
	override void SquadDropOldGun(){
		if(bhasdropped||self is "ChainsawMarine")return;
		bool sh=bshadow;bshadow=false; //a ShellShade marine keeps his Blur Sphere
		SquadDropSplit(false,true);
		bshadow=sh;
	}
	override void SquadMainGone(bool gone){squadfumgone=gone;squadfumbled=false;squadfum=null;}
	//10% on death or incapacitation (always mid-reload): one spare for the gun in hand falls out of the pockets, fullest mag first
	//(shells: 5-7 spilled loose, rocket grenades: 1); never the BFG or chainsaw marine
	bool squaddiedreload; //killed or incapacitated mid-reload: the spare always drops
	override void Die(actor source,actor inflictor,int dmgflags){
		static const string RELOADS[]={"reload","reloadsg","reloadsgloop","reloadrl","reloadrlloop","reloadmag","reloadgl","reloadthunder","reloadbfg",
			"reloadzm66","reloadssg","reloadsg2","reloadsgend","loadamag","squadreload"};
		squaddiedreload=false;
		bSPRITEFLIP=false; //a mirrored left-hand peek pose never sticks to a dead marine
		for(int i=0;i<RELOADS.size()&&!squaddiedreload;i++){
			State st=FindStateByString(RELOADS[i],true);
			squaddiedreload=st&&InStateSequence(curstate,st);
		}
		super.Die(source,inflictor,dmgflags);
	}
	void SquadSpareDrop(){
		bool always=squaddiedreload;
		squaddiedreload=false;
		if(self is "BFGMarine"||self is "ChainsawMarine"||squadinf||(!always&&!SquadAI.Roll(sqai_sparedrop)))return;
		class<HDAmmo> c=null;
		let op=HDOperator(self);
		if(squadraised)c=squadgun?SquadAmmoClass(squadtype):null;
		else if(op)c=op.wep<=0?SquadAmmoClass(SHG_PISTOL):op.SquadMainAmmo(); //wep<=0 = pistol out
		else if(self is "VulcanetteZombie")c="HD4mMag";
		else if(ZombieShotgunner(self))c=SquadAmmoClass(ZombieShotgunner(self).wep<0?SHG_ZM66:SHG_HUNTER);
		if(!c||SquadHas(c)<1)return;
		if(SquadIsMag(c)){
			HDMagAmmo.SpawnMag(self,c,SquadTakeMag(c,0));
			return;
		}
		class<HDAmmo> sh="HDShellAmmo";
		if(c==sh){ //5-7 shells spill out one by one in random directions (HD's tumbling shell, a pickup once it lands)
			for(int i=SquadTakeRounds(c,random(5,7));i>0;i--)A_SpawnItemEx("HDFumblingShell",
				frandom(-4,4),frandom(-4,4),8,
				frandom(1,4),0,frandom(2,5),
				frandom(0,360),SXF_NOCHECKPOSITION
			);
			return;
		}
		let s=Inventory(DropNewItem(c));
		if(s)s.amount=SquadTakeRounds(c,1); //rocket grenade
	}
	//dies with its gun knocked away: everything a death drops except a second gun (pistol, battery, handgun drop...)
	override void SquadDeathDrop(){
		super.SquadDeathDrop();
		SquadSphereDrop();
		SquadSpareDrop();
		SquadBustDrop(); //unused door buster (marinebust.zs)
		bnodeathdrop=false; //set below on an earlier death
		if(!squadfumgone||bnotfullyraised)return;
		squadfumgone=false;squadfumbled=false;squadfum=null;
		bhasdropped=false;
		let g=SquadDropSplit(true);
		if(g)g.Destroy(); //already on the floor, or someone has it
		bnodeathdrop=true; //HD's own call next would add a second death's ammo
	}
	override void SquadFumble(){
		if(squadfumbled||health<1)return;
		if(squadraised){ //scavenging (raised or dry): the gun in its hands goes, never the slung empties; back for it after 1.6 s
			if(!squadgun)return;
			SquadDropGun();SquadDrawGun();
			squadgoal=null;squadlook=14;squadidle=56; //A_SquadChase rescans every 4 tics, the idle scan every tic
			return;
		}
		let cs=ChainsawMarine(self);
		HDWeapon g=null;
		if(cs){
			if(cs.sawdropped)return;
			cs.A_DropSaw();g=squadlost;
		}else{
			if(bhasdropped)return; //its guns are already gone (scavenging, or fighting on with the pistol)
			g=SquadDropSplit(false);
			if(!g){bhasdropped=false;return;} //HD drops nothing in the first second of its life
			squadfumgone=true; //bhasdropped stays true: HD's later drops leave the gun alone
		}
		if(!g)return;
		squadfum=g;squadfumbled=true;squadfumtil=level.time+int(sqai_fumbletime*TICRATE); //1.6 s
		squadbest=1e9;squadstuck=0;
		SquadGunDown();
	}
	//every tic (SquadFall): with its gun on the floor no attack goes on with it: the pistol if it has rounds, else back to the chase, which fetches the gun
	override void SquadGunDown(){
		if(!squadfumbled||health<1||squadraised||squadzerkend)return;
		static const string PI[]={"shootpistol","firepistol"};
		static const string FIRE[]={"shootzm66","shootzm662","pullzm66","firezm66","shootsmg","firesmg","shootsg","chambersg","firesg","firesgend","firesgpump","shootssg","shootrl","shootgl","shootthunder","firethunder","shootbfg","shootbfgcharge","shootbfgball","fire","postshot","considercover","cover","shuntmag","chamber"};
		static const string AIM[]={"missile","aiming","aim","shoot","squadwild","squadwildf","squadmshoveshot"};
		if(self is "ChainsawMarine")return;
		let op=HDOperator(self);
		if(op)for(int i=0;i<PI.size();i++)if(SquadInSeq(PI[i]))return;
		bool shot=false,aimed=false;
		for(int i=0;i<FIRE.size()&&!shot;i++)shot=SquadInSeq(FIRE[i]);
		for(int i=0;i<AIM.size()&&!shot&&!aimed;i++)aimed=SquadInSeq(AIM[i]);
		if(!shot&&!aimed)return;
		if(op&&op.pistolloaded>0){
			op.wep=-abs(op.wep);
			if(shot)setstatelabel("shootpistol"); //still aiming: goes on, HD's shoot step takes the pistol
		}else setstatelabel("see");
	}
	bool SquadInSeq(string s){state b=FindStateByString(s,true);return b&&InStateSequence(curstate,b);}
	//chase hook: true = on the floor without its gun (waiting out the 1.6 s, then walking to it); the caller skips the rest of its chase
	bool SquadFumbleStep(){
		if(!squadfumbled||squadzerkend)return false;
		let g=squadfum;
		if(!g||g.owner||squadskip.find(g)<squadskip.size()){ //taken, or 3 s without getting closer (SquadWalk)
			squadfumbled=false;squadfum=null;
			let op=HDOperator(self);
			if(op&&(op.pistolloaded>0||SquadHas("HD9mMag15")>0)){ //fights on with its pistol (SquadNoMain: no main gun reloads or trips)
				op.gunloaded=0;op.glloaded=false;op.wep=-abs(op.wep);
				return false;
			}
			SquadScavenge();
			return true;
		}
		if(level.time<squadfumtil){vel.xy*=0.5;if(target)A_FaceTarget(10,10);return true;}
		if(distance2d(g)<radius+g.radius+12&&abs(g.pos.z-pos.z)<height){
			let cs=ChainsawMarine(self);
			if(cs)cs.sawcharge=g.weaponstatus[CSAWS_BATTERY];
			g.Destroy();squadfumbled=false;squadfum=null;
			if(cs)cs.sawdropped=false;else{bhasdropped=false;squadfumgone=false;}
			let op=HDOperator(self);if(op&&op.gunloaded>0)op.wep=abs(op.wep); //SquadGunDown had the pistol out
			return false;
		}
		SquadWalk(g);
		return true;
	}
	//---- marine ladder: its own kind, stood up from below onto a platform 1 step to 16 m higher.
	//Goes up when another marine stands on a platform 1.5 m+ higher within 40 m, or when its ammo/gun goal is up there.
	//Uses the one ladder for that pair of platforms first (its single claimant at a time: walking there, setting up or climbing).
	//BFG carries none, Chainsaw never climbs. A route-built ladder stays up for the pair; a spot ladder is taken back as before.
	SquadLadder squadlad; //ladder it is going to / climbing / waiting at
	SquadLadder squadladmine; //its own ladder while out of its pack (planned or standing)
	SquadLadderClimb squadladfly; //on the ladder
	int squadladph; //0 none, 1 going to the foot, 2 setting it up, 3 climbing, 4 owner up top waiting, 5 owner walking back to take it, 6 walking to an edge to jump down
	vector3 squadjtop;double squadjang;vector2 squadjedge; //jump down: take-off spot, direction off the edge, the edge
	double squadjgz;vector2 squadjland; //jump down: floor it lands on, where
	actor squaddownt; //this trip down goes after it: called off if it climbs above the floor the trip ends on
	int squadladt; //phase timer / last progress (level.time)
	int squadladscan; //next platform scan (level.time)
	int squadladsaw; //owner last saw a player near its height (level.time): no fetching its ladder for 15 s after
	double squadladbest; //closest it got to where it walks
	bool squadladdn; //this trip goes down the ladder (top to foot)
	int squadladwait; //last tic it stood at a ladder's end waiting to get on: the player sees it and no teammate gives covering fire (SquadLadCover); not a place in a queue
	int squadladnoup,squadladnodown; //no regroup climb up / chase climb down before (level.time): stops up-down-up loops
	bool squadladchase; //went down after its target: no regroup climb up while that target lives (else down-up-down every 50 s)
	bool squadladreg; //this trip joins teammates up high: dropped once its target is in view
	vector2 squadladbad;int squadladbadtil; //spot it last failed to walk to: not planned again before then
	//straight walk from here to "at" (all its walks are straight): no step up/down over maxstepheight, headroom, no wall or monster-blocking line across its width
	bool SquadLadReach(vector2 at){
		if(level.time<squadladbadtil&&level.Vec2Diff(at,squadladbad).length()<2*HDCONST_ONEMETRE)return false;
		vector2 d=level.Vec2Diff(pos.xy,at);
		double l=d.length();
		if(l<1)return true;
		vector2 u=d/l;
		double prev=floorz;
		for(double s=8;s<l;s+=8){
			vector2 p=pos.xy+u*s;
			double fz=SquadLadder.FloorAt(p,prev,height);
			if(abs(fz-prev)>maxstepheight||SquadLadder.CeilAt(p,fz,height)-fz<height)return false;
			prev=fz;
		}
		let tr=new("SquadWalkTracer");tr.monok=bnoblockmonst;
		vector2 sd=(u.y,-u.x)*(radius-2);
		for(int i=-1;i<=1;i++){
			vector3 e=(pos.xy+sd*i,floorz+maxstepheight+2);
			tr.Trace(e,level.PointInSector(e.xy),(u,0),l,0);
			if(tr.blocked)return false;
		}
		return true;
	}
	bool SquadCarriesLadder(){return !squadladmine&&level.time>=squadladcool&&!(self is "ChainsawMarine"||self is "BFGMarine");} //squadladcool: wait after its last ladder came down
	//chase hook (after the emergencies, before attacking). true = ladder business moved it this call: the caller skips the rest of its chase
	bool SquadLadForget(){ //owner sees a player within 64 units up/down of it: leaves its ladder up, normal AI; back for it after 15 s without seeing the player
		bool paused=squadladsaw&&level.time-squadladsaw<15*TICRATE;
		for(int i=0;i<MAXPLAYERS;i++){
			let p=players[i].mo;
			if(!playeringame[i]||!p||p.health<1)continue;
			if((paused||abs(p.pos.z-pos.z)<=64)&&checksight(p)){squadladsaw=level.time;paused=true;} //while paused any sighting restarts the 15 s
		}
		if(paused)squadladscan=max(squadladscan,squadladsaw+15*TICRATE); //also keeps SquadLadBusy off (normal AI)
		return paused;
	}
	//getting on a ladder: only while no player has it on screen (facing it within 65 degrees, clear line), or a teammate is giving it covering fire (SquadNeedsCover counts a waiting climber).
	//Once on, being seen changes nothing. Allies (their foes aren't players) never wait.
	bool SquadLadWaiting(){return squadladwait&&level.time-squadladwait<=2;}
	bool SquadLadBusy(){return squadladph&&squadladph!=4&&!(squadladph==5&&level.time<squadladscan);} //on a ladder trip; owner waiting on top / fighting before fetching it = normal AI
	bool SquadLadderStep(bool hold=false){
		if(health<1)return false;
		if(SquadRtOn()&&squadladchase&&squadwkfor==3&&SquadRwOf(SRW_LEDGE)&&!squadgapfly&&pos.z<=floorz+1&&(squadrtmv>=SquadRouteHandler.JK_LADUP?squadladph>=1&&squadladph<=2:squadrtsub==1)
			&&target&&target.health>0&&CheckSight(target)){ //down after its target by route, not off the edge / on the ladder yet: it came into view, fights from here
			SquadRwEnd(SRW_LEDGE);squadladchase=false;squadgapsaw=level.time;squadladscan=level.time+5*TICRATE;
			SquadAILog.Mob(self,"stops going down: sees you, fights from here");
			return false;
		}
		if(SquadRtOn()){SquadRwKeep();return !SquadLadWaiting();} //a route's jump/ladder/climb under way: the walker drives it (SquadRtMove); waiting to get on a ladder: its chase fights meanwhile
		if(target&&CheckSight(target))squadgapsaw=level.time;
		if(SquadRwOf(SRW_LEDGE)){ //walking round to a teammate instead of a ladder
			if(squadwkfor!=2&&target&&target.health>0&&CheckSight(target)){SquadRwEnd(SRW_LEDGE);if(squadwkfor==3)squadladchase=false;return false;} //its target in view comes first (also on the way down after it)
			return SquadLedgeStep();
		}
		if(!squadladph){
			if(hold||level.time<squadladscan||pos.z>floorz+1||sqai_rtjump&&SquadRwActive())return false; //walking a route: it has its own ladders
			squadladscan=level.time+2*TICRATE;
			if(!SquadLadderAlly()&&!SquadLadderDown())return false;
			if(SquadRwOf(SRW_LEDGE))return SquadLedgeStep();
		}
		return SquadLadderGo();
	}
	//idle marines (spawn/idle states, no chase running): a platform to join, or a ladder trip under way = into its chase (SquadLadderHandler, every second)
	override void SquadLadderIdle(){
		if(health<1||SquadRtOn()||!(InStateSequence(curstate,SpawnState)||InStateSequence(curstate,FindState("idle"))))return;
		if(squadfumbled){setstatelabel("see");return;} //its gun on the floor: go get it (chase hook)
		if(squadselfish&&!SquadLoner())return; //selfish: no ladders (chainsaw: no reload either)
		let op=HDOperator(self); //lost its target with an empty gun (e.g. after fetching mags up a ladder): HD reloads only in its chase
		if(op&&op.gunloaded<1&&!threat&&level.time>=squadrestil&&op.ReloadNow(2048)){setstatelabel("reload");return;}
		if(SquadRwOf(SRW_LEDGE)){setstatelabel("see");return;} //walking round to a teammate: its chase drives the walk
		if(!squadladph){
			if(level.time<squadladscan||pos.z>floorz+1)return;
			squadladscan=level.time+2*TICRATE;
			if(!SquadLadderAlly())return;
		}
		setstatelabel("see");
	}
	//scavenging/resupply hook (SquadWalk): goal on a higher or lower platform = ladder up/down to it
	override bool SquadLadderWalk(actor dest){
		if(squadselfish&&!SquadLoner())return false; //selfish: no ladders
		if(SquadRtOn()){SquadRwKeep();return true;} //a route's jump/ladder/climb under way
		if(SquadRwOf(SRW_LEDGE))return SquadLedgeStep(); //walking round to it instead of a ladder
		if(squadladph)return SquadLadderGo();
		if(!dest||level.time<squadladscan||pos.z>floorz+1)return false;
		double up=abs(dest.floorz-floorz);
		if(up<=maxstepheight||up>16*HDCONST_ONEMETRE)return false;
		int ww=SquadWalkWay(dest.pos.xy,1,true);
		if(ww>0){SquadLedgeGo(dest.pos.xy,dest.floorz,2);return SquadLedgeStep();} //the route takes it there, ladders on the way included
		if(ww==0||ww==-2)return false; //still looking: its own walk meanwhile / the route map knows no way: none
		squadladscan=level.time+2*TICRATE;
		return SquadLadderPlan((dest.pos.xy,dest.floorz))&&SquadLadderGo();
	}
	//another marine standing 1.5 m to 16 m higher within 40 m; the platform budget and the ladder's one claim decide whether it can go now
	bool SquadLadderAlly(){
		if(squadselfish||level.time<squadladnoup||SquadStaysPut())return false; //selfish or guarding an area: no joining teammates; just came down chasing
		if(squadladchase){if(target&&target.health>0)return false;squadladchase=false;}
		if(target&&target.health>0&&CheckSight(target))return false; //its target in view: fights first
		double m=HDCONST_ONEMETRE;
		let it=BlockThingsIterator.Create(self,sqai_ladrange*m);
		while(it.Next()){
			let a=it.thing;
			if(a==self||a.health<1||a.bfriendly!=bfriendly||!SquadLadder.IsMarine(a)||HDMobBase(a).squadselfish||a.pos.z>a.floorz+1)continue;
			double up=a.floorz-floorz;
			if(up<=max(maxstepheight,sqai_ladmin*m)||up>sqai_ladheight*m||distance2d(a)>sqai_ladrange*m)continue;
			int ww=SquadWalkWay(a.pos.xy,1,true);
			if(ww>0){SquadLedgeGo(a.pos.xy,a.floorz,1);return true;} //a route up there (ladders on the way included): walks it (marineroute.zs)
			if(ww==0)return false; //still looking: asked again on the next scan
			if(ww==-2)continue; //the route map knows no way up to that one
			if(SquadLadderPlan((a.pos.xy,a.floorz))){squadladreg=true;return true;}
		}
		return false;
	}
	//chase: its target 1 step to 16 m lower within 40 m and out of sight 10 s = ladder down after it
	bool SquadLadderDown(){
		let t=target;
		if(!t||t.health<1||level.time<squadladnodown||SquadStaysPut()||IsFriend(t)||health<SpawnHealth()*3/4)return false; //under 3/4 health: holds its ledge
		if(level.time-squadgapsaw<10*TICRATE)return false; //saw it in the last 10 s: holds its height advantage
		double dn=floorz-t.floorz;
		if(dn<=maxstepheight||dn>sqai_ladheight*HDCONST_ONEMETRE||distance2d(t)>sqai_ladrange*HDCONST_ONEMETRE||CheckSight(t))return false;
		if(sqai_rtjump&&SquadRtJumps()){ //a route down to it, ladders and jumps included: walks it to where it is (the chase by route goes by its last seen spot)
			int w=SquadWalkWay(t.pos.xy,0,true);
			if(w>0){SquadLedgeGo(t.pos.xy,t.floorz,3);squadladchase=true;return true;}
			if(w!=-1)return false; //still looking / the route map knows no way: none
		}else if(SquadWalkFirst())return false; //a walking route down to it: the chase by route walks it
		squadladchase=SquadLadderPlan((t.pos.xy,t.floorz));
		if(squadladchase)squaddownt=t;
		return squadladchase;
	}
	//chainsaw marine (no ladders): its target 1 step to 16 m lower within 40 m, seen or not = safe jump down after it
	bool SquadSawDown(){
		if(SquadRtOn()){SquadRwKeep();return true;}
		if(squadladph==6)return SquadLadderGo();
		let t=target;
		if(!t||t.health<1||IsFriend(t)||level.time<squadladscan||pos.z>floorz+1)return false;
		squadladscan=level.time+TICRATE;
		double dn=floorz-t.floorz;
		if(dn<=maxstepheight||dn>sqai_ladheight*HDCONST_ONEMETRE||distance2d(t)>sqai_ladrange*HDCONST_ONEMETRE)return false;
		if(SquadWalkFirst())return false; //a walking route down to it: the chase by route walks it
		if(!SquadJumpPlan((t.pos.xy,t.floorz),floorz,t.floorz))return false;
		squaddownt=t;
		return SquadLadderGo();
	}
	//a ledge hides the floor below it: items 1 step to 16 m lower are looked for from the edge (it leans over), the ladder or a jump down fetches them
	override bool SquadSeeBelow(actor mo){
		if(squadselfish&&!SquadLoner()||pos.z>floorz+1)return false;
		double m=HDCONST_ONEMETRE,dn=floorz-mo.floorz;
		if(dn<=maxstepheight||dn>sqai_ladheight*m)return false;
		vector2 d=level.Vec2Diff(pos.xy,mo.pos.xy);
		double l=d.length();
		d/=max(l,1.);
		for(double s=8;s<min(l,4*m);s+=8){
			if(SquadFloorAt(pos.xy+d*s)>=floorz-maxstepheight)continue;
			s+=8; //clear of the edge line (a trace starting on it still uses the ledge's floor)
			double eye=height*0.8;
			vector3 to=level.Vec3Diff((pos.xy+d*s,floorz+eye),mo.pos+(0,0,mo.height*0.5));
			double tl=to.length();
			FLineTraceData t;
			return !LineTrace(VectorAngle(to.x,to.y),tl,-asin(to.z/max(tl,1.)),TRF_THRUACTORS,eye,s,data:t)||t.Distance>=tl-mo.radius-4;
		}
		return false;
	}
	//a ladder end at p (floor z) a marine can step onto: floor within a step and headroom across its width (square turned along d), no wall or blocking line through that square
	bool SquadLadStand(vector2 p,double z,vector2 d){
		if(SquadCrushSpot(p))return false;
		vector2 f=d*radius,s=(d.y,-d.x)*radius;
		for(int i=0;i<5;i++){ //corners round the square, then the middle
			vector2 c=i<4?p+f*(i<2?1:-1)+s*(i==0||i==3?1:-1):p;
			if(!level.IsPointInLevel((c,z+1)))return false;
			double fz=SquadLadder.FloorAt(c,z,height);
			if(abs(fz-z)>maxstepheight||SquadLadder.CeilAt(c,z,height)<z+height)return false;
			if(i<4){int j=(i+1)%4;if(!SquadWalkTracer.Clear(c,p+f*(j<2?1:-1)+s*(j==0||j==3?1:-1),z+maxstepheight+2,0,bnoblockmonst))return false;}
		}
		return true;
	}
	//route map (marineroute.zs): false only when it knows a and b are walking areas apart (map not built yet, or a spot off it = true)
	bool SquadLadLinks(vector2 a,vector2 b){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return true;
		int pa=SquadLadPatch(h,a),pb=SquadLadPatch(h,b);
		return pa<0||pb<0||h.SameWay(pa,pb,false);
	}
	//route patch under v on v's own floor (a patch square can poke a few units over a ledge onto the other floor)
	int SquadLadPatch(SquadRouteHandler h,vector2 v){
		int c=h.CellOf(v.x,v.y);if(c<0||c>=h.pnum.size())return -1;
		double z=SquadFloorAt(v);
		for(int k=h.pfirst[c],e=h.pfirst[c]+h.pnum[c];k<e;k++){
			double r=h.psz[k]*0.5;
			if(abs(v.x-h.px[k])<=r&&abs(v.y-h.py[k])<=r&&abs(SquadFloorAt((h.px[k],h.py[k]))-z)<=maxstepheight)return k;
		}
		return -1;
	}
	double SquadFloorAt(vector2 p){return level.PointInSector(p).floorplane.ZAtPoint(p);}
	double SquadCeilAt(vector2 p){return level.PointInSector(p).ceilingplane.ZAtPoint(p);}
	//way up/down to the floor at "at": the one ladder for its platform pair (either way) if one exists, else its own on the edge nearest to it
	//only before the route map is ready (or with its routes' ladders off, sqai_rtjump): otherwise ladders come from routes (SquadWalkWay lad)
	//with the route map: the walking-only platform group (pgrp) pair is the key, any distance along the ledge. Before it is built: height + 40 m.
	bool SquadLadderPlan(vector3 at){
		squaddownt=null;
		if(squadselfish&&!SquadLoner())return false; //ShellShade marine: no ladders, no planned jump-downs
		bool down=at.z<floorz;
		double m=HDCONST_ONEMETRE,pz=down?floorz:at.z,gz=down?at.z:floorz; //platform / ground heights
		vector2 hp=down?pos.xy:at.xy; //a spot on the platform
		if(down&&SquadJumpPlan(at,pz,gz))return true; //jumps down instead of a ladder when the fall can't put it down
		let h=SquadRouteHandler.Get();
		int gs=-1,gd=-1;
		if(h&&h.done){gs=h.CrowdGroup(pos.xy);gd=h.CrowdGroup(at.xy);}
		if(gd>=0&&SquadCrowdForbidden(gd))return false; //it gave up on that platform for now
		let ti=ThinkerIterator.Create("SquadLadder");SquadLadder l;
		bool ladpair=false;
		while(l=SquadLadder(ti.Next())){
			bool match=gs>=0&&gd>=0?l.OnPair(gs,gd):abs(l.top.z-pz)<=maxstepheight&&abs(l.foot.z-gz)<=maxstepheight&&level.Vec2Diff(pos.xy,down?l.top.xy:l.foot.xy).length()<40*m;
			if(!match)continue;
			if(gs>=0&&gd>=0)ladpair=true;
			if(!SquadLadReach(down?l.top.xy:l.foot.xy)||!SquadLadLinks(down?l.foot.xy:l.top.xy,at.xy))continue;
			//an existing ladder for the pair: claim it now if free, never put up a second
			if(gd>=0&&SquadCrowdDeny(gd))return false;
			squadladdn=down;
			if(SquadLadderJoin(l))return true;
			if(gd>=0)SquadCrowdForget(gd);
			return false; //busy (or gone): not now
		}
		if(ladpair)return false; //a ladder exists for the pair and cannot be used from here: no second one
		if(gd>=0&&SquadCrowdDeny(gd))return false; //platform full: no new ladder toward it
		if(!SquadCarriesLadder())return false;
		//edges: walk out from the platform spot in 12 directions (toward the low spot first) till the floor drops; the foot must be on the low level
		double a0=down?VectorAngle(at.x-pos.x,at.y-pos.y):VectorAngle(pos.x-at.x,pos.y-at.y),best=40*m,ba=0;
		vector3 bf,bt;vector2 bw;
		for(int k=0;k<12;k++){
			double a=a0+((k+1)/2)*(k%2?30.:-30.);
			vector2 d=AngleToVector(a);
			double edge=-1;
			for(double s=8;s<=40*m;s+=8){
				vector2 p=hp+d*s;
				if(!level.IsPointInLevel((p,pz)))break;
				double fz=SquadLadder.FloorAt(p,pz,height);
				if(SquadLadder.CeilAt(p,pz,height)<pz+height||fz>pz+maxstepheight)break; //wall, or a 3D floor in the way
				if(fz<pz-maxstepheight){edge=s;break;}
			}
			if(edge<0)continue;
			double lo=edge-8,hi=edge;
			for(int i=0;i<4;i++){double md=(lo+hi)*0.5;if(SquadLadder.FloorAt(hp+d*md,pz,height)<pz-maxstepheight)hi=md;else lo=md;}
			vector2 e=hp+d*hi,foot=e+d*(radius+2),top=hp+d*(lo-radius-4);
			double lz=SquadLadder.FloorAt(foot,gz,height),tz=SquadLadder.FloorAt(top,pz,height);
			if(abs(lz-gz)>maxstepheight||abs(SquadLadder.FloorAt(e+d,lz,height)-lz)>8||abs(tz-pz)>maxstepheight||tz-lz>16*m)continue;
			if(SquadLadder.CeilAt(foot,lz,height)<tz+height+4||SquadLadder.CeilAt(top,tz,height)<tz+height+4)continue; //room to climb and stand (3D floors included)
			if(tz-lz<=maxstepheight)continue; //the ladder itself must climb more than a step (each end may sit a step off its level)
			if(SquadRouteHandler.FloorMoves(level.PointInSector(foot))||SquadRouteHandler.FloorMoves(level.PointInSector(top)))continue; //a lift/floor moving right now
			bool wall=true; //one drop from top to foot: stairs and slopes have floors in between
			vector2 tf=level.Vec2Diff(top,foot);double tl=tf.length();
			for(double s=4;s<tl;s+=4){double fz=SquadLadder.FloorAt(top+tf/tl*s,pz,height);if(abs(fz-tz)>2&&abs(fz-lz)>2){wall=false;break;}}
			if(!wall)continue;
			if(!SquadLadStand(top,tz,d)||!SquadLadStand(foot,lz,d))continue; //it can stand on both ends (room, no wall or fence where it steps off)
			if(!SquadWalkTracer.Clear(top,foot,tz+maxstepheight+2,radius-2,bnoblockmonst))continue; //no impassable line (railing, fence) on the edge it climbs over
			if(!SquadLadLinks(down?foot:top,at.xy))continue; //the far end leads to where it is going (not a fenced-off pit or ledge)
			if(!down&&!SquadWalkTracer.Clear(top,hp,tz+maxstepheight+2,radius*0.5,bnoblockmonst))continue; //up: it can walk from the top to where it is going
			double fd=level.Vec2Diff(pos.xy,down?top:foot).length(); //the end it walks to
			if(fd<best&&SquadLadReach(down?top:foot)){best=fd;bf=(foot,lz);bt=(top,tz);bw=e+d;ba=a;}
		}
		if(best>=40*m)return false;
		l=SquadLadder(Actor.Spawn("SquadLadder",bf));
		if(!l)return false;
		l.owner=self;l.foot=bf;l.top=bt;l.wall=bw;l.angle=ba;
		if(gs>=0&&gd>=0){l.grouped=true;l.grpFoot=down?gd:gs;l.grpTop=down?gs:gd;}
		squadladmine=l;squadladdn=down;
		if(!SquadLadderJoin(l)){squadladmine=null;l.owner=null;l.Destroy();return false;}
		return true;
	}
	//landing from h units up after the step-off hop: the most SquadFall can deal leaves it over a quarter of its health (HD mob_damage: under a quarter can knock it down)
	bool SquadSafeDrop(double h){
		double v;int t;[v,t]=SquadDrop(h);
		double dmg=v>8?v*v*0.1:0;
		return health-dmg-1>=(SpawnHealth()>>2);
	}
	//downward speed at landing and tics in the air for the step-off hop (vel.z = 4 tics of gravity) from h units up
	double,int SquadDrop(double h){
		double g=GetGravity(),v=-g*4,z=h;int t=0;
		while(t<300&&z>0){v+=g;z-=v;t++;}
		return v,t;
	}
	//jump down to the floor at "at" (gz) from this platform (pz): nearest edge in 12 directions (toward it first) with that floor below and a safe drop
	bool SquadJumpPlan(vector3 at,double pz,double gz){
		if(pz-gz>(self is "ChainsawMarine"?sqai_sawjumpmax:sqai_jumpmax)*HDCONST_ONEMETRE||!SquadSafeDrop(pz-gz+maxstepheight))return false;
		double m=HDCONST_ONEMETRE,a0=VectorAngle(at.x-pos.x,at.y-pos.y),best=40*m;
		for(int k=0;k<12;k++){
			double a=a0+((k+1)/2)*(k%2?30.:-30.);
			vector2 d=AngleToVector(a);
			double edge=-1;
			for(double s=8;s<=40*m;s+=8){
				vector2 p=pos.xy+d*s;
				if(!level.IsPointInLevel((p,pz)))break;
				double fz=SquadFloorAt(p);
				if(fz>pz+maxstepheight)break; //wall
				if(fz<pz-maxstepheight){edge=s;break;}
			}
			if(edge<0||edge>=best)continue;
			double lo=edge-8,hi=edge;
			for(int i=0;i<4;i++){double md=(lo+hi)*0.5;if(SquadFloorAt(pos.xy+d*md)<pz-maxstepheight)hi=md;else lo=md;}
			vector2 top=pos.xy+d*max(0.,lo-radius-4); //walkable (closer, its step-off check veers it away)
			double v;int t;[v,t]=SquadDrop(pz-gz);
			vector2 land=top+d*(radius*2+24)/8*t; //shortcut: lands where the hop carries it, nothing checked in between; check walls under ledges if they catch it in game
			double lz=SquadFloorAt(land);
			if(abs(lz-gz)>maxstepheight||!SquadSafeDrop(pz-lz)||SquadCeilAt(land)<lz+height||SquadCrushHandler.LandEarly(self,land,d)||!SquadLadReach(top))continue;
			if(!SquadRouteHandler.DropArc(top,d,pz,(radius*2+12)/8.,radius,height,GetGravity()))continue; //headroom and walls all along the hop, not just where it lands
			best=edge;squadjland=land;squadjtop=(top,pz);squadjang=a;squadjedge=pos.xy+d*hi;
		}
		if(best>=40*m)return false;
		squadladph=6;squadladt=level.time;squadladbest=1e9;squadjgz=gz;squaddownt=null;
		return true;
	}
	//this ladder's one place: a route claim already held for the leg, or a spot trip takes it now. No queue, no waiting.
	bool SquadLadderJoin(SquadLadder l){
		if(!l)return false;
		if(l.Busy(self)){
			SquadAILog.Mob(self,String.Format("ladder busy: platforms %d-%d, not now",l.grpFoot,l.grpTop));
			SquadCrowdForget(l.grouped?(squadladdn?l.grpFoot:l.grpTop):-1);
			return false;
		}
		bool wasmine=l.claimant==self;
		l.claimant=self;
		if(l.placed&&!l.owner&&!l.routebuilt&&!squadladmine&&!(self is "BFGMarine")){l.owner=self;squadladmine=l;} //one left standing
		l.down=squadladdn;
		if(squadladclaim==l){squadladclaim=null;squadladclaimj=-1;}
		squadlad=l;squadladph=1;squadladreg=false;squadladt=level.time;squadladbest=1e9;
		if(!wasmine)SquadAILog.Mob(self,String.Format("ladder claimed: %s, platforms %d-%d",squadladdn?"down":"up",l.grpFoot,l.grpTop));
		return true;
	}
	override void SquadLadHurt(){ //hurt by something else while climbing: lets go (falls, HD fall damage) and drops that ladder for 60 s
		if(!squadladfly)return;
		let l=squadlad;
		squadladfly.Done();
		if(l){squadladbad=l.foot.xy;squadladbadtil=level.time+60*TICRATE;} //it lands at the foot: no plan through it meanwhile
		SquadLadderQuit();
		squadladscan=level.time+5*TICRATE;
	}
	void SquadLadderQuit(string why=""){
		let l=squadlad;
		if(l){
			if(l.claimant==self){SquadAILog.Mob(self,String.Format("ladder released: %s",why==""?"trip ended":why));l.Release(self);}
			if(l.owner==self&&!l.placed){l.Destroy();squadladmine=null;}
			SquadLadLeave(l);
		}
		squadlad=null;squadladph=0;
	}
	//its own ladder stays standing without it: nobody's, so it can put up another after the usual wait. The next one up takes it over, and back at the top
	void SquadLadLeave(SquadLadder l){
		if(!l||l!=squadladmine||l.routebuilt)return;
		l.owner=null;squadladmine=null;squadladcool=level.time+int(sqai_ladcool*TICRATE);
		SquadAILog.Mob(self,"leaves its ladder standing");
	}
	override void SquadLadDropped(SquadLadder l){ //that ladder was destroyed under it (lift moved an end, owner died before setting it up)
		if(squadlad==l){squadlad=null;squadladph=0;}
		if(squadladclaim==l){squadladclaim=null;squadladclaimj=-1;}
	}
	//walks toward a spot (veers 45/90 degrees round what's in the way, eases in to stop on it); false = 3 s without getting closer
	bool SquadLadderWalkTo(vector2 at){
		vector2 to=level.Vec2Diff(pos.xy,at);
		double d=to.length();
		if(d<squadladbest-4){squadladbest=d;squadladt=level.time;}
		else if(level.time-squadladt>3*TICRATE)return false;
		to/=max(d,1.);
		vector2 dir=to;
		for(int i=0;i<5;i++){
			dir=rotatevector(to,((i+1)/2)*(i%2==1?45.:-45.));
			if(checkmove(pos.xy+dir*radius*2,PCM_DROPOFF))break;
		}
		angle+=clamp(deltaangle(angle,atan2(dir.y,dir.x)),-30,30);
		vel.xy=dir*min(vel.xy.length()+speed*0.16,d*0.12);
		CheckFootStepSound();
		return true;
	}
	bool SquadLadderGo(){
		if(squaddownt&&(squadladph==6||(squadladdn&&squadlad&&squadladph<=2))){ //going down after it, not on the ladder yet
			if(squaddownt.health>0&&squaddownt.floorz>(squadladph==6?squadjgz:squadlad.foot.z)+maxstepheight){ //it climbed above where the trip ends: stays up
				if(squadladph==6)squadladph=0;else SquadLadderQuit();
				squaddownt=null;squadladchase=false;squadladscan=level.time+5*TICRATE;
				return false;
			}
			if(squadladchase&&squaddownt.health>0&&target==squaddownt&&CheckSight(squaddownt)){ //it came into view on the way: fights from here (goes down again only after 10 s out of sight)
				if(squadladph==6)squadladph=0;else SquadLadderQuit();
				squaddownt=null;squadladchase=false;squadgapsaw=level.time;squadladscan=level.time+5*TICRATE;
				SquadAILog.Mob(self,"stops going down: sees you, fights from here");
				return false;
			}
		}
		if(squadladph==6){ //to the edge, then a hop off it
			if(level.Vec2Diff(pos.xy,squadjtop.xy).length()>12){
				if(pos.z<squadjtop.z-maxstepheight){squadladph=0;return false;} //already off (pushed / fell)
				if(!SquadLadderWalkTo(squadjtop.xy)){squadladph=0;squadladscan=level.time+10*TICRATE;squadladbad=squadjtop.xy;squadladbadtil=level.time+60*TICRATE;return false;}
				return true;
			}
			angle=squadjang;
			vector2 d=AngleToVector(squadjang);
			if(SquadCrushHandler.LandEarly(self,squadjland,d)){squadladph=0;squadladscan=level.time+TICRATE;return false;} //a crusher down there: looks again in a second
			double de=max(0.,level.Vec2Diff(pos.xy,squadjedge) dot d);
			vel=(d*clamp((de+radius+8)/8,3.,12.),GetGravity()*4); //clears the edge in the 8 tics the hop is up
			squadgapfly=new("SquadGapLand");squadgapfly.mob=self; //no slide on landing
			bnodropoff=false; //HD's chase sets it on the ground, it comes back there
			if(!bdropoff){bdropoff=true;squadgapfly.undrop=true;} //the engine stops monsters stepping over a ledge
			squadladph=0;squadladnoup=level.time+30*TICRATE;squadladscan=level.time+5*TICRATE;
			squadladbad=squadjtop.xy;squadladbadtil=level.time+60*TICRATE; //no second hop from this spot for 60 s: one that bounces back (something its check missed) is not retried every few seconds
			squadgapseen=squadgapcd-1; //leash: its spot is down here now
			return true;
		}
		let l=squadlad;
		if(!l){squadlad=null;squadladph=0;return false;} //its ladder was taken away / the owner died before setting it up
		double m=HDCONST_ONEMETRE;
		vector3 st=squadladdn?l.top:l.foot,en=squadladdn?l.foot:l.top; //where it gets on / off
		switch(squadladph){
		case 1:{ //to the end it gets on at (foot, or top going down)
			if(squadladreg&&target&&target.health>0&&CheckSight(target)){SquadLadderQuit("target in view");squadladscan=level.time+5*TICRATE;return false;} //joining teammates: its target in view comes first
			double d=level.Vec2Diff(pos.xy,st.xy).length();
			if(d<=12){
				squadladbest=1e9;squadladt=level.time; //at its end counts as progress: shoved off while waiting = walks back, no give-up
				if(l.placed){
					int cov=SquadLadCover();
					if(!cov){ //seen, nobody covering: fights from the ladder's end till covered or out of sight
						if(!SquadLadWaiting())SquadAILog.Mob(self,"waits at a ladder: player sees it, no covering fire");
						squadladwait=level.time;return false;
					}
					SquadAILog.Mob(self,String.Format("gets on the ladder: %s%s",cov==2?"covering fire":"out of sight",SquadLadWaiting()?" (waited)":""));
					squadladwait=0;
				}
				vel.xy=(0,0);angle=l.angle+180;
				if(!l.placed){squadladph=2;squadladt=level.time+TICRATE;return true;} //1 s to stand it up
				if(l.climber&&l.climber!=self){SquadLadderQuit("someone else is on it");squadladscan=level.time+5*TICRATE;return false;}
				l.climber=self;bnogravity=true;squadladph=3;
				squadladfly=new("SquadLadderClimb");squadladfly.mob=self;squadladfly.lad=l;squadladfly.down=squadladdn;
				return true;
			}
			if(!SquadLadderWalkTo(st.xy)){SquadCrowdForget(l.grouped?(squadladdn?l.grpFoot:l.grpTop):-1);SquadLadderQuit("could not reach it");squadladscan=level.time+10*TICRATE;squadladbad=st.xy;squadladbadtil=level.time+60*TICRATE;return false;}
			return true;
		}
		case 2: //setting it up
			vel.xy=(0,0);angle=l.angle+180;
			if(level.time>=squadladt){l.Place();squadladph=1;}
			return true;
		case 3:{ //climbing
			if(squadladfly)return true;
			l.Release(self);
			SquadAILog.Mob(self,String.Format("ladder released: %s",abs(pos.z-en.z)<=8?"at the far end":"fell off"));
			if(abs(pos.z-en.z)<=8){if(squadladdn)squadladnoup=level.time+30*TICRATE;else squadladnodown=level.time+20*TICRATE;}
			if(abs(pos.z-en.z)>8||l.owner!=self){ //off (or fell off, or not its own): free again; a route ladder stays up for the pair
				SquadLadLeave(l);squadlad=null;squadladph=0;
			}else{squadladph=4;squadladt=level.time+3*TICRATE;}
			squadgapseen=squadgapcd-1; //leash: its spot is up here now
			squadladscan=level.time+5*TICRATE;
			return false;
		}
		case 4: //off at the far end, owner: a route-built ladder stays up for its platform pair, a spot ladder is taken back when clear
			if(l.routebuilt){squadlad=null;squadladph=0;squadladscan=level.time+5*TICRATE;return false;}
			if(SquadLadForget())return false;
			if(level.time<squadladt||l.claimant||l.climber)return false;
			squadladph=5;squadladt=level.time;squadladbest=1e9;
		case 5:{ //back to the top of it, take it
			if(SquadLadForget())return false;
			if(l.claimant&&l.claimant!=self){SquadLadLeave(l);squadlad=null;squadladph=0;return false;} //another claimed it: leave it to them
			if(target&&target.health>0&&checksight(target)){squadladscan=level.time+TICRATE;squadladbest=1e9;} //target in view: normal AI (shoot, cover, flank, flee), fetch again 1 s after losing it
			if(level.time<squadladscan)return false; //also blocked last try: fight a moment, then try again
			if(level.Vec2Diff(pos.xy,en.xy).length()<2*m&&abs(pos.z-en.z)<24){ //within reach of its end
				A_StartSound("misc/ladder",CHAN_AUTO);
				l.Destroy();squadladmine=null;squadlad=null;squadladph=0;
				return false;
			}
			if(!SquadLadderWalkTo(en.xy)){squadladscan=level.time+2*TICRATE;squadladbest=1e9;return false;} //blocked (teammates on a narrow platform): retry in 2 s
			return true;
		}
		}
		return false;
	}
	//---- jumps, ladders, climbs inside a route (marineroute.zs step 9): the walker walks it to the take-off spot, this does the move ----
	int squadrtcr; //tics waited for a crusher where it would land
	int squadrtmv,squadrtsub,squadrtj,squadrtping; //move kind under way (JK_*, 0 none), 1 to the take-off spot / 2 in the move, its jump, last tic the walker drove it
	bool SquadRtOn(){return squadrtmv&&level.time-squadrtping<=2;} //a walker that stopped calling (destroyed without a word) never leaves the chase blocked
	override bool SquadRtJumps(){return true;}
	override bool SquadRtBusy(){return SquadRtOn();}
	override void SquadRtAbility(SquadRoute r){
		if(!sqai_rtjump||health<1)return;
		double m=HDCONST_ONEMETRE;bool saw=self is "ChainsawMarine";
		r.gapmax=SquadGapMax();if(r.gapmax>0)r.jm|=SquadRouteHandler.JK_GAP;
		r.climbmax=default.maxdropoffheight;r.jm|=SquadRouteHandler.JK_CLIMB; //64, Vulcanette/Rocket/BFG 48 (SquadClimbWall)
		if(saw&&sqai_sawjump>0){r.sawmax=sqai_sawjump*m;r.jm|=SquadRouteHandler.JK_SAWUP;}
		if((!squadselfish||SquadLoner())&&sqai_ladheight>0){
			r.ladmax=min(sqai_ladheight,16.)*m; //SquadLadderPlan's own limit
			if(SquadCarriesLadder())r.jm|=SquadRouteHandler.JK_LADUP|SquadRouteHandler.JK_LADDN;
		}
		if(saw||!squadselfish||SquadLoner()){ //ShellShade: no planned jumps down (SquadLadderPlan); the drop must leave it over a quarter of its health (SquadJumpPlan)
			double mx=(saw?sqai_sawjumpmax:sqai_jumpmax)*m;
			while(mx>0&&!SquadSafeDrop(mx+maxstepheight))mx-=16;
			if(mx>0){r.dnmax=mx;r.jm|=SquadRouteHandler.JK_DROP;}
		}
		r.jpen=sqai_rtledge?(sqai_rtledgemax>=100?1e5:sqai_rtledgemax*m):0; //each one must save more than the walk-first margin (off: whichever is shorter)
	}
	override int SquadRtMove(int ph,SquadRouteHandler h,int j){
		if(ph==4){squadrtj=j;return 0;} //the same jump, another number (mapchange.zs)
		if(ph==0){ //stopped: a ladder not climbed yet is left (one being climbed: the ladder code finishes it), jumps finish in the air on their own
			if(squadrtmv>=SquadRouteHandler.JK_LADUP&&squadladph&&squadladph<=2)SquadLadderQuit();
			squadrtmv=0;return 0;
		}
		if(health<1)return -1;
		squadrtping=level.time;
		int k=h.jkind[j];
		vector2 a=(h.jax[j],h.jay[j]),b=(h.jbx[j],h.jby[j]),mp=(h.jmx[j],h.jmy[j]);
		double bz=h.jbz[j];
		if(ph==1){
			static const string KN[]={"gap jump","jump down","wall climb","chainsaw jump up","ladder up","ladder down"};
			int ki=0;while(ki<5&&!(k&(1<<ki)))ki++;
			SquadAILog.Mob(self,String.Format("route: %s, %.1f m",KN[ki],k==SquadRouteHandler.JK_GAP?h.jw[j]/HDCONST_ONEMETRE:abs(bz-h.jaz[j])/HDCONST_ONEMETRE));
			squadrtmv=k;squadrtj=j;squadrtsub=1;squadrtcr=0;squadladt=level.time;squadladbest=1e9;
			if(k>=SquadRouteHandler.JK_LADUP&&!SquadRtLadder(h,j)){squadrtmv=0;return -2;}
			return 1;
		}
		if(!squadrtmv||squadrtj!=j)return -1;
		if(k>=SquadRouteHandler.JK_LADUP){ //the ladder code: to its end, stand it up, climb
			if(squadladph>=4){ //owner off at the far end: the ladder stays up for its platform pair, so the next marine can reuse it
				SquadLadLeave(squadlad);squadlad=null;squadladph=0;squadrtmv=0;return 2;
			}
			if(!squadladph){squadrtmv=0;return abs(pos.z-bz)<=maxstepheight?2:-2;} //off at the far end (not its own), or it gave up on the way
			SquadLadderGo();
			return SquadLadWaiting()?3:1; //3: waits at the foot for covering fire / out of view (combat), not for a ladder place; the walker's 25 s limit starts over
		}
		if(squadrtsub==2){if(squadgapfly||pos.z>floorz+1)return 1;squadrtmv=0;return 2;} //landed
		if(pos.z>floorz+1)return 1;
		if(level.Vec2Diff(pos.xy,a).length()>12){if(SquadLadderWalkTo(a))return 1;squadrtmv=0;return -2;} //onto the take-off spot (3 s without getting closer = a fresh route)
		vector2 d=level.Vec2Diff(a,b);d/=max(d.length(),1.);
		angle=VectorAngle(d.x,d.y);vel.xy=(0,0);
		if(squadrtcr<TICRATE*15&&SquadCrushHandler.LandEarly(self,b,d)){ //as in front of a crusher on foot: waits up to 15 s, then goes anyway
			squadrtcr++;SquadAILog.Every(self,"crushjump",10,"crusher where it would land: waits for time to get out from under it");return 1;
		}
		if(k==SquadRouteHandler.JK_CLIMB){ //straight up the wall, onto the ledge (SquadClimbWall)
			vector2 land=mp+d*(radius+2);
			double z0=pos.z;SetZ(bz);bool ok=CheckMove(land);SetZ(z0);
			if(!ok||level.PointInSector(land).ceilingplane.ZAtPoint(land)<bz+height){squadrtmv=0;return -1;}
			let c=new("SquadWallClimb");c.mob=self;c.upz=bz;c.land=land;squadgapfly=c;
		}else if(k==SquadRouteHandler.JK_SAWUP){
			if(!SquadSawUpGo(a,b,bz)){squadrtmv=0;return -1;}
		}else{
			if(k==SquadRouteHandler.JK_GAP){ //12 tics in the air (SquadGapTry)
				double land=level.Vec2Diff(pos.xy,b).length();
				vel=(d*land/12.,GetGravity()*6);
			}else{ //hop off the edge (SquadLadderGo's jump down)
				double de=max(0.,level.Vec2Diff(pos.xy,mp) dot d);
				vel=(d*clamp((de+radius+8)/8,3.,12.),GetGravity()*4);
				squadladnoup=level.time+30*TICRATE;
			}
			squadgapfly=new("SquadGapLand");squadgapfly.mob=self;
			bnodropoff=false; //HD's no-ledge rule stops even a mid-air move over a deeper drop
			if(!bdropoff){bdropoff=true;squadgapfly.undrop=true;}
		}
		squadgapcd=level.time+TICRATE;squadgapseen=squadgapcd-1; //leash: its spot is over there now
		squadrtsub=2;
		return 1;
	}
	//the ladder for a route's ladder leg is claimed before the walk heads there; this activates that claim
	bool SquadRtLadder(SquadRouteHandler h,int j){
		bool down=h.jkind[j]==SquadRouteHandler.JK_LADDN;
		let l=squadladclaim;
		if(!l||squadladclaimj!=j)return false;
		squadladdn=down;squaddownt=null;
		return SquadLadderJoin(l);
	}
	//commit to a route ladder leg NOW: 1 = claimed, 0 = not now (busy/full/forgotten; cooldown set), 2 = the existing ladder for the pair
	//is at another edge (ask the route again to that end), -1 = this marine cannot put up a ladder (and none exists for the pair)
	override int SquadLadRouteReserve(SquadRouteHandler h,int j,bool gate){
		if(!h||j<0||j>=h.jfrom.size())return -1;
		int k=h.jkind[j];
		if(k!=SquadRouteHandler.JK_LADUP&&k!=SquadRouteHandler.JK_LADDN)return -1;
		bool down=k==SquadRouteHandler.JK_LADDN;
		int gfrom=h.pgrp[h.jfrom[j]],gto=h.pgrp[h.jto[j]]; //walking-only platforms it starts on / lands on
		vector2 a=(h.jax[j],h.jay[j]),b=(h.jbx[j],h.jby[j]),mp=(h.jmx[j],h.jmy[j]);
		vector3 foot=down?(b,h.jbz[j]):(a,h.jaz[j]),top=down?(a,h.jaz[j]):(b,h.jbz[j]);
		if(gate){
			if(SquadCrowdForbidden(gto))return 0; //it gave up on that platform for now
			if(SquadCrowdDeny(gto))return 0; //platform full: no ladder toward it
		}
		let l=SquadLadder.FindPair(gfrom,gto);
		if(l){
			if(l.Busy(self)){
				SquadAILog.Mob(self,String.Format("ladder busy: platforms %d-%d, not now",gfrom,gto));
				if(gate)SquadCrowdForget(gto);
				return 0;
			}
			if(!l.Serves(h,j))return 2; //it stands at another edge of the pair: route to that end, never build a second
			if(!l.Claim(self))return 0;
			l.down=down;
			squadladclaim=l;squadladclaimj=j;squadladdn=down;
			SquadAILog.Mob(self,String.Format("ladder claimed: existing, %s, platforms %d-%d",down?"down":"up",gfrom,gto));
			return 1;
		}
		if(!SquadCarriesLadder())return -1;
		l=SquadLadder(Actor.Spawn("SquadLadder",foot));
		if(!l)return -1;
		vector2 nh=level.Vec2Diff(foot.xy,top.xy);nh/=max(nh.length(),1.);
		l.owner=self;l.foot=foot;l.top=top;l.wall=mp-nh;l.angle=VectorAngle(-nh.x,-nh.y);
		l.grouped=true;l.grpFoot=down?gto:gfrom;l.grpTop=down?gfrom:gto;l.routebuilt=true;
		l.claimant=self;
		l.down=down;
		squadladclaim=l;squadladclaimj=j;squadladdn=down;
		SquadAILog.Mob(self,String.Format("ladder claimed: new ladder, %s, platforms %d-%d",down?"down":"up",gfrom,gto));
		return 1;
	}
}
class SquadWalkTracer:LineTracer{ //SquadLadReach: hits a wall a monster can't walk through (heights come from its floor samples)
	bool blocked,monok; //monok: the walker has +noblockmonst (chainsaw marine after the player)
	//no wall or blocking line from a to b at height z, along the middle and w to each side
	static bool Clear(vector2 a,vector2 b,double z,double w,bool monok){
		vector2 d=level.Vec2Diff(a,b);double l=d.length();
		if(l<1)return true;
		vector2 u=d/l,sd=(u.y,-u.x)*w;
		let tr=new("SquadWalkTracer");tr.monok=monok;
		for(int i=w>0?-1:0;i<=(w>0?1:0);i++){
			vector3 e=(a+sd*i,z);
			tr.Trace(e,level.PointInSector(e.xy),(u,0),l,0);
			if(tr.blocked)return false;
		}
		return true;
	}
	override ETraceStatus TraceCallback(){
		if(results.HitType==TRACE_HitActor)return TRACE_Skip;
		if(results.HitType!=TRACE_HitWall)return TRACE_Stop;
		let l=results.HitLine;
		if(!l.sidedef[1]||(l.flags&(Line.ML_BLOCKING|Line.ML_BLOCKEVERYTHING|(monok?0:Line.ML_BLOCKMONSTERS)))){blocked=true;return TRACE_Stop;}
		return TRACE_Skip;
	}
}
//marine ladder (SquadGap): built at the foot until Place(), then HD's ladder sections up the wall.
//One ladder per pair of walking platforms (grpFoot/grpTop). One marine at a time claims it: walking there, setting it up, climbing it.
class SquadLadder:Actor{
	default{+nointeraction +invisible radius 1;height 1;}
	actor owner,claimant,climber;
	vector3 foot,top; //where the climber stands below / steps off on the platform
	vector2 wall; //just off the wall face (sections)
	bool placed;
	int grpFoot,grpTop;bool grouped; //walking-only route-map platform groups it connects (pgrp); grouped = they are known
	bool down; //this claimant's trip goes down (toward grpFoot); up goes toward grpTop
	bool routebuilt; //built for a ladder leg of a route: it stays up for its pair (a spot ladder is taken back as before)
	array<actor> pieces;
	static bool IsMarine(actor a){
		if(!a)return false;
		name n=a.GetClassName();
		return n=="ZM66Marine"||n=="SMGMarine"||n=="RocketMarine"||n=="ShotgunMarine"||n=="ShellShadeMarine"||n=="ThunderMarine"||n=="VulcanetteMarine"||n=="BFGMarine"||n=="ChainsawMarine"||n=="SniperMarine"||n=="EngineerMarine"||n=="EngineerHunterMarine"||n=="EngineerThunderMarine"||HDMobBase(a)&&HDMobBase(a).squadally;
	}
	//The floor / ceiling a body with its feet at z (height h) has at p, solid 3D floors included (the engine's own CheckPosition test).
	//The route map and the plain sector planes know only the main floor: a 3D floor slab flush with its top or blocking a climb is missed by them.
	static double FloorAt(vector2 p,double z,double h){
		let sc=level.PointInSector(p);double f=sc.floorplane.ZAtPoint(p);
		for(int i=0;i<sc.Get3DFloorCount();i++){
			let ff=sc.Get3DFloor(i);
			if((ff.flags&(F3DFloor.FF_EXISTS|F3DFloor.FF_SOLID))!=(F3DFloor.FF_EXISTS|F3DFloor.FF_SOLID))continue;
			double b=ff.bottom.ZAtPoint(p),t=ff.top.ZAtPoint(p),mid=(b+t)*0.5;
			if(t>f&&abs(z-mid)<abs(z+h-mid))f=t;
		}
		return f;
	}
	static double CeilAt(vector2 p,double z,double h){
		let sc=level.PointInSector(p);double c=sc.ceilingplane.ZAtPoint(p);
		for(int i=0;i<sc.Get3DFloorCount();i++){
			let ff=sc.Get3DFloor(i);
			if((ff.flags&(F3DFloor.FF_EXISTS|F3DFloor.FF_SOLID))!=(F3DFloor.FF_EXISTS|F3DFloor.FF_SOLID))continue;
			double b=ff.bottom.ZAtPoint(p),t=ff.top.ZAtPoint(p),mid=(b+t)*0.5;
			if(b<c&&abs(z-mid)>=abs(z+h-mid))c=b;
		}
		return c;
	}
	//the same walking-only platform pair (canonical: either direction)
	bool OnPair(int ga,int gb){
		if(!grouped||grpFoot<0||grpTop<0||ga<0||gb<0)return false;
		return grpFoot==ga&&grpTop==gb||grpFoot==gb&&grpTop==ga;
	}
	//this ladder stands at the spot of route ladder leg j (either direction): its ends are the leg's near / far ends
	bool Serves(SquadRouteHandler h,int j){
		if(!h||j<0||j>=h.jfrom.size())return false;
		int k=h.jkind[j];if(k!=SquadRouteHandler.JK_LADUP&&k!=SquadRouteHandler.JK_LADDN)return false;
		bool down=k==SquadRouteHandler.JK_LADDN;
		vector3 f=down?(h.jbx[j],h.jby[j],h.jbz[j]):(h.jax[j],h.jay[j],h.jaz[j]);
		vector3 t=down?(h.jax[j],h.jay[j],h.jaz[j]):(h.jbx[j],h.jby[j],h.jbz[j]);
		return abs(foot.z-f.z)<=maxstepheight+1&&abs(top.z-t.z)<=maxstepheight+1&&level.Vec2Diff(foot.xy,f.xy).length()<16&&level.Vec2Diff(top.xy,t.xy).length()<16;
	}
	//one claimant at a time: the marine walking to it, setting it up or climbing it. No slots, no queue.
	bool Busy(actor who=null){return claimant&&claimant!=who&&claimant.health>0;}
	bool Claim(actor who){
		if(!who||who.health<1)return false;
		if(Busy(who))return false;
		claimant=who;return true;
	}
	void Release(actor who){
		if(claimant==who)claimant=null;
		if(climber==who&&(!claimant||claimant==who))climber=null;
	}
	//the ladder for a platform pair, wherever along the ledges it stands (null = none exists yet)
	static SquadLadder FindPair(int ga,int gb){
		if(ga<0||gb<0)return null;
		let ti=ThinkerIterator.Create("SquadLadder");SquadLadder l;
		while(l=SquadLadder(ti.Next()))if(l.OnPair(ga,gb))return l;
		return null;
	}
	void Place(){
		placed=true;
		A_StartSound("misc/ladder",CHAN_AUTO);
		int n=int(ceil((top.z-foot.z)/LADDER_SECTIONLENGTH));
		for(int i=1;i<=n;i++){
			let p=Actor.Spawn("SquadLadderPiece",(wall,max(foot.z,top.z-LADDER_SECTIONLENGTH*i)));
			if(p){p.angle=angle+frandom(-1.,1.);pieces.push(p);}
		}
		//the player climbs it with HD's own ladder (use at the foot); invisible top = jump only lets go, can't take it
		let tp=Actor.Spawn("SquadLadderTop",(wall,top.z));
		let bt=Actor.Spawn("hdladderbottom",(wall,foot.z));
		if(tp)pieces.push(tp);
		if(bt){bt.target=tp;bt.angle=angle;bt.pitch=-27;bt.binvisible=true;pieces.push(bt);}
	}
	override void OnDestroy(){
		let o=HDMobBase(owner);if(placed&&o)o.squadladcool=level.time+int(sqai_ladcool*TICRATE); //taken back, fell, anything: no new ladder for a while
		let c=HDMobBase(claimant);if(c)c.SquadLadDropped(self);
		let k=HDMobBase(climber);if(k)k.SquadLadDropped(self);
		for(int i=0;i<pieces.size();i++)if(pieces[i])pieces[i].Destroy();
		super.OnDestroy();
	}
	bool Drifted(vector3 p){return abs(SquadLadder.FloorAt(p.xy,p.z,1)-p.z)>4;}
	override void Tick(){
		if(Drifted(foot)||Drifted(top)){A_StartSound("misc/ladder",CHAN_AUTO);Destroy();return;} //a lift moved an end: it falls, climbers drop off, users go back to normal AI
		if(claimant&&claimant.health<1){SquadAILog.Mob(claimant,"ladder claim released: died");claimant=null;}
		if(climber&&climber.health<1)climber=null;
		if(!placed&&(!owner||owner.health<1))Destroy(); //owner died before standing it up
	}
}
class SquadLadderHandler:EventHandler{ //once a second: idle marines check for ladder business
	override void WorldThingSpawned(WorldEvent e){
		if(!e.thing||!SquadLadder.IsMarine(e.thing))return;
		let f=new("SquadFall");f.mob=e.thing;
		if(!(e.thing is "ChainsawMarine")){let r=new("SquadReloadTime");r.mob=e.thing;} //reload lengths (marinecover.zs)
		e.thing.maxdropoffheight=e.thing.maxstepheight; //never walks off anything deeper than a step (HD: 64); goes down by jump-down/ladder
		HDMobBase(e.thing).bclimber=false; //HD's wall climb off: SquadClimbWall does it in one go
	}
	override void WorldTick(){
		if(level.time%TICRATE)return;
		let it=ThinkerIterator.Create("HDMobBase");HDMobBase m;
		while(m=HDMobBase(it.Next()))if(m.health>0&&SquadLadder.IsMarine(m))m.SquadLadderIdle();
	}
}
class SquadLadderTop:Actor{default{+nointeraction +invisible radius 1;height 1;}} //HD ladder top for the player's climb (pieces)
class SquadLadderPiece:Actor{
	default{+wallsprite +nointeraction}
	states{spawn:LADD B -1;stop;}
}
extend class HDMobBase{
	//Narrow stairs: its body covers three steps at once, more than one step of drop, and the engine would hold it there like at a ledge.
	//True when every floor edge within r of where it stands is no higher than a step; one real ledge there and the normal limit stays.
	bool SquadStairs(double r){
		vector2 c=pos.xy;int n=0;
		let it=BlockLinesIterator.Create(self,r);
		while(it.Next()){
			Line l=it.curline;Sector f=l.frontsector,b=l.backsector;
			if(!b||f==b)continue;
			vector2 p=l.v1.p-c,q=l.v2.p-c;
			if(min(p.x,q.x)>=r||max(p.x,q.x)<=-r||min(p.y,q.y)>=r||max(p.y,q.y)<=-r)continue;
			vector2 d=q-p;
			if(abs(d.x*p.y-d.y*p.x)>=r*(abs(d.x)+abs(d.y)))continue; //the line passes beside the box
			if(f.Get3DFloorCount()||b.Get3DFloorCount())return false;
			double k=d dot d;vector2 e=l.v1.p+d*(k>0?clamp(-(p dot d)/k,0.,1.):0.);
			if(abs(f.floorplane.ZAtPoint(e)-b.floorplane.ZAtPoint(e))>maxstepheight)return false;
			n++;
		}
		return n>1;
	}
	//SquadStepOk's second look at a stride that failed: a body-long stride skips over narrow steps, so it goes there in strides of 8,
	//standing on the highest floor under its body. Only true over stairs (or coming down off them): anything else keeps the first answer.
	bool SquadStairWalk(vector2 np,bool walls){
		vector3 p0=pos;double md=maxdropoffheight;vector2 d=np-p0.xy;int n=int(ceil(d.length()/8));bool st=false,ok=n>0;
		if(!walls&&pos.z>floorz&&pos.z-floorz<=SquadRouteHandler.RT_DROP){st=true;setxyz((pos.xy,floorz));} //running down them it is in the air half the time: measured from the floor it is coming down on
		for(int k=0;k<=n&&ok;k++){
			vector2 q=p0.xy+(n?d*k/n:(0,0));double was=pos.z;
			FCheckPosition tm;
			ok=(walls?SquadCheckWalls(q,0,tm):CheckMove(q,0,tm))&&tm.floorz>=was-maxstepheight;
			if(!ok)break;
			setxyz((q,tm.floorz)); //down on that floor first: the engine measures the drop from where it stands
			bool s=SquadStairs(radius);st=st||s;maxdropoffheight=s?max(maxstepheight,SquadRouteHandler.RT_DROP):maxstepheight;
			ok=walls?SquadCheckWalls(q,PCM_DROPOFF):CheckMove(q,PCM_DROPOFF);
		}
		setxyz(p0);maxdropoffheight=md;
		return ok&&st;
	}
}
extend class HDMobBase{virtual void SquadGunDown(){}}
//marines take the player's landing damage (HD pl_ticker: over 8 units/tic lost = speed squared *0.1 *0.6..1, "falling")
//shortcut: vertical speed only, since AI walks and the gap-jump landing zero the sideways speed in one tic (the player never does)
class SquadFall:Thinker{
	actor mob;double lastvz;bool undrop; //undrop: let off someone's head (+dropoff), taken back on the floor
	override void Tick(){
		if(!mob){Destroy();return;}
		if(HDMobBase(mob))HDMobBase(mob).SquadGunDown();
		double vz=mob.vel.z;
		if(lastvz<-8&&vz>=0&&mob.health>0&&(mob.pos.z<=mob.floorz||mob.bonmobj)){
			double fv=vz-lastvz;
			mob.DamageMobj(mob,mob,int(fv*fv*0.1*sqai_falldmg*frandom(0.6,1.)),"falling");
			let hm=HDMobBase(mob);
			if(hm&&hm.health>0&&!(hm is "ChainsawMarine")&&SquadAI.Roll(sqai_fumble))hm.SquadFumble(); //1 in 3 hurting landings knock the gun out of its hands; the chainsaw marine never loses its saw
		}
		lastvz=vz;
		if(undrop&&(mob.pos.z<=mob.floorz||mob.health<1)){mob.bdropoff=false;undrop=false;}
		if(mob.health>0&&mob.pos.z>mob.floorz+1&&abs(vz)<1)SlideOff(); //resting above the floor (bonmobj stays off for monsters)
		if(mob.health>0&&mob.pos.z<=mob.floorz)mob.maxdropoffheight=HDMobBase(mob).SquadStairs(mob.radius+max(6,mob.vel.xy.length()))?max(mob.maxstepheight,SquadRouteHandler.RT_DROP):mob.maxstepheight;
	}
	//landed on someone's head (jumped down at a player standing under the ledge): slides off, never rides it
	void SlideOff(){
		let it=BlockThingsIterator.Create(mob,mob.radius);
		while(it.Next()){
			let a=it.thing;
			if(a==mob||a.health<1||!(a.bismonster||a.player)||abs(a.pos.z+a.height-mob.pos.z)>2)continue;
			vector2 d=level.Vec2Diff(a.pos.xy,mob.pos.xy);
			if(d.length()>a.radius+mob.radius)continue;
			double a0=d==(0,0)?mob.angle+180:VectorAngle(d.x,d.y);
			mob.bnodropoff=false; //the head counts as a ledge: monsters never walk off one
			if(!mob.bdropoff){mob.bdropoff=true;undrop=true;}
			vector3 was=mob.pos;
			for(int k=0;k<8;k++){ //straight off, else the nearest free side (a player in a corner: away = into the wall)
				vector2 dir=Actor.AngleToVector(a0+((k+1)/2)*(k%2?45.:-45.));
				if(mob.CheckMove(mob.pos.xy+dir*4,PCM_DROPOFF)){mob.vel.xy=dir*4;return;}
				mob.SetOrigin((a.pos.xy+dir*(a.radius+mob.radius+2),a.floorz),false);
				bool fits=mob.TestMobjLocation();
				mob.SetOrigin(was,false);
				if(fits){mob.SetOrigin((a.pos.xy+dir*(a.radius+mob.radius+2),a.pos.z+a.height),true);mob.vel.xy=(0,0);return;} //wedged (already touching a wall): hop down beside it
			}
			return;
		}
	}
}
//moves a marine up (or down) a ladder (lift each tic, like HD's wall climbers in CheckClimb), steps it off at the other end
class SquadLadderClimb:Thinker{
	actor mob;SquadLadder lad;int age;bool down;
	static const double OX[]={0,1,-1,0,2,-2,1,-1}; //step-off spots: sideways along the edge / inward, in 2.2 radii
	static const double OY[]={0,0,0,1,0,0,1,1};
	override void Tick(){
		age++;
		if(!mob||mob.health<1||!lad||age>TICRATE*15){Done();return;}
		mob.bnogravity=true;mob.bthruactors=true;mob.vel=(0,0,0);mob.angle=lad.angle+180; //thru: HD's ladder bottom (56 high) at the foot caught climbers coming down
		double z=mob.pos.z+(down?-3:3); //about 2.8 m a second
		if(down?z>lad.foot.z:z<lad.top.z){mob.SetOrigin((lad.foot.xy,z),true);return;}
		//step off on the end spot, else beside it along the wall or further from it (teammates standing there)
		mob.bthruactors=GetDefaultByType(mob.GetClass()).bthruactors; //step off only where it fits
		vector3 was=mob.pos,en=down?lad.foot:lad.top;
		vector2 inw=Actor.AngleToVector(lad.angle)*(down?1:-1),side=(inw.y,-inw.x);
		for(int i=0;i<8;i++){
			vector2 p=en.xy+side*OX[i]*mob.radius*2.2+inw*OY[i]*mob.radius*2.2;
			if(abs(SquadLadder.FloorAt(p,en.z,mob.height)-en.z)>mob.maxstepheight||SquadLadder.CeilAt(p,en.z,mob.height)<en.z+mob.height)continue;
			if(i&&!SquadWalkTracer.Clear(en.xy,p,en.z+mob.maxstepheight+2,0,mob.bnoblockmonst))continue; //never past a wall or railing from the ladder's end
			mob.SetOrigin((p,en.z),true);
			if(mob.TestMobjLocation()){Done();return;}
		}
		mob.SetOrigin((was.xy,en.z),true); //all taken: hang on
	}
	void Done(){
		if(mob){mob.bnogravity=GetDefaultByType(mob.GetClass()).bnogravity;mob.bthruactors=GetDefaultByType(mob.GetClass()).bthruactors;}
		if(lad&&lad.climber==mob)lad.climber=null;
		Destroy();
	}
}
class SquadGapLand:Thinker{ //stops the gap jump's slide on landing
	actor mob;int age;bool undrop; //undrop: the jump down let it off the ledge (+dropoff), taken back on landing
	double upz,upspd;vector2 updir; //jump up (chainsaw.zs SquadSawUp): straight up till above upz, then over the ledge
	override void Tick(){
		age++;
		if(upspd>0&&mob&&mob.pos.z>mob.floorz)mob.vel.xy=mob.pos.z>=upz?updir*upspd:(0,0);
		if(!mob||mob.health<1||age>70){if(mob&&undrop)mob.bdropoff=false;Destroy();return;}
		if(age>2&&(mob.pos.z<=mob.floorz||mob.bonmobj)){
			mob.vel.xy=(0,0);if(undrop)mob.bdropoff=false;
			let cm=ChainsawMarine(mob);if(cm&&upspd>0&&mob.floorz<upz-10)cm.squadgapcd=level.time+8*TICRATE; //jump-up fell short: no retry for 8 s (HD's pathing meanwhile)
			Destroy();
		}
	}
}
class SquadWallClimb:SquadGapLand{ //SquadClimbWall: straight up the wall, then onto the ledge; as squadgapfly it blocks every other move step meanwhile
	vector2 land;
	override void Tick(){
		age++;
		if(!mob||mob.health<1||age>TICRATE*3){Done();return;}
		mob.bnogravity=true;mob.vel=(0,0,0);
		if(mob.pos.z+4<upz){mob.SetZ(mob.pos.z+4);return;} //about 3.8 m a second
		vector3 was=mob.pos;mob.SetOrigin((land,upz),true);
		if(!mob.TestMobjLocation())mob.SetOrigin(was,true); //someone stepped onto its spot: drops back down
		Done();
	}
	void Done(){if(mob)mob.bnogravity=GetDefaultByType(mob.GetClass()).bnogravity;Destroy();}
}
extend class HDMobBase{
	virtual int SquadLadCover(){return 1;}virtual bool SquadSeeBelow(actor mo){return false;}virtual void SquadLadHurt(){}int squadladcool;
	virtual int SquadLadRouteReserve(SquadRouteHandler h,int j,bool gate){return -1;}
	virtual void SquadLadDropped(SquadLadder l){} //that ladder was destroyed under it (SquadGap clears its trip / claim)
	SquadLadder squadladclaim; //route ladder leg: the ladder it has claimed before squadlad is active
	int squadladclaimj; //the route jump that claim is for; -1 none
	int squadcrowdgrp,squadcrowdtil; //platform group it gave up on for now (full/busy/failed ladder), level.time deadline
	bool SquadCrowdForbidden(int g){return squadcrowdtil>level.time&&squadcrowdgrp==g;}
	void SquadCrowdForget(int g){ //forget that destination now; only a later natural route ask looks again
		if(g<0)return;
		squadcrowdgrp=g;squadcrowdtil=level.time+int(sqai_crowdcool*TICRATE);
		SquadAILog.Mob(self,String.Format("platform retry cooldown set: group %d, %.0f s",g,sqai_crowdcool));
	}
	bool SquadCrowdDeny(int g){ //true = full for it now (logs the census, sets the cooldown)
		let h=SquadRouteHandler.Get();
		if(!h||!h.done||g<0||!h.CrowdFull(g,self))return false;
		h.CrowdLogFull(self);
		SquadCrowdForget(g);
		return true;
	}
	void SquadLadClaimDrop(string why="route ended"){ //only a pre-move claim; an active climb is released by SquadLadderQuit/the ladder itself
		let l=squadladclaim;
		if(l){
			if(l.claimant==self){SquadAILog.Mob(self,String.Format("ladder released: %s",why));l.Release(self);}
			if(l.owner==self&&!l.placed)l.Destroy();
		}
		squadladclaim=null;squadladclaimj=-1;
	}
} //marines only (SquadGap)
