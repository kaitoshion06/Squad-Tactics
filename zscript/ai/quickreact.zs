// Squad Tactics: marines attack the player on first sight after their own reaction time, 0.25-0.35 s like HD's operator (no loitering,
// no flinching from gunfire), then HD's normal AI. The menu roll sqai_qrnormal (default 2.5 in 10) skips the quick first shot.
// The weapon/range choice stays the marine's own missile code (pistol up close etc.).
#include "zscript/squad_latcomp.zs"
#include "zscript/squad_moblatency.zs"
#include "zscript/squad_mobledge.zs"
#include "zscript/squad_monsterways.zs"
#include "zscript/squad_mobclimb.zs"
#include "zscript/squad_mapchange.zs"
#include "zscript/squad_mobblood.zs"
#include "zscript/squad_babuin.zs"
#include "zscript/squad_painlord.zs"
#include "zscript/squad_presetdata.zs"
#include "zscript/squad_presets.zs"
#include "zscript/squad_marineblast.zs"
#include "zscript/squad_marinecrush.zs"
extend class HDMobBase{
	bool squadally; //allied bot with the marine AI (allies.zs)
	static bool SquadIsPlayer(actor t){return t&&(t.player||t is "BotBot");} //a player or HD's bot for a player slot
	static bool SquadIsReality(){return skill==4;} //the Reality difficulty (build.py reality_skills: skill 4, below Hideous, above b e a u t i f u l)
	//the side it fights: hostile marines fight players (and their bots), allied ones (friendly) hostile monsters
	int squadhurtat; //last hit by the player's side, armour or not (level.time, SquadMoraleHandler.BulletHit)
	bool SquadFoe(actor t){return t&&(bfriendly?!t.player&&t.bismonster&&t.bshootable&&!t.bfriendly:SquadIsPlayer(t));}
	bool SquadRushee(actor t){return SquadFoe(t)&&!(t is "DERPBot");} //run-at target that isn't a DERP or a frag
	static vector3 SquadEyeOf(actor t){return t.player?(t.pos.xy,t.player.viewz):t.pos+(0,0,t.height*0.9);}
	//a's eyes and facing on m within half degrees off centre (plus m's width)
	static bool SquadLooksAt(actor a,actor m,double half){
		vector3 ad=(cos(a.angle)*cos(a.pitch),sin(a.angle)*cos(a.pitch),-sin(a.pitch));
		vector3 d=level.Vec3Diff(SquadEyeOf(a),m.pos+(0,0,m.height*0.5));
		double l=d.length();
		return l>1&&acos(clamp((d/l) dot ad,-1,1))<=half+atan(m.radius/l);
	}
	//a downed foe: a player incapacitated, a monster knocked down
	static bool SquadIsDown(actor t){let p=HDPlayerPawn(t);return p?p.incapacitated>0:t.InStateSequence(t.curstate,t.ResolveState("falldown"));}
	virtual void SquadHeardDown(actor p){}
	//knocked down or getting up (HD's falldown/standup)
	bool SquadDownPose(){return InStateSequence(curstate,ResolveState("falldown"))||InStateSequence(curstate,ResolveState("standup"));}
	//down, dead or being raised: Doomguy-body marines show the weaponless set there (ALY1), no gun in hand
	bool SquadBarePose(){return health<1||SquadDownPose()||InStateSequence(curstate,ResolveState("raise"))||InStateSequence(curstate,ResolveState("ungib"))||InStateSequence(curstate,ResolveState("raisezombie"));}
	actor squadaimby;int squadaimtic; //player whose aim was last on it + when (AimScan, any target)
	//does its body fit standing at p. Never setxyz + TestMobjLocation: that compares with the floor and ceiling where it stands now, so lower spots never fit
	bool SquadFitsAt(vector3 p){
		vector3 was=pos;bool pk=bpickup;FCheckPosition tm;
		setxyz(p);bpickup=false;
		bool ok=CheckPosition(p.xy,false,tm)&&p.z>=tm.floorz&&p.z+height<=tm.ceilingz;
		bpickup=pk;setxyz(was);
		return ok;
	}
	//CheckMove past other actors, walls always checked: with PCM_NOACTORS an actor in the way makes the engine skip the wall check
	bool SquadCheckWalls(vector2 np,int fl=0,FCheckPosition tm=null){
		bool was=bTHRUACTORS;bTHRUACTORS=true;
		bool ok=CheckMove(np,fl,tm);
		bTHRUACTORS=was;
		return ok;
	}
	virtual void SquadUnderFire(actor pl,actor dp){} //a player's crosshair on it (+ a DERP shooting it, else null), every tic: marinederp.zs
	virtual void SquadDerpScan(){} //enemy DERPs around: pick between you and them (0.5 s), marinederp.zs
	virtual void SquadBarrelScan(){} //a barrel near you: shoot it first (quickreact.zs)
virtual void SquadLoneTick(){} //alone in cover: hides till it finds its courage (marinecover.zs)
virtual void SquadSupNear(){} //one of your bullets passed or landed near it (marinemorale.zs BulletSeg): pinned-down meter (marinecover.zs)
virtual void SquadSupTick(){} //pinned down + won't step into your view while you fire (marinecover.zs)
virtual void SquadHuntWatch(){} //per-tic hurt/hit sight record for the hurt-player door hunt (marinebust.zs)
virtual bool SquadLoner(){return false;} //selfish (snipers, engineers), but still looks after itself: flees wounded, reloads in cover, hides from HERPs, uses ladders, shoves nobody
virtual bool SquadStaysPut(){return false;} //guards an area (engineer.zs): never rushes, hunts, flanks or searches for you
virtual bool SquadHuntCanJoin(actor pl){return false;} //may be recruited into a hurt-player hunt group (marinebust.zs)
virtual bool SquadLofHeld(){return false;}
	virtual bool SquadFightsYou(actor pl){return false;} //after pl and fighting (not fleeing, healing, falling back or downed): a fleeing teammate leaves the shooting to it (marinecover.zs)
	// aim settle (A_StartAim, DOWN_AIM hook): only changed on the Reality difficulty for our marines; every other
	// difficulty keeps HD's own timing (a flat wait: 30 tics = 0.86 s for operators, Hunter a random 3-40 tics).
	// Reality: the settle time runs from sqai_realaimnear at 2 m to sqai_realaimfar at 40 m, log scale with distance,
	// then linear to sqai_realaim100 at 100 m and sqai_realaim200 at 200 m and beyond
	// (seconds, minimum 2 tics). HD's own monsters and operators are never touched.
	int SquadAimLag(int lag,double rate,int maxtics){
		if(!SquadLadder.IsMarine(self)||!SquadIsReality()||!target||maxtics<1)return lag;
		double dm=clamp(max(1.,lasttargetdist)/HDCONST_ONEMETRE,0.5,1e6);
		double f=clamp(log(dm/2)/log(20),0,1); //0 at 2 m, 1 at 40 m and beyond
		double s=sqai_realaimnear+(sqai_realaimfar-sqai_realaimnear)*f;
		if(dm>100)s=sqai_realaim100+(sqai_realaim200-sqai_realaim100)*min((dm-100)/100,1);
		else if(dm>40)s=sqai_realaimfar+(sqai_realaim100-sqai_realaimfar)*(dm-40)/60;
		int n=int(s*TICRATE+0.5);
		return max(n,2);
	}
	// turn to the aim point in the attack state (missile: A_TurnToAim, once per 3 tics for operators/Hunter, 5 for Vulcanette):
	// on Reality our marines swing round 3x further each call (operators/Hunter 40 deg a tic, Vulcanette 24 deg a tic)
	double SquadAimTurn(double maxturn){
		if(!SquadLadder.IsMarine(self)||!SquadIsReality()||!sqai_realturn)return maxturn;
		return max(maxturn,120.);
	}
	// gun tracks the target while the aim settles (Reality only, sqai_aimtrack, A_StartAim hook): the throw-off HD applied is kept as an offset
	// from the live target direction; SquadAimTrack turns the marine each tic of the settle state
	int squadaimtracktil; //safety end (level.time) for the tracker of the current settle, 0 = none
	double squadaimoffa,squadaimoffp; //throw-off angle (right) and pitch (up) degrees, set in A_ThrowOffAim
	int squadaimat,squadaimlen,squadaimfired,squadaimtook;double squadaimdm; //AI log: aim started, its settle tics and range (m); the shot that ended it and how long it took
	int squadtcleftwhy; //AI log: why it shoots left-handed: 1 its right-hand gun line is blocked, 2 the wall is on its right
	void SquadAimTrackStart(int lagtics){
		if(target&&SquadLadder.IsMarine(self)){squadaimat=level.time;squadaimlen=lagtics;squadaimdm=distance3d(target)/HDCONST_ONEMETRE;}
		squadaimoffa=0;squadaimoffp=0;squadaimtracktil=0;
		if(!SquadLadder.IsMarine(self)||!SquadIsReality()||!sqai_aimtrack||!target||lagtics<1)return;
		squadaimtracktil=level.time+lagtics+16; //+16: Thunder's detonator adds 10 tics after A_StartAim; the state change ends it first
		SquadAimTrack t=new("SquadAimTrack");
		t.m=self;t.tgt=target;t.endtic=squadaimtracktil;t.st=curstate;
		t.ChangeStatNum(Thinker.STAT_ACTORMOVER);
	}
}
//what a marine or monster acts on when it aims at someone's real place: a clear line, and no smoke, gas in its eyes or darkness between
extend class HDMobBase{
	bool SquadSees(actor t){return t&&checksight(t)&&!SquadSmoke.Blocks(self,t);}
}
//sight of someone using a Blur Sphere (or HD's other cloaks): the odds of HD's own CheckTargetInSight, rolled per look. Plain
//checksight passes 1 in 5 against a fully invisible target and always when it flickers. Not blurred = plain checksight
extend class HDMobBase{
	bool SquadBlurred(actor t){return t&&(t.bshadow||t.bspecialfiredamage);}
	bool SquadSeesBlurred(actor t,bool scoped=false){ //scoped: a sniper aiming sees through its own smoke
		if(!SquadBlurred(t))return t&&checksight(t)&&!SquadSmoke.Blocks(self,t,scoped); //smoke, gassed eyes and darkness hide it, as in HD's own look (smoke.zs)
		if(!checksight(t,SF_IGNOREVISIBILITY)||SquadSmoke.Blocks(self,t,scoped))return false;
		double d=level.Vec3Diff(pos,lasttargetpos).length()-t.radius;
		if(bnoblurgaze||bseeinvisible||(t.bspawnsoundsource&&d<HDCONST_MOBSOUNDRANGE))return true; //noise this close gives it away
		double off=absangle(angle,AngleTo(t))+d*0.1;
		if(t.bspecialfiredamage)return !random(0,int(600+off)); //fully invisible
		if(t.InStateSequence(t.curstate,t.ResolveState("pain")))return true;
		return !random(0,max(13,int(off)-((255-t.cursector.lightlevel)>>5)));
	}
}
mixin class SquadQuickReact{
	int squadqr; //0 not rolled yet, 1 attacks first, 2 normal AI (rolled so, or already attacked)
	int squadforcehp; //health when the first attack was forced, 0 = none yet
	int squadreact; //reaction time in tics
	int squadspotted; //level.time it first saw the player, 0 = not yet
	int squadlogshot; //AI log: level.time it last fired a shot
	int squadholdtil; //hold-on-hearing end (level.time), 0 = not rolled yet, -1 = rolled no
	override void OnAlert(bool dostate){
		super.OnAlert(dostate);
		//heard the player (no sight): a roll to stay put, gun ready; 15-40 s within 25 m, 40-100 s within 55 m, 50-140 s beyond
		if(!squadholdtil&&!squadraised&&SquadFoe(target)&&!targetinsight){
			if(SquadAI.Roll((cursector.lightlevel<sqai_holddarklight?sqai_holddark:sqai_holdlit)*SquadMoodV(1,"sqai_mrhold"))){ //1 in 10 in a sector darker than 144, else 1 in 25
				double dm=distance3d(target)/HDCONST_ONEMETRE;
				squadholdtil=level.time+(dm<=sqai_holdneard?SquadAI.Secs(sqai_holdnear0,sqai_holdnear1):dm<=sqai_holdmidd?SquadAI.Secs(sqai_holdmid0,sqai_holdmid1):SquadAI.Secs(sqai_holdfar0,sqai_holdfar1));
				if(!squadspotted&&!squadforcehp){ //fires on sight after 0.25 s, the fastest normal reaction (SquadReactFirst)
					squadqr=1;
					squadreact=SquadAI.Secs(SquadLatComp.Holdsight0(target),SquadLatComp.Holdsight1(target))+SquadExtraAim();
				}
			}else squadholdtil=-1;
		}
	}
	int squadhitat; //level.time one of its bullets last reached the player, 0 = none pending
	int squadrushtil; //rush end (level.time), 0 = not rushing
	int squadrushaim; //rush and smoke walk: heads for the last seen spot again from then on (level.time)
	int squadrushcool; //no cover thoughts till then (level.time): sqai_rushnocover s after a rush ends
	bool squadhitboom; //that hit was an explosion (frag, blast, Thunder Buster)
	int squadboomat; //explosive follow-up due (level.time), 0 = none
	override void SquadHitPlayer(actor victim,bool boom){ //build.py RUSH_HIT (bullets/frags), SquadRushHandler (blasts, lightning)
		if(victim!=target||squadraised)return;
		SquadBustHitNote(boom); //door busters (marinebust.zs)
		if(squadhitat!=level.time)squadhitboom=false;
		squadhitat=level.time;
		squadhitboom|=boom;
	}
	//hit the player, who then left its line of sight within 3 s: 1 in 2 rush (HD's 1.7x hurry, Vulcanette never sprints)
	//toward where it last saw them, until it sees them again or gives up after 10-18 s.
	//An explosive hit instead fires another explosive at that spot 2-3 s later (SquadBoomShot)
	double SquadRush(double speedmult){
		if(SquadHides())squadhitat=0; //alone in cover or pinned down (marinecover.zs): no rush after hitting you
		if(squadhitat&&target&&!checksight(target)){
			if(level.time-squadhitat<=sqai_rushwindow*TICRATE&&SquadAI.Roll(SquadMoodV(sqai_rushchance,"sqai_mrrush"))){
				if(squadhitboom)squadboomat=level.time+SquadAI.Secs(sqai_boomdelay0,sqai_boomdelay1);
				else if(!squadselfish){squadrushtil=level.time+SquadAI.Secs(sqai_rushtime0,sqai_rushtime1);SquadSmokeRush();} //may smoke first (marinesmoke.zs)
				if(squadholdtil>0)squadholdtil=-1; //stop holding still
			}
			squadhitat=0; //one roll per hit
		}
		if(!squadrushtil)return speedmult;
		if(level.time>=squadrushtil||!target||target.health<1||checksight(target)&&!SquadSmoke.Blocks(self,target)){squadrushtil=0;squadrushcool=level.time+int(sqai_rushnocover*TICRATE);return speedmult;}
		//head for the last seen spot; refreshed only every 20 tics so HD's own sidestep around walls gets time to work
		if(level.time>=squadrushaim&&(lasttargetpos.xy-pos.xy).length()>2*HDCONST_ONEMETRE){squadrushaim=level.time+20;movepos.xy=lasttargetpos.xy;}
		return (self is "VulcanetteMarine")?speedmult:speedmult*sqai_rushspeed;
	}
//hurt-player hunt (marinebust.zs): latched when a target seen hurt or just hit is lost; it walks the route to the last known spot
//ahead of cover, flank and search so a shut door on the way gets the door-buster roll. A heal after the latch does not end it.
	override void SquadHuntWatch(){ //every tic: the per-marine "saw you hurt/hit" record, independent of the chase branch order
		bool seen=target&&SquadBustPl(target)&&checksight(target);
		if(!seen)return;
		if(squadbusthit&&level.time-squadbusthit<TICRATE*60)squadbustseen=level.time;
		squadhuntready=SquadBustEligible();
		if(squadhunttil)SquadHuntStop("sees you",0);
	}
	override bool SquadHuntCanJoin(actor pl){ //a nearby gun marine the leader may bring along: awake, free, not already hunting
		if(health<1||SquadZed()||SquadIsDown(self)||SquadAsleep()||squadhunttil>level.time||squadhuntg||SquadStaysPut())return false;
		if(target&&target!=pl)return false;
		if(target==pl&&checksight(pl))return false; //already fighting it
		if(squadbustph||squadwph||squadwndstate||squadfb||squadzerkend||squadfleefrag||squadlone||squadsupon||SquadHolding()||squadgapfly||SquadLadBusy()||SquadRtBusy()||SquadSmokeShy()||squadbev||squadnadeat||squadheld||squadnadekickg||squadderpgo)return false;
		return true;
	}
	void SquadHuntStop(string why,int wait){
		if(squadhunttil)SquadAILog.Mob(self,"hurt-door hunt: ends ("..why..")");
		squadhunttil=0;squadhuntready=false;squadhuntg=null;
		if(SquadRwOf(SRW_HUNT))SquadRwEnd(SRW_HUNT);
		if(squadbustph==10){squadbustph=0;squadbustno=level.time+TICRATE*5;SquadAILog.Mob(self,String.Format("door claim on line %d dropped: hurt-door hunt ended",squadbustli));}
		squadchnext=level.time+wait;
	}
	bool SquadHurtHunt(double speedmult,bool rush=true){
		if(target&&SquadBustPl(target)&&checksight(target))return false; //sight handling is SquadHuntWatch's, every tic
		if(!squadhunttil){
			if(!squadhuntready)return false;
			squadhuntready=false;
			if(!sqai_bust||health<1||!target||!SquadBustPl(target)||target.health<1)return false;
			let hh=SquadHuntHandler.Get();if(!hh)return false;
			if(hh.ForPlayer(target)){SquadAILog.Mob(self,"hurt-door hunt: a hunt is already out");return false;}
			if(!SquadAI.Roll(sqai_huntchance)){SquadAILog.Mob(self,String.Format("hurt-door hunt: rolled no (%.1f in 10)",sqai_huntchance));return false;}
			SquadAILog.Mob(self,String.Format("hurt-door hunt: starts (%s)",target.health<=sqai_busthp?"you hurt":"hit you"));
			hh.Start(self);
		}
		if(level.time>=squadhunttil){SquadHuntStop("time up",0);return false;}
		if(health<1||!target||target.health<1||!SquadBustPl(target)){SquadHuntStop("target gone",TICRATE*3);return false;}
		if(squadbustph&&squadbustph!=10)return false; //the buster/gas phases run their own ticks first
		if(squadwndstate||squadfb||squadzerkend||squadfleefrag||squadlone||squadsupon||SquadHolding()||squadgapfly||SquadLadBusy()||SquadRtBusy()||SquadSmokeShy())return false; //higher-priority care or movement: the latch waits
		if(!SquadRwOf(SRW_HUNT)&&level.time<squadhuntnext)return false; //between tries: normal chase for now, the latch stays
		if(squadsrph)SquadSrStop(5);
		if(squadfl)SquadFlStop();
		if(squadfpon)SquadFpStop(0);
		if(squadrg)SquadRgStop(0);
		if(squadtc)squadtc=0;
		if(SquadRwOf(SRW_CHASE))SquadChStop(0,"hurt-door hunt");
		if(rush)speedmult=SquadRush(speedmult);
		double mult=clamp(speedmult,0.5,3);vector2 goal=lasttargetpos.xy;
		int r=SquadRwStep(SRW_HUNT,goal,mult);
		if(r==3){if(SquadRwAgain())r=1;else {SquadHuntStop("walk lost",TICRATE);return false;}}
		if(r==4){SquadRwEnd(SRW_HUNT);squadhuntnext=level.time;r=0;}
		if(r==2){SquadHuntStop("at its last spot",TICRATE*2);return false;}
		if(r==-1){ //the route walker failed (stuck, no way): drop the walk, keep the latch and look again after a short wait
			int why=squadrw.why;SquadRwEnd(SRW_HUNT);squadhuntnext=level.time+(why>=1&&why<=5?TICRATE*10:TICRATE*3);
			SquadAILog.Mob(self,String.Format("hurt-door hunt: route gave up (%s), looks again",SquadAILog.RouteWhy(why)));return false;
		}
		if(r!=1){
			squadhuntnext=level.time+TICRATE;
			if(!SquadRwPlan(goal)){SquadHuntStop("no route",TICRATE);return false;}
			SquadRwGo(SRW_HUNT,squadrwto,mult);squadrwspot=goal;
			SquadAILog.Mob(self,String.Format("hurt-door hunt: route to its last spot, %.0f m straight",squadrwd/HDCONST_ONEMETRE));
		}
		let rs=FindState("roam");if(rs&&InStateSequence(curstate,rs))SetStateLabel("see");
		return true;
	}
	override bool SquadBustZed(){return SquadZed();}
	override void SquadGasDoorAmbush(){ //door gas: holds the door, fires 0.25 s after seeing you (as the hearing hold)
		if(squadraised)return;
		squadqr=1;squadspotted=0;squadforcehp=0;squadreact=SquadAI.Secs(SquadLatComp.Holdsight0(target),SquadLatComp.Holdsight1(target))+SquadExtraAim();
	}
	override bool SquadBustJoin(vector3 ltp,double lth){ //a teammate's door buster went off: rush through with it (not mid-rush or mid-flank)
		if(squadselfish||squadrushtil||squadfl||SquadNoRush()||SquadZed())return false;
		lasttargetpos=ltp;lasttargetheight=lth;
		squadrushtil=level.time+SquadAI.Secs(sqai_rushtime0,sqai_rushtime1);squadbustrushtil=squadrushtil;
		if(squadholdtil>0)squadholdtil=-1;
		return true;
	}
	override void SquadBustRush(){ //door busted: rush through to the last spot it knew you at
		if(squadselfish)return;
		squadrushtil=level.time+SquadAI.Secs(sqai_rushtime0,sqai_rushtime1);squadbustrushtil=squadrushtil;
		if(squadholdtil>0)squadholdtil=-1;
		if(!target)return;
		//teammates after the same target within sqai_bustsafe + 4 m of the door (held back by its buster or frag) rush through with it
		double r=(sqai_bustsafe+4)*HDCONST_ONEMETRE;
		let it=BlockThingsIterator.CreateFromPos(squadbustdoor.x,squadbustdoor.y,pos.z,0,r,false);
		while(it.Next()){
			let a=HDMobBase(it.thing);
			if(!a||a==self||a.health<1||a.bfriendly!=bfriendly||!a.SquadTeammate()||a.target!=target||a.squadbustph||level.Vec2Diff(a.pos.xy,squadbustdoor).length()>r)continue;
			if(a.SquadBustJoin(lasttargetpos,lasttargetheight))SquadAILog.Mob(self,String.Format("door buster: teammate %s rushes through with it",SquadAILog.Name(a)));
		}
	}
	//shared spotting: a marine shooting at the player passes the player's spot (its lasttargetpos) to marines already after
	//the player within sqai_tellrange of it, and on from those (a web): up to sqai_tellhops links from the shooter, at most
	//sqai_tellmax marines per shout (nearest links first), at most once per sqai_tellcd seconds per shooter.
	int squadtellat;
	override void SquadFired(){
		squadtacfired=level.time; //tactical reload: last shot (also the leash's no-shot check)
		if(squadsgquiet&&level.time-squadsgquiet<=TICRATE)return; //a can into a room to block it (searchgas.zs)
		if(squadselfish||SquadZed()||health<1||!SquadFoe(target)||target.health<1||!SquadAI.Known(lasttargetpos)||level.time<squadtellat||sqai_tellrange<=0||sqai_tellhops<1||sqai_tellmax<1)return;
		squadtellat=level.time+max(1,int(sqai_tellcd*TICRATE));
		SquadSearchHandler.Shout(self);
		double r=sqai_tellrange*HDCONST_ONEMETRE*SquadAdapt.X(SquadAdapt.SA_BLUR,sqai_adblur1,sqai_adblur2,sqai_adblur);
		array<actor> web;web.push(self);
		array<int> hop;hop.push(0);
		for(int i=0;i<web.size()&&hop[i]<sqai_tellhops;i++){
			let it=BlockThingsIterator.Create(web[i],r);
			while(it.next()){
				let m=HDMobBase(it.thing);
				if(!m||m.target!=target||m.health<1||web.find(m)<web.size()||web[i].distance3d(m)>r)continue;
				if(m.SquadTold(target,lasttargetpos)){
					SquadHeavy.Tell(HDMobBase(web[i]),m); //also pass on a heavy weapon this teller has confirmed
					web.push(m);hop.push(hop[i]+1);
					if(web.size()>sqai_tellmax)return;
				}
			}
		}
	}
	override void SquadShotMade(){
		squadlogshot=level.time;
		if(SquadFoe(target)&&checksight(target)&&!SquadSmoke.Blocks(target,self))squadwndheard=level.time; //its chase doesn't run mid-attack: wound care's quiet time starts after it
		if(squadaimat){squadaimfired=level.time;squadaimtook=level.time-squadaimat;squadaimat=0;}
	}
	override bool SquadTold(actor p,vector3 spot){
		if(squadselfish||SquadZed()||!SquadAI.Known(spot))return false;
		if(!targetinsight){lasttargetpos=spot;squadblurat=level.time;} //HD's chase heads there; cover/wounded count it as hearing the player; fresh for blur frags
		return true;
	}
	//heard the player use Second Flesh (SquadRushHandler.Heard: within 15 m, sound reaches): 1 in 2 rush the spot like after a hit
	override void SquadHeardFlesh(actor p){
		if(squadraised||squadselfish||health<1||!SquadAI.Roll(sqai_fleshchance))return;
		SquadHeardIt(p);
		if(!target||!targetinsight)target=p;
		if(target!=p)return; //busy fighting something it can see
		lasttargetpos=p.pos;
		if(SquadNoRush())return; //fleeing: knows where you are, no rush
		squadholdtil=-1;squadboomat=0;squadhitat=0; //no hold roll, no other plan
		squadrushtil=level.time+SquadAI.Secs(sqai_rushtime0,sqai_rushtime1);
		SquadSmokeRush(); //may smoke first (marinesmoke.zs)
	}
	//player grenades (SquadRushHandler.Heard, sound reach): pin pulled within sqai_pinrush m = a roll (sqai_pinrushchance, by morale) to sprint at the player (DERP-rush run, till 2 m or 5 s);
	//pin pulled farther out = flee from them till 4 s (HD's 140 tic fuze) after the pin last was out
	int squadpinfleetil;
	//every live frag (SquadRushHandler.FragScan; also a whiffed kick, a frag that rolled off, a cut-short throw-back run): runs from it
	//first, every other plan on hold (SquadFragFleeRun), till it blows or it is past 512+2 m outside its blast
	actor squadfleefrag;
	bool squadfrgclean; //other plans to stop on the next chase call (a gap jump or ladder leg finishes first)
	vector2 squadfrggoal;
	bool squadfrghas,squadfrgrt; //walking route to a clear spot / that route is this marine's SRW_COVER walk
	int squadfrgnext;
	override actor SquadFragFleeing(){return squadfleefrag;}
	int squadpingo; //a pin rush under way (level.time it ends): it never runs from a live frag; one near it by then keeps this up till the frag is gone
	bool squadpingosaw;
	override void SquadFragScan(){ //every tic: runs from the nearest frag whose blast can reach it (12 m around where it will blow)
		if(SquadWndMustHeal())SquadWndCallOff();
		if(SquadZed()||health<1||bNOFEAR||squadzerkend||squadheld||squadkami!=null||SquadFragExempt()||HDMobBase.SquadIsDown(self))return;
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!h)return;
		if(level.time<squadpingo){ //decided to rush you over your pin: sees it through
			if(h.NearestFrag(pos,radius)){
				squadpingo=max(squadpingo,level.time+2);
				if(!squadpingosaw){squadpingosaw=true;SquadAILog.Mob(self,"pin rush: frag near, does not run from it");}
			}
			if(SquadNadeScared())threat=null; //HD's Frighten
			return;
		}
		if(squadfleefrag&&SquadRushHandler.FragLive(squadfleefrag))return; //running already: the run minds every frag in reach (SquadFragDir), no new start for each
		let best=h.NearestFrag(pos,radius,squadderpgo,squadnadekickg); //the throw-back/kick pick for it is exempt
		if(best)SquadFragFlee(best);
	}
	override void SquadFragFlee(actor g){
		if(!g||g.bnointeraction||bNOFEAR||SquadZed()||health<1||squadheld||squadzerkend||squadkami!=null||SquadFragExempt()||level.time<squadpingo)return;
		if(squadfleefrag==g)return;
		if(squadfleefrag&&squadfleefrag.pos==g.pos){squadfleefrag=g;return;} //HD swapped the flying frag for its roller at the same spot (SquadRushHandler.WorldThingSpawned)
		if(g==squadnadekickg&&InStateSequence(curstate,ResolveState("squadnadekick")))return; //winding up to kick it: back to normal after (a whiff clears squadnadekickg first)
		if(g==squadderpgo)return; //won the throw-back or kick roll for it: goes for it
		if(SquadNadeStay(g))return; //its cover blocks the blast (marinecover.zs)
		squadfleefrag=g;squadfrgclean=true;squadfrghas=false;squadfrgrt=false;squadfrgnext=0;
		SquadAILog.Mob(self,String.Format("frag flee: %.1f m from a frag, runs",level.Vec3Diff(pos,SquadRushHandler.FragCentre(g)).length()/HDCONST_ONEMETRE));
		threat=null;squadholdtil=-1;squadrushtil=0;
		if(squadderpgo)squadderpgo=null; //a DERP kick or another frag's run gives way
		if(SquadBusyState())return; //reloads etc. finish first
		setstatelabel("see");
	}
	void SquadFragFleeEnd(){
		if(squadfleefrag)SquadAILog.Mob(self,"frag flee: ends, clear of the frag");
		if(squadfrgrt)SquadRwEnd(SRW_COVER);
		squadfleefrag=null;squadfrgclean=false;squadfrghas=false;squadfrgrt=false;squadfrgnext=0;
	}
	//Drops the plans that give way to the one starting now (DRP_*, end of this file). Ranks follow the decision list (SquadChaseBody):
	//a plan only ever drops plans below it, each rank drops what the one before it does and more. Call it after the new plan is set up:
	//it never touches that plan's own walk, except from DRP_BLAST up (those start theirs later).
	//A gap jump or ladder leg always finishes first. The hurt-player hunt and a door buster only wait while it is wounded or falling back.
	string SquadDropList(int rank){ //AI log: what SquadDropPlans(rank) is about to end
		string d="";int now=level.time;
		if(squadholdtil>now)d=d..", hold";
		if(squadrushtil>now)d=d..", rush";
		if(squadboomat>0)d=d..", explosive follow-up";
		if(rank!=DRP_HEAL){
			if(squadtc)d=d..", cover fight";
			if(squadfl)d=d..", flank";
			if(squadrg)d=d..", regroup";
			if(squadfpon)d=d..", firing position";
			if(squadhelp&&rank!=DRP_FRAG)d=d..", helping a teammate";
			if(rank!=DRP_FALLBACK){
				if(squadfb)d=d..", fall back";
				if(rank!=DRP_FLEE){
					if(squadwph)d=d..", tripwire";
					if(squadbustph&&squadbustph!=10)d=d..", door buster";
					if(squadnadeat)d=d..", frag wind-up";
					if(squadsmokeat||squadsmokeplan)d=d..", smoke";
					if(squadsrph)d=d..", search";
					if(rank!=DRP_FRAG&&squadhunttil)d=d..", hurt-door hunt";
				}
			}
		}
		return d.Mid(2);
	}
	void SquadDropPlans(int rank,string why){
		if(SquadAILog.LogOn()){string dl=SquadDropList(rank);if(dl!="")SquadAILog.Every(self,"drop"..why,2,String.Format("%s: drops %s",why,dl));}
		squadholdtil=-1;squadrushtil=0;squadboomat=0;
		if(rank==DRP_HEAL)return; //heals on the spot: the rest goes on after
		squadtc=0;squadtcpeekleft=false;bSPRITEFLIP=false;
		SquadFlStop();
		if(squadrg)SquadRgStop(0);
		if(squadfpon)SquadFpStop(rank==DRP_FLEE?7:10);
		if(squadhelp&&rank!=DRP_FRAG){SquadHelpWalkEnd(why);squadhelp=null;} //its patient is free for another helper
		if(rank==DRP_FALLBACK)return;
		if(squadfb)SquadFbStop(4);
		if(rank==DRP_FLEE)return;
		if(squadwph)SquadWireStop(5,why);
		if(squadbustph&&squadbustph!=10){if(squadbustph==5)SquadBustHideFrag();SquadBustEnd(why);}
		squadnadekickg=null; //a cut-short kick wind-up is over
		if(rank==DRP_FRAG)SquadFragHeavyDrop();else SquadHeavyDrop(why);
		if(squadnadeat){squadnadeat=0;SquadShowFrag(false);squadnadecut=level.time;}
		if(squadsmokeat||squadsmokeplan||squadsmokeintentth){squadsmokeat=0;squadsmokeintentth=null;squadsmokeintenttil=0;SquadShowSmoke(false);SquadSmokePlanDrop(why);}
		SquadCrStop();
		if(squadsrph)SquadSrStop(5);
		if(squadlofon)SquadLofStop(3);
		if(rank==DRP_FRAG){ //a short run: the smoke walk, the hunt and its patient wait for it
			if(squadbev){squadbevhas=false;squadbevnext=level.time;} //its blast-evac walk is gone: picks again after
			squadderpgo=null;
		}else{
			if(squadsmkwalk)SquadSmkWalkStop(4);
			if(squadhunttil)SquadHuntStop(why,0);
		}
		if(rank==DRP_ALL){
			squadderpgo=null;squadpinfleetil=0;
			if(squadbev)SquadBlastCancel();
			squadwndstate=0;squadpanicrun=false;
		}
		SquadRwEnd();
	}
	//running for its life or past caring: a rush, which ranks below all of these, can't start now
	bool SquadNoRush(){return SquadStaysPut()||squadfleefrag||squadbev||squadwndstate||squadfb||squadzerkend||squadkami;}
	void SquadFragClean(){
		squadfrgclean=false;
		SquadDropPlans(DRP_FRAG,"frag near");
	}
	//walking-map spot clear of the blast: the one nearest the release distance (far) that is past it, else the farthest past 13 m,
	//else one at least a metre farther; never a path passing nearer the frag than the marine is now minus 2 m. True = squadfrggoal set
	//With more than one frag in reach (two): clear of all of them, in time, and a metre better than the best straight run (SquadFragDir)
	bool SquadFragRouteGoal(vector3 c,double far,bool two,double step){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return false;
		array<int> ps;array<double> ds;
		if(h.Reach(pos.xy,45*HDCONST_ONEMETRE,ps,ds)<0)return false;
		double my=level.Vec2Diff(pos.xy,c.xy).length(),keep=my-2*HDCONST_ONEMETRE;
		array<double> fx,fy,fl;double reach=1e9;
		if(two){
			let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(rh)rh.FragsNear(pos,far,fx,fy,fl);
			for(int k=0;k<fx.size();k++){my=min(my,level.Vec2Diff(pos.xy,(fx[k],fy[k])).length());reach=min(reach,fl[k]*step);}
		}
		double bestfar=0,bestsafe=0,bestany=0;vector2 vfar=(0,0),vsafe=(0,0),vany=(0,0);
		for(int i=0;i<ps.size();i++){
			int p=ps[i];
			if(ds[i]<2*HDCONST_ONEMETRE)continue;
			if(keep>0&&h.ReachNear(p,c.xy,keep))continue; //the walk there never passes nearer the frag than now minus 2 m
			vector2 v=(h.px[p],h.py[p]);
			double td=level.Vec2Diff(v,c.xy).length();
			if(two){
				if(ds[i]>reach)continue;
				for(int k=0;k<fx.size();k++)td=min(td,level.Vec2Diff(v,(fx[k],fy[k])).length());
				if(td<squadfrgdirsc+HDCONST_ONEMETRE)continue;
			}
			if(td>=far){if(bestfar==0||td<bestfar){bestfar=td;vfar=v;}continue;}
			if(td<13*HDCONST_ONEMETRE&&td<my+HDCONST_ONEMETRE)continue;
			if(td>=13*HDCONST_ONEMETRE){if(td>bestsafe){bestsafe=td;vsafe=v;}}
			else if(td>bestany&&td>my+HDCONST_ONEMETRE){bestany=td;vany=v;}
		}
		if(bestfar>0)squadfrggoal=vfar;
		else if(bestsafe>0)squadfrggoal=vsafe;
		else if(bestany>0)squadfrggoal=vany;
		else return false;
		return true;
	}
	//the live-frag run (first branch of every chase): straight away from the frag's blast centre at full run; blocked = walking
	//route to a spot clear of the blast, else 40/80/120 deg round the corner, else HD's flee. True = it moved the marine this tic
	bool SquadFragFleeRun(int flags,double speedmult){
		let g=squadfleefrag;
		if(!g)return false;
		if(SquadZed()||squadzerkend||health<1||bNOFEAR||squadkami!=null||SquadFragExempt()){SquadFragFleeEnd();return false;}
		vector3 c=SquadRushHandler.FragCentre(g);
		double far=512+HDCONST_ONEMETRE*2;
		bool live=!g.bnointeraction&&(g is "HDFragGrenade"||g is "HDFragGrenadeRoller");
		if(live){int f=g is "HDFragGrenade"?HDFragGrenade(g).fuze:HDFragGrenadeRoller(g).fuze;if(f>=140)live=false;}
		if(!live||level.Vec3Diff(pos,c).length()>far){SquadFragFleeEnd();return false;}
		if(squadfrgclean){
			if(squadgapfly||SquadLadBusy())return false; //mid gap jump or ladder leg: finishes first
			SquadFragClean();
		}
		double sm=sqai_pinfleespeed; //full run whatever pace the chase state asks (shotgun roam2 asks 0.6)
		vector2 to=level.Vec2Diff(c.xy,pos.xy);double l=to.length();
		to=l>0?to/l:AngleToVector(angle);
		bool straight=SquadRunClear(to,speed*sm*0.17)||l<=radius+HDCONST_ONEMETRE*0.5;
		bool two=SquadFragDir(far,speed*sm*0.17); //another frag in reach: away from this one alone may lead right to it
		if(two){
			if(squadfrgdirsc>0)to=squadfrgdir;
			straight=squadfrgdirsc>=13*HDCONST_ONEMETRE&&!squadfrgrt; //no straight run gets clear: looks for a way round
		}
		if(!straight){
			if(!squadfrghas||level.time>=squadfrgnext){squadfrghas=SquadFragRouteGoal(c,far,two,speed*sm*0.17);squadfrgnext=level.time+TICRATE;}
			if(squadfrghas){
				int r=SquadRwStep(SRW_COVER,squadfrggoal);
				if(r==0){SquadRwGo(SRW_COVER,squadfrggoal,1.,true);r=1;} //starts the walk (same run speed as the straight run, 0.29*speed)
				else if(r==3){let w=SquadRwAgain();r=w?1:-1;}
				else if(r==4){SquadRwGo(SRW_COVER,squadfrggoal,1.,true);r=1;} //its look found a better spot: there now
				if(r==1){
					squadfrgrt=true;
					super.A_HDChase("squadnomelee",null,flags|CHF_FLEE|CHF_DONTMOVE,sm);
					threat=null;
					return true;
				}
				if(r==2||r<0){SquadRwEnd(SRW_COVER);squadfrgrt=false;squadfrghas=false;if(r==2)squadfrgnext=0;}
			}
			bool veer=two&&squadfrgdirsc>0;
			for(int k=1;k<=3&&!veer;k++)for(int sg=-1;sg<=1&&!veer;sg+=2){
				vector2 v=AngleToVector(VectorAngle(to.x,to.y)+sg*k*40,1);
				if(SquadRunClear(v,speed*sm*0.17)&&level.Vec2Diff(c.xy,pos.xy+v*(radius+8)).length()>l){to=v;veer=true;}
			}
			if(!veer){super.A_HDChase("squadnomelee",null,flags|CHF_FLEE,sm);threat=null;return true;}
		}else{
			if(squadfrgrt){SquadRwEnd(SRW_COVER);squadfrgrt=false;}
			squadfrghas=false;
		}
		super.A_HDChase("squadnomelee",null,flags|CHF_DONTMOVE,sm);
		vel.xy=to*min(vel.xy.length()+speed*sm*0.16,speed*sm*0.17);
		A_FaceMovementDirection(0,20,20);
		threat=null;
		return true;
	}
	override void SquadHeardNade(actor p,bool thrown){
		if(SquadZed()||squadzerkend||health<1||squadheld||(squadderpgo&&!SquadRushee(squadderpgo)))return; //busy with a DERP or a frag
		if(squadfleefrag)return; //running from a live frag: another pin changes nothing (no rush kept for after)
		SquadHeardIt(p);
		if(SquadOnBarrel()&&squadbarrelp==p)SquadBarrelDrop(); //your pin comes before the barrel by you
		if(!target||!targetinsight)target=p;
		if(target!=p)return; //busy fighting something it can see
		lasttargetpos=p.pos;
		squadholdtil=-1;squadrushtil=0;squadboomat=0;
		//near enough: rolls once per pin (chance by morale, sqai_mrpinrush0/2/3), lost = runs away; fearless ones always rush, one already rushing keeps at it
		bool near=distance3d(p)<=sqai_pinrush*HDCONST_ONEMETRE,sure=thrown||bNOFEAR||level.time<squadpingo;
		bool dying=SquadWndMustHeal(); //heals first
		bool go=!squadselfish&&!dying&&!SquadStaysPut()&&(sure||near&&SquadAI.Roll(SquadMoodV(sqai_pinrushchance,"sqai_mrpinrush")));
		if(SquadAILog.LogOn()&&!(go&&level.time<squadpingo))SquadAILog.Every(self,"pin",near?2:15,String.Format("your pin at %.0f m: %s",distance3d(p)/HDCONST_ONEMETRE,
			go&&sure?(bNOFEAR?"rushes you (fearless)":"rushes you"):dying?"no rush (bleeding to death)":squadselfish||SquadStaysPut()?(bNOFEAR?"no rush, no running (never rushes a pin, fearless)":"runs (never rushes a pin)"):!near?"too far to rush, runs"
			:String.Format("%s (%.1f in 10, %s morale)",go?"rushes you":"rolled no rush, runs",SquadMoodV(sqai_pinrushchance,"sqai_mrpinrush"),SquadAILog.MoodName(SquadMood()))));
		if(go){squadpinfleetil=0;SquadDerpRush(p);squadderpgotil=level.time+int(sqai_pinrushtime*TICRATE);squadpingo=squadderpgotil;squadpingosaw=false;return;}
		if(bNOFEAR)return; //fearless: rushes at any range, never runs from a pin
		squadpinfleetil=level.time+140;
		if(SquadBusyState())return; //reloads etc. finish first
		setstatelabel("see");
	}
	bool SquadPinFlee(int flags,double speedmult){
		if(SquadFragFleeRun(flags,speedmult))return true; //a live frag near it runs first
		if(!squadpinfleetil)return false;
		if(!SquadFoe(target)||target.health<1){squadpinfleetil=0;return false;}
		let gt=target.player?HDGrenadeThrower(target.player.readyweapon):null;
		if(gt&&gt.weaponstatus[0]&FRAGF_PINOUT)squadpinfleetil=max(squadpinfleetil,level.time+140);
		if(level.time>=squadpinfleetil){squadpinfleetil=0;return false;}
		super.A_HDChase("squadnomelee",null,flags|CHF_FLEE,speedmult*sqai_pinfleespeed);
		squadwndknown=lasttargetpos;
		SquadPushAway(target);
		return true;
	}
	//you went down (incapacitated, faked too) and it saw or heard it (SquadRushHandler: the fall within sqai_exechear, sound reach):
	//sprint in and shoot from 2 m. Only while it feels safe: no other standing player in its sight, none of your DERPs/HERPs within
	//20 m in its sight, no live player grenade within 16 m, no pin out in your hands. Safe = no dodging, cover, flanking, holding, leash
	int squadexecat,squadexecgo; //last tic it knew you were down (0 = doesn't know); this rush started (level.time, 0 = none)
	override bool SquadExecuting(){return squadexecgo>0&&target&&SquadIsDown(target);} //HD's A_ThrowOffAim skips its random throw-off
	override void SquadHeardDown(actor p){
		if(SquadZed()||squadselfish||health<1||!sqai_exec)return;
		SquadHeardIt(p);
		if(!target||!targetinsight)target=p;
		if(target!=p)return; //busy fighting something it can see
		squadexecat=level.time;lasttargetpos=p.pos;
		if(squadholdtil>0)squadholdtil=-1;
		if(SquadBusyState())return; //reloads etc. finish first
		setstatelabel("see");
	}
	bool SquadExecSafe(){
		let p=target;
		if(!SquadFoe(p)||!SquadIsDown(p)||p.health<1||!sqai_exec||SquadZed()||squadselfish||squadzerkend||health<1||SquadSkips(SKP_EXEC)){squadexecat=0;squadexecgo=0;return false;}
		if(SquadSees(p))squadexecat=level.time;
		if(!squadexecat)return false;
		if(sqai_mrexec&&SquadMood()>1){squadexecgo=0;return false;} //shaken or broken: no sprint in, fights from where it is (frags come from the camping rule)
		bool safe=true;
		if(bfriendly){ //ally: another foe up within 20 m in its view
			let it=BlockThingsIterator.Create(self,20*HDCONST_ONEMETRE);
			while(safe&&it.Next()){let q=it.thing;if(q!=p&&SquadFoe(q)&&q.health>0&&!SquadIsDown(q)&&checksight(q))safe=false;}
		}else for(int i=0;i<MAXPLAYERS&&safe;i++){ //another player still up and in its view
			let q=playeringame[i]?BotBot.GetPMoOrBot(i):null;
			if(q&&q!=p&&q.health>0&&!SquadIsDown(q)&&checksight(q))safe=false;
		}
		let w=HDWeapon(p.player?p.player.readyweapon:null);
		if(w&&((HDGrenadeThrower(w)&&w.weaponstatus[0]&FRAGF_PINOUT)||(IncapFrag(w)&&w.weaponstatus[0]&HDIncapWeapon.INCF_PINOUT)))safe=false;
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(h&&safe){
			for(int i=0;i<h.frags.size()&&safe;i++){let g=h.frags[i];if(g&&!g.bnointeraction&&SquadFoe(g.target)&&distance3d(g)<512)safe=false;} //HD's frag scare radius
			for(int i=0;i<h.derps.size()&&safe;i++){let d=h.derps[i];if(d&&d.health>0&&!SquadAI.DerpDry(d)&&d.bfriendly!=bfriendly&&distance3d(d)<20*HDCONST_ONEMETRE&&checksight(d))safe=false;}
			for(int i=0;i<h.herps.size()&&safe;i++){let d=h.herps[i];if(d&&d.health>0&&d.bfriendly!=bfriendly&&distance3d(d)<20*HDCONST_ONEMETRE&&checksight(d))safe=false;}
		}
		if(!safe||!SquadExecPick(p,h)){squadexecgo=0;return false;}
		if(!squadexecgo)squadexecgo=level.time;
		return true;
	}
	//one marine per downed foe sprints in, the rest fight from where they stand (with the lock-on wind-up, marinecover.zs).
	//The first one that feels safe takes it; for 1/7 s a nearer one (by 1 m+) still can. It keeps it while it feels safe
	//(calls this at least every 2 s); dead, gone or no longer safe = the next one that feels safe takes over.
	bool SquadExecPick(actor p,SquadRushHandler h){
		if(!h)return true;
		int i=h.exdown.find(p);
		if(i>=h.exdown.size()){h.exdown.push(p);h.exby.push(null);h.exseen.push(0);h.exlock.push(0);}
		let by=h.exby[i];
		if(by==self){h.exseen[i]=level.time;return true;}
		bool held=by&&by.health>0&&level.time-h.exseen[i]<=TICRATE*2;
		if(held&&!(level.time<h.exlock[i]&&distance3d(p)<by.distance3d(p)-HDCONST_ONEMETRE))return false;
		if(!held)h.exlock[i]=level.time+5;
		h.exby[i]=self;h.exseen[i]=level.time;
		return true;
	}
	//you down out of its sight with walls between (sqai_rtexec): it walks a real route to you, the rest of the way the straight sprint
	int squadexfnext; //in view of the foe: no second walk round a prop before then, it shoots from where it is stuck (SquadExecStuck)
	int squadexsawt;double squadexsawd; //a route ended because it saw the foe: when, and how far off
	int squadexnext,squadexend,squadexck,squadexforce;double squadexlastd; //squadexforce: walk started because the straight sprint got stuck (a prop), no straight check till then; distance at the last route check //next route check (level.time), the walk gives up then, next "straight now?" check
	void SquadExecWalkEnd(string why,int wait=0){
		let w=SquadRwOf(SRW_EXEC);
		if(w&&why!="")SquadAILog.Mob(self,String.Format("downed rush: %s after %.1f s",why,(level.time-w.began)/double(TICRATE)));
		SquadRwEnd(SRW_EXEC);squadexlastd=0;
		if(wait)squadexnext=level.time+wait;
	}
	bool SquadExecFire(actor p){ //p lies in heat that hurts it, and that heat starts within its next 1.5 m
		actor s;
		if(!SquadFire.At(self,p.pos,s)||SquadFire.Holds(s,pos,self))return false;
		vector2 to=level.Vec2Diff(pos.xy,p.pos.xy);double l=to.length();
		return l>1&&SquadFire.Cut(self,pos.xy,pos.xy+to/l*min(l,1.5*HDCONST_ONEMETRE),s);
	}
	bool SquadExecRoute(actor p,int flags,bool sight){
		if(!sqai_rtexec||bfloat){SquadExecWalkEnd("other plan");return false;}
		if(SquadRwOf(SRW_EXEC)&&distance3d(p)<=2.5*HDCONST_ONEMETRE){SquadExecWalkEnd("close");return false;}
		if(sight&&SquadExecFire(p)&&SquadSees(p)){ //at the edge of a fire you lie in: no way in, shoots from here (SquadExecStuck keeps it)
			SquadExecWalkEnd("fire round you");
			if(!squadexhere)SquadAILog.Mob(self,String.Format("downed rush: fire round you, shoots from %.1f m",distance3d(p)/HDCONST_ONEMETRE));
			squadexhere=true;squadexstd=distance3d(p);squadexstlast=level.time;
			return false;
		}
		if(sight&&SquadRwOf(SRW_EXEC)&&level.time>=squadexck&&level.time>=squadexforce){ //sees you: the straight sprint once nothing (a ledge, a railing, a tripwire, fire: as SquadRwPlan asks) is in the way
			squadexck=level.time+10;
			let h=SquadRouteHandler.Get();int sw=h&&h.done?h.Walk(-1,-1,pos.xy,p.pos.xy,radius,true):-1;
			if(sw>=0&&!(sw&SquadRouteHandler.LK_DYN)&&!SquadRouteHandler.WireOnLine(pos.xy,p.pos.xy,bfriendly,self)&&!SquadAvoid.OnLine(self,pos.xy,p.pos.xy)){SquadExecWalkEnd("sees you");squadexsawt=level.time;squadexsawd=distance2d(p);return false;}
		}
		double mult=self is "VulcanetteMarine"?1/1.7:1.; //the DERP-rush sprint pace (Vulcanette marines don't sprint)
		int r=SquadRwStep(SRW_EXEC,p.pos.xy,mult);
		if(r==3){SquadRwAgain();r=1;} //another behaviour had it for a while: a fresh route from here
		if(r==4){SquadExecWalkEnd("you moved");r=0;}
		if(r==1&&level.time>=squadexend)r=-1;
		if(r==2){SquadExecWalkEnd("at your spot",TICRATE*2);return false;} //there: the straight sprint from here
		if(r==-1){int why=squadrw&&squadrw.status<0?squadrw.why:0;SquadExecWalkEnd(String.Format("gave up (%s)",SquadAILog.RouteWhy(why)),why>=1&&why<=5?TICRATE*10:TICRATE*3);return false;}
		if(r==0){
			if(level.time<squadexnext)return false;
			squadexnext=level.time+TICRATE; //looked over once a second
			double dd=distance2d(p);bool stuck=squadexlastd>0&&dd>squadexlastd-HDCONST_ONEMETRE*0.5;squadexlastd=dd; //under 0.5 m closer since the last look
			bool go=SquadRwPlan(p.pos.xy);
			if(!go&&stuck&&dd>=3*HDCONST_ONEMETRE&&(level.time>=squadexfnext||!SquadSees(p))){ //a clear straight way it still can't run (a prop or a thing the map of walkable ground doesn't hold): the walker steers round it
				let h=SquadRouteHandler.Get();
				if(h&&h.done){int gm=h.Near(pos.xy),gg=h.Near(p.pos.xy);go=gm>=0&&gg>=0&&h.pgrp[gm]==h.pgrp[gg];squadrwto=p.pos.xy;squadrwd=dd;}
				if(go){squadexforce=level.time+TICRATE*3;squadexfnext=level.time+TICRATE*13;}
			}
			if(!go)return false; //close, or a straight walk there that works: the straight sprint
			if(squadexsawt&&level.time-squadexsawt<=TICRATE*3&&dd>squadexsawd-HDCONST_ONEMETRE*0.5)squadexforce=max(squadexforce,level.time+TICRATE*3); //the last route ended for a sprint that got nowhere: keeps this one
			SquadRwGo(SRW_EXEC,squadrwto,mult);squadrwspot=p.pos.xy;squadexend=level.time+TICRATE*40;squadexck=level.time+10;
			SquadAILog.Mob(self,String.Format("downed rush: route to you, %.0f m straight",squadrwd/HDCONST_ONEMETRE));
		}
		if(squadderpgo==p)squadderpgo=null; //the straight sprint (it runs before this in the chase) stays off while walking
		super.A_HDChase("squadnomelee",null,flags|CHF_DONTMOVE,1.7); //HD's chase for frames and sounds, the walker moves it
		squadwndknown=lasttargetpos;
		let rs=FindState("roam");if(rs&&InStateSequence(curstate,rs))SetStateLabel("see"); //HD's unseen-target search stops to look round (no chase calls)
		return true;
	}
	//sprint at a downed foe stuck on something (a tree, a railing) with it in view: 0.6 s of running without gaining 0.25 m (2.5 s from 4 m up,
	//a route round it gets its try first) = shoots from where it stands, till the foe is 0.5 m farther off or it has no clear shot
	int squadexblk,squadexpush,squadexstlast;double squadexstd;bool squadexhere; //tics run without a gain, last sprint call, last look, nearest it got, shooting from here
	void SquadExecPush(double d){ //every sprint call (SquadDerpRunAt); a break (stagger, another state) starts the count over
		int gap=level.time-squadexpush;squadexpush=level.time;
		if(gap>12||d<squadexstd-0.25*HDCONST_ONEMETRE){squadexblk=0;squadexstd=d;}
		else squadexblk+=gap;
	}
	bool SquadExecStuck(double d,bool sight){
		int gap=level.time-squadexstlast;squadexstlast=level.time;
		if(!sight||d<=2*HDCONST_ONEMETRE){squadexhere=false;squadexblk=0;return false;}
		if(squadexhere&&(gap>TICRATE*5||d>squadexstd+0.5*HDCONST_ONEMETRE)){squadexhere=false;squadexblk=0;}
		if(!squadexhere&&level.time-squadexpush<=12&&squadexblk>=(d<4*HDCONST_ONEMETRE?TICRATE*3/5:TICRATE*5/2)){
			squadexhere=true;squadexstd=d;
			SquadAILog.Mob(self,String.Format("downed rush: stuck %.1f m from you, shoots from here",d/HDCONST_ONEMETRE));
		}
		return squadexhere;
	}
	bool SquadExecRun(statelabel missilestate,int flags,double speedmult){
		if(!SquadExecSafe()){SquadExecWalkEnd("not safe");return false;}
		let p=target;
		if(squadholdtil>0)squadholdtil=-1;
		squadrushtil=0;squadboomat=0;
		lasttargetpos=p.pos;
		double d=distance3d(p);
		bool sight=checksight(p);
		if(SquadExecRoute(p,flags,sight))return true; //walls or a ledge between: a real route (sight alone doesn't end it)
		bool here=SquadExecStuck(d,sight&&SquadSees(p)); //never from there through smoke, gassed eyes or darkness
		if(!sight||d>2*HDCONST_ONEMETRE&&!here&&level.time>=squadsidetil){ //the DERP-rush sprint (no shots on the way), till 2 m; a sidestep under way finishes first
			squadsidetil=0;
			squadderpgo=p;squadderpgotil=level.time+TICRATE;
			return SquadDerpRunAt(flags,speedmult);
		}
		if(here&&squadderpgo==p)squadderpgo=null;
		reactiontime=0;threat=null;
		if(SquadSidestep(missilestate,flags,speedmult))return true; //teammate within 0.5 m of its aim: step clear first (HD's check is one thin line, bursts spread)
		if(!CanDoMissile(true,d,missilestate)){squadexhere=false;squadexblk=0;return false;} //teammate in the line: HD's chase
		setstatelabel(missilestate);
		return true;
	}
	override bool SquadTough(){return true;} //half stun, quick pain (build.py TOUGH_*)
	//marinebecome.zs: what goes along when he changes type, and when he can't right now
	override void SquadKeepOut(SquadKeep k){
		k.qr=squadqr;k.forcehp=squadforcehp;k.react=squadreact;k.spotted=squadspotted;k.anchor=squadanchor;k.anchorsaw=squadanchorsaw;k.sawsince=squadsawsince;
		k.stims=squadwndstims;k.wndnext=squadwndnext;k.wndhp=squadwndhp;k.wndbl=squadwndbl;k.wndhurt=squadwndhurt;k.wndsaw=squadwndsaw;k.wndheard=squadwndheard;k.regen=squadwndregen;
		squadwndregen=null;SquadRwEnd();
	}
	override void SquadKeepIn(SquadKeep k){
		if(!k.spotted&&!k.qr)return; //he had no such memory (chainsaw marine)
		squadqr=k.spotted?2:k.qr;squadforcehp=k.forcehp;squadreact=k.react;squadspotted=k.spotted;squadanchor=k.anchor;squadanchorsaw=k.anchorsaw;squadsawsince=k.sawsince;
		squadwndstims=k.stims;squadwndnext=k.wndnext;squadwndhp=k.wndhp;squadwndbl=k.wndbl;squadwndhurt=k.wndhurt;squadwndsaw=k.wndsaw;squadwndheard=k.wndheard;squadwndregen=k.regen;
	}
	override void SquadDriedUp(){if(squadsmokeat||squadsmokeplan||squadsmokeintentth||squadbustph||squadwph)SquadDropPlans(DRP_BLAST,"ran dry");} //its smoke throw or wire would never be finished
	override bool SquadBecomeBusy(){return squadwndstate||squadkami||squadfleefrag||squadderpgo||squadnadeat||squadsmokeat||squadbustph;}
	//raised from death = plain scavenger; a marine that ran dry scavenges under squadraised too but stays a marine
	bool SquadZed(){return squadraised&&!squaddried;}
	//dry marine walking for ammo or scavenging (build.py A_SquadResupply/A_SquadChase): its reactions still run there
	override bool SquadDryReact(){
		if(SquadZed()||health<1)return false;
		return SquadFragKami()||SquadFragFleeRun(0,1.)||SquadDerpRunAt(0,1.)||SquadPinFlee(0,1.)||SquadWounded(0,1.)||SquadCampNade();
	}
	bool SquadHolding(){return level.time<squadholdtil&&health>0;}
	//call after super.A_HDChase(...flags|CHF_DONTMOVE...) while holding: gun up, facing where it thinks the player is
	void SquadHoldPose(state before){
		if(curstate!=before)return; //went to attack/pain etc.
		frame=4; //E = gun raised on every marine sprite set
		vector2 to=(targetinsight&&target)?target.pos.xy-pos.xy:lasttargetpos.xy-pos.xy;
		if(to!=(0,0))angle+=clamp(deltaangle(angle,VectorAngle(to.x,to.y)),-10,10);
	}
	//reserved marines: player in sight = stay within 4 m of where it (re)gained sight, HD's chase would walk at them; out of sight = free to move far
	vector2 squadanchor;
	int squadanchorsaw; //last tic it saw the player
	int squadsawsince,squadleashfree,squadstarewait; //sight (re)gained at; leash off till (level.time); no-shot wait (tics, 2-3 s)
	void SquadReanchor(){squadanchor=pos.xy;squadanchorsaw=level.time;} //its spot moves with it (else the leash pulls it straight back: ping-pong)
	int SquadLeash(int flags){
		if(flags&CHF_FLEE||SquadLadBusy()){SquadReanchor();return flags;} //fleeing / backing off / ladder trip
		bool onb=SquadOnBarrel();
		if(!onb&&(!SquadFoe(target)||target.health<1))return flags;
		if(squadtc>=2){ //fighting from cover: within 3 m of the spot, seen or not (peeks out to shoot)
			if(level.Vec2Diff(squadtcspot,pos.xy).length()<sqai_coverleash*HDCONST_ONEMETRE)return flags;
			movepos.xy=squadtcspot;
			return flags|CHF_DONTCHANGEMOVEPOS;
		}
		if(onb)return flags; //barrel: only the cover leash
		if(sqai_leash<=0||!checksight(target))return flags;
		if(level.time-squadanchorsaw>TICRATE){squadanchor=pos.xy;squadsawsince=level.time;squadstarewait=SquadAI.Secs(2,3);} //sight regained after 1 s+: new spot
		if(squadgapseen!=squadgapcd){squadgapseen=squadgapcd;squadanchor=pos.xy;} //just gap-jumped: its spot is where it landed, not back across
		squadanchorsaw=level.time;
		if(level.time<squadleashfree){squadanchor=pos.xy;return flags;}
		if(level.time-max(squadsawsince,squadtacfired)>squadstarewait){ //sees the player but no shot from this spot for 2-3 s: HD's chase finds a new one for 3 s
			squadleashfree=level.time+3*TICRATE;squadanchor=pos.xy;squadsawsince=squadleashfree;squadstarewait=SquadAI.Secs(2,3);
			return flags;
		}
		if(level.Vec2Diff(squadanchor,pos.xy).length()<sqai_leash*HDCONST_ONEMETRE)return flags;
		movepos.xy=squadanchor; //strayed out: walk back (HD's blocked-path turns and threat dodging still apply)
		return flags|CHF_DONTCHANGEMOVEPOS;
	}
	int SquadExtraAim(){return (self is "VulcanetteMarine"||self is "RocketMarine")?int(SquadLatComp.Heavysight(target)*TICRATE):0;}
	//a live monster on its side (not itself, not its target) within r of an explosive's spot. Detonator 11 m, GL/rocket 8 m, frag 10 m
	//shortcut: plain distance, ignores walls between (holds an explosive a bit more often than needed)
	override bool SquadBlastTeam(vector3 spot,double r){
		let it=BlockThingsIterator.CreateFromPos(spot.x,spot.y,spot.z,0,r,false);
		while(it.Next()){
			let a=it.thing;
			if(a!=self&&a!=target&&a.health>0&&(a.bismonster&&a.bshootable&&a.bfriendly==bfriendly||bfriendly&&a.player)&&level.Vec3Diff(spot,a.pos+(0,0,a.height*0.5)).length()<r+a.radius)return true;
		}
		//a teammate rushing through a busted door toward that spot runs into the blast
		it=BlockThingsIterator.CreateFromPos(spot.x,spot.y,spot.z,0,30*HDCONST_ONEMETRE,false);
		while(it.Next()){let a=HDMobBase(it.thing);if(a&&a!=self&&a.health>0&&a.bfriendly==bfriendly&&a.SquadBustRushTo(spot,r))return true;}
		return false;
	}
	override bool SquadBustRushTo(vector3 spot,double r){return squadrushtil&&level.time<squadbustrushtil&&level.Vec2Diff(lasttargetpos.xy,spot.xy).length()<r+4*HDCONST_ONEMETRE;}
	//barrels (HD's HDBarrel + flaming ones): you in sight within sqai_barrel m + 0.5 m of one it sees = it shoots the barrel first (the main blast
	//always reaches 7 m, its fire 3.5 m). Not while it or a teammate stands that close to the barrel. Picks every 0.5 s, nearest barrel to you;
	//back on you once the barrel blows or you are out of range. Not BFG, berserk, zombies, DERP runners, allies, door busters (their plan ends on sight anyway, a frag phase would be lost)
	actor squadbarrel,squadbarrelp;int squadbarrellook;
	vector3 squadbarrelsaw; //where it last saw you while it is on the barrel
	bool SquadOnBarrel(){return squadbarrel&&target==squadbarrel;} //shooting a barrel by you: cover, firing position and lone hiding keep their plans for after
	void SquadBarrelDrop(){
		if(target==squadbarrel&&squadbarrelp&&squadbarrelp.health>0){target=squadbarrelp;lasttargetpos=SquadSees(squadbarrelp)?squadbarrelp.pos:squadbarrelsaw;} //gone out of its sight meanwhile: it doesn't know where to
		else if(squadbarrel&&target==squadbarrel)A_ClearTarget(); //you died or left: the barrel alone is no enemy
		squadbarrel=null;squadbarrelp=null;
	}
	override void SquadBarrelScan(){
		if(squadbarrel&&target==squadbarrelp&&squadbarrel.health>0)target=squadbarrel; //HD's chase / other picks put it back on you: the barrel stays first till the next pick
		if(squadbarrel&&(target!=squadbarrel||squadbarrel.health<1||!squadbarrelp||squadbarrelp.health<1))SquadBarrelDrop(); //blown, or something other than you took over
		if(squadbarrel&&SquadSees(squadbarrelp))squadbarrelsaw=squadbarrelp.pos;
		if(level.time<squadbarrellook)return;
		squadbarrellook=level.time+TICRATE/2;
		if(bfriendly||!sqai_barrel||squadzerkend||squadraised||SquadZed()||health<1||squadderpgo||level.time<squadpinfleetil||squadbustph||self is "BFGMarine"||InStateSequence(curstate,ResolveState("spawn"))){if(squadbarrel)SquadBarrelDrop();return;}
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		actor p=squadbarrel?squadbarrelp:SquadIsPlayer(target)?target:null;
		if(!h||!p)return;
		if(!squadbarrel&&!SquadSees(p))return; //starts only on you in view (it knows where you stand)
		double r=(sqai_barrelr+0.5)*HDCONST_ONEMETRE;
		actor best=null;double bd=r;
		for(int i=0;i<h.barrels.size();i++){
			let b=h.barrels[i];
			if(!b||b.health<1||!b.bshootable)continue;
			double d=b.distance3d(p);
			if(d>bd||distance3d(b)<=r||!checksight(b)||SquadBlastTeam(b.pos+(0,0,b.height*0.5),r))continue;
			best=b;bd=d;
		}
		if(best==squadbarrel)return;
		if(!best){SquadBarrelDrop();return;}
		if(!squadbarrel)squadbarrelsaw=p.pos;
		squadbarrel=best;squadbarrelp=p;lastenemy=p; //HD's look falls back on you if it loses the barrel
		target=best;lasttargetpos=best.pos;
	}
	bool SquadQuick(){ //still on its first attack
		if(!squadqr)squadqr=SquadAI.Roll(SquadIsReality()?sqai_realqr:SquadLatComp.Qrnormal(target))?2:1; //Reality has its own skip chance (Reality settings)
		if(!squadreact)squadreact=SquadAI.Secs(SquadLatComp.Sight0(target),SquadLatComp.Sight1(target))+SquadExtraAim(); //+ the menu extra aim time for Vulcanette/Rocket marines (default 0)
		return squadqr==1&&!squadraised;
	}
	//explosive follow-up: grenade/rocket (HD's shootgl aims at the ground by the last seen spot) or the Thunder Buster's detonator
	bool SquadBoomShot(){
		if(!squadboomat)return false;
		let op=HDOperator(self);
		if(!op||!target||target.health<1||checksight(target)&&!SquadSmoke.Blocks(self,target)){squadboomat=0;return false;} //back in sight: HD's AI
		if(level.time<squadboomat){ //wait: stand, gun up, turn to the spot (no blind shot of HD's own before it)
			frame=4;
			A_FaceLastTargetPos(10);
			return true;
		}
		squadboomat=0;
		angle=VectorAngle(lasttargetpos.x-pos.x,lasttargetpos.y-pos.y);
		let tm=ThunderMarine(self);
		if(tm){
			if(op.gunloaded<1||tm.tbpistol||level.Vec2Diff(pos.xy,lasttargetpos.xy).length()<12*HDCONST_ONEMETRE)return false; //detonator needs 12 m
			op.wep=abs(op.wep);
			tm.tbscatter=false;
			tm.SquadAimFloor(0);
			setstatelabel("shootthunder");
			return true;
		}
		if(op.wep==HDOperator.HDMW_ROCKET?op.gunloaded<1:!op.glloaded)return false;
		if(op.SquadRL()&&level.Vec2Diff(pos.xy,lasttargetpos.xy).length()<=SQUAD_RLMIN)return false; //the launcher never fires within 6 m
		if(SquadBlastTeam(lasttargetpos,sqai_teamgl*HDCONST_ONEMETRE))return false; //teammate near the spot: no blind grenade
		setstatelabel("shootgl");
		return true;
	}
	//HD's Frighten made a live frag its threat (HD's flee): first-sight attacks and the fire urge leave it be, else they cleared it and it stood next to the frag
	bool SquadNadeScared(){return threat&&(threat is "HDFragGrenade"||threat is "HDFragGrenadeRoller")&&!threat.bnointeraction;}
	bool SquadReactFirst(statelabel missilestate){
		if(SquadNadeScared())return false;
		if(missilestate&&SquadBoomShot())return true;
		if(!SquadQuick()||!missilestate)return false; //null missilestate = reloading/fleeing
		if(squadforcehp>0){
			if(health>=squadforcehp){squadqr=2;return false;} //the attack ran through
			squadforcehp=0; //hurt before it went off: try again
		}
		if(
			!target
			||!SquadFoe(target)
			||target.health<1
			||level.time<TICRATE*5 //HD's map-start grace
			||!SquadSeesBlurred(target)
		)return false;
		squadwndheard=level.time; //wound care: no quiet moment
		if(!squadspotted)squadspotted=level.time;
		if(level.time-squadspotted<squadreact){ //reacting: hold and turn to the player
			let rm=RocketMarine(self);if(rm&&rm.SquadRL()&&rm.SquadRLBacking()&&rm.SquadRLNear())rm.SquadRLStepBack(4); //too close for its launcher: reacts walking backwards
			A_Face(target,(SquadIsReality()&&sqai_realturn)?40:20,0); //Reality: 40 deg a tic (about-face in 0.13 s); other difficulties 20
			return true;
		}
		lasttargetpos=target.pos;
		reactiontime=0;
		threat=null;
		if(!CanDoMissile(true,distance3d(target),missilestate))return false; //blocked line, friendly in the way
		squadforcehp=health;
		setstatelabel(missilestate);
		return true;
	}
	//you in sight with a grenade in your hand (any grenade weapon selected, or the downed frag with its pin out): shoot now,
	//no first-sight wait or fire-urge roll, ahead of the pin rush/flee, wounds, cover, flanks and covering fire. Running from or at a live frag or DERP still comes first
	bool SquadNadeShoot(statelabel missilestate){
		if(!sqai_nadeshoot||!missilestate||SquadNadeScared()||squadfleefrag||squadfumbled||SquadLadBusy()||squadwndstate==3||squadwndstate==4||(squadderpgo&&squadderpgo!=target)||squadraised||!target||!target.player||!SquadFoe(target)||target.health<1||level.time<TICRATE*5)return false; //gun knocked out, ladder trip, stim in hand: those finish first
		let w=target.player.readyweapon;
		if(!(w is "HDGrenadeThrower"||(IncapFrag(w)&&IncapFrag(w).weaponstatus[0]&HDIncapWeapon.INCF_PINOUT))||!SquadSeesBlurred(target))return false;
		lasttargetpos=target.pos;
		reactiontime=0;
		threat=null;
		if(!CanDoMissile(true,distance3d(target),missilestate))return false; //blocked line, friendly in the way
		if(squadtc==3&&!SquadGunClear())return false; //peek: eyes round the corner before the gun
		if(squadtc==3)squadtcshot=true;
		setstatelabel(missilestate);
		return true;
	}
	//sees the player without firing: every 0.5 s a roll to shoot now, chance = time waited / sqai_urge (sure by then; sooner while the player looks its way).
	//Cover runs, peeks and flanks otherwise kept marines from firing for 10 s+ while in view
	int squadurgesaw,squadurgein,squadurgenext,squadurgeat,squadurgeshot; //last tic in sight; tics seen since its last shot; next roll; last forced shot; last shot seen
	bool SquadFireUrge(statelabel missilestate){
		if(SquadNadeScared())return false;
		if(!missilestate||SquadLatComp.Urge(target)<=0||squadraised||!SquadFoe(target)||target.health<1||level.time<TICRATE*5)return false;
		if(squadtacfired!=squadurgeshot){squadurgeshot=squadtacfired;squadurgein=0;} //it fired: count again
		if(!SquadSeesBlurred(target)){if(level.time-squadurgesaw>3*TICRATE)squadurgein=0;return false;} //out of sight 3 s+: a fresh sighting
		squadurgein+=clamp(level.time-squadurgesaw,0,8); //the chase runs every few tics; cover peeks and short blips keep the count
		squadurgesaw=level.time;
		if(level.time<squadurgenext)return false;
		squadurgenext=level.time+TICRATE/2;
		double waited=squadurgein/double(TICRATE);
		if(waited<0.5)return false;
		bool looked=SquadLooksAt(target,self,sqai_urgecone*0.5); //foe looking its way (within sqai_urgecone across, plus its body): sure sooner, by sqai_urgelook
		double l=level.Vec3Diff(SquadEyeOf(target),pos+(0,0,height*0.5)).length();
		double far=sqai_urgefar>0?1+max(0,l/HDCONST_ONEMETRE-sqai_urgenear)/sqai_urgefar:1; //farther = slower: each 20 m past the near range adds 1x the wait
		if(frandom(0,(looked?min(SquadLatComp.Urge(target),SquadLatComp.Urgelook(target)):SquadLatComp.Urge(target))*far*SquadAdapt.X(SquadAdapt.SA_CLEAN,sqai_adurge1,sqai_adurge2,sqai_adurge))>waited)return false;
		lasttargetpos=target.pos;
		reactiontime=0;
		threat=null;
		if(!CanDoMissile(true,distance3d(target),missilestate))return false; //blocked line, friendly in the way: next roll in 0.5 s
		if(squadtc==3&&!SquadGunClear())return false; //peek: eyes round the corner before the gun, like its own peek shots
		squadurgeat=level.time;
		if(squadtc==3)squadtcshot=true; //peek: shot taken, back to cover after (shoot and scoot)
		setstatelabel(missilestate);
		return true;
	}
	//rocket marine range rules (CanDoMissile pick: RocketMarine.SquadRocketPick): within 4 m pistol; 4-6 m launcher up and aimed at you while it backs off,
	//holding fire, pistol after 2 s stuck there; past 6 m again (within 10 s, a reload run out of sight in between still counts) with a clear line = rocket at once,
	//no aiming wait when it had you in sight in the 4-6 m band for the aim time
	int squadrlupat; //tic the launcher came into view (RocketMarine.Tick); the instant shot needs it up for the aim time, so it never appears and fires at once
	int squadrlclose,squadrlsafeat,squadrlzonein,squadrlaimfrom; //last tic within 6 m; last safe-range shot (AI log); tic it entered 4-6 m; tic its aim on you began there
	bool squadrlpistol; //stuck in 4-6 m: pistol till past 6 m (AI log)
	bool SquadRLSafeShot(statelabel missilestate){
		if(!missilestate||!(HDOperator(self)&&HDOperator(self).SquadRL())||!target||!SquadFoe(target)||target.health<1)return false;
		double d=distance3d(target);
		bool insight=SquadSeesBlurred(target);
		if(d<=SQUAD_RLMIN){
			squadrlclose=level.time;
			if(d<=SQUAD_RLPISTOL)squadrlzonein=squadrlaimfrom=0; //pistol range
			else{
				if(!squadrlzonein)squadrlzonein=level.time;
				if(level.time-squadrlzonein>=TICRATE*2)squadrlpistol=true;
				if(!insight)squadrlaimfrom=0;else if(!squadrlaimfrom)squadrlaimfrom=level.time;
			}
			let rm=HDOperator(self);
			if((d<=SQUAD_RLPISTOL||squadrlpistol)&&rm.pistolloaded<1&&rm.SquadHas("HD9mMag15")>0){setstatelabel("reload");return true;} //pistol picked but empty: HD only reloads it with the pistol selected, its chase keeps re-picking the loaded launcher
			return false;
		}
		squadrlzonein=0;squadrlpistol=false;
		if(!insight)squadrlaimfrom=0; //aim kept past 6 m till it fires or loses sight
		bool aimed=squadrlaimfrom&&squadrlupat&&level.time-max(squadrlaimfrom,squadrlupat)>=TICRATE*0.3; //HD's turn + aim
		if(HDOperator(self).gunloaded<1||!squadrlclose||level.time-squadrlclose>TICRATE*10||!insight)return false; //0 = not been within 6 m
		lasttargetpos=target.pos;
		lasttargetdist=d;
		reactiontime=0;
		threat=null;
		if(!CanDoMissile(true,d,missilestate))return false; //blocked line, friendly in the way
		squadrlclose=squadrlaimfrom=0;
		squadrlsafeat=level.time;
		if(aimed)A_Face(target,0,0);
		if(aimed)setstatelabel("shootrl");else setstatelabel(missilestate);
		return true;
	}
	//4-6 m band with you in sight: launcher kept on you while it backs off (RocketMarine.Tick, after HD's chase turned it)
	void SquadRLFace(){if(squadrlaimfrom&&target&&!squadraised&&health>0)A_Face(target,15,0);}
	//crossfire: HD's TryShoot won't fire through a monster on its side but then the marine just stands there.
	//Ally in the line: step sideways (1.5-3.5 m, away from the ally's side first) to a spot with a clear line, then HD's chase shoots
	actor squadblocker; //ally the last SquadLineFrom hit
	int squadsidetil; //this sidestep spot is given up then (picks again)
	int squadwallno; //close-wall sidestep found no spot: none till then (level.time)
	int squadcorpseno; //corpse sidestep found no spot: corpses ignored till then (level.time)
	const SIDECORPSEMAX=6; //longest step round a corpse (m)
	vector2 squadsidespot;
	//0 clear (or reached want), 1 an ally (live monster on its side) in the way, 2 wall/floor in the way
	//lane: half width of extra parallel lines either side (bursts don't recheck the line between bullets, spread hit allies the centre line missed)
	//corpses: a big corpse (SquadAllyTracer.BIGCORPSE) in the way counts as an ally (bullets stop in it)
	int SquadLineFrom(vector3 eye,vector3 at,actor want=null,double lane=0,bool corpses=false){
		let tr=SquadAllyTracer(new("SquadAllyTracer"));
		tr.me=self;tr.want=want;tr.corpses=corpses;
		vector3 dd=level.Vec3Diff(eye,at);
		double l=dd.length();
		squadblocker=null;
		if(l<1)return 0;
		dd/=l;
		vector2 sd=dd.xy==(0,0)?(0,0):(dd.y,-dd.x).unit()*lane;
		int r=0;
		for(int i=lane>0?-1:0;i<=(lane>0?1:0);i++){
			vector3 e=eye+(sd*i,0);
			if(!tr.Trace(e,level.PointInSector(e.xy),dd,l,0))continue;
			if(tr.results.HitType!=TRACE_HitActor||SquadAI.Prop(tr.results.HitActor,want)){if(!i)r=2;continue;} //side lines clipping a wall don't count
			if(tr.results.HitActor==want)continue;
			squadblocker=tr.results.HitActor;
			return 1;
		}
		return r;
	}
	bool SquadSidestep(statelabel missilestate,int flags,double speedmult){
		vector3 aim=target?target.pos+(0,0,target.height*0.6):pos;
		bool bodies=sqai_sidecorpse&&level.time>=squadcorpseno;
		int lf=(!missilestate||!target||target.health<1||!checksight(target))?0:SquadLineFrom(pos+SquadGunPos(),aim,target,0.5*HDCONST_ONEMETRE,bodies);
		bool corpse=lf==1&&squadblocker&&squadblocker.health<1; //big corpse between it and you (you crouched or lying behind it): HD would fire into it
		bool wall=sqai_wallm>0&&lf==2&&level.time>=squadwallno; //eyes see it, gun line hits a wall or the edge of the ledge it stands on: HD refuses the shot and it would aim forever (0 = off, as before)
		if(!(lf==1&&(corpse||sqai_sidestep))&&!wall){squadsidetil=0;return false;}
		if(level.time>=squadsidetil||level.Vec2Diff(pos.xy,squadsidespot).length()<=radius){
			vector2 to=level.Vec2Diff(pos.xy,target.pos.xy);
			if(to==(0,0))return false;
			to=to.unit();
			vector2 rt=(to.y,-to.x);
			double s=!squadblocker?randompick(-1,1):(level.Vec2Diff(pos.xy,squadblocker.pos.xy) dot rt)>0?-1:1;
			squadsidespot=pos.xy+rt*s*2*HDCONST_ONEMETRE; //no clear spot: step away anyway, picks again on the way
			array<double> offs; //sideways offsets to try (map units, + = rt)
			if(corpse){ //the exact step that puts the shot line past the corpse's edge (+ the half-metre lane), shortest side first, then half a metre more
				vector2 tc=level.Vec2Diff(pos.xy,squadblocker.pos.xy);
				double dt=level.Vec2Diff(pos.xy,target.pos.xy).length(),e=tc dot rt;
				double k=1-(tc dot to)/max(dt,1); //moving s sideways moves the line at the corpse by s*k (you stay put)
				double need=squadblocker.radius+0.75*HDCONST_ONEMETRE;
				if(k>0.05){
					double sa=(e+need)/k,sb=(e-need)/k;
					if(abs(sb)<abs(sa)){double t=sa;sa=sb;sb=t;}
					double half=0.5*HDCONST_ONEMETRE,most=SIDECORPSEMAX*HDCONST_ONEMETRE;
					if(abs(sa)<=most){offs.push(sa);offs.push(sa+(sa<0?-half:half));}
					if(abs(sb)<=most){offs.push(sb);offs.push(sb+(sb<0?-half:half));}
				}
			}else for(int i=0;i<6;i++)offs.push(((i&1)?-s:s)*(1.5+(i>>1))*HDCONST_ONEMETRE);
			bool found=false;
			if(wall&&!squadblocker){ //a ledge lip or wall blocks the gun line: first step toward the target on the same floor until the line clears (from a high ledge the gun, lower than the eyes, hits the edge while the body below is in view)
				double dm=HDCONST_ONEMETRE;
				for(double d=0.5*dm;d<=3*dm+0.01&&!found;d+=0.5*dm){
					vector2 c=pos.xy+to*d;
					if(!SquadStepOk(c)||SquadCrushSpot(c))continue; //no drop off a ledge, no wall
					double fz=level.PointInSector(c).floorplane.ZAtPoint(c);
					if(abs(fz-pos.z)>maxstepheight)continue;
					if(SquadLineFrom(pos+(0,0,maxstepheight+2),(c+to*radius,pos.z+maxstepheight+2))!=0)continue;
					if(SquadLineFrom((c+SquadGunAt(c,aim),fz+gunheight),aim,target,0.5*HDCONST_ONEMETRE,bodies)!=0)continue;
					squadsidespot=c;found=true;
					SquadAILog.Every(self,"gunline",5,"steps toward its target to clear the gun line");
				}
			}
			for(int i=0;i<offs.size()&&!found;i++){
				double o=offs[i];
				vector2 c=pos.xy+rt*o;
				if(SquadCrushSpot(c))continue;
				double fz=level.PointInSector(c).floorplane.ZAtPoint(c);
				if(abs(fz-pos.z)>maxstepheight)continue;
				vector2 c2=pos.xy+rt*(o+(o<0?-radius:radius));
				if(SquadLineFrom(pos+(0,0,maxstepheight+2),(c2,pos.z+maxstepheight+2))!=0)continue; //wall or ally on the way
				if(SquadLineFrom((c+SquadGunAt(c,aim),fz+gunheight),aim,target,0.5*HDCONST_ONEMETRE,bodies)!=0)continue;
				squadsidespot=c;found=true;
				break;
			}
			if(wall&&!found){squadwallno=level.time+TICRATE*3;squadsidetil=0;return false;} //no spot clears the wall (low cover): HD's AI 3 s, no dance
			if(corpse&&!found){squadcorpseno=level.time+TICRATE*3;squadsidetil=0;return false;} //no reachable spot past the corpse: HD's AI 3 s (shoots into it)
			squadsidetil=level.time+TICRATE*3/2;
		}
		//own legs, strafing: HD's chase would turn it to walk there and lower the gun
		state before=curstate;
		super.A_HDChase("squadnomelee",null,flags|CHF_DONTMOVE,speedmult);
		squadwndknown=lasttargetpos;
		vector2 to=level.Vec2Diff(pos.xy,squadsidespot);
		double l=to.length();
		if(l>radius){
			to/=l;
			if(CheckMove(pos.xy+to*min(l,radius+8)))vel.xy=to*min(vel.xy.length()+speed*speedmult*0.16,l*0.12); //HD's own push per chase call, eased in
			else squadsidetil=0; //blocked: pick again next call
		}
		SquadHoldPose(before); //gun up, turning to the target
		SquadReanchor();
		return true;
	}
	//dodging the player's aim (SquadRushHandler.AimScan, every 2 tics): first chance when the crosshair lands on it, then a smaller chance
	//every half second that grows the longer the aim stays on it. Not BFG/Vulcanette (chainsaw has no SquadQuickReact)
	int squadaimt,squadaimlast,squadaimroll,squaddodgecd; //tics aimed at this spell, last aimed (level.time), next roll, no dodge till
	double squaddodgeskill;bool squaddodgerolled,squadaimfirst;
		double SquadDodgeCv(string n,bool roll=false){ //menu pair n0..n1: chances sit at this marine's own spot, distance/time rolled per dodge
		double a=CVar.FindCVar(n.."0").GetFloat(),b=CVar.FindCVar(n.."1").GetFloat();
		return roll?frandom(min(a,b),max(a,b)):a+(b-a)*squaddodgeskill;
	}
	override bool SquadBusyMove(){return super.SquadBusyMove()||squadgapfly||SquadLadBusy()||squadladfly||squadderpgo||squadhvmoving;} //jumps, ladders, DERP/grenade runs, heavy spacing walk (walks facing where it goes)
	override void SquadAimedAt(actor p,bool on){
		if(squadzerkend||self is "BFGMarine"||self is "VulcanetteMarine")return;
		if(on&&(target!=p||!SquadSees(p)||SquadExecSafe()))on=false; //doesn't know it's being aimed at / you are down and it feels safe
		if(!on){if(level.time-squadaimlast>TICRATE){squadaimt=0;squadaimfirst=false;}return;} //off it a second: the next aim is a fresh one
		squadaimlast=level.time;
		squadaimt+=2;
		if(squadaimt<sqai_dodgedelay*TICRATE)return; //needs a moment to notice the aim
		bool fresh=!squadaimfirst;
		if(level.time<squaddodgecd||(!fresh&&level.time<squadaimroll))return;
		squadaimfirst=true; //first chance used (waits out a cooldown first)
		squadaimroll=level.time+TICRATE/2;
		string k=self is "SMGMarine"?"sqai_dodgesmg":"sqai_dodge";
		if(!squaddodgerolled){squaddodgerolled=true;squaddodgeskill=frandom(0,1);} //how dodgy this marine is, between the menu's lowest and highest chances
		double ch=fresh?SquadDodgeCv(k.."first"):SquadDodgeCv(k.."then")+SquadDodgeCv(k.."rise")*squadaimt/TICRATE;
		if(!SquadAI.Roll(ch*SquadAdapt.X(SquadAdapt.SA_LONG,sqai_adlongdodge1,sqai_adlongdodge2,sqai_adlongdodge)*SquadMoodV(1,"sqai_mrdodge")))return;
		if(pos.z>floorz+1||squadgapfly||SquadLadBusy()||squadladfly||squadkami||InStateSequence(curstate,ResolveState("falldown")))return;
		vector2 to=level.Vec2Diff(p.pos.xy,pos.xy);
		double l=to.length();
		if(l<1)return;
		to/=l;
		vector2 rt=(to.y,-to.x);
		double s=(rt dot (cos(p.angle),sin(p.angle)))>0?-1:1; //away from the side the crosshair is on
		double dist=SquadDodgeCv(k.."m",true)*HDCONST_ONEMETRE;
		int tics=max(1,int(round(SquadDodgeCv(k.."t",true)*TICRATE)));
		for(int i=0;i<4;i++){ //full distance either side, then 60% either side
			double sd=(i&1)?-s:s,d=dist*(i<2?1:0.6);
			vector2 c=pos.xy+rt*sd*d;
			if(!SquadStepOk(pos.xy+rt*sd*d*0.5)||!SquadStepOk(c)||SquadCrushSpot(c))continue; //no ledge, room to stand
			if(SquadLineFrom(pos+(0,0,maxstepheight+2),(c+rt*sd*radius,pos.z+maxstepheight+2))!=0)continue; //wall or teammate on the way
			let dg=new("SquadDodge");dg.m=self;dg.v=rt*sd*d/tics;dg.left=tics;
			squaddodgecd=level.time+tics+SquadAI.Secs(sqai_dodgewait0,sqai_dodgewait1);
			return;
		}
	}
}
class SquadDodge:Thinker{ //holds the dodge speed for its tics, then brakes
	actor m;vector2 v;int left;
	override void Tick(){
		if(m&&m.health>0&&left>0&&m.pos.z<=m.floorz+1){m.vel.xy=v;left--;return;}
		if(m)m.vel.xy*=0.3;
		Destroy();
	}
}
//keeps a marine's gun on its target while the aim settles (Reality only, A_StartAim hook, sqai_aimtrack): HD freezes the aim at the spot the
//target stood on when settling began. Turns toward the target's live position each tic, keeping HD's throw-off as an offset.
//Ends at the first state change after the settle (shoot) or the safety tic; ticks after every actor (STAT_ACTORMOVER)
class SquadAimTrack:Thinker{
	HDMobBase m;actor tgt;int endtic;state st;
	override void Tick(){
		if(!HDMobBase.SquadIsReality()||!sqai_aimtrack||!m||m.health<1||!tgt||tgt.health<1||level.time>=endtic||m.curstate!=st||m.target!=tgt||m.squadaimtracktil!=endtic){Destroy();return;}
		if(!m.checksight(tgt)||SquadSmoke.Blocks(m,tgt))return; //lost sight mid-aim (or smoke): keep the current aim
		double ta=HDMath.AngleTo(m.pos.xy,tgt.pos.xy);
		double tp=clamp(HDMath.PitchTo((m.pos.xy,m.pos.z+m.gunheight),(tgt.pos.xy,tgt.pos.z+tgt.height*0.7))-m.squadaimoffp,-90,90);
		m.angle+=clamp(Actor.deltaangle(m.angle,ta+m.squadaimoffa),-40,40);
		m.pitch+=clamp(tp-m.pitch,-40,40);
	}
}
//in a fight, a marine the player looks at never shows its back (side views are fine); SquadBusyMove runs may. Ticks after every actor
//(STAT_ACTORMOVER), so the angle it leaves is the one drawn; only turns the sprite, HD's chase moves by its own heading
class SquadFaceGuard:Thinker{
	override void Tick(){
		if(sqai_noback<=0)return;
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!h)return;
		for(int pi=0;pi<MAXPLAYERS;pi++){
			if(!playeringame[pi]||!players[pi].mo||players[pi].mo.health<1)continue;
			let pm=players[pi].mo;
			vector3 eye=(pm.pos.xy,players[pi].viewz);
			vector3 ad=(cos(pm.angle)*cos(pm.pitch),sin(pm.angle)*cos(pm.pitch),-sin(pm.pitch));
			for(int i=0;i<h.aimees.size();i++){
				let m=h.aimees[i];
				if(!m||m.health<1||m.bfriendly||!HDMobBase.SquadIsPlayer(m.target)||m.SquadBusyMove()||m.InStateSequence(m.curstate,m.ResolveState("falldown")))continue;
				double to=m.AngleTo(pm),off=Actor.deltaangle(to,m.angle);
				if(abs(off)<=90)continue; //front or side
				vector3 d=level.Vec3Diff(eye,m.pos+(0,0,m.height*0.5));
				double l=d.length();
				if(l<1||acos(clamp((d/l) dot ad,-1,1))>sqai_noback+atan(m.radius/l)||!pm.CheckSight(m)||SquadSmoke.Blocks(pm,m))continue; //not looked at (smoke hides it)
				m.angle+=clamp(Actor.deltaangle(m.angle,to+(off>0?90:-90)),-30,30); //nearer side view, 30 degrees a tic
				m.squadnobackat=level.time;
			}
		}
		for(int i=0;i<h.aimees.size();i++){ //allies: their foe looking at them
			let m=h.aimees[i];
			if(!m||m.health<1||!m.bfriendly||!m.SquadFoe(m.target)||m.target.health<1||m.SquadBusyMove()||m.InStateSequence(m.curstate,m.ResolveState("falldown")))continue;
			let f=m.target;
			double to=m.AngleTo(f),off=Actor.deltaangle(to,m.angle);
			if(abs(off)<=90||!HDMobBase.SquadLooksAt(f,m,sqai_noback)||!f.CheckSight(m)||SquadSmoke.Blocks(f,m))continue;
			m.angle+=clamp(Actor.deltaangle(m.angle,to+(off>0?90:-90)),-30,30);
			m.squadnobackat=level.time;
		}
	}
}
mixin class SquadQuickChase{
	int squadchasein,squadchaselogat; //chase calls nested in this tic: a state that jumps straight back into the chase can't loop forever
	//How many teammates one blast or one open Vulcanette lane could catch together with a position.
	//Thunder Buster's A_HDBlast blastradius is 420 map units (wep_thunderbuster.zs); BFG9K keeps the wider 840 bound.
	int SquadHeavyBundle(actor pl,vector2 spot,double z){
		let hh=SquadHeavyHandler.Get();if(!hh)return 0;
		let k=hh.K(self,pl,false);if(!k)return 0;
		bool ton=k.tAt>0&&level.time-k.tAt<=SquadHeavy.MemTics(),von=k.vAt>0&&level.time-k.vAt<=SquadHeavy.MemTics(),bon=k.bAt>0&&level.time-k.bAt<=SquadHeavy.MemTics();
		if(!ton&&!von&&!bon)return 0;
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(!rh)return 0;
		bool seen=SquadSees(pl);
		vector3 eye=seen?SquadEyeOf(pl):lasttargetpos+(0,0,lasttargetheight*0.8);
		vector3 cand=(spot,z+height*0.7);int n=0;
		for(int i=0;i<rh.aimees.size();i++){
			let o=rh.aimees[i];if(!o||o==self||o.health<1||o.bfriendly!=bfriendly||!o.SquadTough())continue;
			double d=level.Vec2Diff(o.pos.xy,spot).length();
			if(d>40*HDCONST_ONEMETRE)continue;
			vector3 oe=o.pos+(0,0,o.height*0.85);
			if((ton&&d<=420||bon&&d<=2*420)&&SquadPointSeen(oe,cand,o))n++;
			if(von&&d<=30*HDCONST_ONEMETRE&&SquadPointSeen(eye,o.pos+(0,0,o.height*0.55),pl)&&SquadPointSeen(eye,cand,pl)&&SquadPointSeen(oe,cand,o))n++;
		}
		return n;
	}
	//Nearest same-side tough teammate to a spot: the spacing measure for a spot that cannot lower the blast bundle.
	double SquadHeavyGap(vector2 spot,double z){
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(!rh)return 1e9;
		double best=1e9;
		for(int i=0;i<rh.aimees.size();i++){
			let o=rh.aimees[i];if(!o||o==self||o.health<1||o.bfriendly!=bfriendly||!o.SquadTough())continue;
			double d=level.Vec3Diff(o.pos,(spot,z)).length();
			if(d<best)best=d;
		}
		return best;
	}
	//Route-map spots in walking order, up to 30 m. The patch centre and a ring around it are tried because most
	//centres overlap a wall or a packed teammate. A spot must widen the nearest-teammate gap by 0.75 m or more,
	//must not raise the blast bundle and must not be closer to you than the marine already stands; a lower bundle
	//wins, then the wider gap. A clear gun line is preferred
	//but not required: in a packed room nearly every line to you passes through a teammate.
	bool SquadHeavyPickSpot(actor pl){
		int cur=SquadHeavyBundle(pl,pos.xy,pos.z);if(cur<=0)return false;
		double curgap=SquadHeavyGap(pos.xy,pos.z);
		double curpl=level.Vec2Diff(pos.xy,pl.pos.xy).length();
		vector3 aim=SquadSees(pl)?pl.pos+(0,0,pl.height*0.67):lasttargetpos+(0,0,lasttargetheight*0.67);
		vector3 p0=pos,gp=SquadGunPos();double gy=gp.z;
		int bestn=cur;double bestgap=curgap;vector2 bestv=(0,0);bool got=false,bestline=false;
		int tried=0,total=0,lowest=cur;double far=0;
		double m=HDCONST_ONEMETRE,mingain=0.75*m;
		let h=SquadRouteHandler.Get();
		if(h&&h.done){
			array<int> ps;array<double> ds;
			if(h.Reach(pos.xy,30*m,ps,ds,1200)>=0){
				int here=h.Near(pos.xy);
				for(int i=0;i<ps.size();i++){
					if(ds[i]>30*m)break;
					far=ds[i];
					//Route patches are navigation cells, not all standable spots for a marine-sized actor: their
					//centres often overlap a wall or a packed teammate. Try the centre and a ring of positions in
					//the same reachable patch area, so a narrow ledge or a body does not hide every way out.
					for(int off=-1;off<8;off++){
						vector2 v=(h.px[ps[i]],h.py[ps[i]]);
						if(off>=0)v+=AngleToVector(off*45,radius+8);
						//Reach can cross a drop to another walking group; the route walker (climb false) cannot.
						int pp=h.Near(v);if(pp<0||h.Shifts(pp)||ps.Find(pp)<0||here<0||!h.SameWay(here,pp,false))continue;
						total++;
						if(level.Vec2Diff(v,pos.xy).length()<1.5*m)continue;
						double dpl=level.Vec2Diff(v,pl.pos.xy).length();
						if(dpl<4*m)continue;
						double z=h.FloorOf(pp);
						bool fits=SquadFitsAt((v,z));
						if(!fits)continue;
						if(SquadSpotBad((v,z)))continue;
						actor hot=null;if(SquadFire.At(self,(v,z),hot))continue;
						bool lineok=SquadFpLine((v,z+gy),aim);
						if(!SquadHeavyRoutesClear(pl,(v,z),2*m))continue;
						tried++;
						int n=SquadHeavyBundle(pl,v,z);
						if(n<lowest)lowest=n;
						if(n>cur)continue;
						double gap=SquadHeavyGap(v,z);
						//Spreading means the nearest teammate is actually farther away, whether or not the new
						//view happens to cut the predicted blast count. A lower count with a smaller gap is just
						//a different firing angle from the same bunch (seen in real logs as 0.8 -> 0.7 m).
						if(gap<curgap+mingain)continue;
						if(dpl<curpl)continue; //a separated spot must never get closer to you than the marine already stands, even when it lowers the blast count
						if(n<bestn||n==bestn&&(gap>bestgap||gap==bestgap&&lineok&&!bestline)){bestn=n;bestgap=gap;bestv=v;bestline=lineok;got=true;}
					}
				}
			}
		}
		setxyz(p0);
		squadhvtried=tried;squadhvtotal=total;squadhvlowest=lowest;squadhvfarthest=far/m;
		if(got){
			squadhvgoal=bestv;squadhvgoaln=bestn;squadhvgoalcur=cur;
			squadhvcurgap=curgap;squadhvgoalgap=bestgap;squadhvgoalclear=bestline;
		}
		return got;
	}
	bool SquadHeavyRoutesClear(actor pl,vector3 spot,double r){
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(!rh)return true;
		for(int i=0;i<rh.aimees.size();i++){
			let o=rh.aimees[i];if(!o||o==self||o.health<1||o.bfriendly||o.target!=pl||!o.squadhvmoving)continue;
			if(level.Vec2Diff(o.squadhvgoal,spot.xy).length()<r+HDCONST_ONEMETRE)return false;
		}
		return true;
	}
	int SquadHeavyMovers(actor pl){
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(!rh)return 0;
		int n=0;
		for(int i=0;i<rh.aimees.size();i++){let o=rh.aimees[i];if(o&&o.health>0&&o.target==pl&&o.squadhvmoving)n++;}
		return n;
	}
	void SquadHeavyRelease(int cooldown){
		let hh=SquadHeavyHandler.Get();
		if(hh&&target)hh.Cool(self,level.time+cooldown);
		SquadRwEnd(SRW_HEAVY);squadhvmoving=false;
	}
	//a live frag near or a blast evacuation: the heavy stance stands down and any spacing move ends
	override void SquadHeavyDrop(string why){
		if(squadhvactive||squadhvmoving||squadnadeat)SquadHeavyEnd(why);
		if(squadhvmoving)SquadHeavyRelease(2*TICRATE);
	}
	//heavy-weapon stance advance frag wind-up (th.pending == self): checked before the generic camping wind-up so that
	//a target seen walking into the landing area cancels it before release and the frag stays in the pocket
	bool SquadHeavyFragWind(){
		if(!squadnadeat||!target)return false;
		let hh=SquadHeavyHandler.Get();if(!hh)return false;
		let th=hh.FindRecord(target);
		if(!th||th.pending!=self)return false;
		if(SquadSees(target)&&level.Vec2Diff(target.pos.xy,squadnadespot.xy).length()<6*HDCONST_ONEMETRE){
			squadnadeat=0;SquadShowFrag(false);th.pending=null;
			SquadAILog.Mob(self,"advance frag: called off, you entered the danger area");
			return false;
		}
		return SquadCampNade();
	}
	void SquadHeavyEnd(string why=""){
		let hh=SquadHeavyHandler.Get();
		if(hh&&target){
			let th=hh.FindRecord(target);
			if(th&&th.pending==self){th.pending=null;squadnadeat=0;SquadShowFrag(false);}
			if(th&&th.sortie==self){th.sortie=null;th.sortieProbe=0;th.probeNext=level.time+TICRATE;}
		}
		if(squadhvactive){
			squadhvactive=false;
			if(why!="")SquadAILog.Mob(self,String.Format("heavy-weapon stance: stands down (%s%s)",why,squadhvmoving?"; finishing spacing move":""));
			else SquadAILog.Mob(self,"heavy-weapon stance: stands down");
		}
	}
	override void SquadFragHeavyDrop(){ //a live frag near (SquadFragClean): the stance stands down and any spacing move ends
		SquadHeavyDrop("frag near");
	}
	bool SquadHeavyIntent(){return squadhunttil>level.time||squadfl>0||squadrushtil>level.time||squadtc==1||squadfpon>0;}
	string SquadHeavyIntentName(){return squadhunttil>level.time?"hunt":squadfl>0?"flank":squadrushtil>level.time?"rush":squadtc==1?"cover":squadfpon>0?"firing position":"action";}
	void SquadHeavyNoteSortie(SquadHeavyThreat th,string why){
		if(why=="hunt")th.nhunt++;
		else if(why=="flank")th.nflank++;
		else if(why=="rush")th.nrush++;
		else if(why=="cover")th.ncover++;
	}
	//One shared roll; the first eligible marine in the group takes it, using its own morale.
	bool SquadHeavyFragRoll(actor pl){
		let hh=SquadHeavyHandler.Get();if(!hh)return false;
		let th=hh.FindRecord(pl);if(!th||!th.advancing||level.time<th.nextRoll)return false;
		if(!sqai_hvnade)return false;
		if(th.pending)return false;
		int cool=int(sqai_hvnadecool*TICRATE);
		if(th.lastLaunch&&level.time-th.lastLaunch<cool)return false;
		if(th.launches.size()>=2||th.epLaunches>=2)return false;
		if(squadhvfragep==th.episode)return false;
		if(SquadHas("HDFragGrenadeAmmo")<1)return false;
		vector3 spot=(th.kx,th.ky,th.kz);
		double dd=level.Vec2Diff(pos.xy,spot.xy).length();
		if(dd<8*HDCONST_ONEMETRE||dd>28*HDCONST_ONEMETRE)return false;
		double rr=max(sqai_teamfrag,10.0)*HDCONST_ONEMETRE;
		if(SquadGasOn(spot)||SquadBlastTeam(spot,rr)||!SquadHeavyRoutesClear(pl,spot,rr))return false;
		if(!SquadArcClear(spot,true))return false;
		int mood=SquadMood();
		double ch=SquadHeavy.FragChance(mood);
		th.nextRoll=level.time+3*TICRATE;
		if(!SquadAI.Roll(ch)){
			SquadAILog.Mob(self,String.Format("advance frag: no (%d in 10, %s morale)",int(ch),mood>=3?"broken":mood==2?"shaken":"steady"));
			return false;
		}
		SquadAILog.Mob(self,String.Format("advance frag: throws at your known approach (%.1f m, %d in 10, %s morale)",dd/HDCONST_ONEMETRE,int(ch),mood>=3?"broken":mood==2?"shaken":"steady"));
		if(!SquadNadeWind(spot))return false;
		squadhvfragep=th.episode;th.pending=self;th.pendingTic=level.time;
		return true;
	}
	//One tick of a committed spacing walk. 1 = the walk owns this tick's movement; 0 = it ended and normal stance/chase
	//logic may continue. A stance loss does not stop a walk already under way; only these walk outcomes or a hard
	//invalidation (checked by the caller) do.
	bool SquadHeavyMoveStep(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(!squadhvmoving)return false;
		if(level.time>=squadhvmoveend){
			SquadHeavyRelease(3*TICRATE);
			SquadAILog.Mob(self,"heavy-weapon stance: spacing move timed out after 20 s");
			return false;
		}
		if(!SquadRwOf(SRW_HEAVY)){
			SquadHeavyRelease(3*TICRATE);
			SquadAILog.Mob(self,"heavy-weapon stance: spacing move dropped, another action took the route");
			return false;
		}
		int r=SquadRwStep(SRW_HEAVY,squadhvgoal);
		if(r==3){let w=SquadRwAgain();r=w?1:-1;}
		if(r==2){
			SquadHeavyRelease(4*TICRATE);
			if(squadhvgoalclear)SquadAILog.Mob(self,"heavy-weapon stance: at a safer firing spot");else SquadAILog.Mob(self,"heavy-weapon stance: at a separated spot (no clear gun line)");
			return false;
		}
		if(r<0){
			int wy=squadrw?squadrw.why:-1;vector2 gv=squadhvgoal;
			SquadHeavyRelease(4*TICRATE);
			SquadAILog.Mob(self,String.Format("heavy-weapon stance: no route to a safer spot (walker reason %d, goal %.0f,%.0f)",wy,gv.x,gv.y));
			return false;
		}
		super.A_HDChase("squadnomelee",missilestate,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;
		return true;
	}
	bool SquadHeavyTactics(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(!SquadHeavy.InStance(self)||!SquadHeavy.Presented(self)){
			if(squadhvactive)SquadHeavyEnd(SquadHeavy.LossReason(self));
			if(squadhvmoving){
				if(SquadHeavy.CanFinishSpacing(self)&&SquadHeavyMoveStep(meleestate,missilestate,flags,speedmult))return true;
				if(squadhvmoving){
					SquadHeavyRelease(3*TICRATE);
					SquadAILog.Mob(self,String.Format("heavy-weapon stance: spacing move cancelled, %s",SquadHeavy.LossReason(self)));
				}
			}else SquadRwEnd(SRW_HEAVY); //a loaded game keeps the walk, not its owner
			return false;
		}
		actor pl=target;let hh=SquadHeavyHandler.Get();let th=hh.FindRecord(pl);
		if(!squadhvactive){squadhvactive=true;SquadAILog.Mob(self,"heavy-weapon stance: waits for your approach");}
		if(SquadHeavyFragRoll(pl))return true;
		if(th.sortie&&(th.sortie.health<1||level.time>=th.sortieUntil||!SquadHeavy.InStance(HDMobBase(th.sortie)))){
			if(th.sortie.health>0&&level.time>=th.sortieUntil&&HDMobBase(th.sortie))HDMobBase(th.sortie).squadhvnosortie=level.time+3*TICRATE;
			th.sortie=null;th.sortieProbe=0;th.sortieLogged=0;th.probeNext=level.time+TICRATE/2;
		}
		if(th.sortie==self){
			if(squadhvmoving)SquadHeavyRelease(2*TICRATE);
			if(SquadHeavyIntent()){
				th.sortieProbe=0;
				th.sortieUntil=min(th.sortieStart+15*TICRATE,level.time+2*TICRATE);
				if(!th.sortieLogged){th.sortieLogged=1;string why=SquadHeavyIntentName();SquadHeavyNoteSortie(th,why);SquadAILog.Mob(self,"heavy-weapon stance: sortie allowed, "..why);}
				return false;
			}
			if(th.sortieProbe)return false;
			//the action this permit was for is over (its intent is gone): give the permit up now instead of letting it
			//run out, so no spacing walk starts while still holding it (the release at the top would drop it next tic)
			th.sortie=null;th.sortieProbe=0;th.sortieLogged=0;th.probeNext=level.time+TICRATE/2;
		}else if(!th.sortie&&!squadhvmoving&&SquadHeavyIntent()&&level.time>=squadhvnosortie){
			th.sortie=self;th.sortieStart=level.time;th.sortieUntil=level.time+2*TICRATE;th.sortieProbe=0;th.sortieLogged=1;
			if(squadhvmoving)SquadHeavyRelease(2*TICRATE);
			string why=SquadHeavyIntentName();SquadHeavyNoteSortie(th,why);SquadAILog.Mob(self,"heavy-weapon stance: sortie allowed, "..why);
			return false;
		}else if(!th.sortie&&level.time>=th.probeNext){
			actor cand=SquadHeavy.Probe(pl);th.probeNext=level.time+15;
			if(cand){th.sortie=cand;th.sortieStart=level.time;th.sortieUntil=level.time+2*TICRATE;th.sortieProbe=1;th.sortieLogged=0;}
			if(th.sortie==self){if(squadhvmoving)SquadHeavyRelease(2*TICRATE);return false;}
		}
		//Spacing is separate from the sortie permit. Any watcher that is not the sortie holder may keep its relocation
		//route while another marine runs its sortie.
		if(squadhvmoving&&SquadHeavyMoveStep(meleestate,missilestate,flags,speedmult))return true;
		if(level.time>=squadhvcheckat){
			squadhvcheckat=level.time+10;
			int hn=SquadHeavyBundle(pl,pos.xy,pos.z);
			squadhvneedn=hn;squadhvneed=hn>0;
		}
		bool need=squadhvneed;
		if(need&&SquadHeavy.OtherWatcher(self,pl)&&!hh.IsCool(self)&&level.time>=th.pickNext){
			int cap=clamp(1+squadhvneedn/2,1,4); //a dense bunch peels off up to four at once (5+ mates: three, 6+: four)
			if(SquadHeavyMovers(pl)<cap){
				th.pickNext=level.time+8;
				if(SquadHeavyPickSpot(pl)){
					SquadRwGo(SRW_HEAVY,squadhvgoal,1.,true);squadhvmoving=true;squadhvmoveend=level.time+20*TICRATE;
					SquadAILog.Mob(self,String.Format("heavy-weapon stance: moves to a %s (bundle %d -> %d, nearest mate %.1f -> %.1f m)",squadhvgoalclear?"separated firing spot":"separated spot with no clear gun line",squadhvgoalcur,squadhvgoaln,squadhvcurgap/HDCONST_ONEMETRE,squadhvgoalgap/HDCONST_ONEMETRE));
					super.A_HDChase("squadnomelee",missilestate,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;return true;
				}
				if(level.time>=squadhvlogat){
					squadhvlogat=level.time+5*TICRATE;
					SquadAILog.Mob(self,String.Format("heavy-weapon stance: bundled with %d teammates; no reachable spot spreads them (nearest mate %.1f m; %d of %d spots tried up to %.1f m, lowest bundle %d)",squadhvneedn,SquadHeavyGap(pos.xy,pos.z)/HDCONST_ONEMETRE,squadhvtried,squadhvtotal,squadhvfarthest,squadhvlowest));
				}
				SquadHeavyRelease(4*TICRATE);
			}
		}
		vel.xy=(0,0);state before=curstate;
		super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);
		squadwndknown=lasttargetpos;
		SquadHoldPose(before);
		return true;
	}
	override bool SquadCrushReckless(){return squadzerkend||squadfleefrag||squadkami;} //crushers (marinecrush.zs)
	override void SquadCrushOut(){
		SquadDropPlans(DRP_BLAST,"crusher");
		if(squadheld)return; //a live frag in hand: throws it on the way
		if(SquadInReload(16))return; //mid-reload: goes on with it, running
		setstatelabel("see");
	}
	override void A_HDChase(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(squadcrushgo){super.A_HDChase("squadnomelee",null,flags|CHF_DONTMOVE,speedmult);return;} //running out from under a crusher: nothing else, no shots
		if(squadchasein>=4){ //4 deep: a state loop (state -> chase -> state ...), stop here instead of overflowing the engine
			vel.xy=(0,0);
			if(level.time>=squadchaselogat){squadchaselogat=level.time+TICRATE*5;SquadAILog.Mob(self,String.Format("chase loop stopped: %s, search phase %d, holding %d, cover %d",SquadStateName(),squadsrph,SquadHolding(),squadtc));}
			return;
		}
		squadchasein++;
		SquadChaseBody(meleestate,missilestate,flags,speedmult);
		squadchasein--;
	}
	string SquadStateName(){
		static const string SQUADSTATENAMES[]={"see","missile","melee","roam","roam2","pain","spawn","idle","spawn2","reload","squadmissile"};
		for(int i=0;i<SQUADSTATENAMES.size();i++){let st=FindStateByString(SQUADSTATENAMES[i]);if(st&&InStateSequence(curstate,st))return "state "..SQUADSTATENAMES[i];}
		return "state ?";
	}
	//The one decision list of every marine but the chainsaw one, top to bottom: the first plan that acts ends the call.
	//A marine's exceptions: steps it leaves out (SquadSkips) and its own gun's steps (SquadOwn*), see the end of this file
	//walk frames and sounds while a route walk moves it (engineer.zs: a subclass can't reach HD's own chase)
	void SquadWorkChase(int flags,double speedmult){
		super.A_HDChase("squadnomelee",null,flags|CHF_FLEE|CHF_DONTMOVE,speedmult*1.7);squadwndknown=lasttargetpos;squadworkat=level.time;
	}
	//the same, backing off with its target in sight: faces it, HD's chase may shoot
	void SquadWorkFight(int flags,double speedmult,bool shoot=true){
		state before=curstate;double was=angle;
		statelabel ms="missile";if(!shoot)ms=null;
		super.A_HDChase("squadnomelee",ms,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;squadworkat=level.time;
		if(shoot)SquadHoldPose(before);
		else if(curstate==before){frame=4;angle=was;} //still turning to its target: not back to where it last saw it
	}
	void SquadChaseBody(
		statelabel meleestate,
		statelabel missilestate,
		int flags,
		double speedmult
	){
		bNOTARGETSWITCH=target&&target.health>0&&!targetinsight&&(lastheard==target||SquadRushHandler.SoundMark(cursector)==target||checksight(target)); //HD's out-of-sight retarget drops a target its own look picks right back up: circles
		if(squadgapfly||!SquadHolding()&&!squadfpon&&squadtc<2&&SquadClimbWall())return; //mid gap jump / wall climb (not while holding or at cover): nothing else may steer it (cover/sidestep/ladder steps cut jumps short)
		SquadDropMate(); //never a teammate as its target (marinecover.zs)
		SquadNextPlayer();
		if(missilestate&&SquadFragFleeRun(flags,speedmult))return; //a live frag near it: runs from it first, every other plan waits
		if(squadwph){super.A_HDChase("squadnomelee",null,flags|CHF_DONTMOVE,speedmult);return;} //setting a tripwire (marinewire.zs): it moves itself
		if(SquadGas.Chase(self,speedmult)>1)return; //tear gas: walking out of it / stumbling out blinded (misc/teargas.zs)
		if(missilestate&&SquadWndMustHeal()&&SquadWounded(flags,speedmult))return; //about to bleed to death: only a frag, gas or the player in sight stops its healing
		if(!target&&SquadInReload(16))return; //reload states: no target = HD's chase goes idle mid-reload
		SquadMoodYell(); //shaken/broken morale tell (marinecover.zs)
		SquadSeeMates(); //teammates in view, for regroup (marinecover.zs)
		SquadSelfishShove(); //selfish: teammates in its way get shoved aside (marinecover.zs)
		if(!SquadSkips(SKP_ZERK)&&SquadZerk(!!missilestate,flags))return; //last stand berserk: rolling, or running at the player punching (marinecover.zs)
		if(SquadReloadChase())return; //reload started in the player's view: run to cover first (marinecover.zs)
		let sgm=ShotgunMarine(self);if(sgm)sgm.SquadLimp(); //operators limp in their own chase
		bool act=!!missilestate,free=!SquadSkips(SKP_SCAVENGING)||!squadraised&&meleestate!=NULL; //act: may start plans (not mid-reload); free: not a scavenger that skips them
		int own=0; //SOWN_*: what its own gun has it doing
		if(free){
		if(act&&!squadselfish&&!SquadSkips(SKP_KAMIFRAG)&&SquadFragKami())return; //grenade kamikaze: winding up; the run is SquadDerpRunAt
		if(SquadHeavyFragWind())return; //heavy advance frag wind-up: finishes the throw, unless you walk into the landing area
		if(squadnadeat&&SquadCampNade())return; //camping/blur frag wind-up under way: it finishes the throw (only getting hurt stops it, SquadNadeHurt)
		if(!SquadSkips(SKP_SMOKE)&&SquadSmokeStep(meleestate,missilestate,flags,speedmult))return; //smoke grenade wind-up, a rush waiting for its smoke, smoke for a fleeing teammate (marinesmoke.zs)
		if(!SquadSkips(SKP_NADESHOOT)&&SquadNadeShoot(missilestate))return; //you hold a grenade in its sight: shoot at once (before the pin rush/flee it heard)
		if(act&&SquadDerpRunAt(flags,speedmult))return; //picked to go kick a DERP
		if(act&&!SquadSkips(SKP_PINFLEE)&&SquadPinFlee(flags,speedmult))return; //heard a pin pulled past 8 m
		if(SquadSkips(SKP_BLASTRUN)){if(squadbev)SquadBlastCancel();}
		else if(SquadBlastRun(meleestate,missilestate,flags,speedmult))return; //real explosions: run far from the player and into cover (marinecover.zs)
		if(act&&(!squadselfish||SquadLoner())&&SquadHerpHide(flags,speedmult))return; //heard a player HERP and it sees it: get out of its view (before wound care)
		if(act&&!SquadSkips(SKP_EXEC)&&SquadExecRun(missilestate,flags,speedmult))return; //you are down and it feels safe: rush in, shoot from 2 m
		own=SquadOwnMode(meleestate,missilestate,flags,speedmult);
		if(act&&SquadWounded(flags,speedmult))return;
		if(act&&SquadOwnPlan(flags,speedmult))return; //BFG: 2+ marines in the ball's line
		if(!SquadSkips(SKP_STANCE)&&!(own&(SOWN_BACK|SOWN_FLEE))){
			if(act&&(squadhvactive||squadhvmoving||SquadHeavy.InStance(self))&&(SquadReactFirst(missilestate)||!SquadSkips(SKP_URGE)&&SquadFireUrge(missilestate)||SquadOwnShot(missilestate,true)))return; //first-sight quick shot and the seen-too-long fire urge run before the stance's hold
			if(SquadHeavyTactics(meleestate,missilestate,flags,speedmult))return; //you have a Thunder Buster, Vulcanette or BFG: hold, spread and defend
		}
		if(!SquadSkips(SKP_LOF)&&!(own&SOWN_FLEE)&&SquadLofHeld()){vel.xy=(0,0);state before=curstate;super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);SquadHoldPose(before);return;} //you are firing and its next steps were in your view
		if(act&&!squadselfish&&!SquadSkips(SKP_HELP)&&SquadHelpDowned(flags,speedmult))return; //downed teammate near, player out of sight: get it up (marinecover.zs)
		}
		if(SquadFumbleStep())return; //gun knocked out of its hands by a fall: back to it after 1.6 s
		if(SquadBustStep(speedmult)){if(squadbustph==12||squadbustph==13||squadbustph==21)super.A_HDChase("squadnomelee",null,flags|CHF_DONTMOVE,speedmult);else super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);return;} //door gas can in hand: no gun till it's thrown and the door shut //door buster: planting, backing off, setting it off (marinebust.zs)
		if(free){
		if(act&&!SquadSkips(SKP_DERPFIGHT)&&SquadDerpFight(missilestate,flags,speedmult))return; //enemy DERPs as targets + crossfire cover (marinederp.zs)
		if(act&&!squadraised&&!SquadSkips(SKP_PUNCH)&&!(target is "DERPBot")&&SquadShove.InReach(self)&&FindState("melee")){setstatelabel("melee");return;} //you in punching reach: shove or punch (SquadMeleeState, marinecover.zs), no waiting for HD's own reach check
		if(act&&!SquadSkips(SKP_HERPBOOM)&&SquadHerpBoom())return; //enemy HERP it knows of (or a DERP picked for explosives): explosives at it first
		if(SquadLadderStep(SquadHolding()||squadfpon))return; //marine ladder: to it, setting it up, climbing (marinegap.zs)
		if(SquadRLSafeShot(missilestate))return; //rocket marine just backed out past its 6 m hold-fire range: rocket now
		if(act&&SquadTacReload())return; //quiet moment: part-used mag swapped for a fuller one (marinecover.zs)
		if(SquadReactFirst(missilestate))return;
		if(!SquadSkips(SKP_URGE)&&SquadFireUrge(missilestate))return; //seen too long without a shot: fire now
		if(act&&!squadselfish&&!(own&SOWN_FLEE)&&!SquadSkips(SKP_FALLBACK)&&SquadFallBack(missilestate,flags,speedmult))return; //shaken/broken morale: walk back to cover facing you (marinecover.zs)
		if(act&&!SquadSkips(SKP_SMOKEFACE)&&SquadSmokeFace(meleestate,missilestate,flags,speedmult))return; //smoke hides you: walks through, explosives, bursts (marinesmoke.zs)
		if(!(own&(SOWN_HOLD|SOWN_FLEE))&&SquadHurtHunt(speedmult,!SquadSkips(SKP_RUSH))){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;SquadOwnHunt();return;} //hurt player lost: hunt the route to its last spot first; a shut door on it gets the buster roll (marinebust.zs)
		if(act&&!squadselfish&&!SquadSkips(SKP_COVERFIRE)&&SquadCoverFire(missilestate,flags,speedmult))return; //teammate reloading/healing/fleeing: shoot at the player's last spot (marinecover.zs)
		if(!(own&SOWN_FLEE)&&!SquadSkips(SKP_FIREPOS)){
			if(squadfpon&&SquadOwnShot(missilestate,true))return;
			if(SquadFirePos(missilestate,flags,speedmult))return; //you stay put where it can't walk to: a spot with a gun line on you, fights from there (marinecover.zs)
		}
		if(act&&!squadselfish&&!SquadSkips(SKP_FLANK)&&(squadfl||!(own&(SOWN_HOLD|SOWN_FLEE)))&&SquadFlank(flags,speedmult,missilestate))return; //a teammate has the player in sight: walk round to their side (marinecover.zs)
		if(act&&!squadselfish&&!(own&SOWN_HOLD)&&SquadTakeCover(missilestate,flags,speedmult))return; //scoot to cover near the player
		if(act&&!squadselfish&&!SquadSkips(SKP_REGROUP)&&SquadRegroup(flags,speedmult))return; //shaken/broken morale, alone: join the nearest teammate (marinecover.zs)
		if(SquadSidestep(missilestate,flags,speedmult))return; //ally in the line of fire: step sideways
		if(SquadOwnShot(missilestate,false))return; //BFG and sniper: own shot rhythm
		if(act&&SquadCampNade())return;
		}
		if(SquadGapJump(SquadHolding()||SquadStaysPut()))return; //gap jump (also blocks the chase mid-air)
		if(!SquadSkips(SKP_RUSH))speedmult=SquadRush(speedmult);
		bool hold=SquadHolding(),away=(own&(SOWN_BACK|SOWN_FLEE))!=0; //away: its gun has it backing off
		if(hold)away=(own&SOWN_FLEE)!=0; //the BFG's back-off waits while it holds
		if(own&SOWN_HOLD)hold=true;
		state before=curstate;
		if(!(own&SOWN_FLEE)&&!SquadSkips(SKP_SMOKESHY)&&SquadSmokeShy()){vel.xy=(0,0);super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);SquadHoldPose(before);SquadOwnAfter(0,before);return;} //shaken/broken: no step into smoke (marinesmoke.zs)
		if(!hold&&!away&&SquadSrMove(meleestate,missilestate,flags,speedmult))return; //no idea where you are, your last spot checked empty: guards it, checks rooms, waits after (marinesearch.zs)
		if(act&&!hold&&!away&&!squadselfish&&!squadrushtil&&!squadkami&&!SquadStaysPut()&&!squadrg&&squadtc<2&&!SquadLadBusy()&&SquadDsHold(flags)){SquadChStop(0,"waits, others died there");vel.xy=(0,0);super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);SquadHoldPose(before);SquadOwnAfter(0,before);return;} //others keep dying ahead (noise.zs)
		if(SquadRouteChase(speedmult,flags,!hold&&!away&&squadtc<2&&!SquadLadBusy()&&!squadrg)){if(squadbustph==12||squadbustph==13||squadbustph==21)super.A_HDChase("squadnomelee",null,flags|CHF_DONTMOVE,speedmult);else super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;SquadReanchor();return;} //out of sight, walls between: walk the route to its last spot (marinecover.zs)
		if(away)SquadReanchor();
		before=curstate;
		super.A_HDChase(meleestate,missilestate,hold?flags|CHF_DONTMOVE:away?flags:SquadLeash(flags),speedmult);
		squadwndknown=lasttargetpos; //HD's own chase moves it (search drift, lingering sector sound): not a fresh hearing
		if(hold)SquadHoldPose(before);
		SquadOwnAfter(away?own:0,before);
		if(!hold)SquadHerpStep(); //no step into a heard HERP's view (marineherp.zs)
	}
}
//tells a mob that its explosion or lightning hurt the player (bullets and frags: build.py RUSH_HIT, before armour)
class SquadAllyTracer:LineTracer{ //stops on walls, solid props, the wanted actor, a live monster on the marine's side, or (corpses) a big corpse
	actor me,want;bool corpses;
	const BIGCORPSE=16; //corpse radius (map units) that counts: Baron, Cacodemon, Mancubus, Arachnotron and up; zombies, imps and knights pass
	override ETraceStatus TraceCallback(){
		if(results.HitType==TRACE_HitActor){
			let a=results.HitActor;
			if(a==want||SquadAI.Prop(a,want)||(a!=me&&a.health>0&&(a.bismonster&&a.bshootable&&a.bfriendly==me.bfriendly||me.bfriendly&&a.player)))return TRACE_Stop; //allies: players count
			if(corpses&&a!=me&&a.health<1&&a.bshootable&&a is "HDMobBase"&&a.radius>=BIGCORPSE)return TRACE_Stop;
			return TRACE_Skip;
		}
		if(results.HitType==TRACE_HitWall&&results.Tier==TIER_Middle&&results.HitLine.sidedef[1])return TRACE_Skip; //see-through middle texture (grate)
		return TRACE_Stop;
	}
}
class SquadRushHandler:EventHandler{
	array<actor> fademark; array<int> fadeat; //per sector: the engine's sound mark moved here + when it was last set (SoundFade)
	array<DERPBot> derps; //every DERP: kicking marines within 1.5 m (WorldTick)
	array<HDBarrel> barrels; //every barrel: marines shoot one near you (SquadBarrelScan)
	array<HDMobBase> derprush; //per DERP: the marine sent to kick it
	array<HERPBot> herps; //every HERP on the map (marines check these for sight, marineherp.zs SquadHerpLearn)
	array<actor> frags; //every live frag (every side flees it: FragScan; player/hostile-marine ones get thrown back: NadeScan)
	array<HDMobBase> fragguy; //per frag: the marine running at it / holding it
	array<int> fragat; //per frag: 0 no marine saw it yet, >0 reaction ends (level.time), -1 decided
	array<double> fragcx,fragcy,fragcz; //per frag: where it will blow, computed once a tic in FragScan (SquadRushHandler.FragCentre)
	array<actor> exdown; array<HDMobBase> exby; array<int> exseen,exlock; //per downed foe: the one marine finishing it off, its last safe check, nearer-marine window end (SquadExecPick)
	int shotscan; //PlayerShot: last tic scanned
	//a player bullet whose line passes within 3 m of a marine the player can see = that marine was shot at (tactical reload waits)
	static void PlayerShot(actor pm){
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		SquadBustHandler.Noise(pm); //a marine at its door buster hears it (marinebust.zs)
		if(!h||h.shotscan==level.time||!pm.player)return; //one scan a tic: a shotgun's pellets all fly the same way
		h.shotscan=level.time;
		vector3 eye=(pm.pos.xy,pm.player.viewz);
		vector3 ad=(cos(pm.angle)*cos(pm.pitch),sin(pm.angle)*cos(pm.pitch),-sin(pm.pitch));
		for(int i=0;i<h.aimees.size();i++){
			let m=h.aimees[i];
			if(!m||m.health<1||m.bfriendly)continue;
			vector3 d=level.Vec3Diff(eye,m.pos+(0,0,m.height*0.5));
			double along=d dot ad;
			if(along>0&&(d-ad*along).length()<=3*HDCONST_ONEMETRE&&pm.CheckSight(m)&&!SquadSmoke.Blocks(pm,m))m.SquadShotAt();
		}
	}
	array<actor> shots; //marine rockets/grenades/BFG balls spawned this tic: shooter told at the next WorldTick (target set by then)
	//menu page "Health, armour, fear" (build.py AI_MENU): runs after the class's own postbeginplay
	void SquadStats(HDHumanoid m){
		if(m.health<1)return; //spawned dead
		string k=m is "ShellShadeMarine"?"shade":m is "ZM66Marine"?"zm66":m is "SMGMarine"?"smg":m is "ShotgunMarine"?"sg":m is "RocketMarine"?"rocket":m is "ThunderMarine"?"thunder"
			:m is "VulcanetteMarine"?"vulc":m is "BFGMarine"?"bfg":m is "ChainsawMarine"?"saw":m is "SniperMarine"?"sn":"";
		if(k=="")return;
		k="sqai_"..k;
		m.StartHealth=SquadAI.Rnd(CVar.FindCVar(k.."hplo").GetInt(),CVar.FindCVar(k.."hphi").GetInt()); //rolled between the menu's lowest and highest
		m.A_SetHealth(m.StartHealth);
		m.PainChance=int(round(CVar.FindCVar(k.."flinch").GetFloat()*25.6));
		m.bNOFEAR=SquadAI.Roll(SquadAdapt.Add(SquadAdapt.SA_BOOM,CVar.FindCVar(k.."fearless").GetFloat(),sqai_adboomfear1,sqai_adboomfear2,sqai_adboomfear));
		let ih=SquadInsulatedHandler(EventHandler.Find("SquadInsulatedHandler"));
		if(m is "EngineerMarine"||m is "EngineerHunterMarine"||m is "EngineerThunderMarine"){let ew=m.givearmour(1,0,0.6);if(ew&&ih)ih.Swapping(ew);return;} //engineers: always insulated armour
		if(m is "BFGMarine"){ //battle or insulated armour, never garrison
			double bb=SquadAdapt.BfgBattle(sqai_bfgbattle)/10;
			let bw=m.givearmour(sqai_bfgarmour/10,bb,0.6);
			if(bw&&ih&&bw is "GarrisonArmourWorn")ih.Swapping(bw);
			return;
		}
		let aw=m.givearmour(CVar.FindCVar(k.."armour").GetFloat()/10,SquadAdapt.Battle(CVar.FindCVar(k.."battle").GetFloat())/10,m is "VulcanetteMarine"?-0.4:0.6); //durability floor stays the class's
		if(aw&&ih)ih.Want(aw); //Adaptive Tactics: some issued garrison armour becomes insulated
	}
	override void WorldThingSpawned(WorldEvent e){
		if(e.Thing is "HDHumanoid")SquadStats(HDHumanoid(e.Thing));
		let bb=HDBarrel(e.Thing);if(bb){for(int i=barrels.size()-1;i>=0;i--)if(!barrels[i])barrels.delete(i);barrels.push(bb);}
		let am=HDMobBase(e.Thing);if(am&&am.SquadTough())aimees.push(am);
		if(am&&am.SquadTeammate())am.bNOBLOCKMONST=true; //marines ignore monster-blocking map lines everywhere (walls and ledges still hold them)
		if(e.Thing is "SlowProjectile"||e.Thing is "HDFireball"||e.Thing is "HDFragGrenade")shots.push(e.Thing);
		if(e.Thing is "HDFragGrenade"||e.Thing is "HDFragGrenadeRoller"){
			for(int i=0;i<frags.size();i++)if(frags[i] is "HDFragGrenade"&&frags[i].pos==e.Thing.pos){ //landed: HD swaps in a roller at the same spot
				let it=BlockThingsIterator.Create(e.Thing,600);
				while(it.Next()){let mm=HDMobBase(it.thing);if(mm&&mm.SquadFragFleeing()==frags[i])mm.SquadFragFlee(e.Thing);} //fleeing ones keep running from it
				frags[i]=e.Thing;vector3 fcc=FragCentre(e.Thing);fragcx[i]=fcc.x;fragcy[i]=fcc.y;fragcz[i]=fcc.z;return;
			}
			for(int i=frags.size()-1;i>=0;i--)if(!frags[i]&&!fragguy[i]){frags.delete(i);fragguy.delete(i);fragat.delete(i);fragcx.delete(i);fragcy.delete(i);fragcz.delete(i);}
			frags.push(e.Thing);fragguy.push(null);fragat.push(0);fragcx.push(0);fragcy.push(0);fragcz.push(0);
			return;
		}
		let dp=DERPBot(e.Thing);if(dp){for(int i=derps.size()-1;i>=0;i--)if(!derps[i]){derps.delete(i);derprush.delete(i);derpfireat.delete(i);}derps.push(dp);derprush.push(null);derpfireat.push(0);}
		let h=HERPBot(e.Thing);
		if(!h)return;
		for(int i=herps.size()-1;i>=0;i--)if(!herps[i])herps.delete(i);
		herps.push(h);
	}
	SquadFaceGuard faceguard; //recreated each map (thinkers die on map change)
	array<HDMobBase> aimees; //marines that can dodge the player's aim (SquadAimedAt)
	//map change: the arrays only hold pointers into the old map. WorldUnloaded drops them; WorldLoaded (map things spawned
	//before it) registers what is in the new map now and starts the per-map state over
	void ClearMap(){
		aimees.clear();frags.clear();fragguy.clear();fragat.clear();fragcx.clear();fragcy.clear();fragcz.clear();derps.clear();derprush.clear();derpfireat.clear();barrels.clear();herps.clear();shots.clear();
		exdown.clear();exby.clear();exseen.clear();exlock.clear();herphit.clear();herphitat.clear();fademark.clear();fadeat.clear();
		panicn[0]=panicn[1]=0;panicat[0]=panicat[1]=0;shotscan=0;faceguard=null;
		for(int i=0;i<MAXPLAYERS;i++){lastkit[i]=null;lastgren[i]=null;lastpin[i]=false;lastdown[i]=false;lastflesh[i]=0;}
	}
	override void WorldUnloaded(WorldEvent e){ClearMap();}
	override void WorldLoaded(WorldEvent e){
		ClearMap();
		let ai=ThinkerIterator.Create("HDMobBase");HDMobBase am;
		while(am=HDMobBase(ai.Next()))if(am.SquadTough())aimees.push(am);
		let bi=ThinkerIterator.Create("HDBarrel");HDBarrel bb;
		while(bb=HDBarrel(bi.Next()))barrels.push(bb);
		for(int k=0;k<2;k++){
			let fi=ThinkerIterator.Create(k?"HDFragGrenadeRoller":"HDFragGrenade");Actor fg;
			while(fg=Actor(fi.Next())){vector3 fc=FragCentre(fg);frags.push(fg);fragguy.push(null);fragat.push(0);fragcx.push(fc.x);fragcy.push(fc.y);fragcz.push(fc.z);}
		}
		let di=ThinkerIterator.Create("DERPBot");DERPBot dp;
		while(dp=DERPBot(di.Next())){derps.push(dp);derprush.push(null);derpfireat.push(0);}
		let hi=ThinkerIterator.Create("HERPBot");HERPBot hp;
		while(hp=HERPBot(hi.Next()))herps.push(hp);
	}
	void AimScan(){
		if(sqai_dodgerange<=0)return;
		for(int i=aimees.size()-1;i>=0;i--)if(!aimees[i]||aimees[i].health<1)aimees.delete(i);
		for(int pi=0;pi<MAXPLAYERS;pi++){
			if(!playeringame[pi]||!players[pi].mo||players[pi].mo.health<1)continue;
			let pm=players[pi].mo;
			vector3 eye=(pm.pos.xy,players[pi].viewz);
			vector3 ad=(cos(pm.angle)*cos(pm.pitch),sin(pm.angle)*cos(pm.pitch),-sin(pm.pitch));
			for(int i=0;i<aimees.size();i++){
				let m=aimees[i];
				if(m.bfriendly)continue;
				vector3 d=level.Vec3Diff(eye,m.pos+(0,0,m.height*0.5));
				double l=d.length();
				bool on=l>1&&l<=sqai_dodgerange*HDCONST_ONEMETRE&&acos(clamp((d/l) dot ad,-1,1))<=sqai_dodgecone*0.5+atan(m.radius/l)&&pm.CheckSight(m)&&!SquadSmoke.Blocks(pm,m); //cone + its own width, smoke hides it
				if(on){m.squadaimby=pm;m.squadaimtic=level.time;}
				m.SquadAimedAt(pm,on);
			}
		}
		for(int i=0;i<aimees.size();i++){ //allies: a foe after it, facing it within the cone and in sight (a monster's crosshair)
			let m=aimees[i];
			if(!m.bfriendly)continue;
			actor by=null;
			let it=BlockThingsIterator.Create(m,sqai_dodgerange*HDCONST_ONEMETRE);
			while(!by&&it.Next()){let a=it.thing;if(a.target==m&&a.health>0&&m.SquadFoe(a)&&m.distance3d(a)<=sqai_dodgerange*HDCONST_ONEMETRE&&HDMobBase.SquadLooksAt(a,m,sqai_dodgecone*0.5)&&a.CheckSight(m)&&!SquadSmoke.Blocks(a,m))by=a;}
			if(by){m.squadaimby=by;m.squadaimtic=level.time;}
			m.SquadAimedAt(by,by!=null);
		}
	}
	array<actor> herphit;array<int> herphitat; //things a HERP hit + when (SquadHerpHide's 3.25 s give-up)
	override void WorldThingDamaged(WorldEvent e){
		bool bled=e.DamageType=="bleedout"||e.DamageType=="invisiblebleedout"; //a bleeding tick is no new hit
		if(HERPBot(e.DamageSource)&&e.Thing&&(!bled||e.Thing.health<1)){
			int i=herphit.find(e.Thing);
			if(i<herphit.size())herphitat[i]=level.time;
			else{
				for(int j=herphit.size()-1;j>=0;j--)if(!herphit[j]){herphit.delete(j);herphitat.delete(j);}
				herphit.push(e.Thing);herphitat.push(level.time);
			}
		}
		if(!bled&&HDMobBase.SquadIsPlayer(e.DamageSource)&&HDMobBase(e.Thing))HDMobBase(e.Thing).SquadShotAt(); //hurt by the player = shot at
		if(HDMobBase(e.Thing)&&e.Damage>0&&!bled)HDMobBase(e.Thing).SquadNadeHurt(); //hurt mid-throw = drops the frag
		if(HDMobBase(e.Thing)&&e.Damage>0&&e.DamageSource!=e.Thing&&!bled)HDMobBase(e.Thing).SquadLadHurt(); //shot on a ladder = falls off
		let m=HDMobBase(e.DamageSource);
		if(m&&HDMobBase.SquadIsPlayer(e.Thing)&&e.Inflictor!=m&&!(e.Inflictor is "HDBulletActor"))m.SquadHitPlayer(e.Thing,true);
		let am=HDMobBase(e.Thing); //allies: hurt by a foe = shot at; hitting a foe (any way) = the hit rush
		if(!bled&&am&&am.bfriendly&&am.SquadFoe(e.DamageSource))am.SquadShotAt();
		if(!bled&&m&&m.bfriendly&&m.SquadFoe(e.Thing))m.SquadHitPlayer(e.Thing,e.Inflictor!=m&&(!(e.Inflictor is "HDBulletActor")||e.Inflictor is "HDB_frag"));
	}
	//the player's medikit Second Flesh count drops = a use (all four HD paths: patch self/other, burns self/other)
	HDWeapon lastkit[MAXPLAYERS];
	HDWeapon lastgren[MAXPLAYERS];bool lastpin[MAXPLAYERS]; //grenade in hand (standing or downed): pin pulled (throws: NadeScan)
	bool lastdown[MAXPLAYERS]; //player was incapacitated last tic
	array<int> derpfireat; //per DERP: last tic it fired
	//your crosshair on m (AimScan, every 2 tics): that player, else null
	actor PlayerAimingAt(HDMobBase m){
		let p=m.squadaimby;
		return p&&p.player&&p.health>0&&level.time-m.squadaimtic<=4?p:null;
	}
	//a live DERP with m as its target that fired within 1 s
	actor DerpFiringAt(actor m){
		for(int i=0;i<derps.size();i++){let d=derps[i];if(d&&d.health>0&&d.target==m&&level.time-derpfireat[i]<=TICRATE)return d;}
		return null;
	}
	int lastflesh[MAXPLAYERS];
	//teammates killed close together: every marine within sqai_panicr m that sees the latest body rolls to flee (SquadPanic)
	int panicn[2],panicat[2]; //per side (bfriendly): kills in the chain, last kill (level.time)
	override void WorldThingDied(WorldEvent e){
		let d=HDMobBase(e.Thing);
		if(!d||!d.SquadTough())return; //shortcut: a raised zombie marine's death counts too, add a check if that ever matters
		int s=d.bfriendly;
		double hr=sqai_healdeath*HDCONST_ONEMETRE;
		if(hr>0)for(int i=0;i<aimees.size();i++){ //before the panic roll: a healing one backs off instead
			let m=aimees[i];if(!m||m==d||m.health<1||m.bfriendly!=d.bfriendly)continue;
			bool saw=m.checksight(d)&&!SquadSmoke.Blocks(m,d);double dd=m.distance3d(d);
			if(saw||dd<=5*HDCONST_ONEMETRE)m.SquadSawDeath(saw&&dd<=hr);
		}
		if(level.time-panicat[s]>sqai_panicwin*TICRATE)panicn[s]=0;
		panicn[s]++;panicat[s]=level.time;
		if(sqai_mrfb||sqai_mryell){ //marines that see a teammate die close by: fall back roll (shaken/broken morale, SquadFallBack)
			double fr=sqai_mrfbkill*HDCONST_ONEMETRE;
			for(int i=0;i<aimees.size();i++){let m=aimees[i];if(m&&m!=d&&m.health>0&&m.bfriendly==d.bfriendly&&m.distance3d(d)<=fr&&m.checksight(d))m.SquadFbWant();}
		}
		if(panicn[s]<2)return;
		int b=SquadMoraleHandler.Mood(s);
		double ch=min(10,SquadMoraleHandler.MoodV(b,sqai_panic,"sqai_mrpanic")+(panicn[s]-2)*SquadMoraleHandler.MoodV(b,sqai_panicstep,"sqai_mrpstep")),r=sqai_panicr*HDCONST_ONEMETRE;
		for(int i=0;i<aimees.size();i++){let m=aimees[i];if(m&&m!=d&&m.health>0&&m.bfriendly==d.bfriendly&&m.distance3d(d)<=r&&m.checksight(d))m.SquadPanic(e.Inflictor,ch);}
	}
	override void WorldThingRevived(WorldEvent e){let am=HDMobBase(e.Thing);if(am&&am.SquadTough()&&aimees.find(am)>=aimees.size())aimees.push(am);} //raised marines: back on the list
	override void WorldTick(){
		BecomeTick(); //dry marines with a loaded gun again (marinebecome.zs)
		if(!(level.time%4))SoundFade();
		if(!(level.time%TICRATE))for(int i=0;i<aimees.size();i++){ //friendly revived marine with a loaded gun its own code fires: a marine again (allies.zs)
			let hm=HDHumanoid(aimees[i]);
			if(hm&&hm.bfriendly&&hm.health>0&&hm.squadraised&&!hm.squaddried&&hm.squadgun&&!hm.SquadDry()&&!hm.InStateSequence(hm.curstate,hm.ResolveState("squadtake"))&&hm.SquadNative())hm.SquadUnraise();
		}
		if(!faceguard){faceguard=new("SquadFaceGuard");faceguard.ChangeStatNum(Thinker.STAT_ACTORMOVER);}
		if(!(level.time&1))AimScan();
		for(int i=0;i<shots.size();i++)if(shots[i]&&HDMobBase(shots[i].target))HDMobBase(shots[i].target).SquadFired();
		for(int i=0;i<derps.size();i++)if(derps[i]&&derps[i].curstate==derps[i].FindState("noreallyfire"))derpfireat[i]=level.time; //its 1-tic muzzle flash frame
		for(int i=0;i<derps.size();i++)if(derps[i])derps[i].bnevertarget=SquadAI.DerpDry(derps[i]); //out of ammo: HD's look skips it (DERPs never set it themselves)
		for(int i=0;i<aimees.size();i++){let m=aimees[i];if(!m||m.health<1)continue;if(m.bfriendly&&m.target&&(m.target.player||m.target.bfriendly))m.A_ClearTarget(); /*turned friendly (soulsphere): off you and its new teammates*/let pl=PlayerAimingAt(m);if(pl)m.SquadUnderFire(pl,DerpFiringAt(m));else if(derps.size())m.SquadDerpScan();if(barrels.size())m.SquadBarrelScan();m.SquadLoneTick();m.SquadSrTick();m.SquadHuntWatch();m.SquadSupTick();m.SquadWakeTick();m.SquadDoorTick();m.SquadWireTick();m.SquadNadeKickTick();} //every tic: mid-burst too
		shots.clear();
		for(int i=0;i<derprush.size();i++){ //every tic: a DERP runner that stops to look or starts an attack goes straight back to running
			let r=derprush[i];
			if(!r||r.health<1||r.SquadDerpRushing()!=derps[i])continue;
			for(int j=0;j<DERPRUNSTOP.size();j++)if(r.InStateSequence(r.curstate,r.FindState(DERPRUNSTOP[j]))){r.setstatelabel("see");break;}
		}
		for(int i=0;i<aimees.size();i++){ //every tic: one running from a frag that stops to look, wander or start an attack goes straight back to running
			let m=aimees[i];
			if(m&&m.health>0&&m.SquadFragFleeing())for(int j=0;j<DERPRUNSTOP.size();j++)if(m.InStateSequence(m.curstate,m.FindState(DERPRUNSTOP[j]))){m.setstatelabel("see");break;}
		}
		if(!(level.time&3))for(int i=0;i<derps.size();i++){
			let d=derps[i];
			if(!d||d.health<1)continue;
			let it=BlockThingsIterator.Create(d,HDCONST_ONEMETRE*sqai_kickr);
			while(it.Next()){let m=HDMobBase(it.thing);if(m&&m.FindState("squadkick"))m.SquadDerpNear(d);}
			DerpSendRusher(i);
		}
		NadeScan();
		FragScan();
		for(int i=0;i<MAXPLAYERS;i++){
			let pm=playeringame[i]?players[i].mo:null;
			let gw=pm?HDWeapon(players[i].readyweapon):null;
			bool pin=gw&&((HDGrenadeThrower(gw)&&gw.weaponstatus[0]&FRAGF_PINOUT)||(IncapFrag(gw)&&gw.weaponstatus[0]&HDIncapWeapon.INCF_PINOUT));
			if(pin&&gw==lastgren[i]&&!lastpin[i])Heard(pm,HDCONST_ONEMETRE*sqai_pinhear,1);
			lastgren[i]=gw;lastpin[i]=pin;
			let hp=HDPlayerPawn(pm);
			bool down=hp&&hp.health>0&&hp.incapacitated>0;
			if(down&&!lastdown[i]&&sqai_exechear>0)Heard(pm,HDCONST_ONEMETRE*sqai_exechear,3);
			lastdown[i]=down;
			let kit=pm?HDMedikitter(players[i].readyweapon):null;
			if(kit&&kit==lastkit[i]&&kit.weaponstatus[MEDS_SECONDFLESH]<lastflesh[i])Heard(pm,HDCONST_ONEMETRE*sqai_fleshhear,0);
			lastkit[i]=kit;
			if(kit)lastflesh[i]=kit.weaponstatus[MEDS_SECONDFLESH];
		}
	}
	//DERP targeting someone: one random kicking marine (not Vulcanette: HD's AI as normal) within 12 m of it and in its sight runs at it. Prefers the
	//target's group (marines within 10 m of the target, in sight of it); none in range = anyone in range
	static const statelabel DERPRUNSTOP[]={"missile","aim","aiming","postshot","considercover","cover","coverfire","scanturn","roam","roam2"}; //HD attack starts and stop-and-look states
	void DerpSendRusher(int i){
		let d=derps[i];let r=derprush[i];
		if(r&&r.health>0&&r.SquadDerpRushing()==d)return;
		derprush[i]=null;
		let t=d.target;
		if(!t||t.health<1||SquadAI.DerpDry(d))return;
		bool tm=HDMobBase(t)&&t.FindState("squadkick");
		array<HDMobBase> all,grp;
		let it=BlockThingsIterator.Create(d,sqai_derprush*HDCONST_ONEMETRE);
		while(it.Next()){
			let m=HDMobBase(it.thing);
			if(!m||m==t||m.health<1||m.bfriendly==d.bfriendly||!m.FindState("squadkick")||m is "VulcanetteMarine"||m.squadselfish||m.SquadDerpRushing()||d.distance3d(m)>sqai_derprush*HDCONST_ONEMETRE||!d.checksight(m)||m.SquadDerpShoot(d))continue;
			all.push(m);
			if(tm&&m.distance3d(t)<=HDCONST_ONEMETRE*sqai_derpgroup&&m.checksight(t))grp.push(m);
		}
		if(grp.size())r=grp[random(0,grp.size()-1)];
		else if(all.size())r=all[random(0,all.size()-1)];
		else return;
		derprush[i]=r;
		r.SquadDerpRush(d);
	}
	//every live frag near every marine: a frag of any side within 12 m of where it will blow makes it run (SquadFragFlee)
	//each frag's blast centre is worked out once here, not once per marine (FragCentre traces)
	void FragScan(){
		if(!frags.size())return;
		fragcx.resize(frags.size());fragcy.resize(frags.size());fragcz.resize(frags.size());
		for(int i=0;i<frags.size();i++){let g=frags[i];if(g){vector3 c=FragCentre(g);fragcx[i]=c.x;fragcy[i]=c.y;fragcz[i]=c.z;}}
		for(int i=0;i<aimees.size();i++){let m=aimees[i];if(m&&m.health>0)m.SquadFragScan();}
	}
	//the nearest live frag whose blast can reach a marine at at with its radius (12 m around where it will blow): skip1/skip2 are
	//the frags it is handling (throw-back pick, kick wind-up). Uses the FragScan centres.
	actor NearestFrag(vector3 at,double rad,actor skip1=null,actor skip2=null){
		actor best=null;double bd=0;
		for(int i=0;i<frags.size();i++){
			let g=frags[i];
			if(!g||g.bnointeraction||g==skip1||g==skip2||SquadSmoke.IsCan(g))continue;
			let a=HDFragGrenade(g);let b=HDFragGrenadeRoller(g);
			if(!a&&!b)continue;
			if((a?a.fuze:b.fuze)>=140)continue;
			vector3 c=i<fragcx.size()?(fragcx[i],fragcy[i],fragcz[i]):FragCentre(g);
			double d=level.Vec3Diff(at,c).length();
			if(d>12*HDCONST_ONEMETRE+rad)continue;
			if(!best||d<bd){best=g;bd=d;}
		}
		return best;
	}
	static bool FragLive(actor g){
		let a=HDFragGrenade(g);let b=HDFragGrenadeRoller(g);
		return (a||b)&&!g.bnointeraction&&(a?a.fuze:b.fuze)<140;
	}
	//every live frag that blows within r of at: where, and the tics left
	void FragsNear(vector3 at,double r,out array<double> x,out array<double> y,out array<double> left){
		for(int i=0;i<frags.size();i++){
			let g=frags[i];
			if(!g||SquadSmoke.IsCan(g)||!FragLive(g))continue;
			vector3 c=i<fragcx.size()?(fragcx[i],fragcy[i],fragcz[i]):FragCentre(g);
			if(level.Vec3Diff(at,c).length()>r)continue;
			let a=HDFragGrenade(g);let b=HDFragGrenadeRoller(g);
			x.push(c.x);y.push(c.y);left.push(140-(a?a.fuze:b.fuze));
		}
	}
	//where a live frag blows: here or rolled out along its path (flying and rolling frags keep their speed till a wall bounce),
	//walls stop it (same estimate as SquadNadeSafe in marinecover.zs)
	static vector3 FragCentre(actor g){
		let a=HDFragGrenade(g);let b=HDFragGrenadeRoller(g);
		int left=140-(a?a.fuze:b?b.fuze:140);
		double v=g.vel.xy.length(),d=v*max(left,0);
		if(d>8){FLineTraceData t;if(g.LineTrace(VectorAngle(g.vel.x,g.vel.y),d,0,TRF_THRUACTORS,1,data:t))d=max(0,t.Distance-4);}
		vector2 dir=v>0?g.vel.xy/v:(0,0);
		return (g.pos.xy+dir*d,g.pos.z);
	}
	//player or hostile-marine frags: the closest free gun marine on the other side within sqai_throwbackr m that sees it decides
	//(SquadNadeGo) once its 8-14 tic reaction is up: throws it back or kicks it. Fearless ones nearby rush the thrower.
	//(everyone the blast can reach runs: FragScan; smoke cans are never feared)
	void NadeScan(){
		for(int i=0;i<frags.size();i++){
			let g=frags[i];let m=fragguy[i];
			if(m){
				if(m.SquadDerpRushing()==g)for(int j=0;j<DERPRUNSTOP.size();j++)if(m.InStateSequence(m.curstate,m.FindState(DERPRUNSTOP[j]))){m.setstatelabel("see");break;}
				if(!m.SquadNadeTick(g))fragguy[i]=null;
				continue;
			}
			if(!g||g.bnointeraction||SquadSmoke.IsCan(g)||!g.target||!(g.target.player||g.target is "HDMobBase"))continue;
			if(fragat[i]<0)continue; //decided already
			bool tf=g.target.player||g.target.bfriendly; //thrower's side: the other side's marines react (a hostile marine's frag = allies)
			let a=HDFragGrenade(g);let b=HDFragGrenadeRoller(g);
			int left=140-(a?a.fuze:b?b.fuze:140);
			if(left<=0)continue;
			array<HDMobBase> near,brave; //brave: fearless marines within HD's frag scare radius (512), they rush past it unless picked to throw it back
			double tbr=sqai_throwbackr*HDCONST_ONEMETRE*SquadAdapt.X(SquadAdapt.SA_BOOM,sqai_adboomreach1,sqai_adboomreach2,sqai_adboomreach);
			let it=BlockThingsIterator.Create(g,max(tbr,512.));
			while(it.Next()){
				let mm=HDMobBase(it.thing);
				if(!mm||mm.health<1||mm.bfriendly==tf||!mm.FindState("squadgrab")||!mm.checksight(g))continue;
				double d=g.distance3d(mm);
				if(d<=tbr)near.push(mm);
				if(d<=512&&mm.bNOFEAR)brave.push(mm);
			}
			if(!near.size()&&!brave.size())continue;
			if(!fragat[i]){fragat[i]=level.time+int(SquadAI.Secs(SquadLatComp.Throwbackreact0(g.target),SquadLatComp.Throwbackreact1(g.target))*SquadAdapt.X(SquadAdapt.SA_BOOM,sqai_adboomreact1,sqai_adboomreact2,sqai_adboomreact));continue;}
			if(level.time<fragat[i])continue;
			while(near.size()){ //closest first; a busy one (reloading, holding one) passes it on, a 'no time' ends it
				int k=0;
				for(int j=1;j<near.size();j++)if(near[j].distance2d(g)<near[k].distance2d(g))k=j;
				int r=near[k].SquadNadeGo(g,left);
				if(r==2)fragguy[i]=near[k];
				if(r)break;
				near.delete(k);
			}
			for(int k=0;k<brave.size();k++)if(brave[k]!=fragguy[i])brave[k].SquadHeardNade(g.target,true);
			fragat[i]=-1;
		}
	}
	//the engine never clears a sector's sound mark, and its flood ignores distance: any shot leaves every connected room able to point HD's look at you for good
	//so each fresh mark moves here with its time; the engine re-marks on every noise, which refreshes the time
	void SoundFade(){
		let sn=SquadNoise.Get();if(sn)sn.Detect(); //before the marks are gone (noise.zs)
		int n=level.sectors.size();
		if(fademark.size()!=n){fademark.resize(n);fadeat.resize(n);}
		for(int i=0;i<n;i++){
			let s=level.sectors[i];
			if(s.soundtarget){fademark[i]=s.soundtarget;fadeat[i]=level.time;s.soundtarget=null;}
		}
	}
	//a sector's sound mark, gone after sqai_soundfade s of quiet (read by HD's A_HDLook instead of cursector.soundtarget)
	static actor SoundMark(sector s){
		if(s.soundtarget)return s.soundtarget;
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		int i=s.Index();
		return h&&i<h.fademark.size()&&(sqai_soundfade<=0||level.time-h.fadeat[i]<sqai_soundfade*TICRATE)?h.fademark[i]:null;
	}
	//a noise of a's reached this sector since that time (SoundFade stamps them every 4 tics; no stamps with the fading off)
	static bool SoundSince(sector s,actor a,int since){
		if(sqai_soundfade<=0)return false;
		if(s.soundtarget)return s.soundtarget==a;
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		int i=s.Index();
		return h&&i<h.fademark.size()&&h.fademark[i]==a&&h.fadeat[i]>=since;
	}
	//the engine's own sound reach: A_AlertMonsters marks lastheard within r of pm (15 m for a shout); every other lastheard and
	//sector sound mark is put back after. The ones who heard pm are left in alertheard.
	//(SquadRushHandler.Heard, HDPlayerPawn.SquadPlayerStep)
	array<actor> alertheard;
	void AlertWho(actor pm,double r){
		alertheard.clear();
		array<actor> near,was,marks;
		let it=BlockThingsIterator.Create(pm,r);
		while(it.Next()){near.push(it.thing);was.push(it.thing.lastheard);it.thing.lastheard=null;}
		for(int i=0;i<level.sectors.size();i++)marks.push(level.sectors[i].soundtarget);
		pm.A_AlertMonsters(r);
		for(int i=0;i<level.sectors.size();i++)level.sectors[i].soundtarget=marks[i];
		for(int i=0;i<near.size();i++){
			if(near[i].lastheard==pm)alertheard.push(near[i]);
			near[i].lastheard=was[i];
		}
	}
	//who hears it = AlertWho; only the rush rolls act on it
	void Heard(actor pm,double r,int what){ //what: 0 Second Flesh, 1 pin pulled, 3 went down
		AlertWho(pm,r);
		for(int i=0;i<alertheard.size();i++){
			let hm=HDMobBase(alertheard[i]);if(!hm||!hm.SquadFoe(pm)||!hm.SquadHearsQuiet(pm,r))continue;
			if(what==3)hm.SquadHeardDown(pm);else if(what)hm.SquadHeardNade(pm,what==2);else hm.SquadHeardFlesh(pm);
		}
	}
}
//menu values (build.py AI_MENU: CVARINFO + MENUDEF, HD's add-on menu): chances are "x in 10", times in seconds
class SquadAI{
	static bool Roll(double in10){return frandom(0,10)<in10;}
	static bool Known(vector3 v){return abs(v.xy.length()-32000)>1500||level.IsPointInLevel(v);} //false = HD's ResetTargetPos "don't know" spot (32000 out, straight ahead; its chase lets it drift)
	static int Secs(double a,double b){return int(frandom(min(a,b),max(a,b))*TICRATE);}
	static int Rnd(int a,int b){return random(min(a,b),max(a,b));}
	static bool DerpDry(actor d){let b=DERPBot(d);return b&&b.ammo<1;} //out of ammo: harmless, marines lose interest in it
	static bool Prop(actor a,actor want=null){return a&&a!=want&&a.bsolid&&!a.bismonster&&!a.player&&!(a is "SquadWireBlock");} //solid map Thing (pillar, lamp, barrel): a wall for shots and throws
}
//menu entries in HD options (build.py ai_menu_lumps): MENUDEF can only append, so Squad Tactics AI moves itself to just
//below HD's add-on menu and Squad Tactics Miscellanea to just below Squad Tactics AI (both run each time, any order)
class OptionMenuItemSquadAIEntry:OptionMenuItemSubmenu{
	override void OnMenuCreated(){
		let d=OptionMenuDescriptor(MenuDescriptor.GetDescriptor('HDOptionsMenu'));
		if(!d)return;
		Place(d,'SquadAIMenu','HDAddonMenu');
		Place(d,'SquadMiscMenu','SquadAIMenu');
	}
	static void Place(OptionMenuDescriptor d,name what,name after){
		int me=-1,at=-1;
		for(int i=0;i<d.mItems.size();i++){
			name a=d.mItems[i].GetAction();
			if(a==what&&d.mItems[i] is "OptionMenuItemSquadAIEntry")me=i;
			else if(a==after)at=i+1;
		}
		if(me<0||at<0||me==at)return;
		let it=d.mItems[me];
		d.mItems.Delete(me);
		d.mItems.Insert(me<at?at-1:at,it);
	}
}
//marine AI menu items (build.py ai_menu_lumps): a value changed from its default is drawn in gold
class OptionMenuItemSquadSlider:OptionMenuItemSlider{
	int heldkey;double heldfrom,heldlast; //left/right held down (ms)
	override void SetSliderValue(double val){ //a mouse drag lands on the decimals shown
		double sc=10**max(0,mShowValue);
		super.SetSliderValue(clamp(round(val*sc)/sc,mMin,mMax));
	}
	override bool MenuEvent(int mkey,bool fromcontroller){ //wide ranges: a key held for over 1 s moves in bigger steps
		if(mkey!=Menu.MKEY_Left&&mkey!=Menu.MKEY_Right||mMax-mMin<20||mStep>=1)return super.MenuEvent(mkey,fromcontroller);
		double now=MSTimeF(),st=mStep;
		if(mkey!=heldkey||now-heldlast>150)heldfrom=now;
		heldkey=mkey;heldlast=now;
		if(now-heldfrom>1000)mStep=max(1,round((mMax-mMin)/100));
		bool r=super.MenuEvent(mkey,fromcontroller);
		mStep=st;
		return r;
	}
	override int Draw(OptionMenuDescriptor desc,int y,int indent,bool selected){
		int r=super.Draw(desc,y,indent,selected);
		if(!mCVar||mEnter||mShowValue<0)return r;
		double shown=GetSliderValue();
		string ac=""..GetAction();
		if(SquadLatComp.IsKnob(ac))shown=round(SquadLatComp.V(ac,players[consoleplayer].mo)*scale)/scale; // High-ping help: the number that is read, not the preset's
		if(shown==round(mCVar.GetDefaultFloat()*scale)/scale)return r;
		int right=mDrawX+(12*16+4)*CleanXfac_1; //where DrawSlider put the number: same text drawn over it
		if(mSliderShort)right-=5*8*CleanXfac;
		int tw=max(Menu.OptionWidth(FormatSliderValue(mMin),false),Menu.OptionWidth(FormatSliderValue(mMax),false))*CleanXfac_1;
		if(right+tw<=screen.GetWidth())drawText(right,y,Font.CR_GOLD,GetSliderValueText(shown),IsGrayed());
		return r;
	}
}
class OptionMenuItemSquadOption:OptionMenuItemOption{
	override int Draw(OptionMenuDescriptor desc,int y,int indent,bool selected){
		if(mCenter)indent=screen.GetWidth()/2;
		drawLabel(indent,y,selected?OptionMenuSettings.mFontColorSelection:OptionMenuSettings.mFontColor,isGrayed());
		String text=StringTable.Localize(OptionValues.GetText(mValues,GetSelection()));
		if(text.Length()==0)text=StringTable.Localize("$TXT_UNKNOWN");
		bool changed=mCVar&&mCVar.GetFloat()!=mCVar.GetDefaultFloat();
		drawValue(indent,y,changed?Font.CR_GOLD:OptionMenuSettings.mFontColorValue,text,isGrayed());
		return indent;
	}
}
//laser colour rows (build.py SquadColour): a small square in the picked colour after the value; on the other players'
//row, value 0 = "Their own colour" = upright red/green/blue/yellow stripes
class OptionMenuItemSquadColour:OptionMenuItemSquadOption{
	override int Draw(OptionMenuDescriptor desc,int y,int indent,bool selected){
		int r=super.Draw(desc,y,indent,selected);
		if(!mCVar)return r;
		if(mCenter)indent=screen.GetWidth()/2;
		String text=StringTable.Localize(OptionValues.GetText(mValues,GetSelection()));
		if(text.Length()==0)text=StringTable.Localize("$TXT_UNKNOWN");
		int x=indent+CursorSpace()+(Menu.OptionWidth(text)+6)*CleanXfac_1;
		int fh=Menu.OptionHeight()*CleanYfac_1,sz=max(4,fh-2*CleanYfac_1),top=y+(fh-sz)/2;
		bool oth=mValues=='sqai_laserothercol'; //its value list is named after it (build.py)
		int v=mCVar.GetInt()-(oth?1:0);
		double fade=isGrayed()?0.4:1.;
		int fr=max(1,CleanXfac_1/2);
		screen.Dim(Color(255,224,224,224),fade,x,top,sz,sz); //frame
		int ix=x+fr,iw=sz-2*fr,iy=top+fr;
		if(v<0){
			for(int i=0;i<4;i++){int x0=ix+iw*i/4,x1=ix+iw*(i+1)/4;screen.Dim(ColOf(i),fade,x0,iy,x1-x0,iw);}
		}else if(v==SquadLaserDot.RAINBOW){ //Rainbow: cycling square
			int c=SquadLaserDot.Hue(MSTimeF()*0.035);
			screen.Dim(Color(255,(c>>16)&255,(c>>8)&255,c&255),fade,ix,iy,iw,iw);
		}else if(v>=SquadLaserDot.CUSTOM){ //Custom: the picker's colour
			int c=CVar.GetCVar(oth?'sqai_laserothercustom':mValues=='sqai_sncolor'?'sqai_sncustom':'sqai_lasercustom',players[consoleplayer]).GetInt()&0xffffff;
			screen.Dim(Color(255,(c>>16)&255,(c>>8)&255,c&255),fade,ix,iy,iw,iw);
		}else screen.Dim(ColOf(clamp(v,0,SquadLaserDot.COLBEAM.size()-1)),fade,ix,iy,iw,iw);
		return r;
	}
	static Color ColOf(int i){int c=SquadLaserDot.COLBEAM[i];return Color(255,(c>>16)&255,(c>>8)&255,c&255);}
}
extend class HDMobBase{
	virtual bool SquadWildPain(){return false;} //pain hook (build.py WILD_*): shot while firing = sprays (SquadCover)
	virtual int SquadWildShot(bool check){return 0;} //one wild shot: tics to the next, -1 fired but no more, 0 can't (check: only whether it can)
	void SquadWildShell(){A_SpawnItemEx("HDSpentShell",cos(pitch)*8,0,height-7-sin(pitch)*8,vel.x+cos(pitch)*cos(angle-random(86,90))*6,vel.y+cos(pitch)*sin(angle-random(86,90))*6,vel.z+sin(pitch)*random(5,7),0,SXF_ABSOLUTEMOMENTUM|SXF_NOCHECKPOSITION|SXF_TRANSFERPITCH);}
}
extend class HDMobBase{virtual void SquadFbWant(){}virtual void SquadSawDeath(bool danger){}virtual void SquadPanic(actor src,double chance){}virtual void SquadFragFlee(actor g){}virtual actor SquadFragFleeing(){return null;}virtual void SquadFragScan(){}virtual bool SquadFragExempt(){return false;}virtual void SquadFragHeavyDrop(){}virtual void SquadHeavyDrop(string why){}} //marines only (SquadQuickReact)
//The decision list's per-marine exceptions (SquadChaseBody). A marine lists the steps it leaves out in SquadSkips and adds what
//only its own gun does in the SquadOwn* calls; everything else is shared, so a new step reaches every marine
extend class HDMobBase{
	enum SquadDropRank{DRP_HEAL,DRP_FALLBACK,DRP_FLEE,DRP_BLAST,DRP_FRAG,DRP_ALL} //SquadDropPlans, lowest first (DRP_ALL: berserk, grenade kamikaze)
	enum SquadSkipSteps{
		SKP_ZERK,SKP_KAMIFRAG,SKP_SMOKE,SKP_NADESHOOT,SKP_PINFLEE,SKP_BLASTRUN,SKP_EXEC,SKP_STANCE,SKP_LOF,SKP_HELP,SKP_DERPFIGHT,SKP_PUNCH,SKP_HERPBOOM,
		SKP_URGE,SKP_FALLBACK,SKP_SMOKEFACE,SKP_COVERFIRE,SKP_FIREPOS,SKP_FLANK,SKP_REGROUP,SKP_CAMPNADE,SKP_RUSH,SKP_SMOKESHY,SKP_WOUNDS,
		SKP_SCAVENGING //out of ammo or raised: only the plans outside the "free" blocks
	}
	enum SquadOwnModes{SOWN_HOLD=1,SOWN_BACK=2,SOWN_FLEE=4} //stays on its spot; backs off facing you (BFG); backs off with HD's flee (Thunder, pistol out)
	virtual bool SquadSkips(int step){return false;}
	virtual int SquadOwnMode(out statelabel meleestate,out statelabel missilestate,out int flags,out double speedmult){return 0;}
	virtual bool SquadOwnPlan(int flags,double speedmult){return false;}
	virtual bool SquadOwnShot(out statelabel missilestate,bool early){return false;} //early: before a plan that would stand still, only with a clear line
	virtual void SquadOwnHunt(){}
	virtual void SquadOwnAfter(int own,state before){} //after HD's own chase; own = SOWN_* while it backs off
	//a shot at lasttargetpos without seeing anyone there, already facing it. false = holds fire
	virtual bool SquadBlindShot(statelabel missilestate){
		if(FindState("shoot"))setstatelabel("shoot");else setstatelabel(missilestate);
		return true;
	}
}
//Two or more live frags in reach (squadfrgdirsc = how far off the nearest blast that leaves it, 0 = no way out): the heading that ends
//farthest from every one of them by the time each blows; walls end a run. Looked up again every 9 tics, keeps its heading unless another is 1 m better
extend class HDMobBase{
	vector2 squadfrgdir;double squadfrgdirsc;int squadfrgdirat;
	//room to run that way, up to a body width on: every half step too (step: map units a tic). Touching a corner it can have room 1 unit
	//and a body width on, while the step it really makes hits the corner
	bool SquadRunClear(vector2 v,double step){
		double e=radius+8;step=max(1,step*0.5);
		if(!SquadRunSpot(pos.xy+v))return false;
		for(double d=step;d<e;d+=step)if(!SquadRunSpot(pos.xy+v*d))return false;
		return SquadRunSpot(pos.xy+v*e);
	}
	bool SquadRunSpot(vector2 q){return bnodropoff?SquadFirm(q):CheckMove(q);} //a drop it won't walk off counts as no room
	virtual bool SquadKickBusy(){return false;} //can't take a passed DERP now (marinederp.zs)
	bool SquadFragDir(double r,double step){ //step: map units it runs a tic
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(!h)return false;
		array<double> fx,fy,fl;h.FragsNear(pos,r,fx,fy,fl);
		if(fx.size()<2)return false;
		if(level.time<squadfrgdirat)return true;
		vector2 was=level.time<squadfrgdirat+9?squadfrgdir:(0,0);
		squadfrgdirat=level.time+9;squadfrgdirsc=0;
		double best=0;
		for(int k=0;k<24;k++){
			vector2 v=AngleToVector(k*15,1);
			if(!SquadRunClear(v,step))continue;
			FLineTraceData t;LineTrace(k*15,560,0,TRF_THRUACTORS,height*0.5,data:t);
			double room=max(0,t.Distance-radius-4),sc=1e9;
			for(int i=0;i<fx.size();i++)sc=min(sc,(level.Vec2Diff((fx[i],fy[i]),pos.xy)+v*min(room,fl[i]*step)).length());
			double w=sc+((v dot was)>0.99?HDCONST_ONEMETRE:0);
			if(w>best){best=w;squadfrgdir=v;squadfrgdirsc=sc;}
		}
		return true;
	}
}
