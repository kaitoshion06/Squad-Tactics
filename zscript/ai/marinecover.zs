// Squad Tactics wounded marines (flee, stims, Second Flesh) and fighting from cover (mixed in by SquadQuickReact)
mixin class SquadCover{
	//straight push away from a: HD's CHF_FLEE barely turns (wounded flee, pin flee, BFG backing off)
	void SquadPushAway(actor a,double minspeed=5){
		if(!a)return; //lost its target on the way
		vector2 away=pos.xy-a.pos.xy;
		if(away==(0,0))return;
		away=away.unit();
		if(CheckMove(pos.xy+away*(radius+8)))vel.xy=away*max(vel.xy.length(),minspeed);
	}
	//wounded (bleeding, or under sqai_wndfarhp tenths of health past sqai_wndfar m / under sqai_wndnearhp within it): rolls on every hit from anything (you, frags, DERPs, teammates, falls), sqai_wndcool s apart.
	//Any distance (not ShellShade/chainsaw), 3 in 10 flee, only if the route map has a hidden spot 15 m+ farther from you within the walk it can sprint before the 20 s retreat cap, never nearing you on the way (else a stim at once) (to the nearest hiding spot 2-10 m away, else straight away): out of sight for 1 s = 15-25 m farther away out of sight (stim on the way if it would bleed out first), then Second Flesh till no wound or lasting injury is left, then a stim (nowhere farther to go: heals right there); still seen = picks cover again every second, till the retreat cap or cornered.
	//Retreat: 20 s cap for all of it; the back-off leg has its own clock (2 x the straight sprint left + 3 s, fresh on each escape and hit); no headway 2 s = cornered (heals if hidden, else stim/fight);
	//in your view, alone in the fight: 3 in 10 a second it turns and fires one burst. Panic runs: 2.5-3.5 s seen = fights, no turn-and-fire.
	//No flee, within sqai_wndfar m: 3 in 10 stim at once. Hit while healing = rolls again. 2 own stims (no item, HD's sounds + spent stim); a stim ends stun and pain flinches for 2 min.
	//Bleeding (or a closed wound under half health) without having run: once it has lost the player for sqai_wndwait s it backs off out of sight to sqai_quietfar m if closer, then Second Flesh (no stim after).
	//Healing stops for: the player in sight; the player heard within sqai_healhear m or a teammate seen dying within sqai_healdeath m = backs off 15-25 m farther out of sight and goes on there
	//(nowhere to go: waits there, goes on after sqai_wndwait s of quiet). A teammate dying in view farther away, or unseen within 5 m = only that wait. Would bleed to death on that run = keeps healing where it is, only the player in sight stops it.
	bool squadpanicrun; //this run is a panic (teammates killed in view): no heal or stim at the end, straight back to fighting
	int squadwndstate; //0 none, 1 fleeing, 2 Second Flesh, 3 stim, 4 stim injected, 5 Second Flesh in a quiet moment, 6 building distance
	int squadwndbleedchk; //next quiet-wait bleed-out check (level.time)
	int squadwndsaw; //last tic it saw the player (0 = never: SquadAgo)
	int SquadAgo(int t){return t?level.time-t:1<<30;} //tics since t; 0 = never (a map's first seconds must not count as just seen/heard)
	int squadwndheard; //last tic it saw the player (not through smoke) or heard them closer than its last known spot
	vector3 squadwndknown; //lasttargetpos last tic, to spot a hearing that moved it closer (moves under 8 units = HD's search drift)
	int squadwndtil; //flee give-up / next step time (level.time)
	int squadwndseen; //fleeing: last tic the player saw it
	int squadwndhp,squadwndbl; //health and blood loss last look: a health drop beyond the blood lost = hit by anything
	int squadwndnext; //next wound roll allowed (level.time)
	bool squadwndpend; //hit since its last wound roll: rolls once squadwndnext allows
	int squadwndhurt; //squadhurtat at the last look
	bool squadwndquiet; //backing off for a quiet heal: no stim after
	actor squadwndfrom; //what hurt it (newest wound's hostile source, else its target): flees out of its sight
	int squadwndout; //last wound roll (log): 1 fled to cover, 2 flee roll won but no cover in reach, 3 stim, 4 fights on, 6 falls back
	int squadwndstims; //stims used, max 2
	int squadwndnopain; //stim pain immunity end (level.time)
	SquadStimRegen squadwndregen; //stim healing, 8 health a second for 20 s
	vector2 squadcover; //fleeing: hiding spot it runs to
	bool squadhascover;
	int squadcovert; //next cover pick (level.time)
	double squadwndfar; //building distance: how far from the player it wants to be before healing
	int squadwndback; //state to go back to after a stim (0 = fight)
	int squadwndrun; //retreat start (fleeing + building distance, level.time): capped at sqai_wndrun s
	int squadwndgaveup; //log: tic the retreat hit its time limit
	int squadwnddose; //next Second Flesh dose (level.time)
	bool squadwnddire; //healing: would bleed to death on a run to safety, stays (SquadWndTooBad, looked at again with each dose)
	bool squadwnddanger; //backing off because its healing was cut short
	int squadwndrestil; //healing: no dose before this (level.time), waits hidden till it is quiet again (SquadWndRest)
	int squadwndnofar; //nowhere farther to go: no new back-off before this (level.time)
	bool squadwndnear; //heard the player within sqai_healhear m since the last look
	int squadwndlook; //last look (level.time)
	int squadwndbackt; //building distance: this leg gives up then (level.time): time to sprint what is left + 3 s, restarted on a hit
	vector2 squadwndstart;double squadwndbestd,squadwndbests;int squadwndstuck,squadwndlast; //cornered rule: retreat start, best distance from the threat / from the start, tics without headway, last counted tic
	int squadwndcorner; //log: tic it was cornered
	int squadwndtfnext,squadwndtfat; //turn-and-fire: next roll (level.time); log: tic it turned to fire
	vector2 squadpickfrom; //building distance: player spot when the route was picked
	//Cover while fleeing: walk out 12 ways in steps like HD's own path check (CheckMove, no drop or climb past step height),
	//take the first spot 2-10 m out the player's eyes can't see (head height, centre and both sides) that isn't much closer to the player; nearest wins.
	//route/walk step from the current (setxyz) spot, no drop past step height: CheckMove only catches straddling a ledge, a near-body-width step can land wholly in a pit
	bool SquadStepOk(vector2 np,int fl=PCM_DROPOFF|PCM_NOACTORS){
		vector2 mid=(pos.xy+np)*0.5;
		return (fl&PCM_NOACTORS?SquadCheckWalls(np,PCM_DROPOFF):checkmove(np,fl))&&min(getzat(np.x,np.y,0,GZF_ABSOLUTEPOS),getzat(mid.x,mid.y,0,GZF_ABSOLUTEPOS))>=pos.z-maxstepheight
			||SquadStairWalk(np,!!(fl&PCM_NOACTORS)); //narrow stairs (marinegap.zs)
	}
	bool SquadFindCover(actor threat=null,double range=0,bool closer=false,actor also=null,double farther=0,bool team=false){ //farther: at least that much farther from the threat than now; team: within sqai_mrfbteam m of a teammate //threat: the player (target) by default, or a HERP (its own view cone); closer: spots nearer the player allowed (not within 4 m); also: hidden from this one too
		squadhascover=false;
		let herp=HERPBot(threat);
		if(!threat)threat=target;
		if(!threat)return false;
		vector3 eye=SquadEyeOf(threat);
		double mydist=distance2d(threat);
		vector3 p0=pos;
		double mdoh=maxdropoffheight;
		maxdropoffheight=maxstepheight;
		double step=radius*1.99,rangebest=range>0?range:(herp?20:10)*HDCONST_ONEMETRE; //a HERP's cone is wide: look farther
		//darkness: a darker spot counts as nearer. fgot/fscore = best spot yet; fraw = farthest raw distance that can still beat it.
		double fpct=(sqai_dark&&!herp)?clamp(sqai_darkcover,0,80):0,fmin=1.-fpct/100.,fscore=rangebest,fraw=rangebest;bool fgot=false;
		array<double> matex,matey;
		if(team){
			let it=BlockThingsIterator.Create(self,rangebest+sqai_mrfbteam*HDCONST_ONEMETRE);
			while(it.next()){let m=HDMobBase(it.thing);if(m&&m!=self&&m.bfriendly==bfriendly&&m.SquadTeammate()&&!m.squadselfish){matex.push(m.pos.x);matey.push(m.pos.y);}}
			if(!matex.size())return false;
		}
		double a0=frandom(0,30);
		for(int a=0;a<12;a++){
			vector2 dir=angletovector(a0+a*30,1);
			vector2 p=p0.xy;
			for(double d=step;d<=fraw;d+=step){
				vector2 np=p0.xy+dir*d;
				setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS))); //step checks are against the floor it stands on
				if(!SquadStepOk(np))break;
				p=np;
				double td=level.Vec2Diff(np,threat.pos.xy).length();
				if(d<2*HDCONST_ONEMETRE||(closer?td<4*HDCONST_ONEMETRE:(!herp&&td<mydist*0.7)))continue; //a HERP can be flanked: behind it is out of view
				if(farther>0&&td<mydist+farther)continue;
				if(team){bool nm=false;for(int k=0;k<matex.size()&&!nm;k++)nm=level.Vec2Diff(np,(matex[k],matey[k])).length()<=sqai_mrfbteam*HDCONST_ONEMETRE;if(!nm)continue;}
				double fz=getzat(np.x,np.y,0,GZF_ABSOLUTEPOS);
				vector3 pt=(np,fz+height*0.85);
				if(herp?SquadHerpSees(herp,pt):SquadAnySees(eye,pt,threat))continue;
				if(also&&SquadPointSeen(also.pos+(0,0,also.height*0.5),pt,also))continue;
				if(SquadSpotBad((np,fz)))continue; //near a tripwire frag it knows (marinewire.zs)
				double fsc=d;
				if(fpct>0)fsc*=SquadDarkHandler.PrefBand(SquadDarkHandler.SpotBand((np,fz+height*0.5)),int(fpct));
				if(!fgot||fsc<fscore){
					fgot=true;fscore=fsc;squadcover=np;squadhascover=true;
					fraw=min(rangebest,fscore/fmin); //only a spot nearer than this can still win
				}
			}
		}
		setxyz(p0);
		maxdropoffheight=mdoh;
		return squadhascover;
	}
	//Building distance once hidden: walk each of 12 ways only while out of sight (up to 10 m), then from each end one turn further (8 ways, up to 6 m).
	//Target = the spot farthest from the player, or the end of a leg whose turn leads farther; must be at least 1 m farther than now.
	vector2 squadwalkspot;double squadwalkd; //SquadWalkHidden results: farthest spot from the player on the walk + its distance
	vector2 SquadWalkHidden(vector3 eye,vector2 from,vector2 dir,double maxd){ //returns the last hidden step; caller restores pos
		vector2 p=from;squadwalkd=0;
		double step=radius*1.99;
		for(double d=step;d<=maxd;d+=step){
			vector2 np=from+dir*d;
			setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)));
			if(!SquadStepOk(np))break;
			if(SquadAnySees(eye,(np,getzat(np.x,np.y,0,GZF_ABSOLUTEPOS)+height*0.85)))break; //players only (building distance)
			p=np;
			double pd=level.Vec2Diff(np,target.pos.xy).length();
			if(pd>squadwalkd&&!SquadSpotBad((np,getzat(np.x,np.y,0,GZF_ABSOLUTEPOS)))){squadwalkd=pd;squadwalkspot=np;}
		}
		return p;
	}
	bool SquadFindAway(){
		squadhascover=false;
		if(!target)return false;
		vector3 eye=SquadEyeOf(target);
		double far=distance2d(target)+HDCONST_ONEMETRE;
		vector3 p0=pos;
		double mdoh=maxdropoffheight;
		maxdropoffheight=maxstepheight;
		double a0=frandom(0,30);
		for(int a=0;a<12;a++){
			vector2 e=SquadWalkHidden(eye,p0.xy,angletovector(a0+a*30,1),10*HDCONST_ONEMETRE);
			if(squadwalkd>far){far=squadwalkd;squadcover=squadwalkspot;squadhascover=true;}
			if(level.Vec2Diff(p0.xy,e).length()<radius*4)continue; //too short for a turn to matter
			for(int b=0;b<8;b++){
				SquadWalkHidden(eye,e,angletovector(a0+b*45,1),6*HDCONST_ONEMETRE);
				if(squadwalkd>far){far=squadwalkd;squadcover=e;squadhascover=true;} //walk this leg, pick again at its end
			}
		}
		setxyz(p0);
		maxdropoffheight=mdoh;
		return squadhascover;
	}
	bool SquadPointSeen(vector3 eye,vector3 pt,actor from=null){
		if(!from)from=target;
		vector2 side=level.Vec2Diff(eye.xy,pt.xy);
		side=side==(0,0)?(0,0):(side.y,-side.x).unit()*radius;
		for(int i=-1;i<=1;i++){
			vector3 dd=level.Vec3Diff(eye,pt+(side*i,0));
			FLineTraceData t;
			if(!from.LineTrace(VectorAngle(dd.x,dd.y),dd.length(),-VectorAngle(dd.xy.length(),dd.z),TRF_THRUACTORS,eye.z-from.pos.z,data:t)&&!SquadSmoke.BlocksPt(eye,pt+(side*i,0)))return true; //smoke on the line hides it
		}
		return false;
	}
	//co-op: any living player (or HD bot) but skip sees pt
	bool SquadOthersSee(vector3 pt,actor skip=null){
		if(bfriendly)return false; //allies hide from their target only
		for(int i=0;i<MAXPLAYERS;i++){
			let p=playeringame[i]?BotBot.GetPMoOrBot(i):null;
			if(p&&p!=skip&&p.health>0&&SquadPointSeen(SquadEyeOf(p),pt,p))return true;
		}
		return false;
	}
	bool SquadAnySees(vector3 eye,vector3 pt,actor from=null){return SquadPointSeen(eye,pt,from)||SquadOthersSee(pt,from?from:target);}
	bool SquadPlayerWatches(){ //a player has it on screen: facing it within 65 degrees (widescreen view), clear line from his eyes
		for(int i=0;i<MAXPLAYERS;i++){
			let p=playeringame[i]?BotBot.GetPMoOrBot(i):null;
			if(p&&p.health>0&&absangle(p.angle,p.AngleTo(self))<=65&&p.CheckSight(self)&&!SquadSmoke.Blocks(p,self))return true; //smoke hides it
		}
		return false;
	}
	bool SquadPlayerSeesMe(){
		if(bfriendly)return SquadFoe(target)&&target.health>0&&target.checksight(self)&&!SquadSmoke.Blocks(target,self);
		for(int i=0;i<MAXPLAYERS;i++){
			let p=playeringame[i]?BotBot.GetPMoOrBot(i):null;
			if(p&&p.health>0&&checksight(p)&&!SquadSmoke.Blocks(p,self))return true;
		}
		return false;
	}
	//co-op: its player (or HD bot) out of sight or dead = straight onto the nearest other one it can see, any direction
	void SquadNextPlayer(){
		if(bfriendly||!SquadIsPlayer(target))return; //allies: HD's own look picks the next monster
		bool other=false;
		for(int i=0;i<MAXPLAYERS&&!other;i++){let p=playeringame[i]?BotBot.GetPMoOrBot(i):null;other=p&&p!=target;}
		if(!other||(target.health>0&&checksight(target))||!SquadToNearestPlayer(target))return; //solo: no sight check at all
		squadtc=0;SquadFlStop(); //cover and flank spots were picked against the old target
	}
	//melee state (every way in: HD's chase, A_Watch in roam/cover, the Hunter's reload chase): roll a shove (sqai_shove in 10)
	//or HD's punch; dry = punch. Landed shove with a round loaded = quick shot, then 3-4.5 s before the next quick one
	//Landed shove = no shove for sqai_shovecd0-1 s; in reach again before that = one roll: sqai_shovepunch in 10 punches
	//till you are 2 m+ away (squadmpunch, ended by SquadPunchLatch), else shoves anyway
	int squadmshot,squadmshotcd,squadmshovecd;
	bool SquadShoveRoll(){
		if(squadraised||squadzerkend||squadmpunch||SquadAllDry()||(target is "DERPBot")||!SquadShove.InReach(self))return false;
		if(level.time>=squadmshovecd)return SquadAI.Roll(SquadLatComp.Shove(target));
		if(!SquadAI.Roll(sqai_shovepunch))return true;
		squadmpunch=true;
		let l=new("SquadPunchLatch");l.mob=self;
		return false;
	}
	void SquadMShovePush(){
		squadmshot=0;
		if(!SquadShove.Push(self))return;
		squadmshovecd=level.time+SquadAI.Secs(sqai_shovecd0,sqai_shovecd1);
		if(level.time<squadmshotcd||SquadLoaded()<1)return;
		squadmshot=level.time+random(4,8); //+ the aim state's ~10 tics at this range = shot 0.4-0.5 s after the push
		squadmshotcd=level.time+random(105,158);
	}
	void SquadMShoveShot(){
		squadmshot=0;
		if(!target||target.health<1)return;
		A_FaceTarget(0,0);
		CheckTargetInSight(); //fresh distance: the aim time comes from it (stale = up to 1 s)
		let op=HDOperator(self);
		if(op&&abs(op.wep)==HDOperator.HDMW_ROCKET)op.wep=-HDOperator.HDMW_ROCKET; //pistol up close, never a rocket
		state s=FindState("aiming"); //operators, shotgun marines
		if(!s)s=FindState("shoot"); //Vulcanette: its aim state takes 0.6 s+
		if(s)setstate(s);
	}
	//run to squadcover: HD's chase for the rest, our own legs. 0 blocked (pick again), 1 running, 2 there
	int SquadRunTo(int flags,double speedmult,statelabel melee="squadnomelee",bool through=false){ //melee null = HD's chase can't start a reload (reload run); through: a leg on the way, no slowing for its end
		super.A_HDChase(melee,null,flags|CHF_FLEE|CHF_DONTMOVE,speedmult*1.7);
		squadwndknown=lasttargetpos; //HD's own chase moves it (search drift, lingering sector sound): not a fresh hearing
		vector2 to=level.Vec2Diff(pos.xy,squadcover);
		double l=to.length();
		if(l<=radius){vel.xy*=0.5;return 2;}
		to/=l;
		if(!SquadStepOk(pos.xy+to*min(l,radius+8),0)){vel.xy=(0,0);squadcovert=0;squadhascover=false;return 0;} //another monster in the way
		double v=vel.xy.length()+speed*speedmult*1.7*0.16; //HD's own push per chase call
		vel.xy=to*min(v,through?max(l*0.12,speed*0.29):l*0.12); //ease in so it stops on the spot
		A_FaceMovementDirection(0,20,20);
		return 1;
	}
	//Fighting from cover: player in sight = scoot (gun up, HD's chase still shoots on the way) to the nearest spot within 16 m
	//(one turn allowed) the player can't see, nearer to them or not (not within 4 m of them), then stay within 3 m of it (SquadLeash).
	//Hidden 1-3 s = peek: step out (up to 3 m) to the nearest spot with a line to where it last knew the player, shoot, scoot back.
	//Player sees the spot (flanked) = scoot to another, none = HD's AI till one turns up. Leaves cover sqai_coverforget* s (by morale) after it last saw or heard the player.
	int squadtc; //0 none, 1 running to cover, 2 at cover, 3 peeking
	vector2 squadtcpeekspot,squadtcpeeklast;bool squadtchaspeek; //last peek spot: shaken/broken marines peek from somewhere else next time if they can
	int squadtcnext; //next peek (level.time)
	int squadtcpeekend; //peek gives up then (level.time)
	bool squadtcshot; //peek: went to attack
	bool squadtcpeekleft; //peek: its spot uses the left-hand gun (sprite mirrored)
	vector2 squadtcspot;
	int squadtcpick; //next cover check (level.time)
	int squadtcgive; //running: give this spot up then (level.time)
	int squadtcforget; //tics without seeing/hearing the player before it leaves cover
	int squadtcknew; //last tic it saw or heard the player (SquadWounded)
	vector2 squadtcvia;bool squadtchasvia; //corner to run to first (SquadTcTurn)
	double SquadCoverM(){return sqai_coverrange<=0?0:max(sqai_coverrange,SquadMoodV(0,"sqai_mrcover"));} //shaken/broken search farther
	bool SquadTcFind(){
		squadtc=0;squadtchasvia=false;
		double l;
		if(SquadFindCover(null,SquadCoverM()*HDCONST_ONEMETRE*SquadAdapt.CoverX(),true))l=level.Vec2Diff(pos.xy,squadcover).length();
		else if(!(l=SquadTcTurn()))return false;
		squadtc=1;squadtcspot=squadcover;
		squadtcgive=level.time+SquadRunTics(l)*2+TICRATE*3; //shots on the way take time
		return true;
	}
	//no straight spot: walk each of 12 ways to where it's blocked, then 8 turns from there, 16 m in all. Returns the route length, 0 = none
	double SquadTcTurn(){
		vector3 eye=SquadEyeOf(target);
		vector3 p0=pos;
		double mdoh=maxdropoffheight;
		maxdropoffheight=maxstepheight;
		double step=radius*1.99,best=SquadCoverM()*HDCONST_ONEMETRE*SquadAdapt.CoverX(),a0=frandom(0,30),got=0;
		for(int a=0;a<12;a++){
			vector2 dir=angletovector(a0+a*30,1);
			vector2 p=p0.xy;
			for(double d=step;d<=best;d+=step){
				vector2 np=p0.xy+dir*d;
				setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)));
				if(!SquadStepOk(np))break;
				p=np;
			}
			double leg=level.Vec2Diff(p0.xy,p).length();
			if(leg<radius*4)continue;
			for(int b=0;b<8;b++){
				vector2 dir2=angletovector(a0+b*45,1);
				vector2 q=p;
				for(double e=step;leg+e<=best;e+=step){
					vector2 nq=p+dir2*e;
					setxyz((q,getzat(q.x,q.y,0,GZF_ABSOLUTEPOS)));
					if(!SquadStepOk(nq))break;
					q=nq;
					if(level.Vec2Diff(nq,target.pos.xy).length()<4*HDCONST_ONEMETRE)continue;
					if(SquadAnySees(eye,(nq,getzat(nq.x,nq.y,0,GZF_ABSOLUTEPOS)+height*0.85)))continue;
					if(SquadSpotBad((nq,getzat(nq.x,nq.y,0,GZF_ABSOLUTEPOS))))continue;
					best=got=leg+e;squadtcvia=p;squadcover=nq;squadtchasvia=true;
					break;
				}
			}
		}
		setxyz(p0);
		maxdropoffheight=mdoh;
		return got;
	}
	//Live frag + cover it is at or running to: HD's blast (A_HDBlast) only hurts what its lines from the blast centre reach (head, middle,
	//both sides, feet) and its fragments fly straight from there. No line reaches the spot from where the frag is or where it will roll to,
	//and it gets there 0.5 s before the fuze runs out = stays in cover / keeps running there (no peeks till it blows) instead of fleeing.
	actor squadnadeg,squadnadesafeg;int squadnadechk; //frag last checked, frag it stays in cover from, next check (level.time)
	bool SquadNadeStay(actor g){
		if(!sqai_nadecover||!g||g.bnointeraction)return false;
		if(g!=squadnadeg||level.time>=squadnadechk){squadnadeg=g;squadnadechk=level.time+4;squadnadesafeg=SquadNadeSafe(g)?g:null;}
		if(squadnadesafeg!=g)return false;
		if(threat==g)threat=null; //HD's Frighten
		if(squadtc==3){squadtc=1;squadtcpeekleft=false;bSPRITEFLIP=false;squadtcgive=level.time+TICRATE*3;} //peeking: back behind cover
		return true;
	}
	bool SquadNadeSafe(actor g){
		vector2 spot;double run;
		if(squadwndstate>=2&&squadwndstate<=5){spot=pos.xy;run=0;} //treating itself where it stands, maybe away from its cover spot
		else if(squadwndstate==1&&squadhascover){spot=squadcover;run=level.Vec2Diff(pos.xy,spot).length();}
		else if(squadwndstate)return false;
		else if(squadtc){spot=squadtcspot;run=squadtc==1&&squadtchasvia?level.Vec2Diff(pos.xy,squadtcvia).length()+level.Vec2Diff(squadtcvia,spot).length():level.Vec2Diff(pos.xy,spot).length();}
		else return false;
		let a=HDFragGrenade(g);let b=HDFragGrenadeRoller(g);
		int left=140-(a?a.fuze:b?b.fuze:140);
		if(SquadRunTics(run)+TICRATE/2>left)return false;
		//where it blows: here or rolled out along its path (SquadRushHandler.FragCentre, walls stop it)
		vector3 c=SquadRushHandler.FragCentre(g);
		double rolled=level.Vec2Diff(g.pos.xy,c.xy).length();
		for(int i=0;i<3;i++){ //now, halfway, stop
			vector2 bxy=i==0?g.pos.xy:i==1?(g.pos.xy+c.xy)*0.5:c.xy;
			if(SquadBlastReaches((bxy,i?getzat(bxy.x,bxy.y,0,GZF_ABSOLUTEPOS)+1:g.pos.z+g.height*0.5),spot))return false;
			if(rolled<=8)break;
		}
		return true;
	}
	bool SquadBlastReaches(vector3 b,vector2 spot){ //HD's blast lines from b to a body standing at spot
		vector2 to=level.Vec2Diff(spot,b.xy);double l=to.length();
		if(l<HDCONST_ONEMETRE*4)return true; //closer: fragments ricochet round the cover
		vector2 side=(to.y,-to.x)/l*(radius-0.1);
		double fz=getzat(spot.x,spot.y,0,GZF_ABSOLUTEPOS);
		vector3 p0=pos;bool hit=false;
		for(int i=0;i<5&&!hit;i++){ //head, feet, middle, both sides
			vector2 xy=i<3?spot:i==3?spot+side:spot-side;
			double z=i==0?height-1:i==1?1:height*0.5;
			setxyz((xy,fz));
			vector3 dd=level.Vec3Diff((xy,fz+z),b);
			FLineTraceData t;
			hit=!LineTrace(VectorAngle(dd.x,dd.y),dd.length(),-VectorAngle(dd.xy.length(),dd.z),TRF_THRUACTORS,z,data:t);
		}
		setxyz(p0);
		return hit;
	}
	//lone marine in cover: no teammate within sqai_lonenear m = no peeks, rushes, flanks or covering fire (still fights you in view)
	//till it finds its courage (another monster shooting at or hitting you = at once; you fighting others, each second in a row worth double the last; both within sqai_lonehear m) or sqai_lonemax s pass
	int squadlone; //0 no, 1 hiding alone
	int squadloneend; //why it stopped (log): 1 courage, 2 time up, 3 teammate near, 4 interrupted
	int squadlonetil,squadlonenext,squadlonecheck;double squadlonec,squadlonestep;
	void SquadLoneStop(int why){
		squadlone=0;squadloneend=why;
		if(why<3)squadlonenext=level.time+TICRATE*20; //found its courage or waited long enough: not again for 20 s
		if(why==1)squadtcnext=level.time; //peeks out right away
	}
	override void SquadLoneTick(){ //every tic (SquadRushHandler's aimees loop)
		if(!squadlone){
			if(!sqai_lone||level.time<squadlonenext||level.time<squadlonecheck||squadtc!=2||bfriendly||bNOFEAR||squadselfish||SquadZed()||health<1||!target||!target.player||target.health<1||squadzerkend||squadwndstate||checksight(target))return;
			squadlonecheck=level.time+TICRATE;
			if(SquadMateNear(sqai_lonenear*HDCONST_ONEMETRE))return;
			squadlone=1;squadloneend=0;squadlonetil=level.time+int(sqai_lonemax*TICRATE);squadlonec=squadlonestep=0;
			return;
		}
		if(SquadOnBarrel())return; //shooting a barrel by you: still hiding afterwards
		if(!sqai_lone||health<1||!target||!target.player||target.health<1||squadwndstate||squadzerkend||squadtc!=1&&squadtc!=2){SquadLoneStop(4);return;} //moving to new cover still counts
		if(level.time>=squadlonetil){SquadLoneStop(2);return;}
		if(SquadMoraleHandler.AttackedNear(self,target,sqai_lonehear*HDCONST_ONEMETRE)){SquadLoneStop(1);return;} //someone else shot at you or hit you: courage back at once
		if(level.time<squadlonecheck)return;
		squadlonecheck=level.time+TICRATE;
		if(SquadMateNear(sqai_lonenear*HDCONST_ONEMETRE)){SquadLoneStop(3);return;}
		if(SquadMoraleHandler.FoughtNear(self,target,sqai_lonehear*HDCONST_ONEMETRE)){
			squadlonestep=squadlonestep>0?squadlonestep*2:1./((1<<clamp(int(sqai_lonebrave),1,20))-1);
			squadlonec+=squadlonestep;
			if(squadlonec>=0.999){SquadLoneStop(1);return;}
		}else squadlonestep=0; //a quiet second: the build-up starts small again (what it has gathered stays)
	}
	//pinned down (sqai_sup): your bullets passing or landing within sqai_supr m of it (marinemorale.zs BulletSeg) for sqai_supbuild s
	//with no gap over 0.6 s = no peeks, rushes, flanks, covering fire or firing positions, and it heads for cover even if it hasn't seen you;
	//ends sqai_supquiet s after the last such bullet
	int squadsupon; //0 no, 1 pinned down
	int squadsupat,squadsupfrom; //last of your bullets near it (level.time); start of the run of fire it is in
	override void SquadSupNear(){
		if(!sqai_sup||bfriendly||bNOFEAR||squadselfish||SquadZed()||squadraised||health<1)return;
		if(!squadsupat||level.time-squadsupat>TICRATE*6/10)squadsupfrom=level.time; //a gap: a new run of fire
		squadsupat=level.time;
	}
	bool SquadHides(){return squadlone||squadsupon;} //alone in cover or pinned down
	//won't step into your view while you fire (sqai_lof): out of view of every player who fired lately, the spot 1.5 m ahead in one's view = stops there
	int squadlofon; //0 no, 1 waiting out of your view
	int squadlofend; //why the last wait ended (log): 1 you stopped firing or looked away, 2 time up, 3 interrupted, 4 you have it in view
	int squadloftil,squadlofnext,squadlofchk;vector2 squadlofprev;vector3 squadlofspot;
	override bool SquadLofHeld(){return squadlofon&&health>0;}
	override bool SquadFightsYou(actor pl){return health>0&&!SquadZed()&&target==pl&&!squadwndstate&&!squadfb&&!SquadIsDown(self)&&(targetinsight||SquadAgo(squadtcknew)<TICRATE*4);}
	override bool SquadAwayRun(){return super.SquadAwayRun()||squadwndstate==1||squadwndstate==6||squadfb||SquadRwOf(SRW_COVER)||InStateSequence(curstate,ResolveState("squadreloadrun"));} //fleeing, backing off, falling back, cover/reload runs: shuts doors behind it (marinedoor.zs)
	bool SquadLofFree(){ //moves it makes whatever you do
		return bfriendly||SquadZed()||squadraised||health<1||squadwndstate||squadzerkend||squadfleefrag||squadbev||squadfb||squadderpgo||squadkami||level.time<squadpinfleetil||squadtc==3||squadbustph||squadgapfly||SquadLadBusy()||SquadRwOf(SRW_HEAVY)||!target||!target.player||target.health<1;
	}
	//a player who fired within sqai_lofquiet s and is within sqai_lofrange m has pt on screen with a clear line (me = has this marine on screen now)
	bool SquadLofSees(vector3 pt,bool me){
		for(int i=0;i<MAXPLAYERS;i++){
			if(!playeringame[i]||SquadMoraleHandler.FiredAgo(i)>sqai_lofquiet*TICRATE)continue;
			let p=players[i].mo;
			if(!p||p.health<1||p.Distance2D(self)>sqai_lofrange*HDCONST_ONEMETRE)continue;
			if(me){if(absangle(p.angle,p.AngleTo(self))<=65&&p.CheckSight(self)&&!SquadSmoke.Blocks(p,self))return true;continue;}
			vector2 d=level.Vec2Diff(p.pos.xy,pt.xy);
			if(absangle(p.angle,VectorAngle(d.x,d.y))<=65&&SquadPointSeen(SquadEyeOf(p),pt,p))return true;
		}
		return false;
	}
	void SquadLofStop(int why){squadlofon=0;squadlofend=why;squadlofnext=why==2?level.time+TICRATE*10:level.time;}
	override void SquadSupTick(){ //every tic (SquadRushHandler's aimees loop)
		if(squadsupon){
			if(!sqai_sup||health<1||level.time-squadsupat>sqai_supquiet*TICRATE||squadwndstate||squadzerkend)squadsupon=0;
			else{squadhitat=0;squadrushtil=0;}
		}else if(squadsupat&&level.time-squadsupat<=TICRATE*6/10&&squadsupat-squadsupfrom>=sqai_supbuild*TICRATE&&!squadwndstate&&!squadzerkend&&SquadFoe(target)&&target.health>0){
			squadsupon=1;squadhitat=0;squadrushtil=0;squadrushcool=0;SquadFlStop();
			if(squadtc==3){squadtc=1;squadtcpeekleft=false;bSPRITEFLIP=false;squadtcgive=level.time+TICRATE*3;} //mid-peek: back behind its cover
			else if(!squadtc)squadtcpick=level.time; //no cover yet: look for some now
		}
		if(squadlofon){
			vel.xy=(0,0);
			if(level.time<squadlofchk)return;
			squadlofchk=level.time+4;
			if(!sqai_lof||SquadLofFree())SquadLofStop(3);
			else if(level.time>=squadloftil)SquadLofStop(2);
			else if(SquadLofSees((0,0,0),true))SquadLofStop(4);
			else if(!SquadLofSees(squadlofspot,false))SquadLofStop(1);
			if(!squadlofon)squadlofprev=pos.xy;
			return;
		}
		if(level.time&1)return;
		vector2 d=level.Vec2Diff(squadlofprev,pos.xy),was=squadlofprev;squadlofprev=pos.xy;
		if(!sqai_lof||level.time<squadlofnext||was==(0,0)||SquadLofFree())return;
		double l=d.length();if(l<2||l>64)return; //standing, or teleported
		if(SquadLofSees((0,0,0),true))return; //already on your screen: not stepping into it
		vector2 at=pos.xy+d/l*(radius+HDCONST_ONEMETRE*1.5);
		double fz=getzat(at.x,at.y,0,GZF_ABSOLUTEPOS);
		vector3 pt=(at,fz+height*0.9); //head first (seen over a low wall or sill), then chest
		if(!SquadLofSees(pt,false)){pt.z=fz+height*0.5;if(!SquadLofSees(pt,false))return;}
		squadlofon=1;squadlofend=0;squadlofspot=pt;squadloftil=level.time+int(sqai_lofmax*TICRATE);squadlofchk=level.time+4;vel.xy=(0,0);
	}
	//how long it waits at cover after losing you, by morale (high / normal / shaken / broken), Adaptive Tactics' longer hold on top
	int SquadCoverHold(){
		int b=SquadMood();
		double lo=b==0?sqai_coverforgethi0:b==2?sqai_coverforgetlow0:b==3?sqai_coverforgetbr0:sqai_coverforgetnm0;
		double hi=b==0?sqai_coverforgethi1:b==2?sqai_coverforgetlow1:b==3?sqai_coverforgetbr1:sqai_coverforgetnm1;
		int t=int(SquadAI.Secs(lo,hi)*SquadAdapt.X(SquadAdapt.SA_LONG,sqai_adlonghold1,sqai_adlonghold2,sqai_adlonghold));
		SquadAILog.Every(self,"coverwait",5,String.Format("cover: waits %.1f s after losing you (%s morale)",t/double(TICRATE),b==0?"high":b==2?"shaken":b==3?"broken":"normal"));
		return t;
	}
	bool SquadTakeCover(statelabel missilestate,int flags,double speedmult){
		if(squadtc==2&&SquadOnBarrel())return false; //at cover, shooting a barrel by you: stays there (leashed to it); on the way to cover = HD's AI shoots it, cover picked again after
		if(sqai_coverrange<=0||squadraised||health<1||!SquadFoe(target)||target.health<1){squadtc=0;return false;}
		if(squadrushtil||level.time<squadrushcool){squadtc=0;return false;} //rushing the player, or rushed within sqai_rushnocover s: no cover
		if(squadhitat&&!squadsupon&&!checksight(target))return false; //hit them, now hidden: the rush roll first (SquadRush, later this call)
		if(squadtc&&!squadlone&&level.time-squadtcknew>squadtcforget){squadtc=0;return false;} //lost the player long enough: HD's AI
		bool seen=checksight(target);
		if(!squadtc&&!seen&&!squadsupon&&SquadAgo(squadwndsaw)>=sqai_coverengaged*TICRATE)return false; //engaged = saw the player within 3 s
		if(level.time>=squadtcpick&&(seen||!squadtc)){
			squadtcpick=level.time+TICRATE;
			if(!squadtc){if(SquadTcFind())squadtcforget=SquadCoverHold();}
			else if(SquadAnySees(SquadEyeOf(target),(squadtcspot,getzat(squadtcspot.x,squadtcspot.y,0,GZF_ABSOLUTEPOS)+height*0.85)))SquadTcFind(); //flanked
		}
		if(!squadtc)return false; //blocked or flanked with no new spot: fights on, no walking to the old one
		if(squadtc==2){ //at cover: HD's AI (leashed to the spot) while the player is in view
			if(SquadNadeStay(squadnadesafeg)){SquadTcMove(squadtcspot,missilestate,flags,speedmult);return true;} //frag about to blow: on the spot, no wandering or peeks
			if(seen){squadtcnext=max(squadtcnext,level.time+SquadAI.Secs(sqai_peek0,sqai_peek1));return false;}
			if(SquadHides())return false; //alone or pinned down: no peeks
			if(level.time<squadtcnext)return false;
			if(!SquadTcPeekFind()){squadtcnext=level.time+TICRATE;return false;}
			squadtc=3;squadtcpeekend=level.time+int(TICRATE*SquadMoodV(3,"sqai_mrpeek"));squadtcshot=false;squadtcpeeklast=squadtcpeekspot;squadtchaspeek=true;
		}
		if(squadtc==3){
			if(squadtcshot||level.time>=squadtcpeekend){squadtc=1;squadtcpeekleft=false;bSPRITEFLIP=false;squadtcgive=level.time+TICRATE*3;} //shot (or nothing to shoot): back to cover
			else{
				statelabel ms=missilestate;
				if(!SquadGunClear())ms=null; //eyes round the corner before the gun: no shot into the cover
				int r=SquadTcMove(squadtcpeekspot,ms,flags,speedmult);
				if(r==3)squadtcshot=true;
				else if(r==0){squadtcpeekend=0;squadtcpeekleft=false;bSPRITEFLIP=false;}
				return true;
			}
		}
		if(level.time>=squadtcgive){squadtc=0;squadtcpick=level.time+TICRATE;return false;} //pick again in 1 s
		int r=SquadTcMove(squadtchasvia?squadtcvia:squadtcspot,missilestate,flags,speedmult*1.7); //HD's hurry
		if(r==2&&squadtchasvia)squadtchasvia=false; //corner reached: on to the spot
		else if(r==2){squadtc=2;squadtcnext=level.time+SquadAI.Secs(sqai_peek0,sqai_peek1);}
		else if(r==0){squadtc=0;squadtcpick=level.time+TICRATE;} //blocked: HD's AI 1 s, then pick again (no frozen re-pick every tic)
		return true;
	}
	//own legs, gun up, HD's chase may still shoot. 0 blocked, 1 moving, 2 there, 3 went to attack (or pain)
	int SquadTcMove(vector2 at,statelabel missilestate,int flags,double speedmult,bool run=false){ //run = walk frames, facing where it goes
		state before=curstate;
		super.A_HDChase("squadnomelee",missilestate,flags|CHF_DONTMOVE,speedmult);
		squadwndknown=lasttargetpos;
		if(curstate!=before)return 3;
		vector2 to=level.Vec2Diff(pos.xy,at);
		double l=to.length();
		if(!run)SquadHoldPose(before);
		else if(l>0)angle+=clamp(deltaangle(angle,VectorAngle(to.x,to.y)),-20,20);
		if(l<=radius){vel.xy*=0.5;return 2;}
		to/=l;
		if(!SquadStepOk(pos.xy+to*min(l,radius+8),0)){vel.xy=(0,0);return 0;} //no slide over a ledge
		vel.xy=to*min(vel.xy.length()+speed*speedmult*0.16,l*0.12); //HD's own push per chase call, eased in
		return 1;
	}
	override bool SquadWallShot(double d){return d<sqai_wallm*HDCONST_ONEMETRE;}
	//gun side (sqai_gunside): shots and gun lines start beside the body where the firing sprite draws the gun (eye height stays HD's).
	//GPX = muzzle pixels right of the sprite centre in the front firing frame (F1), scaled with the body
	SpriteID squadgunspr;double squadgunpxv; //sprite set the gun offset was looked up for (SquadGunTick), its offset
	void SquadGunLook(){
		if(sprite==squadgunspr)return;
		squadgunspr=sprite;squadgunpxv=0;
		static const string GSPR[]={"PLAY","ALY3","ALY5","ALY9","AL11","ALY8","ALY6","AL17"}; //Doomguy, ZM66/SMG, Hunter, rocket, Slayer, Thunder Buster, Vulcanette, boss rifle (pistol, BFG: centred)
		static const double GPX[]={4,8,8,7,7,10,9,7};
		for(int i=0;i<GSPR.size();i++)if(sprite==GetSpriteIndex(name(GSPR[i])))squadgunpxv=GPX[i];
	}
	clearscope double SquadGunSide(bool left=false){return sqai_gunside?(left?-squadgunpxv:squadgunpxv)*scale.x:0;} //one hand's offset, for planning (-1 = left)
	clearscope double SquadGunPx(){return SquadGunSide(SquadLeftHand());} //current pose
	override double SquadGunRight(){return SquadGunPx();}
	override vector3 SquadGunPos(){return (angletovector(angle-90,SquadGunRight()),gunheight);}
	bool squadtcleft;int squadtclefttil; //cover fight with the player in view: left hand, next time it may change hands (level.time)
	clearscope bool SquadLeftHand(){return sqai_gunside&&health>0&&(squadtc==3?squadtcpeekleft:squadtc>0&&squadtcleft);}
	override void SquadGunTick(){
		SquadGunLook();
		if(squadtc==3)squadtcleft=squadtcpeekleft; //a peek picks its own hand; kept while it steps back in your view
		else if(!squadtc||!sqai_gunside||health<1)squadtcleft=false;
		else if(level.time>=squadtclefttil&&InStateSequence(curstate,ResolveState("see"))){ //never changes hands while aiming or firing
			bool l=SquadCoverLeft();
			squadtclefttil=level.time+(l!=squadtcleft?TICRATE:7);
			squadtcleft=l;
		}
		bSPRITEFLIP=SquadLeftHand(); //sprite mirrored
	}
	//in cover with the player in view: left hand if only that gun line is clear, or if the wall it uses is on its right and its left is open
	bool SquadCoverLeft(){
		if(!squadgunpxv||!target||!SquadSees(target))return false;
		vector3 at=target.pos+(0,0,target.height*0.6),g=pos+(0,0,gunheight);
		actor sb=squadblocker; //the line checks overwrite it
		bool rc=SquadLineFrom(g+(SquadGunAt(pos.xy,at,false),0),at,target)!=2,lc=SquadLineFrom(g+(SquadGunAt(pos.xy,at,true),0),at,target)!=2;
		bool left=rc!=lc?lc:rc&&SquadWallBeside(g,at,1)&&!SquadWallBeside(g,at,-1);
		squadblocker=sb;
		squadtcleftwhy=!left?0:rc!=lc?1:2;
		return left;
	}
	//wall within 1 m to its side (1 right, -1 left), or in front of that side within 2 m
	bool SquadWallBeside(vector3 g,vector3 at,int side){
		vector2 d=level.Vec2Diff(g.xy,at.xy);if(d==(0,0))return false;
		d=d.unit();
		vector3 s=g+((d.y,-d.x)*side*HDCONST_ONEMETRE,0);
		return SquadLineFrom(g,s)==2||SquadLineFrom(s,s+(d*2*HDCONST_ONEMETRE,0))==2;
	}
	//gun offset standing at a spot facing a point (the hand asked for, not the current peek's)
	clearscope vector2 SquadGunAt(vector2 at,vector3 look,bool left=false){double s=SquadGunSide(left);if(!s)return (0,0);vector2 d=level.Vec2Diff(at,look.xy);return angletovector(VectorAngle(d.x,d.y)-90,s);}
	bool SquadGunClear(){
		vector3 at=SquadSees(target)?target.pos+(0,0,target.height*0.6):lasttargetpos+(0,0,lasttargetheight*0.7);
		return SquadLineFrom(pos+SquadGunPos(),at,target)==0;
	}
	//nearest spot within 3 m of the cover (8 ways, HD's step check) with a clear line from its gun to where it last knew the player's head:
	//right-hand gun first, else the left-hand one (mirrored sprite) at a half-step penalty in the ranking
	bool SquadTcPeekFind(){
		vector3 eye=lasttargetpos+(0,0,target.height*0.8);
		vector3 p0=pos;
		double mdoh=maxdropoffheight;
		maxdropoffheight=maxstepheight;
		double step=radius*1.99,reach=sqai_peekrange*HDCONST_ONEMETRE,best=reach+step,a0=frandom(0,45); //best = best score, reach = the range cap
		bool got=false,swap=sqai_mrpeekswap&&squadtchaspeek&&SquadMood()>1;
		double alt=best;vector2 altspot;bool gotalt=false,altleft=false; //only spot near the last peek: used if nothing else
		squadtcpeekleft=false;
		for(int a=0;a<8;a++){
			vector2 dir=angletovector(a0+a*45,1);
			vector2 p=squadtcspot;
			for(double d=step;d<=reach&&d<best;d+=step){
				vector2 np=squadtcspot+dir*d;
				setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)));
				if(!SquadStepOk(np))break;
				p=np;
				double fz=getzat(np.x,np.y,0,GZF_ABSOLUTEPOS);
				bool left;
				if(!SquadLineFrom((np+SquadGunAt(np,eye,false),fz+gunheight),eye,target))left=false;
				else if(!SquadLineFrom((np+SquadGunAt(np,eye,true),fz+gunheight),eye,target))left=true;
				else continue;
				if(SquadSpotBad((np,fz)))continue;
				double sc=d+(left?step*0.5:0);
				if(sc>=best)continue;
				if(swap&&level.Vec2Diff(np,squadtcpeeklast).length()<1.5*HDCONST_ONEMETRE){if(sc<alt){alt=sc;altspot=np;altleft=left;gotalt=true;}break;}
				best=sc;squadtcpeekspot=np;squadtcpeekleft=left;got=true;
				break;
			}
		}
		setxyz(p0);
		maxdropoffheight=mdoh;
		if(!got&&gotalt){squadtcpeekspot=altspot;squadtcpeekleft=altleft;got=true;}
		return got;
	}
	//tics to run a distance. shortcut: 4.6 units/tic measured on a ZM66 marine (speed 16), scaled by speed; measure others if timing looks off
	int SquadRunTics(double dist){return int(dist/max(speed*0.29,1.));}
	//HD's monster bleeding: every 32 tics each open wound adds its width to bloodloss and closes by its regenrate; HD main takes it from health, HD's release kills at maxbloodloss (else spawn health)
	bool SquadBleedsOut(int tics){
		array<double> dep,wid;double rr=1;
		let it=ThinkerIterator.Create("HDBleedingWound");HDBleedingWound w;
		while(w=HDBleedingWound(it.Next()))if(w.bleeder==self&&w.depth>0){dep.push(w.depth);wid.push(w.width);rr=w.regenrate;}
		int hp=SQHD_BLEEDHP?health:(maxbloodloss>0?maxbloodloss:spawnhealth())-bloodloss;
		int rg=squadwndregen?int(sqai_stimtime*TICRATE)-squadwndregen.age:0; //a working stim puts 8 blood a second back
		for(int t=0;t<tics;t+=32){
			for(int i=0;i<dep.size();i++)if(dep[i]>0){hp-=int(wid[i]);dep[i]-=rr;}
			if(t<rg)hp+=int(sqai_stimheal*32/TICRATE);
			if(hp<1)return true;
		}
		return false;
	}
	void SquadWndHeal(int st){squadwndstate=st;squadwnddanger=false;squadwndrestil=0;squadwnddire=SquadWndTooBad();}
	bool SquadWndTooBad(){return SquadBleedsOut(SquadRunTics(max(sqai_wndaway0,sqai_wndaway1)*HDCONST_ONEMETRE)+TICRATE*3);} //bleeds to death before the longest back-off is over
	bool SquadWndMustHeal(){return (squadwndstate==2||squadwndstate==5)&&squadwnddire;}
	//stopped to save its own life: a pin rush or a frag throw-back it was on is off, so it runs from the frag like anyone else
	void SquadWndCallOff(){
		bool frag=squadderpgo&&(squadderpgo is "HDFragGrenade"||squadderpgo is "HDFragGrenadeRoller");
		if(squadheld||!frag&&level.time>=squadpingo)return;
		if(frag||squadderpgo&&SquadRushee(squadderpgo))squadderpgo=null;
		squadpingo=0;
		SquadAILog.Mob(self,frag?"bleeding to death: gives up the throw-back":"bleeding to death: gives up the pin rush");
	}
	void SquadWndDone(){squadwndstate=0;squadwndquiet=squadwnddanger=false;}
	//out of sight, no farther to go: heals here. Ran from danger = first waits here till it is quiet
	void SquadWndHoldOff(){
		bool wait=squadwnddanger;
		SquadWndHeal(2);
		if(wait){squadwndnofar=level.time+TICRATE*3;SquadWndRest("nowhere farther to go");}
	}
	//stays hidden without healing until sqai_wndwait s after the last danger
	void SquadWndRest(string why){
		if(squadwnddire)return;
		if(level.time>=squadwndrestil)SquadAILog.Mob(self,"healing waits till it is quiet: "..why);
		squadwndrestil=squadwndheard+int(sqai_wndwait*TICRATE);squadwndbleedchk=level.time+TICRATE;
	}
	void SquadWndBackOff(double far){
		squadwndstate=6;squadwndfar=far;squadhascover=false;squadwndrun=level.time;
		squadwndbackt=level.time+SquadWndBackTics();SquadWndProgReset(target);
		SquadDropPlans(DRP_FLEE,"wounded");
	}
	//every wound closed and no stim to come: only the last dose's time is left
	bool SquadWndTreated(){
		if(squadwndstate!=5&&!squadwndquiet&&!squadpanicrun||HDBleedingWound.findbiggest(self,HDBW_FINDPATCHED))return false;
		let op=HDOperator(self);let sg=ShotgunMarine(self);
		return (op?op.lastinginjury:sg?sg.lastinginjury:0)<1;
	}
	//healing cut short: farther away, out of sight, and on with it there
	void SquadWndUnsafe(string why){
		if(level.time<squadwndnofar){squadwndheard=level.time;SquadWndRest(why);return;}
		SquadAILog.Mob(self,"stops healing, backs off farther: "..why);
		if(squadwndstate==5)squadwndquiet=true;
		squadwnddanger=true;squadwndheard=level.time;
		SquadWndBackOff(max(sqai_quietfar*HDCONST_ONEMETRE,(target?distance2d(target):0)+frandom(sqai_wndaway0,sqai_wndaway1)*HDCONST_ONEMETRE));
	}
	override void SquadSawDeath(bool danger){ //danger = seen close by: backs off, else only a pause
		if(squadwndstate!=2&&squadwndstate!=5||SquadWndMustHeal())return;
		if(SquadWndTreated()){SquadWndDone();return;}
		if(danger)SquadWndUnsafe("saw a teammate die");
		else{squadwndheard=level.time;SquadWndRest("a teammate died");}
	}
	//retreat over (whole-retreat cap or cornered): hidden (smoke too) = heals there; seen = stims if bleeding, then fights
	bool SquadWndStop(){
		squadwndback=0;
		actor th=squadwndfrom&&squadwndfrom.health>0?squadwndfrom:target;
		if(!(th&&th.checksight(self)&&!SquadSmoke.Blocks(th,self))){SquadWndHoldOff();return true;}
		if(!squadwndquiet&&HDBleedingWound.findbiggest(self)&&!squadwndregen){SquadWndStim();return !!squadwndstate;}
		SquadWndDone();return false;
	}
	//cornered rule: best distance from the threat and from where the retreat started; either one 2 m past its mark = headway.
	//No headway for sqai_wndcorner s = cornered. Only tics spent running count (a chase call every 3 tics, gaps capped at 4):
	//turning to fire, smoke throws and anything else outside the run don't; nor shutting a door, a tripwire, ladders and jumps
	void SquadWndProgReset(actor th){squadwndstart=pos.xy;squadwndbestd=th?distance2d(th):0;squadwndbests=0;squadwndstuck=0;squadwndlast=level.time;}
	bool SquadWndCornered(actor th){
		int dt=min(level.time-squadwndlast,4);squadwndlast=level.time;
		if(squadwndstate==1&&squadwndseen<level.time&&squadhascover&&!SquadRwOf(SRW_COVER)&&level.Vec2Diff(pos.xy,squadcover).length()<=radius*2)return false; //at its hiding spot, out of sight: waiting the 1 s on purpose
		double d=th?distance2d(th):0,s=level.Vec2Diff(squadwndstart,pos.xy).length();
		if(d>=squadwndbestd+2*HDCONST_ONEMETRE||s>=squadwndbests+2*HDCONST_ONEMETRE){squadwndbestd=max(squadwndbestd,d);squadwndbests=max(squadwndbests,s);squadwndstuck=0;return false;}
		if(sqai_wndcorner<=0||SquadLadBusy()||squadgapfly||level.time<squaddoorhold||squadwph)return false;
		squadwndstuck+=dt;
		return squadwndstuck>=sqai_wndcorner*TICRATE;
	}
	int SquadWndBackTics(){return target?SquadRunTics(max(squadwndfar-distance2d(target),0))*2+TICRATE*3:TICRATE*3;} //back-off leg: twice the straight sprint left (the way out is never straight away from you) + 3 s
	//turn-and-fire while fleeing in your view: one normal shot/burst, only if no other marine is fighting you and its line is clear
	bool SquadWndTurnFire(){
		if(!target||!target.player||SquadLoaded()<1||!SquadSeesBlurred(target)||!SquadGunClear())return false; //gassed eyes, the dark: it can't tell where you are
		state s=FindState("aiming"); //operators, shotgun marines
		if(!s)s=FindState("shoot"); //Vulcanette
		if(!s)return false; //no gun (chainsaw)
		let it=ThinkerIterator.Create("HDMobBase");HDMobBase m;
		while(m=HDMobBase(it.Next()))if(m!=self&&m.bfriendly==bfriendly&&m.SquadFightsYou(target))return false; //teammates in the fight: it just runs
		A_FaceTarget(0,0);
		CheckTargetInSight(); //fresh distance: the aim time comes from it
		let op=HDOperator(self);
		if(op&&abs(op.wep)==HDOperator.HDMW_ROCKET&&distance3d(target)<8*HDCONST_ONEMETRE)op.wep=-HDOperator.HDMW_ROCKET; //pistol up close, never a rocket
		vel.xy*=0.3;
		squadwndtfat=level.time;
		setstate(s);
		return true;
	}
	//back-off with no farther hidden spot in a short walk: a route spot hidden from you at least the back-off distance from you, within the
	//walk it can sprint before the retreat cap, never nearing you on the way; the leg clock covers the walk
	bool SquadBackRoute(){
		if(!sqai_rtcover||!target||squadwndfar<=0)return false;
		double secs=sqai_wndrun>0?max(sqai_wndrun-(level.time-squadwndrun)/double(TICRATE),1.):30.;
		double maxw=max(speed*0.29,1.)*TICRATE*secs,d=distance2d(target);
		if(!SquadRouteSpot(target,maxw,squadwndfar,false,1000)){ //goal out of reach: the farthest of halfway or 3 m on, the goal comes down to that spot
			if(!SquadRouteSpot(target,maxw,(squadwndfar+d)*0.5,false,1000)&&!SquadRouteSpot(target,maxw,d+3*HDCONST_ONEMETRE,false,1000))return false;
			squadwndfar=min(squadwndfar,level.Vec2Diff(squadrtspot,target.pos.xy).length()-HDCONST_ONEMETRE);
		}
		SquadCrStop();
		SquadRwGo(SRW_COVER,squadrtspot,1.,true);
		squadcrfor=4;squadcrcheck=level.time+TICRATE;
		squadcrend=level.time+SquadRunTics(squadrtlen)*2+TICRATE*2;
		squadcover=squadrtspot;squadhascover=true;
		squadwndbackt=max(squadwndbackt,level.time+SquadRunTics(squadrtlen)*2+TICRATE*3); //corners, doors and steps take longer than a straight sprint
		SquadAILog.Mob(self,String.Format("wounded back-off: runs %.0f m round corners to a hidden spot (%.0f m straight)",squadrtlen/HDCONST_ONEMETRE,level.Vec2Diff(pos.xy,squadrtspot).length()/HDCONST_ONEMETRE));
		return true;
	}
	//pre-flee check: a route spot hidden from th, at least sqai_wndaway0 m farther from it than now, within the walk it can sprint before
	//the retreat cap (less 3 s), the way never within 70% of its distance now. Found = nearest hiding spot first (as before), else walks
	//to that spot. No route map = only looks for a hiding spot within 3 s
	bool SquadFleeEscape(actor th){
		if(!th)return false;
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return SquadFleeCover(th);
		double secs=sqai_wndrun>0?max(sqai_wndrun-3,3.):30.;
		if(!SquadRouteSpot(th,max(speed*0.29,1.)*TICRATE*secs,distance2d(th)+sqai_wndaway0*HDCONST_ONEMETRE,false,1000))return false; //the nearest far spots are often in view: looks much deeper than a cover pick (once per flee roll)
		vector2 esc=squadrtspot;double elen=squadrtlen,ez=squadrtz;
		if(SquadFleeCover(th))return true;
		SquadCrStop();squadrtz=ez;
		SquadRwGo(SRW_COVER,esc,1.,true);
		squadcrfor=1;squadcrcheck=level.time+TICRATE;
		squadcrend=level.time+SquadRunTics(elen)*2+TICRATE*2;
		squadcover=esc;squadhascover=true;
		SquadAILog.Mob(self,String.Format("wounded flee: no cover close, runs %.0f m round corners to a hidden spot (%.0f m straight)",elen/HDCONST_ONEMETRE,level.Vec2Diff(pos.xy,esc).length()/HDCONST_ONEMETRE));
		return true;
	}
	void SquadWndStim(int back=0){ //back: the state it returns to afterwards (0 = fight); set every time, a stim cut short leaves nothing behind
		squadwndback=back;
		if(squadwndstims>=sqai_stims){squadwndstate=0;return;}
		squadwndstate=3;
		squadwndtil=level.time+30;
	}
	//one Second Flesh dose on itself (biggest open wound + lasting injury); false = nothing left to treat
	bool SquadSealOne(){
		let w=HDBleedingWound.findbiggest(self,HDBW_FINDPATCHED);
		let op=HDOperator(self); //lasting injury (limp, aim shake): operators + shotgun marine
		let sg=ShotgunMarine(self);
		int inj=op?op.lastinginjury:sg?sg.lastinginjury:0;
		if(!w&&inj<1)return false;
		A_StartSound("medikit/stopper",CHAN_WEAPON);
		A_StartSound("misc/bulletflesh",CHAN_BODY,CHANF_OVERLAP);
		A_StartSound("misc/smallslop",CHAN_BODY,CHANF_OVERLAP);
		let b=spawn("SquadFleshBeast",pos,ALLOW_REPLACE); //HD's crackle + scream; its player-only part ends itself
		if(b)b.target=self;
		if(w){w.depth=0;w.patched=0;} //sealed
		for(int i=0;i<5;i++)if(inj>0&&random(0,2))inj--; //like the player's tissue damage: 5 tries, 2 in 3 each
		if(op)op.lastinginjury=inj;else if(sg)sg.lastinginjury=inj;
		return true;
	}
	//a stim going in: stun gone (a downed marine can get up), no pain flinches, stim healing
	void SquadStimEffect(){
		A_StartSound(painsound,CHAN_VOICE);
		A_StartSound("misc/injection",CHAN_WEAPON,CHANF_OVERLAP);
		stunned=0;
		squadwndnopain=level.time+int(sqai_stimnopain*TICRATE);
		bnopain=true;
		if(!squadwndregen){squadwndregen=new("SquadStimRegen");squadwndregen.mob=self;}
		squadwndregen.age=0; //a second stim restarts the 20 s, never stacks
	}
	//Help downed teammates: a marine that can't see the player runs to a downed teammate (HD's falldown) within sqai_helprange m,
	//seals its wounds with Second Flesh one by one (about 1.4 s each), then gives it one of its own stims so it gets up.
	HDMobBase squadhelp;array<HDMobBase> squadhelpdone; int squadhelptil,squadhelplook,squadhelpgive; double squadhelpbest; //helper side
	int squadhelpplan,squadhelpend,squadhelpck;bool squadhelpstraight; //next route check (level.time), gives this patient up then (walks and waits), next "straight now?" check and its answer
	actor squadhelpby; int squadhelpbyat; //patient side: who helps it; the claim lapses then (level.time)
	override bool SquadDownedFor(actor by){
		if(squadselfish||health<1||SquadZed()||!InStateSequence(curstate,ResolveState("falldown"))||SquadCrushHandler.Under(self))return false; //nobody goes under a crusher for it
		let hb=HDMobBase(squadhelpby); //one helper at a time: its claim holds till it gives up, even while busy with something else
		if(hb&&hb!=by&&hb.health>0&&(level.time<squadhelpbyat||hb.SquadHelpTarget()==self))return false;
		squadhelpby=by;squadhelpbyat=level.time+TICRATE;
		return true;
	}
	override actor SquadHelpTarget(){return level.time<squadhelpgive?squadhelp:null;} //past its give-up time = no longer counts
	override bool SquadTreated(bool stim){
		if(stim){
			SquadStimEffect();
			if(squadwndstate>=2&&squadwndstate<=5){squadwndstate=0;squadwndback=0;} //its own Second Flesh/stim cut short by the fall: the buddy did it, no second stim once up
			return true;
		}
		return SquadSealOne();
	}
	//route walk to the patient (sqai_rthelp): walls between = it walks round through doors, lifts and teleporters; the last bit straight
	void SquadHelpWalkEnd(string why){
		let w=SquadRwOf(SRW_HELP);
		if(w&&why!="")SquadAILog.Mob(self,String.Format("help downed: %s after %.1f s",why,(level.time-w.began)/double(TICRATE)));
		SquadRwEnd(SRW_HELP);
	}
	//the spot beside the patient: reachable from its body without crossing a wall, ledge or teleporter line, and the helper fits there
	vector2 squadhelpspot,squadhelpspotof;bool squadhelpspoton;
	bool SquadHelpPickSpot(SquadRouteHandler h,double reach){
		squadhelpspoton=false;squadhelpspotof=squadhelp.pos.xy;
		vector2 c=squadhelp.pos.xy,d=level.Vec2Diff(c,pos.xy);double a0=d.length()>1?VectorAngle(d.x,d.y):angle;
		for(int i=0;i<8;i++){ //its own side first, then 45 degrees round at a time
			vector2 v=c+AngleToVector(a0+((i+1)/2)*(i%2?45.:-45.),reach);
			int sw=h.Walk(-1,-1,c,v,1,true);
			if(sw<0||sw&SquadRouteHandler.LK_DYN||!CheckPosition(v))continue;
			squadhelpspot=v;squadhelpspoton=true;return true;
		}
		return false;
	}
	//1 walking or waiting for a route (keep going), 0 straight run to squadcover from here, -1 gave up on this patient
	int SquadHelpRoute(int flags,double speedmult){
		let h=SquadRouteHandler.Get();
		if(!sqai_rthelp||!h||!h.done){SquadHelpWalkEnd("other plan");return 0;} //the straight run as before
		if(level.time>=squadhelpend){SquadHelpWalkEnd("too long");return -1;}
		double mult=clamp(speedmult,0.5,3);
		int r=SquadRwStep(SRW_HELP,squadcover,mult);
		if(r==3){SquadRwAgain();r=1;} //another behaviour had it for a while: a fresh route from here
		if(r==4){SquadHelpWalkEnd("new spot");r=0;}
		if(r==-1){SquadHelpWalkEnd(String.Format("gave up (%s)",SquadAILog.RouteWhy(squadrw.why)));return -1;}
		if(r==2){SquadHelpWalkEnd("there");r=0;squadhelpck=0;}
		if(level.time>=squadhelpck){ //a clear straight walk to the spot (no wall, ledge, door or teleporter line on it): the rest on its own legs
			squadhelpck=level.time+10;
			int sw=h.Walk(-1,-1,pos.xy,squadcover,radius,true);
			squadhelpstraight=sw>=0&&!(sw&SquadRouteHandler.LK_DYN);
			if(squadhelpstraight&&r==1&&distance2d(squadhelp)<6*HDCONST_ONEMETRE){SquadHelpWalkEnd("straight from here");r=0;}
		}
		if(r==0){
			if(squadhelpstraight)return 0;
			if(level.time<squadhelpplan){ //no straight way and not looked for a route yet: waits (a straight run could cross a teleporter line)
				vel.xy*=0.8;super.A_HDChase("squadnomelee",null,flags|CHF_FLEE|CHF_DONTMOVE,speedmult*1.7);squadwndknown=lasttargetpos;
				return 1;
			}
			squadhelpplan=level.time+TICRATE; //looked over once a second
			int gm=h.Near(pos.xy),gg=h.Near(squadcover);
			if(gm<0||gg<0){squadhelpstraight=true;return 0;} //off the route map (a ledge edge): the straight run as before
			if(h.pgrp[gm]!=h.pgrp[gg])return -1; //no walking way there at all
			SquadRwGo(SRW_HELP,squadcover,mult);squadrwspot=squadcover;
			SquadAILog.Mob(self,String.Format("help downed: route to %s, %.0f m straight",SquadAILog.Name(squadhelp),distance2d(squadhelp)/HDCONST_ONEMETRE));
		}
		super.A_HDChase("squadnomelee",null,flags|CHF_FLEE|CHF_DONTMOVE,speedmult*1.7); //HD's chase for frames and sounds, the walker moves it
		squadwndknown=lasttargetpos;
		squadhelpgive=level.time+int(sqai_helpgiveup*TICRATE);squadhelpbest=distance2d(squadhelp); //the walk counts as progress (round corners it gets farther first)
		return 1;
	}
	bool SquadHelpDowned(int flags,double speedmult){
		if(sqai_helprange<=0||SquadZed()||health<1||squadwndstate||SquadPlayerSeesMe()){if(squadhelp)SquadHelpWalkEnd("sees a player / other plan");squadhelp=null;return false;} //any player in view
		if(squadhelp&&!squadhelp.SquadDownedFor(self)){SquadHelpWalkEnd("patient up or taken");squadhelp=null;} //got up, died or someone else has it
		if(!squadhelp&&level.time>=squadhelplook){
			squadhelplook=level.time+10;
			for(int i=squadhelpdone.size()-1;i>=0;i--)if(!squadhelpdone[i]||squadhelpdone[i].health<1||!SquadIsDown(squadhelpdone[i]))squadhelpdone.Delete(i); //up or dead: a new fall is a new roll
			double r=sqai_helprange*HDCONST_ONEMETRE;
			let it=BlockThingsIterator.Create(self,r);
			while(it.next()){
				let m=HDMobBase(it.thing);
				if(!m||m==self||squadhelpdone.find(m)<squadhelpdone.size()||m.bfriendly!=bfriendly||distance3d(m)>r||!m.SquadDownedFor(self))continue;
				if(!SquadAI.Roll(SquadMoodV(sqai_helpchance,"sqai_mrhelp"))){squadhelpdone.push(m);continue;} //rolled once per downed teammate, chance by morale
				squadhelp=m;squadhelptil=0;squadhelpplan=0;squadhelpck=0;squadhelpspoton=false;squadhelpend=level.time+TICRATE*30;
				squadhelpgive=level.time+int(sqai_helpgiveup*TICRATE);squadhelpbest=distance2d(m);
				break;
			}
		}
		if(!squadhelp)return false;
		double reach=radius+squadhelp.radius+4; //the spot it runs to, beside the patient
		double hd=distance2d(squadhelp);
		if(hd>reach+radius&&!(hd<=reach+radius*3&&vel.xy.length()<0.5&&checksight(squadhelp))){ //SquadRunTo stops within its radius of the spot; stopped short beside it (its body or a corner in the way) counts too
			double dd=distance2d(squadhelp);
			if(dd<squadhelpbest-8){squadhelpbest=dd;squadhelpgive=level.time+int(sqai_helpgiveup*TICRATE);}
			if(level.time>=squadhelpgive){SquadHelpWalkEnd("no closer");squadhelpdone.push(squadhelp);squadhelp=null;return false;} //sqai_helpgiveup s without getting closer: can't get there
			vector2 d=level.Vec2Diff(squadhelp.pos.xy,pos.xy);
			d=d.length()>1?d.unit():AngleToVector(angle);
			squadcover=level.Vec2Offset(squadhelp.pos.xy,d*reach);squadhascover=false;
			let rh=sqai_rthelp?SquadRouteHandler.Get():null;
			if(rh&&rh.done){ //a fixed spot beside it that the walk can't overshoot into a teleporter or wall
				if(!squadhelpspoton||level.Vec2Diff(squadhelpspotof,squadhelp.pos.xy).length()>16)SquadHelpPickSpot(rh,reach);
				if(squadhelpspoton)squadcover=squadhelpspot;
			}
			int hr=SquadHelpRoute(flags,speedmult);
			if(hr>0)return true;
			if(hr<0){squadhelpdone.push(squadhelp);squadhelp=null;return false;}
			if(SquadRunTo(flags,speedmult)==0){ //straight line blocked: veer 45 then 90 degrees around it (like the ammo walk)
				vector2 to=level.Vec2Diff(pos.xy,squadcover).unit();
				for(int i=1;i<5;i++){
					vector2 dir=RotateVector(to,((i+1)/2)*(i%2?45.:-45.));
					if(checkmove(pos.xy+dir*radius*2,PCM_DROPOFF)&&!(rh&&rh.done&&rh.CrossesBlock(pos.xy,pos.xy+dir*max(radius*2,vel.xy.length()*11),-1,radius))){vel.xy=dir*max(vel.xy.length(),speed*0.3);A_FaceMovementDirection(0,20,20);break;} //never veers over a teleporter line
				}
			}
			return true;
		}
		SquadHelpWalkEnd("there");
		vel.xy*=0.5;frame=0;angle=AngleTo(squadhelp);
		squadhelpgive=level.time+int(sqai_helpgiveup*TICRATE); //treating counts as progress
		if(!squadhelptil)squadhelptil=level.time+int(sqai_helpwait*TICRATE); //a moment beside it first
		if(level.time<squadhelptil)return true;
		if(squadhelp.SquadTreated(false)){squadhelptil=level.time+int(sqai_helpdose*TICRATE);return true;} //sealed a wound
		if(sqai_helpstim&&squadwndstims<sqai_stims){ //one of its own stims
			squadwndstims++;
			squadhelp.SquadTreated(true);
			let s=spawn("SpentStim",pos+(0,0,height*0.5),ALLOW_REPLACE);
			if(s){s.target=self;s.angle=angle;s.vel=(RotateVector((2,0),angle+frandom(-60,60)),2);s.A_StartSound("misc/stimdrop",CHAN_VOICE);}
		}
		squadhelpdone.push(squadhelp);squadhelp=null;squadcovert=0;
		return true;
	}
	//Wound care, one function a stage. squadwndstate: 0 none, 1 flee, 6 back off farther out of sight,
	//2 heal, 5 heal in a quiet moment, 3 stim, 4 stim in, spent one still in hand. True = it has the marine this call
	bool SquadWounded(int flags,double speedmult){
		if(squadwndnopain){ //HD resets bnopain on getting up, so hold it here
			bnopain=level.time<squadwndnopain||default.bnopain;
			if(level.time>=squadwndnopain)squadwndnopain=0;
		}
		if(SquadZed()||health<1)return false;
		bool seen=SquadWndNotice();
		bool hit=squadhurtat>squadwndhurt||health<squadwndhp-(SQHD_BLEEDHP?max(0,bloodloss-squadwndbl):0);squadwndhurt=squadhurtat;squadwndhp=health;squadwndbl=bloodloss; //bleeding is no new hit
		if(SquadSkips(SKP_WOUNDS)&&(squadwndstate||squadpanicrun)){SquadWndDone();squadpanicrun=false;}
		if(!squadwndstate)squadpanicrun=squadwnddanger=false; //also when something else cut its wound care short
		if(SquadRwOf(SRW_COVER)&&(squadcrfor==1||squadcrfor==3?squadwndstate!=1:squadcrfor==4?squadwndstate!=6:!InStateSequence(curstate,ResolveState("squadreloadrun"))))SquadCrStop(); //its flee, back-off or reload run ended
		if(SquadSkips(SKP_WOUNDS))return false; //past caring
		if(!sqai_wounded&&!squadpanicrun){squadwndstate=0;return false;} //off: the saw/heard bookkeeping above still runs (cover, flanking use it)
		if(hit&&(squadwndstate==2||squadwndstate==5)&&!SquadWndMustHeal())SquadWndDone(); //hurt mid-heal: decides again
		if(squadwndstate)squadwndpend=false;else if(hit)squadwndpend=true;
		if(SquadWndBleedCheck(seen))return true;
		SquadWndQuietHeal(seen);
		if(!squadwndstate&&!SquadWndRoll())return false;
		if((squadwndstate==1||squadwndstate==6)&&sqai_wndrun>0&&level.time-squadwndrun>=sqai_wndrun*TICRATE){squadwndgaveup=level.time;return SquadWndStop();} //whole retreat ran too long (never paused): stop
		if((squadwndstate==1||squadwndstate==6)&&SquadWndCornered(squadwndfrom&&squadwndfrom.health>0?squadwndfrom:target)){squadwndcorner=level.time;return SquadWndStop();} //no headway (dead end, back and forth): stop
		if(squadwndstate==1)return SquadWndFlee(seen,flags,speedmult);
		if(squadwndstate==6)return SquadWndAway(seen,hit,flags,speedmult);
		frame=0; //standing still while treating itself
		if(squadwndstate==2||squadwndstate==5)return SquadWndSeal(seen);
		return SquadWndInject();
	}
	bool SquadWndNotice(){ //saw or heard the player: kept even with wound care off (cover, flanking use it). True = in its sight now
		bool sight=SquadFoe(target)&&target.health>0&&checksight(target),seen=sight&&!SquadSmoke.Blocks(target,self); //smoke between = out of sight for wound care; cover and flanking go by sight alone
		if(sight)squadwndsaw=level.time;
		if(seen)squadwndheard=level.time;
		squadwndheard=max(squadwndheard,squadhurtat); //shot by the player's side: no quiet moment
		//heard = the last known spot jumped 2 m+ (a sound or a teammate's tell); HD drifts an unseen spot a few units every tic, that isn't hearing
		bool jumped=level.Vec3Diff(squadwndknown,lasttargetpos).length()>2*HDCONST_ONEMETRE;
		double known=level.Vec3Diff(pos,lasttargetpos).length(),r=sqai_healhear*HDCONST_ONEMETRE;
		//near: a sound or a teammate's tell puts the player within r, or a step or shot of theirs reached it from within r
		squadwndnear=!seen&&(jumped&&known<r||target&&target.player&&distance3d(target)<r&&(squadstepat>=squadwndlook||SquadRushHandler.SoundSince(cursector,target,squadwndlook)));
		squadwndlook=level.time;
		if(squadwndnear||!seen&&jumped&&known<level.Vec3Diff(pos,squadwndknown).length())squadwndheard=level.time;
		if(sight||jumped)squadtcknew=level.time; //cover: saw or heard the player
		squadwndknown=lasttargetpos;
		return seen;
	}
	bool SquadWndBleedCheck(bool seen){
		if(!squadwndstate&&!seen&&level.time>=squadwndbleedchk&&!squadpanicrun){ //waiting for a quiet moment: would it bleed out first?
			squadwndbleedchk=level.time+TICRATE;
			int left=int(sqai_wndwait*TICRATE)-SquadAgo(squadwndheard);
			if(left>0&&HDBleedingWound.findbiggest(self)&&SquadBleedsOut(left)){
				SquadDropPlans(DRP_HEAL,"wounded");
				if(squadwndstims<sqai_stims&&!squadwndregen){SquadWndStim();return true;} //stim, then back to waiting
				SquadWndHeal(5);return true; //no stim to help (or still bleeding out with one working): seals now
			}
		}
		return false;
	}
	void SquadWndQuietHeal(bool seen){ //never ran, lost the player for a while: heals
		if(
			!squadwndstate&&!seen
			&&!(squadwndpend&&level.time>=squadwndnext) //a hit to answer first
			&&(level.time>=squadholdtil||HDBleedingWound.findbiggest(self)) //an ambush hold runs its course unless it's bleeding
			&&SquadAgo(squadwndheard)>=int(sqai_wndwait*TICRATE)
			&&(HDBleedingWound.findbiggest(self)||(health<spawnhealth()*sqai_quiethp/10&&HDBleedingWound.findbiggest(self,HDBW_FINDPATCHED))) //closed wounds only when badly hurt
		){
			if(target&&distance2d(target)<sqai_quietfar*HDCONST_ONEMETRE&&!SquadWndTooBad()){squadwndquiet=true;SquadWndBackOff(sqai_quietfar*HDCONST_ONEMETRE);} //too close: back off first, unless it would bleed to death on the way
			else{SquadWndHeal(5);SquadDropPlans(DRP_HEAL,"wounded");}
		}
	}
	bool SquadWndRoll(){ //just hurt: flee, stim or fight on (false)
		if(!squadwndpend||level.time<squadwndnext)return false;
		squadwndpend=false;
		squadwndfrom=target;
		HDBleedingWound bw;let bi=ThinkerIterator.Create("HDBleedingWound");int ba=TICRATE*3;
		while(bw=HDBleedingWound(bi.Next()))if(bw.bleeder==self&&bw.age<=ba&&bw.source&&bw.source!=self&&bw.source.health>0&&IsHostile(bw.source)){ba=bw.age;squadwndfrom=bw.source;}
		bool bleeding=!!HDBleedingWound.findbiggest(self);
		bool far=!target||distance3d(target)>sqai_wndfar*HDCONST_ONEMETRE;
		if(bleeding||health<spawnhealth()*(far?sqai_wndfarhp:sqai_wndnearhp)/10){
			squadwndnext=level.time+int(sqai_wndcool*TICRATE); //menu: time between wound rolls (a light hit doesn't use one up)
			bool brave=SquadBrave(); //enough teammates close: no flee roll, only the stim-and-fight roll
			bool fearstim=bNOFEAR&&squadwndstims<sqai_stims&&SquadAI.Roll(sqai_wndfearstim); //fearless: own stim roll first, else the usual rolls
			bool flee=!fearstim&&(!squadselfish||SquadLoner())&&!brave&&SquadAI.Roll(sqai_wndflee);
			squadwndout=flee?2:4;
			if(fearstim){squadwndout=3;SquadWndStim();}
			else if(flee&&SquadFbOk()&&SquadFbStart(squadwndfrom,1,true))squadwndout=6; //shaken/broken: a fighting walk back to cover, stim there
			else if(flee&&!SquadFbOk()&&SquadFleeEscape(squadwndfrom)){squadwndout=1;squadwndstate=1;squadwndquiet=false;squadwndrun=level.time;squadwndfar=0;squadwndtil=level.time+TICRATE;squadwndseen=level.time;squadcovert=0;squadwndtfnext=level.time+TICRATE;SquadWndProgReset(squadwndfrom);SquadSmokeFlee(squadwndfrom);}
			else if(flee&&squadwndstims<sqai_stims){squadwndout=3;SquadWndStim();} //wanted to flee, nowhere to go: always stims
			else if((!far||squadselfish||flee||brave)&&SquadAI.Roll(SquadMoodV(sqai_wndstim,"sqai_mrstim"))){squadwndout=3;SquadWndStim();} //no hidden spot far enough: stays and fights (stim roll)
		}else SquadAILog.Every(self,"wndlight",5,"wound roll: hit, not hurt enough"..(squadwndfrom?", by "..SquadAILog.Name(squadwndfrom):""));
		if(!squadwndstate)return false;
		SquadDropPlans(squadwndstate==1?DRP_FLEE:DRP_HEAL,"wounded");
		return true;
	}
	bool SquadWndFlee(bool seen,int flags,double speedmult){ //flee: hiding spot if any, else HD's own flee plus a straight push away (HD's CHF_FLEE barely turns, see the BFG marine)
		actor th=squadwndfrom&&squadwndfrom.health>0?squadwndfrom:target;
		if(th&&th.checksight(self)&&!SquadSmoke.Blocks(th,self))squadwndseen=level.time; //smoke hides it
		if((!th||!target||level.time-squadwndseen>=sqai_wndhidden*TICRATE)&&!(squadcrfor==3&&SquadRwOf(SRW_COVER))){ //escaped (a door run goes on to its door): get 15-25 m farther away out of sight, then heal
			squadwndstate=6;if(squadwndfar<=0)squadwndfar=target?distance2d(target)+frandom(sqai_wndaway0,sqai_wndaway1)*HDCONST_ONEMETRE:0;squadhascover=false; //first goal kept: chasing it doesn't push it farther
			squadwndbackt=level.time+SquadWndBackTics(); //its own clock, fresh on every escape
			SquadWndProgReset(target); //breaking sight counts as headway; the back-off is measured from here (reaching cover may have taken it closer)
			if(squadcrfor==1&&SquadRwOf(SRW_COVER)&&target&&level.Vec2Diff(SquadRwOf(SRW_COVER).goal,target.pos.xy).length()>distance2d(target)+2*HDCONST_ONEMETRE){squadcrfor=4;squadhascover=true;} //a walk to a farther hidden spot goes on as the back-off
			return true;
		}
		if(SquadRwOf(SRW_COVER)){ //route round corners: keeps it while the spot stays hidden, the time limit runs from the walk's length
			squadwndtil=max(squadwndtil,squadcrend+TICRATE);
			if(squadcrfor==3)squadwndrun=level.time; //door run: the running-away time limit starts past the door
			else if(th&&level.time>=squadcrcheck){
				squadcrcheck=level.time+TICRATE;
				vector2 v=squadrw.goal;
				if(SquadAnySees(SquadEyeOf(th),(v,level.PointInSector(v).floorplane.ZAtPoint(v)+squadrtz),th)){SquadCrStop();squadhascover=false;squadcovert=0;} //you moved and see it now: picks again (same check height as the pick)
			}
		}
		if(level.time>=squadwndtil){ //couldn't break sight
			if(squadpanicrun){squadwndstate=0;return false;} //panic: fights after 2.5-3.5 s
			squadwndtil=level.time+TICRATE;squadcovert=0; //wounded: picks cover again (only the retreat cap or the cornered rule end it)
		}
		if(!squadpanicrun&&sqai_wndshoot>0&&seen&&squadwndseen==level.time&&level.time>=squadwndtfnext){ //you see it: once a second a roll to turn and fire
			squadwndtfnext=level.time+TICRATE;
			if(SquadAI.Roll(sqai_wndshoot)&&SquadWndTurnFire()){squadwndtfnext=level.time+TICRATE*2;return true;}
		}
		if(!SquadRwOf(SRW_COVER)&&level.time>=squadcovert&&!(squadcrthere&&squadwndseen<level.time)){ //re-picked every second in case the player moves (a route spot it reached: only once seen there)
			squadcovert=level.time+TICRATE;
			if(SquadFleeCover(th)&&!SquadRwOf(SRW_COVER)){ //can make it within 3 s: keep fleeing till there + the 1 s out of sight
				int eta=SquadRunTics(level.Vec2Diff(pos.xy,squadcover).length());
				squadwndtil=max(squadwndtil,level.time+eta+TICRATE+10);
			}
		}
		if(SquadRwOf(SRW_COVER)&&SquadCrStep(flags,speedmult))return true; //round corners: the walker moves it (gave up = straight away below)
		if(squadhascover&&SquadRunTo(flags,speedmult))return true; //there = stay put until out of sight for 1 s
		super.A_HDChase("squadnomelee",null,flags|CHF_FLEE,speedmult*1.7);
		squadwndknown=lasttargetpos; //HD's own chase moves it (search drift, lingering sector sound): not a fresh hearing
		SquadPushAway(th);
		return true;
	}
	bool SquadWndAway(bool seen,bool hit,int flags,double speedmult){ //building distance out of sight: keeps its route till there or blocked, re-picks early only if the player moves 2 m
		if(seen&&!SquadSmoke.Blocks(target,self)){if(squadcrfor==4&&SquadRwOf(SRW_COVER))squadcrfor=1;squadwndstate=1;squadwndtil=level.time+(squadpanicrun?SquadAI.Secs(sqai_wndfleet0,sqai_wndfleet1):TICRATE);squadwndseen=level.time;squadcovert=0;return true;} //spotted: cover again
		if(!target||distance2d(target)>=squadwndfar){SquadWndHeal(2);return true;} //far enough and out of sight: heals at once
		if(hit)squadwndbackt=level.time+SquadWndBackTics(); //still being shot: keeps running instead of healing in the open
		if(level.time>=squadwndbackt){squadwndgaveup=level.time;SquadWndHoldOff();return true;} //this leg took too long: heals here
		if(SquadRwOf(SRW_COVER)){ //route round corners: keeps it till there (being seen sends it back to cover)
			if(SquadCrStep(flags,speedmult)==1)return true;
			squadhascover=false;SquadCrStop(); //there or gave up: picks on from here
			return true;
		}
		if(!squadhascover||level.Vec2Diff(squadpickfrom,target.pos.xy).length()>2*HDCONST_ONEMETRE){
			squadpickfrom=target.pos.xy;
			if(!SquadFindAway()&&!SquadBackRoute()){SquadWndHoldOff();return true;} //nowhere farther out of sight, near or round corners: heals here
			if(SquadBleedsOut(SquadRunTics(squadwndfar-distance2d(target)))){ //would bleed out before getting there
				if(squadwndstims<sqai_stims&&!squadwndregen){SquadWndStim(6);return true;} //stim now, then carry on
				SquadWndHeal(2);return true; //no stim to help: seal the wounds here
			}
		}
		int r=SquadRunTo(flags,speedmult,through:true); //legs on the way: full pace through each leg end
		if(r==0&&!SquadBackRoute())SquadWndHoldOff(); //straight leg blocked (a teammate, a ledge): round corners instead, else heals here, not a re-plan every tic
		else if(r==2)squadhascover=false; //leg end: pick on from here
		return true;
	}
	bool SquadWndSeal(bool seen){ //one Second Flesh per wound, about 1.4 s each, until none is left
		if(seen&&!SquadSmoke.Blocks(target,self)){SquadWndDone();return false;} //player in sight: fights
		if(squadwndnear&&SquadWndTreated()){SquadWndDone();return false;} //nothing left to heal: back to the fight
		if(squadwndnear&&!squadwnddire){SquadWndUnsafe(String.Format("heard you at %.0f m",(target?distance3d(target):0)/HDCONST_ONEMETRE));return true;}
		if(level.time<squadwndrestil){
			if(level.time>=squadwndbleedchk){squadwndbleedchk=level.time+TICRATE;squadwnddire=SquadWndTooBad();if(squadwnddire)squadwndrestil=0;} //bleeding too much to wait
			vector2 d=level.Vec2Diff(pos.xy,lasttargetpos.xy);
			if(d!=(0,0))angle=VectorAngle(d.x,d.y); //watches the way you'd come
			return true;
		}
		if(level.time<squadwnddose)return true;
		if(!SquadSealOne()){
			if(squadwndstate==5||squadwndquiet||squadpanicrun){SquadWndDone();return false;}
			SquadWndStim();return true;
		}
		squadwnddose=level.time+50;squadwnddire=SquadWndTooBad();
		return true;
	}
	bool SquadWndInject(){
		if(squadwndstate==3&&level.time>=squadwndtil-20){ //stim: inject at 10 tics, drop the spent one at 30 (HD's own effects)
			squadwndstate=4;
			squadwndstims++;
			SquadStimEffect();
		}else if(squadwndstate==4&&level.time>=squadwndtil){
			let s=spawn("SpentStim",pos+(0,0,height*0.5),ALLOW_REPLACE);
			if(s){s.target=self;s.angle=angle;s.vel=(RotateVector((2,0),angle+frandom(-60,60)),2);s.A_StartSound("misc/stimdrop",CHAN_VOICE);}
			squadwndstate=squadwndback;squadwndback=0;squadcovert=0;squadhascover=false;
			if(squadwndstate==6)squadwndbackt=level.time+SquadWndBackTics(); //on with building distance: the leg clock starts again
			return !!squadwndstate; //straight back to fighting, or on with building distance
		}
		return true;
	}
	//Fall back (shaken/broken morale, sqai_mrfb*): you within sqai_mrfbnear m in its view, or a teammate killed within sqai_mrfbkill m in its view:
	//a roll to walk back to cover at least sqai_mrfbfar m farther from you, facing you and shooting on the way, cover near teammates first
	//(they bunch up). There it fights from that cover. Wounded flee rolls and panics do the same at these levels (wounded: stims at the end).
	//While it moves it counts as needing covering fire (bounding).
	int squadfb; //0 none, else why: 1 wounded, 2 you close, 3 teammate killed, 4 panic
	int squadfbend; //how the last one ended (log): 1 there, 2 blocked, 3 too late, 4 interrupted
	vector2 squadfbspot;int squadfbgive,squadfbnext,squadfbwantat;bool squadfbstim,squadfbopen;
	double squadfbwlen; //route fall back (walks SquadRwGo's SRW_FALLBACK): walk length to the spot, 0 = straight
	//no cover in a straight line: cover round corners / through doorways (route map), nearest walk first, within sqai_mrfbwalk m of walking,
	//hidden from the threat, sqai_mrfbfar m farther from it than now, the way there never within 70% of its distance now; near a teammate first
	bool SquadFbRoute(actor th,double far){
		if(sqai_mrfbwalk<=0||!SquadRouteSpot(th,sqai_mrfbwalk*HDCONST_ONEMETRE,distance2d(th)+far,true))return false;
		squadfbspot=squadrtspot;squadfbwlen=squadrtlen;
		SquadAILog.Mob(self,String.Format("fall back: walks %.0f m round corners to cover (%.0f m straight)%s",squadrtlen/HDCONST_ONEMETRE,level.Vec2Diff(pos.xy,squadrtspot).length()/HDCONST_ONEMETRE,squadrtteam?" near a teammate":""));
		return true;
	}
	//nearest hidden spot by walking (route map), within maxw of walking: hidden from th with a margin, at least minfrom from it, the way there
	//never within 70% of its distance now; team: near a teammate first. Result in squadrtspot, its walk length squadrtlen
	vector2 squadrtspot;double squadrtlen,squadrtz;bool squadrtteam; //squadrtz: height above the floor it was checked at (its body height changes when hurt)
	bool SquadRouteSpot(actor th,double maxw,double minfrom,bool team,int maxchecks=40){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done||maxw<=0||!th)return false;
		array<int> ps;array<double> ds;
		if(h.Reach(pos.xy,maxw,ps,ds)<0)return false;
		vector3 eye=SquadEyeOf(th);double mydist=distance2d(th),tr=sqai_mrfbteam*HDCONST_ONEMETRE;
		array<double> matex,matey;
		if(team){
			let it=BlockThingsIterator.Create(self,maxw+tr);
			while(it.next()){let m=HDMobBase(it.thing);if(m&&m!=self&&m.bfriendly==bfriendly&&m.SquadTeammate()&&!m.squadselfish){matex.push(m.pos.x);matey.push(m.pos.y);}}
		}
		squadrtz=height*0.85;
		for(int tm=matex.size()?1:0;tm>=0;tm--){
			int checks=0;
			for(int i=0;i<ps.size()&&checks<maxchecks;i++){
				int p=ps[i];vector2 v=(h.px[p],h.py[p]);
				if(ds[i]<2*HDCONST_ONEMETRE||level.Vec2Diff(v,th.pos.xy).length()<minfrom)continue;
				if(tm){bool nm=false;for(int k=0;k<matex.size()&&!nm;k++)nm=level.Vec2Diff(v,(matex[k],matey[k])).length()<=tr;if(!nm)continue;}
				if(h.ReachNear(p,th.pos.xy,mydist*0.7))continue; //never walks past you to get there
				checks++;
				double z=level.PointInSector(v).floorplane.ZAtPoint(v);
				if(SquadAnySees(eye,(v,z+height*0.85),th))continue;
				bool vis=false; //hidden with a margin: a step either way still out of sight (the walk ends within half a metre or so)
				for(int q=0;q<4&&!vis;q++)vis=SquadAnySees(eye,(v+(q==0?(16,0):q==1?(-16,0):q==2?(0,16):(0,-16)),z+height*0.85),th);
				if(vis)continue;
				if(SquadSpotBad((v,z)))continue;
				bool fits=SquadFitsAt((v,z));
				if(!fits)continue;
				squadrtspot=v;squadrtlen=ds[i];squadrtteam=tm>0;
				return true;
			}
		}
		return false;
	}
	//Cover runs round corners (sqai_rtcover): a wounded or panicked flee or a reload run with no hiding spot in a straight line walks a route
	//(round corners, through doorways) to the nearest hidden one within the same reach, measured in walking. Its own legs as before otherwise.
	int squadcrfor,squadcrend,squadcrnext,squadcrcheck;bool squadcrthere; //walker; 1 flee, 2 reload run, 3 flee to a door to wire, 4 wounded back-off; give up then; no new route before then; next "spot still hidden" check; flee reached its spot (no re-pick while unseen)
	bool SquadCrStart(actor th,double maxw,int why){
		SquadCrStop();
		if(!sqai_rtcover||level.time<squadcrnext||!th||!SquadRouteSpot(th,maxw,distance2d(th)*0.7,false))return false;
		SquadRwGo(SRW_COVER,squadrtspot,1.,true);
		squadcrfor=why;squadcrcheck=level.time+TICRATE;
		squadcrend=level.time+SquadRunTics(squadrtlen)*2+TICRATE*2; //corners, doors and teammates in the way take longer than a straight run
		squadcover=squadrtspot;squadhascover=true;
		SquadAILog.Mob(self,String.Format("%s: runs %.0f m round corners to cover (%.0f m straight)",why==2?"reload":squadpanicrun?"panic flee":"wounded flee",squadrtlen/HDCONST_ONEMETRE,level.Vec2Diff(pos.xy,squadrtspot).length()/HDCONST_ONEMETRE));
		return true;
	}
	void SquadCrStop(){SquadRwEnd(SRW_COVER);squadcrfor=0;}
	//one step of the walk: 0 gave up (no new route for 3 s), 1 walking (or the last bit straight to squadcover), 2 there (squadcover = where it stands now)
	int SquadCrStep(int flags,double speedmult,statelabel melee="squadnomelee"){
		let w=SquadRwOf(SRW_COVER);
		if(!w)return 0;
		int r=SquadRwStep(SRW_COVER,w.goal);
		if(r==3){w=SquadRwAgain();r=1;} //left alone over a second: a fresh route from here
		if(r<0||level.time>=squadcrend){SquadAILog.Mob(self,String.Format("cover run: gave up (%s)",SquadAILog.RouteWhy(w.status<0?w.why:0)));SquadCrStop();squadcrnext=level.time+TICRATE*3;squadhascover=false;return 0;}
		if(r==2){ //the walk ends up to 1.5 m short of the spot: still in view there = the last bit straight on its own legs
			vector2 g=w.goal;SquadCrStop();squadcrthere=true;squadhascover=true;
			if(level.Vec2Diff(pos.xy,g).length()>radius&&SquadPlayerSeesMe()){squadcover=g;squadcovert=level.time+TICRATE;return 1;}
			squadcover=pos.xy;return 2;
		}
		super.A_HDChase(melee,null,flags|CHF_FLEE|CHF_DONTMOVE,speedmult*1.7); //HD's chase for the rest (frames, sounds), the walker moves it
		squadwndknown=lasttargetpos;
		return 1;
	}
	//wounded/panic flee: a hiding spot within 3 s run in a straight line, else one round corners within 3 s of walking
	bool SquadFleeCover(actor th){
		SquadCrStop();squadcrthere=false;
		if(SquadWireDoorPick(th)){ //door run (marinewire.zs): through a door, shut it, wire its far side
			SquadRwGo(SRW_COVER,squadwddest,1.,true);
			squadcrfor=3;squadcrcheck=level.time+TICRATE;squadcrend=level.time+SquadRunTics(squadwdlen)*2+TICRATE*2;
			squadcover=squadwddest;squadhascover=true;
			return true;
		}
		if(SquadFindCover(th)&&SquadRunTics(level.Vec2Diff(pos.xy,squadcover).length())<=TICRATE*3)return true;
		bool far=squadhascover;vector2 fc=squadcover; //straight spot past 3 s: kept as before if no route turns up
		if(SquadCrStart(th,max(speed*0.29,1.)*TICRATE*3,1))return true;
		squadhascover=far;squadcover=fc;
		return false;
	}
	//no cover to fall back to: a spot 3-6 m straight back from the threat (or up to 60 degrees off), walkable steps only
	bool SquadFbBackSpot(actor th){
		vector2 away=level.Vec2Diff(th.pos.xy,pos.xy);
		if(away==(0,0))return false;
		double a0=VectorAngle(away.x,away.y),step=radius*1.99;
		vector3 p0=pos;double mdoh=maxdropoffheight;maxdropoffheight=maxstepheight;
		bool got=false;
		static const double OFF[]={0,30,-30,60,-60,90,-90};
		for(int i=0;i<7&&!got;i++){
			vector2 dir=angletovector(a0+OFF[i],1),p=p0.xy;double d;
			for(d=step;d<=6*HDCONST_ONEMETRE;d+=step){
				vector2 np=p0.xy+dir*d;
				setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)));
				if(!SquadStepOk(np))break;
				p=np;
			}
			if(level.Vec2Diff(p0.xy,p).length()>=3*HDCONST_ONEMETRE&&!SquadSpotBad((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)))){squadfbspot=p;got=true;}
		}
		setxyz(p0);maxdropoffheight=mdoh;
		return got;
	}
	override void SquadFbWant(){squadfbwantat=squaddeathat=level.time;}
	//shaken/broken tell (sqai_mryell): a yell now and then, only while you can see it or right after a teammate dies in its view (never gives away an ambush)
	int squadyellat,squaddeathat;
	void SquadMoodYell(){
		if(sqai_mryell<=0||level.time<squadyellat||squadselfish||SquadZed()||health<1||SquadMood()<2)return;
		squadyellat=level.time+TICRATE;
		bool death=level.time-squaddeathat<TICRATE*2;
		if(!death&&!SquadPlayerSeesMe())return;
		if(!SquadAI.Roll(death?5:sqai_mryell))return;
		A_Vocalize(seesound);
		squadyellat=level.time+SquadAI.Secs(4,8);
	}
	bool SquadFbOk(){return sqai_mrfb&&SquadMood()>1&&!squadselfish&&!SquadZed()&&health>0&&target&&SquadFoe(target)&&target.health>0&&!squadzerkend&&!SquadLadBusy()&&!squadgapfly;}
	bool SquadFbStart(actor th,int why,bool stim=false){
		if(!SquadFbOk())return false;
		if(!th)th=target;
		double r=sqai_mrfbrange*HDCONST_ONEMETRE,far=sqai_mrfbfar*HDCONST_ONEMETRE;
		squadfbopen=false;squadfbwlen=0;
		SquadRwEnd(SRW_FALLBACK);
		if(SquadWireDoorPick(th,true)){ //through a door, shut it, wire its far side (marinewire.zs), still facing you
			squadfbspot=squadwddest;squadfbwlen=squadwdlen;
			SquadRwGo(SRW_FALLBACK,squadfbspot,sqai_mrfbspeed*0.6,false,0);
		}
		else if(SquadFindCover(th,r,false,null,far,true)||SquadFindCover(th,r,false,null,far))squadfbspot=squadcover;
		else if(SquadFbRoute(th,far)){ //round corners: walks the route (searched over the next tics), still facing you
			SquadRwGo(SRW_FALLBACK,squadfbspot,sqai_mrfbspeed*0.6,false,0); //0.6 x run speed: walking back; idle 0: keeps walking it back through its shots (HD's missile states don't call the chase)
		}
		else if(SquadFbBackSpot(th))squadfbopen=true; //no cover: backs off in the open, still facing you
		else return false;
		squadfb=why;squadfbstim=stim;squadfbend=0;
		squadfbgive=level.time+(squadfbwlen>0?int(SquadRunTics(squadfbwlen)*3/(sqai_mrfbspeed*0.6))+TICRATE*3:SquadRunTics(level.Vec2Diff(pos.xy,squadfbspot).length())*3+TICRATE*2);
		SquadDropPlans(DRP_FALLBACK,"falls back");
		SquadSmokeFlee(th); //may toss smoke behind it (marinesmoke.zs)
		return true;
	}
	void SquadFbStop(int how){
		bool stim=squadfbstim&&how<4;
		squadfb=0;squadfbstim=false;squadfbend=how;squadfbnext=level.time+int(sqai_mrfbcool*TICRATE);
		SquadRwEnd(SRW_FALLBACK);
		if(stim)SquadWndStim(); //wounded: stims at the end of the walk
	}
	bool SquadFallBack(statelabel missilestate,int flags,double speedmult){
		if(!squadfb){
			int why=squadfbwantat&&level.time-squadfbwantat<TICRATE*3?3:0; //3 s: a burst under way finishes first
			squadfbwantat=0;
			if(level.time<squadfbnext||squadwndstate||squadfl||squadrushtil||squadhelp||!SquadFbOk())return false;
			if(!why&&checksight(target)&&distance3d(target)<=sqai_mrfbnear*HDCONST_ONEMETRE)why=2;
			if(!why)return false;
			squadfbnext=level.time+TICRATE*2; //one roll per 2 s
			if(!SquadAI.Roll(SquadMoodV(0,"sqai_mrfb"))||!SquadFbStart(target,why))return false;
		}
		if(squadwndstate||squadzerkend||health<1||!target||target.health<1||SquadLadBusy()&&!SquadRtBusy()){SquadFbStop(4);return false;} //its own route's ladder: goes on
		if(level.time>=squadfbgive){SquadFbStop(3);return false;}
		int r;
		if(squadfbwlen>0){ //route: the walker moves it, HD's chase may shoot, faces you
			r=SquadRwStep(SRW_FALLBACK,squadfbspot); //the walker moves it only while this keeps running
			if(r==3)r=SquadRwAgain()?1:0; //left alone over a second: a fresh route from here
			if(r<=0)r=0; //gave up, or another behaviour took the walk: blocked
			else if(r!=2){
				state before=curstate;
				super.A_HDChase("squadnomelee",missilestate,flags|CHF_DONTMOVE,speedmult);
				squadwndknown=lasttargetpos;
				SquadHoldPose(before);
				r=1;
			}
		}else r=SquadTcMove(squadfbspot,missilestate,flags,speedmult*sqai_mrfbspeed); //facing you, HD's chase may shoot
		SquadReanchor(); //leash: its spot moves with it
		if(r==2){
			vector2 at=squadfbwlen>0?pos.xy:squadfbspot; //route walks end within a metre or so of the spot
			SquadFbStop(1);
			if(!squadwndstate&&!squadfbopen){ //fights from this cover (peeks and all)
				squadtc=2;squadtcspot=at;squadtcknew=level.time;squadtcnext=level.time+SquadAI.Secs(sqai_peek0,sqai_peek1);
				squadtcforget=SquadCoverHold();
			}
			return true;
		}
		if(r==0){SquadFbStop(2);return false;}
		return true;
	}
	//Regroup (shaken/broken morale, sqai_mrrg*): no teammate within sqai_mrrgnear m and you out of its sight for 3 s: walks to a
	//teammate until within sqai_mrrgnear/2 m, so you meet them in 2s and 3s. Stops on seeing you.
	//With the route map: only teammates it knows of (seen within sqai_mrrgseen s, or within sqai_mrrgshout m through walls, plus
	//theirs passed along sqai_mrrgsteps steps), at most sqai_mrrgfar m of walking, not one that is regrouping itself, a group of 2+ first.
	//Before the route map is ready: the nearest teammate in view within sqai_mrrgfar m, straight walk.
	int squadrg; //1 walking to a teammate in view, 2 looking for routes, 3 walking a route to a teammate
	HDMobBase squadrgmate;int squadrggive,squadrgnext,squadrgcheck,squadrgstuck;vector2 squadrgfrom;
	transient array<HDMobBase> squadrgcand;transient array<SquadRoute> squadrgask; //not saved: a load mid-search starts over
	override bool SquadRegrouping(){return squadrg>0;}
	override bool SquadRouteBack(){return squadfb||squadrg==3||super.SquadRouteBack();}
	void SquadRgStop(int wait=10){
		squadrg=0;squadrgnext=level.time+TICRATE*wait;
		SquadRwEnd(SRW_REGROUP);
		for(int i=0;i<squadrgask.size();i++)if(squadrgask[i])squadrgask[i].cancel=true;
		squadrgask.clear();squadrgcand.clear();
	}
	//teammates who knows of first-hand: seen lately, or within shouting range (through walls, same walkable area)
	void SquadRgDirect(HDMobBase who,array<HDMobBase> got,SquadRouteHandler h){
		int seen=int(sqai_mrrgseen*TICRATE);
		for(int i=0;i<who.squadknow.size();i++)if(who.squadknow[i]&&level.time-who.squadknowat[i]<=seen)got.push(who.squadknow[i]);
		double sr=sqai_mrrgshout*HDCONST_ONEMETRE;if(sr<=0)return;
		int wp=h.Near(who.pos.xy);if(wp<0)return;
		let it=BlockThingsIterator.Create(who,sr);
		while(it.next()){
			let m=HDMobBase(it.thing);
			if(!m||m==who||m.bfriendly!=bfriendly||!m.SquadTeammate()||who.distance3d(m)>sr)continue;
			int mp=h.Near(m.pos.xy);if(mp>=0&&h.pgrp[mp]==h.pgrp[wp])got.push(m);
		}
	}
	//known teammates (first-hand + passed along), nearest up to 4 asked for routes
	bool SquadRgPlan(SquadRouteHandler h){
		array<HDMobBase> known,front,next,got;front.push(self);
		for(int s=0;s<=sqai_mrrgsteps&&front.size()&&known.size()<64;s++){
			next.clear();
			for(int f=0;f<front.size();f++){
				got.clear();SquadRgDirect(front[f],got,h);
				for(int g=0;g<got.size();g++){let m=got[g];if(m!=self&&known.find(m)==known.size()){known.push(m);next.push(m);}}
			}
			front.move(next);
		}
		double far=sqai_mrrgfar*HDCONST_ONEMETRE;array<double> dd;
		squadrgcand.clear();squadrgask.clear();
		for(int i=0;i<known.size();i++){
			let m=known[i];
			if(!m||m.health<1||!m.SquadTeammate()||m.squadselfish||m.SquadRegrouping())continue;
			double d=distance2d(m);if(d>far)continue; //a route is never shorter than the straight line
			int j=0;while(j<dd.size()&&dd[j]<d)j++;dd.insert(j,d);squadrgcand.insert(j,m);
		}
		while(squadrgcand.size()>4)squadrgcand.pop();
		if(squadrgcand.size())SquadAILog.Mob(self,String.Format("regroup: knows %d teammates, %d in reach to ask",known.size(),squadrgcand.size()));
		for(int i=0;i<squadrgcand.size();i++)squadrgask.push(h.Ask(pos.xy,squadrgcand[i].pos.xy));
		return squadrgcand.size()>0;
	}
	static double SquadRouteLen(SquadRoute r){double l=0;vector2 p=r.from;for(int i=0;i<r.wx.size();i++){vector2 q=(r.wx[i],r.wy[i]);l+=(q-p).length();p=q;}return l;}
	//all routes back: a teammate in a group first, then the shortest walk; -1 still searching, 0 none in reach, 1 walking
	int SquadRgPick(){
		for(int i=0;i<squadrgask.size();i++)if(squadrgask[i].state<2)return -1;
		double far=sqai_mrrgfar*HDCONST_ONEMETRE,nr=sqai_mrrgnear*HDCONST_ONEMETRE,bl=0;int bi=-1;bool bg=false;
		for(int i=0;i<squadrgask.size();i++){
			let m=squadrgcand[i];let r=squadrgask[i];
			if(!m||m.health<1||m.SquadRegrouping()||r.state!=2)continue;
			double l=SquadRouteLen(r);if(l>far)continue;
			bool g=m.SquadMateNear(nr,self);
			if(bi<0||g&&!bg||g==bg&&l<bl){bi=i;bl=l;bg=g;}
		}
		if(bi<0)return 0;
		squadrgmate=squadrgcand[bi];
		SquadAILog.Mob(self,String.Format("regroup: walks %.0f m to a %s (%.0f m straight)",bl/HDCONST_ONEMETRE,bg?"group":"lone teammate",distance2d(squadrgmate)/HDCONST_ONEMETRE));
		squadrgask.clear();squadrgcand.clear();
		squadrg=3;squadrggive=level.time+SquadRunTics(bl)*3+TICRATE*3;squadrgcheck=level.time+TICRATE*2;
		SquadRwGo(SRW_REGROUP,squadrgmate.pos.xy);
		return 1;
	}
	bool SquadRegroup(int flags,double speedmult){
		if(!squadrg){
			if(level.time<squadrgnext||!sqai_mrrg||SquadMood()<2||squadselfish||SquadZed()||health<1||squadwndstate||squadfl||squadfb||squadrushtil||squadhelp||(squadtc&&squadtc!=2)||SquadHolding()||SquadLadBusy())return false; //waiting at cover counts as idle
			squadrgnext=level.time+TICRATE*2;
			if(!target||checksight(target)||SquadAgo(squadwndsaw)<TICRATE*3)return false;
			double nr=sqai_mrrgnear*HDCONST_ONEMETRE;
			if(SquadMateNear(nr))return false;
			let h=SquadRouteHandler.Get();
			if(h&&h.done&&h.Near(pos.xy)>=0){ //route map ready: searches run over the next tics while it carries on
				if(SquadRgPlan(h)){squadrg=2;squadrggive=level.time+TICRATE*5;}
				return false;
			}
			double best=sqai_mrrgfar*HDCONST_ONEMETRE;squadrgmate=null;
			let it=BlockThingsIterator.Create(self,best);
			while(it.next()){
				let m=HDMobBase(it.thing);
				if(!m||m==self||m.bfriendly!=bfriendly||!m.SquadTeammate()||m.squadselfish||m.SquadRegrouping())continue;
				double d=distance3d(m);
				if(d<best&&abs(m.pos.z-pos.z)<2*HDCONST_ONEMETRE&&checksight(m)){best=d;squadrgmate=m;} //in view: a straight walk gets there
			}
			if(!squadrgmate)return false;
			squadrg=1;squadrggive=level.time+SquadRunTics(best)*3+TICRATE*3;squadrgcheck=level.time+TICRATE;squadrgfrom=pos.xy;squadrgstuck=0;squadtc=0;
		}
		if(squadrg==2){
			if(!squadrgask.size()||level.time>=squadrggive||squadwndstate||(target&&checksight(target))){SquadRgStop(squadrgask.size()?10:2);return false;}
			int got=SquadRgPick();
			if(got<0)return false;
			if(!got){SquadRgStop();return false;}
			squadtc=0;
		}
		if(!squadrgmate||squadrgmate.health<1||level.time>=squadrggive||squadwndstate||(target&&checksight(target))){SquadRgStop();return false;}
		if(distance3d(squadrgmate)<=sqai_mrrgnear*HDCONST_ONEMETRE*0.5){SquadRgStop();return false;}
		if(squadrg==3){
			int r=SquadRwStep(SRW_REGROUP,squadrgmate.pos.xy); //the walker moves it only while this keeps running
			if(r<=0){SquadRgStop();return false;}
			if(r>=3||r==2&&level.time>=squadrgcheck){squadrgcheck=level.time+TICRATE*2;SquadRwGo(SRW_REGROUP,squadrgmate.pos.xy);} //left alone over a second, teammate moved 3 m+ off the route's end, or got there first (looked at every 2 s): route to where it is now
			super.A_HDChase("squadnomelee",null,flags|CHF_DONTMOVE,speedmult); //walk frames, no shooting
			squadwndknown=lasttargetpos;
			SquadReanchor();
			return true;
		}
		int r=SquadTcMove(squadrgmate.pos.xy,null,flags,speedmult,true); //walk frames, facing where it goes
		SquadReanchor();
		if(level.time>=squadrgcheck){ //under 0.3 m in a second: stuck on something
			if(level.Vec2Diff(squadrgfrom,pos.xy).length()<0.3*HDCONST_ONEMETRE){if(++squadrgstuck>=3)r=-1;}else squadrgstuck=0;
			squadrgcheck=level.time+TICRATE;squadrgfrom=pos.xy;
		}
		if(r==-1){SquadRgStop();return false;} //stuck 3 s: gives up
		if(r==0||squadrgstuck){ //blocked: veer 45 then 90 degrees around it (as the walk to a downed teammate)
			vector2 to=level.Vec2Diff(pos.xy,squadrgmate.pos.xy).unit();
			for(int i=1;i<5;i++){
				vector2 dir=RotateVector(to,((i+1)/2)*(i%2?45.:-45.));
				if(checkmove(pos.xy+dir*radius*2,PCM_DROPOFF)){vel.xy=dir*max(vel.xy.length(),speed*0.3);A_FaceMovementDirection(0,20,20);break;}
			}
		}
		return true;
	}
	//Covering fire: a teammate that reloads, heals or flees gets one marine (within sqai_cfrange m, after the player but not seeing
	//him, a clear gun line to his last known spot) standing and shooting bursts at that spot till it's done + 1 s.
	actor squadcfby,squadcfby2; int squadcfbyat,squadcfby2at; //needy side: who covers it (shaken/broken: up to 2); the claim lapses then (level.time)
	HDMobBase squadcffor; int squadcfend,squadcflook,squadcfshot; //covering side
	override bool SquadTeammate(){return health>0&&!SquadZed();}
	override bool SquadWireBusy(){return squadnadeat||squadkami||squadgapfly||SquadLadBusy()||squadderpgo||squadfl||squadzerkend||SquadZed()||squadtc==3;} //tripwires (marinewire.zs)
	override bool SquadWireCover(){return squadtc==2;}
	override int SquadWireFrags(){return SquadHas("HDFragGrenadeAmmo");}
	override bool SquadWireTakeFrag(){return SquadTakeRounds("HDFragGrenadeAmmo",1)>0;}
	override int SquadWireGasCans(){return SquadGasOK()?SquadHas("SquadGasGrenadeAmmo"):0;}
	override bool SquadWireTakeGas(){return SquadTakeRounds("SquadGasGrenadeAmmo",1)>0;}
	override bool SquadCanHop(){return SquadGapMax()>0;}
	override bool SquadWireFlying(){return squadgapfly||SquadLadBusy();}
	override void SquadWireLand(){if(!squadgapfly){squadgapfly=new("SquadGapLand");squadgapfly.mob=self;}}
	override void SquadWireMoved(vector2 v){ //stepped clear of a frag it knows: the spot it holds moves with it
		if(squadtc==2||squadtc==1)squadtcspot=v;
		if(squadhascover&&level.Vec2Diff(squadcover,pos.xy).length()<2*HDCONST_ONEMETRE)squadcover=v;
		if(squadfb&&squadfbwlen<=0)squadfbspot=v;
	}
	//saw 2+ teammates killed within sqai_panicwin s of each other: flee from the killer (else its target) like a wounded marine, to cover within 3 s run, else away
	override void SquadPanic(actor src,double chance){
		if(squadblastgo){squadblastgo=0;SquadBlastBegin();return;}
		if(squadbev)return; //an explosion evacuation already owns this marine
		if(health<1||SquadZed()||squadselfish||bNOFEAR||squadwndstate||!SquadAI.Roll(chance))return;
		actor th=src&&src!=self&&src.health>0&&SquadFoe(src)?src:target&&target.health>0&&SquadFoe(target)?target:null;
		if(!th)return;
		if(SquadFbOk()){SquadFbStart(th,4);return;} //shaken/broken: falls back to cover shooting, no flight
		squadpanicrun=true;
		if(!SquadFleeCover(th))squadhascover=false; //none within 3 s (straight or round corners): runs straight away
		squadwndfrom=th;squadpanicrun=true;squadwndstate=1;squadwndquiet=squadwnddanger=false;squadwndrun=level.time;squadwndfar=0;squadwndtil=level.time+SquadAI.Secs(sqai_wndfleet0,sqai_wndfleet1);squadwndseen=level.time;squadcovert=0;SquadWndProgReset(th);
		SquadDropPlans(DRP_FLEE,"panics");
		SquadSmokeFlee(th); //may toss smoke behind it (marinesmoke.zs)
	}
	//at least sqai_wndbraven live marines on its side within sqai_wndbraver m
	bool SquadBrave(){
		if(sqai_wndbraver<=0)return false;
		double r=sqai_wndbraver*HDCONST_ONEMETRE;int n=0;
		let it=BlockThingsIterator.Create(self,r);
		while(it.next()){
			let m=HDMobBase(it.thing);
			if(!m||m==self||m.bfriendly!=bfriendly||!m.SquadTeammate()||distance3d(m)>r)continue;
			n++;if(n>=sqai_wndbraven)return true;
		}
		return false;
	}
	//may it get on a ladder now (marinegap.zs): 1 no player has it on screen (allies always), 2 a teammate gives it covering fire, 0 wait
	override int SquadLadCover(){
		if(bfriendly||!SquadPlayerWatches())return 1;
		return squadcfby&&squadcfby.health>0&&level.time<squadcfbyat||squadcfby2&&squadcfby2.health>0&&level.time<squadcfby2at?2:0;
	}
	override bool SquadNeedsCover(actor by){
		if(squadselfish||health<1||SquadZed())return false;
		bool need=squadwndstate||squadhelp||squadfb||squadfpon==1||SquadLadWaiting()||InStateSequence(curstate,ResolveState("squadreloadrun")); //waiting to get on a ladder (marinegap.zs)
		if(!need)need=SquadInReload(16); //reload + chamber states
		if(!need)return false;
		if(squadcfby==by||!squadcfby||squadcfby.health<1||level.time>=squadcfbyat){squadcfby=by;squadcfbyat=level.time+TICRATE;return true;}
		if(SquadMoodV(1,"sqai_mrcfn")<2)return false;
		if(squadcfby2==by||!squadcfby2||squadcfby2.health<1||level.time>=squadcfby2at){squadcfby2=by;squadcfby2at=level.time+TICRATE;return true;}
		return false;
	}
	//hose stops for a teammate in the line (it skips HD's friendly check and the sidestep) and while running to cover or peeking (one burst, then back)
	override bool SquadHoseStop(){return squadtc==1||squadtc==3||(target&&SquadLineFrom(pos+SquadGunPos(),target.pos+(0,0,target.height*0.6),target,0.5*HDCONST_ONEMETRE)!=0);} //teammate or wall in the line
	bool SquadCfLine(){return !SquadLineFrom(pos+SquadGunPos(),lasttargetpos+(0,0,lasttargetheight*0.67),target);} //not into a wall or a teammate
	bool SquadCoverFire(statelabel missilestate,int flags,double speedmult){
		if(sqai_cfrange<=0||SquadHides()||squadtc==1||squadtc==3||squadfl||squadrushtil||!SquadFoe(target)||target.health<1||SquadZed()||checksight(target)||!SquadCfLine()){squadcffor=null;return false;}
		if(level.time>=squadcflook){
			squadcflook=level.time+10;
			double r=max(sqai_cfrange*SquadAdapt.X(SquadAdapt.SA_CLEAN,sqai_adcfrange1,sqai_adcfrange2,sqai_adcfrange),SquadMoodV(0,"sqai_mrcf"))*HDCONST_ONEMETRE;
			if(squadcffor&&squadcffor.target==target&&distance3d(squadcffor)<=r&&squadcffor.SquadNeedsCover(self))squadcfend=level.time+TICRATE;
			else{
				squadcffor=null;
				let it=BlockThingsIterator.Create(self,r);
				while(it.next()){
					let m=HDMobBase(it.thing);
					if(!m||m==self||m.target!=target||m.health<1||distance3d(m)>r||!m.SquadNeedsCover(self))continue;
					squadcffor=m;squadcfend=level.time+TICRATE;
					break;
				}
			}
		}
		if(level.time>=squadcfend)return false;
		state before=curstate;
		super.A_HDChase("squadnomelee",null,flags|CHF_DONTMOVE,speedmult);
		squadwndknown=lasttargetpos;
		if(curstate!=before)return true; //pain, reload etc.
		SquadHoldPose(before);
		if(level.time>=squadcfshot){ //HD's shot at lasttargetpos, minus its aim step (up to 0.9 s a shot for a spot it can't see)
			squadcfshot=level.time+int(SquadAI.Secs(sqai_cfgap0,sqai_cfgap1)*SquadAdapt.X(SquadAdapt.SA_CLEAN,sqai_adcfgap1,sqai_adcfgap2,sqai_adcfgap));
			A_FaceLastTargetPos(180,gunheight,lasttargetheight*0.7);
			A_ThrowOffAim(3); //spray round the spot
			SquadBlindShot(missilestate);
		}
		return true;
	}
	//Firing positions (sqai_fp): the player it knows of has stayed put sqai_fpafter s where it can't walk to (no walking route, or one over
	//sqai_fpfar m longer than the straight line; ladders and jumps not counted; it leaves cover for it, not while running to cover or peeking) = it looks within sqai_fpwalk m of walking (route map) for a spot with a clear gun line to
	//their body there or (no ladder/jump way either) to a point of their body it saw near that spot, walks there and fights from it: HD's shots when it sees
	//them, bursts at that point when not, gives up after sqai_fphold s without a sight of them. Instead of crowding the foot of the ledge.
	//Spots within sqai_fpmaxt s of running; none within sqai_fpstagger s of a teammate near setting out for one (it gets covering fire); high morale: only by a
	//walk out of their view first (sqai_fphide), shaken/broken only by one (sqai_mrfphide), high morale takes the best spot. At cover: only after no shot at them for sqai_fpcover s (per morale sqai_mrfpcover0/2/3, 0 = never);
	//shaken/broken meanwhile burst from cover at where they showed (sqai_mrfpburst).
	vector3 squadfppt; //the point it aims at (squadfpon, squadfpspot: HDMobBase, teammates read them)
	double squadfplen; //walk there (map units)
	int squadfpnext,squadfpgive,squadfpshot,squadfprec,squadfpclear; //next search, give up then, next burst, next body point check, last tic with a clear shot while seen at the spot
	int squadfpok,squadfpokchk,squadfpway,squadfpwayat,squadfpcb,squadfpmw; //last tic it had a clear shot at them (seen), next check; SquadFpFar result, next; next cover burst; a teammate's stagger ends then
	array<double> squadfpx,squadfpy,squadfpz;array<int> squadfpt; //body points of its target it saw (world spots), when
	//while it sees its target: which of 7 points on their body (head, chest, hips, 4 upper corners) its gun has a clear line to, kept 60 s
	void SquadFpRecord(){
		if(level.time<squadfprec||!target||!target.player||!checksight(target))return;
		squadfprec=level.time+6;
		vector3 g=pos+SquadGunPos();double r=target.radius*0.7,h=target.height;
		for(int i=0;i<7;i++){
			vector2 o=(0,0);if(i>=3)o=(i&1?r:-r,i<5?r:-r);
			vector3 p=target.pos+(o,h*(i==0?0.9:i==1?0.6:i==2?0.3:0.85));
			if(!SquadLineFrom(g,p,target))SquadFpKeep(p);
		}
	}
	void SquadFpKeep(vector3 p){
		int n=squadfpx.size(),old=0;
		for(int i=0;i<n;i++){
			if(level.Vec3Diff((squadfpx[i],squadfpy[i],squadfpz[i]),p).length()<8){squadfpt[i]=level.time;return;}
			if(squadfpt[i]<squadfpt[old])old=i;
		}
		if(n<16){squadfpx.push(p.x);squadfpy.push(p.y);squadfpz.push(p.z);squadfpt.push(level.time);return;}
		squadfpx[old]=p.x;squadfpy[old]=p.y;squadfpz[old]=p.z;squadfpt[old]=level.time;
	}
	//0 a walking route to its target at most sqai_fpfar m longer than the straight line, 1 none but a way with ladders/jumps (route map links), 2 no way at all (off the map too)
	int SquadFpFar(){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return 0;
		int g=h.Near(target.pos.xy);
		if(g<0)return 2;
		if(h.WalkLen(pos.xy,g,distance2d(target)+sqai_fpfar*HDCONST_ONEMETRE)>=0)return 0; //walk to them at most sqai_fpfar m longer than the straight line
		int gm=h.Near(pos.xy);
		return gm>=0&&sqai_rtjump&&SquadRtJumps()&&h.SameWay(g,gm,true)?1:2;
	}
	//aim points: their chest where they camp (HD's aim point; it knows they stay there, as for camping frags), then (shown: no way up
	//by ladder or jump either) body points it saw near that spot, newest first (6 at most), so it covers where they showed;
	//its own spot first, then route map spots in walking order (40 checked, once for each kind of point), none within 1.5 m of a teammate or a teammate's firing spot
	bool SquadFpFind(bool chest,bool shown,bool hidden){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return false;
		double m=HDCONST_ONEMETRE,rad=sqai_camprad*m;
		array<double> ax,ay,az;int ng=0;
		ax.push(target.pos.x);ay.push(target.pos.y);az.push(target.pos.z+target.height*0.67);ng++; //where HD's shot aims (A_LeadTarget): a line only to their head = no shot
		array<int> used;
		for(int k=0;shown&&k<6;k++){
			int b=-1;
			for(int i=0;i<squadfpx.size();i++){
				if(used.Find(i)<used.size()||level.time-squadfpt[i]>TICRATE*60)continue;
				vector3 p=(squadfpx[i],squadfpy[i],squadfpz[i]);
				if(level.Vec2Diff(p.xy,squadcampspot.xy).length()>rad||abs(p.z-squadcampspot.z)>target.height*1.5)continue;
				if(b<0||squadfpt[i]>squadfpt[b])b=i;
			}
			if(b<0)break;
			used.push(b);ax.push(squadfpx[b]);ay.push(squadfpy[b]);az.push(squadfpz[b]);
		}
		if(!ax.size())return false;
		vector3 g=pos+SquadGunPos();
		array<int> ps;array<double> ds;
		if(h.Reach(pos.xy,sqai_fpwalk*m,ps,ds)<0)return false;
		array<double> matex,matey;bool mw=false;
		let it=BlockThingsIterator.Create(self,sqai_fpwalk*m+2*m);
		while(it.next()){
			let mt=HDMobBase(it.thing);
			if(!mt||mt==self||mt.health<1||mt.bfriendly!=bfriendly||!mt.SquadTeammate())continue;
			matex.push(mt.pos.x);matey.push(mt.pos.y);
			if(mt.squadfpon==1&&level.time<mt.squadfpgo+sqai_fpstagger*TICRATE){mw=true;squadfpmw=max(squadfpmw,mt.squadfpgo+int(sqai_fpstagger*TICRATE));} //a teammate set out less than sqai_fpstagger s ago: it goes after (they trickle out, never as a group)
			if(mt.squadfpon){matex.push(mt.squadfpspot.x);matey.push(mt.squadfpspot.y);}
		}
		vector3 gp=SquadGunPos();double gy=gp.z;
		//darkness: a darker spot counts as a shorter walk to it. fpp/fpscore = best spot yet; walk on only while a darker one could still beat it.
		double fpct=sqai_dark?clamp(sqai_darkcover,0,80):0,fmin=1.-fpct/100.;
		for(int pass=chest?0:1;pass<(shown?2:1);pass++){ //first a line to their chest (own spot, then the walk), then to where they showed
			for(int k=pass?ng:0;k<(pass?ax.size():ng);k++){vector3 to=(ax[k],ay[k],az[k]);if(SquadFpLine(g,to)&&!SquadCrushSpot(pos.xy)){squadfpspot=pos.xy;squadfppt=to;squadfplen=0;return true;}}
			int fpp=-1;double fplen=0,fpscore=0;vector3 fppt=(0,0,0);bool fpgot=false;
			for(int i=0,checks=0;!mw&&i<ps.size()&&checks<40;i++){
			vector2 v=(h.px[ps[i]],h.py[ps[i]]);
			if(ds[i]<m)continue;
			if(SquadRunTics(ds[i])>sqai_fpmaxt*TICRATE)break; //walking order: the rest are farther
			if(fpgot&&ds[i]>fpscore/fmin)break; //even a pitch black spot this far could not beat the best one
			bool near=false;for(int k=0;k<matex.size()&&!near;k++)near=level.Vec2Diff(v,(matex[k],matey[k])).length()<1.5*m;
			if(near)continue;
			checks++;
			double z=level.PointInSector(v).floorplane.ZAtPoint(v);
			if(SquadSpotBad((v,z)))continue; //near a tripwire frag it knows (marinewire.zs)
			int hit=-1;
			for(int k=pass?ng:0;k<(pass?ax.size():ng)&&hit<0;k++){vector3 from=(v,z+gy),to=(ax[k],ay[k],az[k]);if(SquadFpLine(from,to))hit=k;}
			if(hit<0)continue;
			bool fits=SquadFitsAt((v,z));
			if(!fits||hidden&&!SquadFpHiddenWay(h,ps[i],v))continue;
			double fps=ds[i];
			if(fpct>0)fps*=SquadDarkHandler.PrefBand(SquadDarkHandler.SpotBand((v,z+height*0.5)),int(fpct));
			if(!fpgot||fps<fpscore){fpgot=true;fpscore=fps;fpp=ps[i];fplen=ds[i];fppt=(ax[hit],ay[hit],az[hit]);}
			}
			if(fpgot){squadfpspot=(h.px[fpp],h.py[fpp]);squadfppt=fppt;squadfplen=fplen;return true;}
		}
		return false;
	}
	//hidden walk (normal morale first, shaken/broken only): the way to patch p (the last Reach) out of your eyes' view, but for its start and the last 3 m
	bool SquadFpHiddenWay(SquadRouteHandler h,int p,vector2 spot){
		vector3 eye=SquadEyeOf(target);
		for(int q=p;q>=0&&h.rpar[q]>=0;q=h.rpar[q]){
			vector2 w=(h.px[q],h.py[q]);
			if(level.Vec2Diff(w,spot).length()<3*HDCONST_ONEMETRE)continue;
			if(SquadPointSeen(eye,(w,level.PointInSector(w).floorplane.ZAtPoint(w)+height*0.85)))return false;
		}
		return true;
	}
	//shaken/broken at cover (sqai_mrfpburst): a burst every sqai_fpgap0-1 s at the newest point of your body it saw at your camping spot, if its gun has a line on it
	bool SquadFpCoverBurst(statelabel missilestate){
		if(level.time<squadfpcb)return false;
		squadfpcb=level.time+SquadAI.Secs(sqai_fpgap0,sqai_fpgap1);
		vector3 g=pos+SquadGunPos();double rad=sqai_camprad*HDCONST_ONEMETRE;int b=-1;
		for(int i=0;i<squadfpx.size();i++){
			if(level.time-squadfpt[i]>TICRATE*60||b>=0&&squadfpt[i]<=squadfpt[b])continue;
			vector3 p=(squadfpx[i],squadfpy[i],squadfpz[i]);
			if(level.Vec2Diff(p.xy,squadcampspot.xy).length()>rad||!SquadFpLine(g,p))continue;
			b=i;
		}
		if(b<0)return false;
		vector3 pt=(squadfpx[b],squadfpy[b],squadfpz[b]);
		lasttargetpos=pt-(0,0,lasttargetheight*0.67);
		A_FaceLastTargetPos(180,gunheight,lasttargetheight*0.67);
		A_ThrowOffAim(2);
		SquadBlindShot(missilestate);
		return true;
	}
	//clear gun line to an aim point with HD's TryShoot margin (4 map units each way)
	bool SquadFpLine(vector3 from,vector3 to){return !SquadLineFrom(from,to,target,4)&&!SquadLineFrom(from,to-(0,0,4),target)&&!SquadLineFrom(from,to+(0,0,4),target);}
	bool SquadFpChest(){return SquadFpLine(pos+SquadGunPos(),target.pos+(0,0,target.height*0.67));} //gun line on its target's chest from here
	void SquadFpStop(int why){
		if(squadfpon){SquadRwEnd(SRW_FIREPOS);SquadAILog.Mob(self,String.Format("firing position: ends (%s)",why==1?"you left that spot":why==2?"couldn't walk there":why==3?"no sight of you":why==4?"line to you blocked":why==5?"no clear shot at you":why==6?"alone, hides":why==7?"wounded":why==8?"rushes you":why==9?"flanks":why==11?"pinned down by your fire":"other plan"));}
		squadfpon=0;
	}
	bool SquadFirePos(statelabel missilestate,int flags,double speedmult){
		if(SquadOnBarrel())return false; //shooting a barrel by you: its spot stays for after
		if(SquadFoe(target))SquadFpRecord();
		int why=!sqai_fp||!missilestate||squadselfish||SquadZed()||!SquadFoe(target)||target.health<1?10:squadlone?6:squadsupon?11:squadwndstate?7:squadrushtil?8:squadfl?9:0;
		if(why){SquadFpStop(why);return false;}
		SquadCampTrack();
		double m=HDCONST_ONEMETRE;int hold=int(sqai_fphold*TICRATE);
		bool seen=checksight(target);
		if(seen&&level.time>=squadfpokchk){squadfpokchk=level.time+4;if(SquadFpChest())squadfpok=level.time;}
		if(!squadfpon){
			if(seen||squadtc==1||squadtc==3||!squadnadeknew||level.time-squadcampsince<sqai_fpafter*TICRATE)return false;
			if(level.time>=squadfpwayat){squadfpwayat=level.time+TICRATE*2;squadfpway=SquadFpFar();}
			if(!squadfpway)return false;
			int b=SquadMood();
			if(squadtc==2){ //at cover: leaves it only after no shot at you (seen with a clear line, or fired) for its morale's wait; 0 = never
				double w=SquadMoodV(sqai_fpcover,"sqai_mrfpcover");
				if(w<=0||level.time-max(squadfpok,squadtacfired)<w*TICRATE)return b>=2&&sqai_mrfpburst&&SquadFpCoverBurst(missilestate);
			}
			if(level.time<squadfpnext)return false;
			squadfpnext=level.time+TICRATE*2;
			bool hid=b>=2&&sqai_mrfphide||b==1&&sqai_fphide; //shaken/broken: a walk out of your view only; normal: that first, else an open one; high: the best spot
			bool sh=squadfpway==2,open=!(b>=2&&sqai_mrfphide); //your chest before where you showed, a hidden walk before an open one
			squadfpmw=0;
			if(!(hid&&SquadFpFind(true,false,true)||open&&SquadFpFind(true,false,false)||sh&&hid&&SquadFpFind(false,true,true)||sh&&open&&SquadFpFind(false,true,false))){if(squadfpmw>level.time)squadfpnext=squadfpmw;return false;}
			squadtc=0; //leaves its cover (the foot of your ledge hides it from you, but it can't hit you from there either)
			squadfpclear=level.time;squadfpshot=level.time+SquadAI.Secs(sqai_fpgap0,sqai_fpgap1);
			if(squadfplen<m){squadfpon=2;squadfpgive=level.time+hold;}
			else{SquadRwGo(SRW_FIREPOS,squadfpspot,1.,true);squadfpon=1;squadfpgo=level.time;squadfpgive=level.time+SquadRunTics(squadfplen)*2+TICRATE*2;}
			SquadAILog.Mob(self,String.Format("firing position: can't reach you, %s",squadfplen<m?"has a line on you from here":String.Format("walks %.0f m to a spot with a line on you",squadfplen/m)));
		}
		if(!seen&&level.Vec2Diff(target.pos.xy,squadfppt.xy).length()>sqai_camprad*m){SquadFpStop(1);squadfpnext=level.time+TICRATE;return false;}
		state before=curstate;
		if(squadfpon==1){
			if(seen&&SquadFpChest()){SquadRwEnd(SRW_FIREPOS);squadfpon=2;squadfpgive=level.time+hold;} //a shot at you on the way: fights from here
			else{
				int r=SquadRwStep(SRW_FIREPOS,squadfpspot);
				if(r==3)r=SquadRwAgain()?1:0; //left alone over a second: a fresh route from here
				if(r==2){squadfpon=2;squadfpgive=level.time+hold;}
				else if(r!=1||level.time>=squadfpgive){SquadFpStop(2);squadfpnext=level.time+TICRATE*3;return false;}
				else{
					super.A_HDChase("squadnomelee",missilestate,flags|CHF_DONTMOVE,speedmult);
					squadwndknown=lasttargetpos;
					SquadHoldPose(before);
					SquadReanchor();
					return true;
				}
			}
		}
		SquadRwEnd(SRW_FIREPOS);
		if(seen){
			squadfpgive=max(squadfpgive,level.time+hold);
			if(SquadFpChest())squadfpclear=level.time;
			else if(level.time-squadfpclear>TICRATE*2){SquadFpStop(5);squadfpnext=level.time+1;return false;} //sees only part of them, HD's shot won't go: a better spot
		}else squadfpclear=level.time;
		if(level.time>=squadfpgive){SquadFpStop(3);squadfpnext=level.time+TICRATE*5;return false;}
		if(SquadCampNade())return true; //frags at your spot first
		super.A_HDChase("squadnomelee",missilestate,flags|CHF_DONTMOVE,speedmult);
		squadwndknown=lasttargetpos;
		SquadReanchor();
		if(curstate!=before)return true; //shooting you, pain, reload
		if(!seen&&level.time>=squadfpshot){
			squadfpshot=level.time+SquadAI.Secs(sqai_fpgap0,sqai_fpgap1);
			if(!SquadFpLine(pos+SquadGunPos(),squadfppt)){SquadFpStop(4);squadfpnext=level.time+1;return false;} //a teammate or a moved body in the way: looks again
			lasttargetpos=squadfppt-(0,0,lasttargetheight*0.67); //HD's aim (A_FaceLastTargetPos, A_LeadTarget): this point
			A_FaceLastTargetPos(180,gunheight,lasttargetheight*0.67);
			A_ThrowOffAim(2);
			SquadBlindShot(missilestate);
			return true;
		}
		if(seen)SquadHoldPose(before);
		else{frame=4;angle+=clamp(deltaangle(angle,VectorAngle(squadfppt.x-pos.x,squadfppt.y-pos.y)),-15,15);}
		return true;
	}
	//Reload run: a reload that starts while the player can see it waits; it runs to the nearest spot within sqai_reloadcover m
	//the player's eyes can't see (not much nearer the player), then the reload goes on from the same state. No spot = reloads where it is.
	int squadrlskip; //no new reload run before then (level.time)
	int squadrlgive; //give the run up then (level.time)
	state squadrlback; //reload state to go on from
	bool squadrlin; //chase calls inside this reload already checked
	bool SquadReloadDuck(){
		if(squadselfish&&!SquadLoner()||sqai_reloadcover<=0||level.time<squadrlskip||squadraised||health<1||squadwndstate||!SquadFoe(target)||target.health<1||!SquadPlayerSeesMe())return false;
		squadrlskip=level.time+TICRATE*2;
		double rr=max(sqai_reloadcover,SquadMoodV(0,"sqai_mrrl"))*HDCONST_ONEMETRE;
		SquadCrStop();
		if(!SquadFindCover(null,rr)&&!SquadCrStart(target,rr,2))return false; //round corners: within the same reach, in walking
		squadrlback=curstate;
		squadrlgive=SquadRwOf(SRW_COVER)?squadcrend:level.time+SquadRunTics(level.Vec2Diff(pos.xy,squadcover).length())*2+TICRATE;
		setstatelabel("squadreloadrun");
		return true;
	}
	//in one of the first n SQUADNOKICK states, or the sniper's rifle reload (not in that list: its order and length are counted on)
	bool SquadInReload(int n){
		for(int i=0;i<n;i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return true;
		return InStateSequence(curstate,ResolveState("reloadboss"));
	}
	//top of every marine's A_HDChase: the first chase call of a reload (HD's reload states start with a plain chase call, before any ammo moves)
	bool SquadReloadChase(){
		if(target&&checksight(target))squadtacsaw=level.time; //tactical reload: last tic it saw its target (top of every chase)
		if(SquadInReload(13)){ //reload .. reloadbfg
			if(squadrlin)return false;
			squadrlin=true;
			return !SquadExecSafe()&&SquadReloadDuck(); //you are down and it feels safe: reloads where it stands
		}
		squadrlin=false;
		return false;
	}
	void SquadReloadRunStep(){
		if(target&&target.health>0&&level.time<squadrlgive&&(SquadRwOf(SRW_COVER)?SquadCrStep(0,1.,null):SquadRunTo(0,1.,null))==1)return;
		SquadCrStop();
		squadrlskip=level.time+TICRATE; //the resumed state may check again
		if(squadrlback)setstate(squadrlback);else setstatelabel("see");
	}
	//Tactical reload: in a quiet moment (its target unseen sqai_tacunseen s, it hasn't fired for sqai_tacquiet s,
	//the player hasn't shot at it or hurt it for sqai_tacshot s, the player farther than sqai_tacnear m, no threat, rush or flank)
	//a gun under sqai_tacfull tenths full gets its fullest pocket mag if that holds more; the part-used one goes in a pocket.
	//ZM66/SMG/pistol (operators), Thunder battery, shotgun marine ZM66. Shell guns, rockets, Vulcanette: no.
	//Shot while firing (sqai_wild): the flinch keeps the trigger down. Instead of the pain frames the marine fires on for
	//sqai_wild0-1 s, gun and body swinging at a steady rate in one random direction (up, down, sideways or between) up to
	//sqai_wildarc degrees, the sprite turned with every shot; no checks for teammates. "Firing" = shot in the last 10 tics.
	//Hit again mid-spray = the same swing goes on (only while still spraying: a spray cut short by a fall never resumes). Gun kinds + ammo: SquadWildShot (operator.zs, shotgunmarine.zs, vulcmarine.zs).
	int squadwild0,squadwildend,squadwildnext,squadwildlast;double squadwilda,squadwildp,squadwildda,squadwilddp;
	override bool SquadWildPain(){
		if(squadpnshoved)return false; //shoved aside by a charge (painlord.zs), not shot
		if(health<1||squadzerkend)return false;
		if(squadwildend>level.time&&level.time-squadwildlast<=1)return true; //hit mid-spray: the same swing goes on
		squadwildend=0; //knocked out of a spray (falldown, death throes...): an old swing never resumes
		if(sqai_wild<=0||level.time-squadtacfired>10||SquadWildShot(true)<1||!SquadAI.Roll(sqai_wild))return false;
		int d=max(4,SquadAI.Secs(sqai_wild0,sqai_wild1));
		double dir=frandom(0,360),arc=sqai_wildarc*frandom(0.6,1.);
		squadwild0=level.time;squadwildend=level.time+d;squadwildnext=level.time;
		squadwilda=angle+frandom(-3,3);squadwildp=pitch+frandom(-2,2); //the hit jolts the aim a little first
		squadwildda=cos(dir)*arc/d;squadwilddp=sin(dir)*arc/d;
		A_Vocalize(painsound);
		SquadAILog.Mob(self,String.Format("shot while firing: fires wildly %.1f s, gun swings %.0f degrees",d/double(TICRATE),arc));
		return true;
	}
	void SquadWildTic(){
		squadwildlast=level.time; //last spray tic: a hit right after it continues the swing
		int t=level.time-squadwild0;
		angle=squadwilda+squadwildda*t+frandom(-0.3,0.3);
		pitch=clamp(squadwildp+squadwilddp*t+frandom(-0.3,0.3),-45,45);
		if(level.time>=squadwildend||health<1){squadwildend=0;setstatelabel("see");return;}
		if(squadwildnext<0||level.time<squadwildnext)return;
		int n=SquadWildShot(false);
		if(n==0){squadwildnext=-1;squadwildend=min(squadwildend,level.time+4);return;} //dry: flinch ends
		if(n<0){squadwildnext=-1;squadwildend=min(squadwildend,level.time+8);} //pump/last shell: one shot only
		else squadwildnext=level.time+n;
		setstatelabel("squadwildf");
	}
	int squadtacsaw,squadtacfired,squadtacshot,squadtaccheck;
	override void SquadShotAt(){squadtacshot=level.time;}
	bool SquadTacReload(){
		if(!sqai_tacreload||level.time<squadtaccheck||squadraised||health<1||threat||!target||squadwndstate||level.time<squadpinfleetil||level.time<squadrushtil||SquadFlanking())return false;
		squadtaccheck=level.time+TICRATE/2;
		if(level.time-squadtacsaw<sqai_tacunseen*TICRATE||level.time-squadtacfired<sqai_tacquiet*TICRATE||level.time-squadtacshot<sqai_tacshot*TICRATE)return false;
		if(target.health>0&&distance3d(target)<sqai_tacnear*HDCONST_ONEMETRE)return false;
		class<HDAmmo> c;int have,full;statelabel st;
		let op=HDOperator(self);let sg=ZombieShotgunner(self);
		if(op){
			if(op.wep<0){c="HD9mMag15";have=op.pistolloaded;full=15;st="reloadmag";}
			else if(op.SquadNoMain())return false;
			else if((op.wep==HDOperator.HDMW_ZM66&&!op.jammed)||op.wep==HDOperator.HDMW_SMG){c=op.SquadMainAmmo();have=op.gunloaded;full=op.gunmax;st="reloadmag";}
			else if(op.wep==HDOperator.HDMW_THUNDER){c="HDBattery";have=op.gunloaded;full=20;st="reloadthunder";}
			else return false;
		}else if(sg&&sg.wep==-1&&!sg.SquadNoMain()){c="HD4mMag";have=sg.gunloaded;full=50;st="reloadzm66";}
		else return false;
		if(have<1||have>=full*sqai_tacfull/10||SquadBestMag(c)<=have||!FindState(st))return false;
		squadtacdone++; //tests
		setstatelabel(st);
		return true;
	}
	int squadtacdone;
	//Flanking: it saw the player within 3 s, a teammate of ours within sqai_flankrange sees them now, nobody near is flanking already:
	//roll every sqai_flankwait s; walk (no shooting, one turn allowed, up to sqai_flankwalk) to the nearest spot 4 m+ from the player, no farther than now,
	//at least sqai_flankangle round from the teammate, with a clear shot. The teammate holds still meanwhile. There, blocked or late = HD's AI.
	//Nobody near sees the player (or it hasn't for 3 s): same walk round its last known spot if it saw/heard them within sqai_flanklast s,
	//the teammate keeps moving in (pincer); seeing them mid-walk ends it.
	//No spot that way: a route walk round through side corridors and other doors (sqai_rtflank, SquadFlankRoute).
	//Pincer (sqai_flankpincer): the nearest free teammate goes too, round the other side (SquadPincerJoin); a third free teammate that
	//sees the player holds still meanwhile, none = nobody holds. Only one of the two finds a spot = a normal flank, the other holds.
	HDMobBase squadflmate; //the other half of a pincer (tests, AI log)
	int squadfl; //0 none, 1 to the corner, 2 to the spot, 3 route walk (SRW_FLANK) to the spot
	vector2 squadflspot,squadflvia;
	int squadflgive,squadflnext; //give up then, next try (level.time)
	HDMobBase squadflpin;
	double squadflroute;
	int squadflend; //why the last one ended (tests): 1 there, 2 late, 3 teammate down, 4 saw the player (last-known flank), 5 route walk gave up
	void SquadFlStop(){squadfl=squadflburst=0;SquadRwEnd(SRW_FLANK);}
	bool squadflblind; //flanking the last known spot
	int squadflroll,squadflburst; //next shoot roll on the run; when its last burst on the way began (0 = none: its give-up time waits it out)
	vector3 squadflknown;int squadflheard; //lasttargetpos last call, last time it jumped 2 m+
	override bool SquadFlanking(){return squadfl&&health>0&&level.time<squadflgive;} //downed mid-walk: its chase stops, so the give-up time ends the claim
	override bool SquadFlankPin(int til){ //true = one of ours, free to hold the player's attention
		if(health<1||squadfl||squadselfish||SquadZed()||squadbustph)return false; //busting a door: not free
		if(til>0&&til>squadholdtil)squadholdtil=til; //til 0 = only asking (0 would mean "hold not rolled yet")
		return true;
	}
	//side 0 = either way round from pa, 1/-1 = only that way (a pincer's halves)
	static bool SquadFlSide(double pa,double a,int side){return absangle(pa,a)>=sqai_flankangle&&(!side||(deltaangle(pa,a)>0)==(side>0));}
	bool SquadFlankOk(vector2 np,double pa,vector3 aim,double far,int side=0){
		vector2 d=level.Vec2Diff(aim.xy,np);
		double td=d.length();
		if(td<4*HDCONST_ONEMETRE||td>far||!SquadFlSide(pa,VectorAngle(d.x,d.y),side))return false;
		if(SquadCrushSpot(np))return false;
		double z=getzat(np.x,np.y,0,GZF_ABSOLUTEPOS);
		return !SquadLineFrom((np+SquadGunAt(np,aim),z+gunheight),aim,target)&&!SquadOthersSee((np,z+height*0.85),target); //co-op: not into another player's view
	}
	vector3 SquadFlAim(){return squadflblind?lasttargetpos+(0,0,lasttargetheight*0.67):target.pos+(0,0,target.height*0.67);}
	//walk 12 ways to where it's blocked, then 8 turns from each end (like SquadTcTurn); shortest route to a flank spot wins.
	//pa: the line it flanks off (angle from the player), side as SquadFlankOk. 0 none, 1 found, 2 already that far round
	int SquadFlankFind(double pa,int side=0){
		vector3 aim=SquadFlAim();
		vector2 d=level.Vec2Diff(aim.xy,pos.xy);
		if(SquadFlSide(pa,VectorAngle(d.x,d.y),side))return 2; //already off the line
		double far=max(d.length(),8*HDCONST_ONEMETRE);
		vector3 p0=pos;
		double mdoh=maxdropoffheight;
		maxdropoffheight=maxstepheight;
		//darkness: a spot in a dark sector counts as a shorter way there. fgot/fscore = best yet; fraw = farthest raw length that can still beat it.
		double step=radius*1.99,maxrange=sqai_flankwalk*HDCONST_ONEMETRE,a0=frandom(0,30);
		double fpct=sqai_dark?clamp(sqai_darkflank,0,80):0,fmin=1.-fpct/100.,fscore=maxrange,fraw=maxrange;bool fgot=false;
		squadflroute=0;
		for(int a=0;a<12;a++){
			vector2 dir=angletovector(a0+a*30,1);
			vector2 p=p0.xy;
			double leg=0;
			for(double e=step;e<fraw;e+=step){
				vector2 np=p0.xy+dir*e;
				setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)));
				if(!SquadStepOk(np))break;
				p=np;leg=e;
				if(SquadFlankOk(np,pa,aim,far,side)){
					double fsc=e;
					if(fpct>0)fsc*=SquadDarkHandler.PrefBand(SquadDarkHandler.SpotBand((np,getzat(np.x,np.y,0,GZF_ABSOLUTEPOS)+height*0.5)),int(fpct));
					if(!fgot||fsc<fscore){fgot=true;fscore=fsc;fraw=min(maxrange,fscore/fmin);squadflroute=e;squadflspot=np;squadfl=2;}
				}
			}
			if(leg<radius*4||leg>=fraw)continue;
			for(int b=0;b<8;b++){
				vector2 dir2=angletovector(a0+b*45,1);
				vector2 q=p;
				for(double e=step;leg+e<fraw;e+=step){
					vector2 nq=p+dir2*e;
					setxyz((q,getzat(q.x,q.y,0,GZF_ABSOLUTEPOS)));
					if(!SquadStepOk(nq))break;
					q=nq;
					if(SquadFlankOk(nq,pa,aim,far,side)){
						double fsc=leg+e;
						if(fpct>0)fsc*=SquadDarkHandler.PrefBand(SquadDarkHandler.SpotBand((nq,getzat(nq.x,nq.y,0,GZF_ABSOLUTEPOS)+height*0.5)),int(fpct));
						if(!fgot||fsc<fscore){fgot=true;fscore=fsc;fraw=min(maxrange,fscore/fmin);squadflroute=leg+e;squadflspot=nq;squadflvia=p;squadfl=1;}
					}
				}
			}
		}
		setxyz(p0);
		maxdropoffheight=mdoh;
		if(squadflroute<=0)SquadFlankRoute(pa,aim,far,side);
		return squadflroute>0?1:0;
	}
	//route map: the nearest flank spot by walking within sqai_rtflankwalk m (round corners, through doors, lifts, teleporters); the way there
	//never gets closer to the player than 70% of the spot's own distance (round, not past them)
	bool SquadFlankRoute(double pa,vector3 aim,double far,int side){
		let h=SquadRouteHandler.Get();
		if(!sqai_rtflank||!h||!h.done)return false;
		array<int> ps;array<double> ds;
		double fpct=sqai_dark?clamp(sqai_darkflank,0,80):0;
		if(h.Reach(pos.xy,sqai_rtflankwalk*HDCONST_ONEMETRE,ps,ds,3000,fpct)<0)return false; //dark way round: dark sectors cost less, so a slightly longer dark way is picked first
		vector3 p0=pos;int checks=0;
		for(int i=0;i<ps.size()&&checks<60;i++){
			int p=ps[i];vector2 v=(h.px[p],h.py[p]);
			if(h.rraw[i]<2*HDCONST_ONEMETRE)continue;
			vector2 d=level.Vec2Diff(aim.xy,v);double td=d.length();
			if(td<4*HDCONST_ONEMETRE||td>far||!SquadFlSide(pa,VectorAngle(d.x,d.y),side))continue;
			if(h.ReachNear(p,aim.xy,td*0.7))continue;
			checks++;
			bool got=false; //smallest patches sit against walls and ledges (where the clear shots are): their centre may be too close to the wall
			for(int k=0;k<9&&!got;k++){
				vector2 w=k?v+AngleToVector(k*45,min(h.psz[p]*0.5,radius)):v;
				if(k&&h.Near(w)!=p)continue;
				let sc=level.PointInSector(w);double z=sc.floorplane.ZAtPoint(w);
				setxyz((w,z));bool fits=CheckPosition(w)&&sc.ceilingplane.ZAtPoint(w)-z>=height;setxyz(p0); //TestMobjLocation compares against the floor it stands on now: spots lower down never fit
				if(fits&&SquadFlankOk(w,pa,aim,far,side)){got=true;v=w;}
			}
			if(!got)continue;
			squadflspot=v;squadflroute=h.rraw[i];squadfl=3;
			return true;
		}
		return false;
	}
	//a flank picked (squadflspot/squadflroute/squadfl set): give-up time, route walk, AI log
	void SquadFlBegin(double speedmult){
		squadtc=0;squadholdtil=-1;squadflend=squadflburst=0;
		squadflgive=level.time+SquadRunTics(squadflroute)*2+TICRATE*2; //route: corners, doors and teammates in the way take longer than a straight run
		if(squadfl==3)SquadRwGo(SRW_FLANK,squadflspot,clamp(speedmult,0.5,3));
		SquadAILog.Mob(self,String.Format("flank: %s %.0f m %s(%.0f m straight)%s%s",squadflmate?"pincer with "..SquadAILog.Name(squadflmate)..",":"alone,",squadflroute/HDCONST_ONEMETRE,
			squadfl==3?"round corners ":"",level.Vec2Diff(pos.xy,squadflspot).length()/HDCONST_ONEMETRE,squadflpin?", "..squadflpin.GetClassName().." holds":"",squadflblind?", your last known spot":""));
	}
	//the other half of a pincer: lead picked it, flanks off line pa on the given side; 0 no spot, 1 started, 2 already that far round
	override int SquadPincerJoin(HDMobBase lead,HDMobBase pin,int side,double pa,bool blind,int next){
		if(SquadSkips(SKP_FLANK)||squadfl||SquadHides()||squadbustph||level.time<squadbustrushtil&&squadrushtil||health<1||squadwndstate||SquadZed()||squadselfish||lead.target!=target||!SquadFoe(target)||target.health<1||HDBleedingWound.findbiggest(self))return 0;
		if(blind&&!SquadAI.Known(lead.lasttargetpos))return 0; //lead has only HD's "don't know" spot
		squadflnext=next;squadflblind=blind;
		if(blind){lasttargetpos=lead.lasttargetpos;lasttargetheight=lead.lasttargetheight;} //told by the lead (shouted, like shared spotting)
		int f=SquadFlankFind(pa,side);
		if(f!=1){squadfl=0;return f;}
		squadflpin=pin;squadflmate=lead;
		SquadFlBegin(1.);
		return 1;
	}
	bool SquadFlank(int flags,double speedmult,statelabel ms=null){
		if(sqai_flankrange<=0||SquadZed()||health<1||squadwndstate||!SquadFoe(target)||target.health<1||HDBleedingWound.findbiggest(self)){SquadFlStop();return false;} //hurt is fine, bleeding (unpatched) is not, also mid-walk
		if(squadflknown!=(0,0,0)&&level.Vec3Diff(squadflknown,lasttargetpos).length()>2*HDCONST_ONEMETRE)squadflheard=level.time; //HD's drift of an unseen spot is a few units a tic: not "heard"
		squadflknown=lasttargetpos;
		if(!squadfl&&(squadbustph||level.time<squadbustrushtil&&squadrushtil))return false; //busting a door (and waiting out its frag) or rushing through the hole: no flank till that ends
		if(!squadfl){
			if(SquadHides())return false; //alone in cover or pinned down: no flank
			bool sees=checksight(target),fresh=sees||SquadAgo(squadwndsaw)<=TICRATE*3;
			bool known=sqai_flanklast>0&&SquadAgo(max(squadwndsaw,squadflheard))<=sqai_flanklast*TICRATE;
			if(level.time<squadflnext||!(fresh||known))return false;
			squadflnext=level.time+TICRATE; //look again in 1 s
			double r=sqai_flankrange*HDCONST_ONEMETRE;
			array<HDMobBase> free;array<bool> fsees; //free teammates after the same target, and do they see it
			let it=BlockThingsIterator.Create(self,r);
			while(it.next()){
				let m=HDMobBase(it.thing);
				if(!m||m==self||m.health<1||distance3d(m)>r)continue;
				if(m.SquadFlanking())return false; //one flank (or pincer) at a time (its target may have switched mid-walk, e.g. to a teammate its splash hit)
				if(m.target!=target||!m.SquadFlankPin(0))continue;
				free.push(m);fsees.push(m.checksight(target));
			}
			HDMobBase pin=null,blind=null,mate=null; //blind = a teammate after the player that doesn't see them
			for(int i=0;i<free.size();i++)if(fsees[i]){if(!pin)pin=free[i];}else if(!blind)blind=free[i];
			bool pincer=sqai_flankpincer&&free.size()>0;
			if(pincer){ //the nearest free teammate goes round the other side, a third that sees the player holds
				double md=0;
				for(int i=0;i<free.size();i++){double dd=distance3d(free[i]);if(!mate||dd<md){mate=free[i];md=dd;}}
				pin=null;for(int i=0;i<free.size()&&!pin;i++)if(free[i]!=mate&&fsees[i])pin=free[i];
				squadflblind=!fresh||!(sees||pin||mate.checksight(target));
			}else{
				if(sees&&!pin)return false; //it's the one seeing the player
				squadflblind=!pin||!fresh;
				if(!pin)pin=blind;
				if(!pin)return false;
			}
			if(squadflblind&&!known)return false;
			squadflnext=level.time+int(sqai_flankwait*TICRATE);
			double fc=SquadMoodV(sqai_flankchance,"sqai_mrflank");
			if(!SquadAI.Roll(fc>0?SquadAdapt.Add(SquadAdapt.SA_LONG,fc,sqai_adlongflank1,sqai_adlongflank2,sqai_adlongflank):0)){SquadFlStop();return false;}
			vector3 aim=SquadFlAim();
			vector2 d=level.Vec2Diff(aim.xy,pos.xy);double ma=VectorAngle(d.x,d.y),pa;int side=0;
			if(pin){vector2 f=level.Vec2Diff(aim.xy,pin.pos.xy);pa=VectorAngle(f.x,f.y);} //off the holder's line
			if(pincer){
				if(!pin){ //nobody holds: off the pair's middle line, one each way
					vector2 e=level.Vec2Diff(aim.xy,mate.pos.xy),u=(d.length()>1?d.unit():(1,0))+(e.length()>1?e.unit():(1,0));
					pa=u.length()>0.01?VectorAngle(u.x,u.y):ma;
				}
				double da=deltaangle(pa,ma);side=da>0?1:da<0?-1:randompick(1,-1); //its own side, the teammate the other
			}
			int fx=SquadFlankFind(pa,side);
			int fy=pincer?mate.SquadPincerJoin(self,pin?pin:fx==1?null:HDMobBase(self),-side,pa,squadflblind,squadflnext):0; //only it found a spot: this one holds
			if(fx!=1){SquadFlStop();return false;}
			squadflpin=pin?pin:fy==1?null:mate;squadflmate=fy==1?mate:null; //only this one found a spot: the teammate holds
			SquadFlBegin(speedmult);
		}
		if(squadflburst){squadflgive+=level.time-squadflburst;squadflburst=0;} //back from a burst: the time it spent shooting doesn't count
		if(ms&&squadfl&&sqai_flankshoot>0&&level.time>=squadflroll&&!squadflblind){ //on the run: about once a second a roll to stop for a burst at you (clear line on your chest), then on round
			squadflroll=level.time+TICRATE;
			if(SquadAI.Roll(sqai_flankshoot)&&SquadSeesBlurred(target)&&SquadFpChest()&&CanDoMissile(true,distance3d(target),ms)){
				squadflburst=level.time;lasttargetpos=target.pos;
				SquadAILog.Mob(self,"flank: stops for a burst at you on the way");
				setstatelabel(ms);
				return true;
			}
		}
		if(level.time>=squadflgive||squadflpin&&squadflpin.health<1){squadflend=level.time>=squadflgive?2:3;if(squadfl==3)SquadAILog.Mob(self,String.Format("flank: route walk %s",squadflend==2?"too late":"teammate down"));SquadFlStop();return false;} //late or teammate down
		if(squadflblind&&checksight(target)){squadflend=4;SquadFlStop();return false;} //came round onto the player: HD's AI fights
		if(!squadflblind&&squadflpin)squadflpin.SquadFlankPin(level.time+10); //last known spot: the teammate keeps closing in too
		if(squadfl==3){
			int w=SquadRwStep(SRW_FLANK,squadflspot,clamp(speedmult,0.5,3));
			if(w==3){SquadRwAgain();w=1;} //another behaviour had it for a while: a fresh route from here
			if(w<=0){SquadAILog.Mob(self,String.Format("flank: route walk gave up (%s)",SquadAILog.RouteWhy(w<0&&squadrw?squadrw.why:0)));squadflend=5;SquadFlStop();return false;}
			if(w==2){SquadRwEnd(SRW_FLANK);squadfl=2;} //the walk ends up to a metre short: the last bit straight on its own legs
			else{
				super.A_HDChase("squadnomelee",null,flags|CHF_DONTMOVE,speedmult); //HD's chase for frames and sounds (no shots, gun up), the walker moves it
				squadwndknown=lasttargetpos;
				SquadReanchor();
				return true;
			}
		}
		int r=SquadTcMove(squadfl==1?squadflvia:squadflspot,null,flags,speedmult*1.7,true);
		SquadReanchor(); //leash: its spot moves with it
		if(r==2&&squadfl==1)squadfl=2;
		else if(r==2){ //there: turn back to the player (it ran facing its way) and HD's AI shoots from here
			vector2 d=level.Vec2Diff(pos.xy,checksight(target)?target.pos.xy:lasttargetpos.xy);
			angle=VectorAngle(d.x,d.y);
			squadflend=1;SquadFlStop();return false;
		}
		else if(!r)return false; //someone in the way: HD's chase steps round this call, on with the walk next one
		return true;
	}
	//Last stand berserk: under sqai_zerkhp tenths of health and bleeding, the player within sqai_zerkrange m and in sight: before attacking,
	//a roll every sqai_zerkroll s (sqai_zerkchance in 10, Vulcanette/rocket marines sqai_zerkchance2; never BFG marines or zombies).
	//A win: berserk pack in (spent one drops), full health, no pain or fear, guns dropped, runs at its target punching
	//(sqai_zerkpunch x HD's humanoid punch); SquadZerkTimer yells every 2-4 s and drops it dead after sqai_zerktime0-1 s.
	int squadzerkroll;
	bool SquadZerk(bool attacking,int flags){
		if(squadzerkend){
			if(level.time<squadzerkgo){vel.xy*=0.5;setstatelabel("squadzerkinj");return true;} //still injecting (back from a knockdown)
			let t=target;
			if(!t||t.health<1){vel.xy*=0.8;return true;}
			bool low=t.pos.z+t.height<pos.z+height*0.6; //downed: step in closer for the kick
			if(distance2d(t)<(low?meleerange*0.8:meleerange)+t.radius&&abs(t.pos.z-pos.z)<height){vel.xy*=0.2;setstatelabel("squadzerk");return true;} //flat reach (a target below a ledge it won't step off still gets hit); brake: a trace started inside the target misses
			double sm=1.7*1.95; //HD's hurry x1.95: about the chainsaw marine's run (7.5 m/s)
			vector2 to=level.Vec2Diff(pos.xy,t.pos.xy);
			double l=max(to.length(),1.);
			to/=l;
			bool straight=CheckMove(pos.xy+to*min(l,radius+8));
			movepos.xy=t.pos.xy;
			super.A_HDChase(null,null,flags|CHF_DONTCHANGEMOVEPOS|(straight?CHF_DONTMOVE:0),sm); //null melee: HD's operator chase skips its reload check
			if(straight){
				double sp=max(speed,16.); //gun dropped: the Vulcanette marine runs like the rest (HD's operator speed)
				vel.xy=to*min(vel.xy.length()+sp*sm*0.16,sp*sm*0.17);
				A_FaceMovementDirection(0,20,20);
			}
			return true;
		}
		if(
			!attacking||SquadZed()||health<1||self is "BFGMarine"||level.time<squadzerkroll
			||health>=spawnhealth()*sqai_zerkhp/10||!SquadFoe(target)||target.health<1
			||distance3d(target)>sqai_zerkrange*HDCONST_ONEMETRE||!HDBleedingWound.findbiggest(self)||!SquadSees(target)
		)return false;
		squadzerkroll=level.time+int(sqai_zerkroll*TICRATE);
		let op=HDOperator(self);
		if(!SquadAI.Roll((self is "VulcanetteMarine"||(op&&abs(op.wep)==HDOperator.HDMW_ROCKET))?SquadMoodV(sqai_zerkchance2,"sqai_mrzerkv"):SquadMoodV(sqai_zerkchance,"sqai_mrzerk")))return false;
		A_StartSound("misc/injection",CHAN_WEAPON,CHANF_OVERLAP);
		let s=spawn("SpentZerk",pos+(0,0,height*0.5),ALLOW_REPLACE);
		if(s){s.target=self;s.angle=angle;s.vel=(RotateVector((2,0),angle+frandom(-60,60)),2);s.A_StartSound("misc/stimdrop",CHAN_VOICE);}
		deathdrop(); //HD's own gun drop (sets bhasdropped, so death only drops the leftovers)
		let it=BlockThingsIterator.Create(self,radius+32);
		while(it.Next()){let w=HDWeapon(it.thing);if(w&&!w.owner&&w.GetAge()<1)w.vel=(vel.xy+RotateVector((frandom(2,5),0),angle+frandom(-70,70)),frandom(1,3));} //tossed aside 1-3 m (HD's drop barely moves it)
		bsolid=true; //the shotgunner's deathdrop starts with A_NoBlocking
		if(self is "ShotgunMarine")squadskinspr=GetSpriteIndex("ALY1");
		squadselfish=true; //no cover, helping, ladders, DERP kicks or rushes (the ShellShade gates)
		health=spawnhealth();bodydamage=0;bloodloss=0;stunned=0;bnopain=true;bfrightened=false;
		squadzerkgo=level.time+random(39,49); //stands still 1.1-1.4 s injecting
		squadzerkend=squadzerkgo+SquadAI.Secs(sqai_zerktime0,sqai_zerktime1);
		let z=new("SquadZerkTimer");z.mob=self;
		SquadDropPlans(DRP_ALL,"berserk");
		vel.xy*=0.2;setstatelabel("squadzerkinj"); //out of whatever aim/fire state called the chase
		return true;
	}
	void SquadZerkPunch(){ //each aimed at its part (a Rocket/Thunder marine still holds its launcher's downward aim)
		if(!target)return;
		bool low=target.pos.z+target.height<pos.z+height*0.6; //downed: a kick down at its body
		double hh=height*(low?0.4:random(0,1)?0.7:0.6);
		double aim=low?0.5:hh>height*0.65?0.85:0.6; //body, head or a downed body
		pitch=HDMath.PitchTo((pos.xy,pos.z+hh),target.pos+(0,0,target.height*aim));
		A_HumanoidMeleeAttack(hh,(low?1.4:1.)*sqai_zerkpunch);
	}
	states{
	squadzerkinj:
		#### A 1{vel.xy*=0.5;if(level.time>=squadzerkgo)setstatelabel("see");}
		loop;
	squadzerk: //HD's humanoid punch frames
		#### B 2 A_FaceTarget(0,0); //8 tics a punch (HD's 11, 35% faster)
		#### C 1;
		#### D 2;
		#### E 3 SquadZerkPunch();
		#### A 0 setstatelabel("see");
	squadreloadrun:
		#### ABCD 3 SquadReloadRunStep();
		loop;
	squadmshove: //shove from the melee state (rifle, SMG, rocket, shotgun, Vulcanette marines)
		#### CD 2 A_FaceTarget(30,30);
		#### E 4 SquadMShovePush();
		#### E 3;
		#### E 0 A_JumpIf(squadmshot,"squadmshoveshot");
		goto see;
	squadwild: //shot while firing: trigger held, gun swinging (SquadWildTic)
		#### E 1 SquadWildTic();
		loop;
	squadwildf:
		#### F 1 bright light("SHOT");
		goto squadwild;
	squadmshoveshot: //aim held on the shoved target till the quick shot is due
		#### E 1 A_FaceTarget(15,15);
		#### E 0 A_JumpIf(level.time<squadmshot,"squadmshoveshot");
		#### E 0 SquadMShoveShot();
		goto see;
	}
	//A real explosion nearby, or one seen killing a teammate: leave the area, far from its opponents,
	//and finish behind cover (SquadBlastHandler puts the trigger in marineblast.zs).
	transient int squadbevgot,squadbev,squadbevend,squadbevprog,squadbevsafe,squadbevcheck,squadbevnext;
	transient vector3 squadbevlast;
	transient vector2 squadbevgoal;
	transient double squadbevneed,squadbevgoalz,squadbevbest;
	transient bool squadbevhas,squadbevgoroute;
	//The closest live opponent for geometry, and the smallest horizontal distance to the opponents.
	actor SquadBlastThreat(){
		if(!bfriendly){
			actor best=null;double bd=1<<30;
			for(int i=0;i<MAXPLAYERS;i++){
				let p=playeringame[i]?BotBot.GetPMoOrBot(i):null;
				if(!p||p.health<1||!SquadFoe(p))continue;
				double d=level.Vec2Diff(pos.xy,p.pos.xy).length();
				if(d<bd){bd=d;best=p;}
			}
			if(best)return best;
		}
		if(target&&target.health>0&&SquadFoe(target))return target;
		if(!bfriendly)return null;
		actor best=null;double bd=2048*HDCONST_ONEMETRE;
		let it=BlockThingsIterator.Create(self,2048*HDCONST_ONEMETRE);
		while(it.next()){
			let a=it.thing;
			if(!a||a==self||a.health<1||!a.bismonster||!SquadFoe(a))continue;
			double d=level.Vec2Diff(pos.xy,a.pos.xy).length();
			if(d<bd){bd=d;best=a;}
		}
		return best;
	}
	double SquadBlastSep(actor th){
		if(!th)return 0;
		if(!bfriendly){
			double best=1<<30;
			for(int i=0;i<MAXPLAYERS;i++){
				let p=playeringame[i]?BotBot.GetPMoOrBot(i):null;
				if(!p||p.health<1||!SquadFoe(p))continue;
				best=min(best,level.Vec2Diff(pos.xy,p.pos.xy).length());
			}
			if(best<(1<<30))return best;
		}
		return level.Vec2Diff(pos.xy,th.pos.xy).length();
	}
	bool SquadBlastHidden(actor th,vector2 v,double z){
		if(!th)return true;
		vector3 eye=SquadEyeOf(th);
		for(int q=0;q<5;q++){
			vector2 off=q==0?(0,0):q==1?(16,0):q==2?(-16,0):q==3?(0,16):(0,-16);
			if(SquadAnySees(eye,(v+off,z+height*0.85),th))return false;
		}
		return true;
	}
	bool SquadBlastCoverPoint(actor th,vector2 v,double z){
		if(!SquadBlastHidden(th,v,z))return false;
		if(SquadSpotBad((v,z)))return false;
		actor hot=null;
		if(SquadFire.At(self,(v,z),hot))return false;
		bool fits=SquadFitsAt((v,z));
		return fits;
	}
	//Farthest suitable straight-line spot found by walking every direction; the caller restores pos.
	bool SquadBlastDirect(actor th,double maxrange,double mindist){
		vector3 p0=pos;
		double step=radius*1.99,best=mindist;
		double mydist=level.Vec2Diff(pos.xy,th.pos.xy).length(),keep=max(mydist-2*HDCONST_ONEMETRE,mydist*0.75);
		vector2 bestv=(0,0);double bestz=0;bool got=false;
		for(int a=0;a<16;a++){
			vector2 dir=angletovector(a*22.5,1),p=p0.xy;
			for(double d=step;d<=maxrange;d+=step){
				vector2 np=p0.xy+dir*d;
				setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)));
				if(!SquadStepOk(np))break;
				p=np;
				double td=level.Vec2Diff(np,th.pos.xy).length();
				if(td<keep)break;
				if(td<mindist||td<=best)continue;
				double z=getzat(np.x,np.y,0,GZF_ABSOLUTEPOS);
				if(!SquadBlastCoverPoint(th,np,z))continue;
				got=true;best=td;bestv=np;bestz=z;
			}
		}
		setxyz(p0);
		if(got){squadbevgoal=bestv;squadbevgoalz=bestz;}
		return got;
	}
	//Farthest suitable cover the walking map can reach within maxw, preferring real cover over a straight run.
	bool SquadBlastRouteGoal(actor th,double maxw,double mindist){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return false;
		array<int> ps;array<double> ds;
		if(h.Reach(pos.xy,maxw,ps,ds)<0)return false;
		vector3 p0=pos;
		double mydist=level.Vec2Diff(pos.xy,th.pos.xy).length(),keep=max(mydist-2*HDCONST_ONEMETRE,mydist*0.75);
		double best=mindist;vector2 bestv=(0,0);double bestz=0;bool got=false;
		for(int i=0;i<ps.size();i++){
			int p=ps[i];
			if(ds[i]<2*HDCONST_ONEMETRE)continue;
			vector2 v=(h.px[p],h.py[p]);
			double td=level.Vec2Diff(v,th.pos.xy).length();
			if(td<mindist||td<=best)continue;
			if(h.ReachNear(p,th.pos.xy,keep))continue;
			double z=level.PointInSector(v).floorplane.ZAtPoint(v);
			if(!SquadBlastCoverPoint(th,v,z))continue;
			got=true;best=td;bestv=v;bestz=z;
		}
		setxyz(p0);
		if(got){squadbevgoal=bestv;squadbevgoalz=bestz;}
		return got;
	}
	bool SquadBlastFind(actor th,double mindist){
		double d=SquadBlastSep(th);
		if(SquadBlastRouteGoal(th,45*HDCONST_ONEMETRE,mindist)){
			SquadRwGo(SRW_COVER,squadbevgoal,1.,true);
			squadbevgoroute=true;return true;
		}
		double r=max(30*HDCONST_ONEMETRE,min(mindist-d+5*HDCONST_ONEMETRE,60*HDCONST_ONEMETRE));
		if(SquadBlastDirect(th,r,mindist)){squadbevgoroute=false;return true;}
		return false;
	}
	void SquadBlastChoose(actor th){
		SquadRwEnd(SRW_COVER);squadbevhas=false;squadbevnext=level.time+TICRATE/2;
		double d=SquadBlastSep(th);
		if(SquadBlastFind(th,squadbevneed)){squadbevhas=true;return;}
		if(d+HDCONST_ONEMETRE<squadbevneed&&SquadBlastFind(th,d+HDCONST_ONEMETRE)){squadbevhas=true;return;}
	}
	void SquadBlastCancel(int why=0){
		if(squadbev)SquadAILog.Mob(self,String.Format("blast evacuation: %s",why==1?"done: hidden and 15 m farther":why==2?"gave up: 15 s time up":why==3?"gave up: no progress for 3 s":why==4?"stopped: no threat":why==5?"stopped: revived":"stopped"));
		SquadRwEnd(SRW_COVER);
		squadbev=0;squadbevhas=false;squadbevsafe=0;
	}
	void SquadBlastBegin(){
		if(health<1||SquadZed()||HDMobBase.SquadIsDown(self)||squadzerkend||squadkami||SquadWndMustHeal())return; //berserk, kamikaze or about to bleed to death: never runs from it
		squadblaststop=false;
		actor th=SquadBlastThreat();
		if(!th){SquadBlastCancel(4);return;}
		bool again=squadbev!=0;
		SquadDropPlans(DRP_BLAST,"blast near");
		squadwndstate=0;squadpanicrun=false;
		squadbev=level.time;squadbevend=level.time+15*TICRATE;squadbevprog=level.time;squadbevbest=SquadBlastSep(th);
		squadbevlast=pos;squadbevsafe=0;squadbevnext=level.time;
		squadbevhas=false;squadbevgoal=(0,0);squadbevgoalz=0;squadbevgot=level.time;
		squadbevneed=SquadBlastSep(th)+15*HDCONST_ONEMETRE;
		SquadAILog.Mob(self,String.Format("blast evacuation: %s, %.1f m from the threat, needs %.1f m%s",squadblastwhy==2?"saw a teammate killed in view":squadblastwhy==1?"close to the blast":"from a blast",(squadbevneed-15*HDCONST_ONEMETRE)/HDCONST_ONEMETRE,squadbevneed/HDCONST_ONEMETRE,again?" again":""));
		if(!squadgapfly&&!SquadLadBusy()&&!squadwph&&!SquadBusyState())setstatelabel("see");
	}
	//running from a blast with somewhere to go (2 s to pick the next spot)
	bool SquadBlastAway(){return squadbev&&level.time<squadbevgot+TICRATE*2;}
	bool SquadBlastRun(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(squadblaststop){squadblaststop=false;if(squadbev)SquadBlastCancel(5);}
		if(!squadbev)return false;
		if(squadfleefrag)return false; //a live frag's immediate flight stays first; this resumes after it
		actor th=SquadBlastThreat();
		if(!th){SquadBlastCancel(4);return false;}
		double d=SquadBlastSep(th);
		if(d>=squadbevneed&&SquadBlastHidden(th,pos.xy,pos.z)){
			squadbevprog=level.time;
			if(!squadbevsafe)squadbevsafe=level.time;
			if(level.time-squadbevsafe>=TICRATE){SquadBlastCancel(1);return false;}
			SquadRwEnd(SRW_COVER);squadbevhas=false;
			return SquadBlastChase(flags|CHF_DONTMOVE,speedmult,true);
		}
		squadbevsafe=0;
		if(level.time>squadbevend){SquadBlastCancel(2);return false;}
		vector3 dv=level.Vec3Diff(pos,squadbevlast);
		if(d>squadbevbest+0.5*HDCONST_ONEMETRE){squadbevbest=d;squadbevprog=level.time;}
		else if(dv.xy.length()>HDCONST_ONEMETRE&&d>=squadbevbest-HDCONST_ONEMETRE)squadbevprog=level.time; //rounding a corner at the same distance is still trying
		squadbevlast=pos;
		if(level.time-squadbevprog>=3*TICRATE){SquadBlastCancel(3);return false;}
		if(squadbevhas&&level.time>=squadbevcheck){
			squadbevcheck=level.time+TICRATE;
			if(!SquadBlastHidden(th,squadbevgoal,squadbevgoalz)){
				SquadRwEnd(SRW_COVER);squadbevhas=false;squadbevnext=level.time;
			}
		}
		if(!squadbevhas&&level.time>=squadbevnext)SquadBlastChoose(th);
		if(squadbevhas){
			squadbevgot=level.time;
			if(squadbevgoroute){
				int r=SquadRwStep(SRW_COVER,squadbevgoal);
				if(r==3){let w=SquadRwAgain();r=w?1:-1;}
				if(r==2){
					SquadRwEnd(SRW_COVER);squadbevhas=false;
					return SquadBlastChase(flags|CHF_DONTMOVE,speedmult,true);
				}
				if(r<0){SquadRwEnd(SRW_COVER);squadbevhas=false;squadbevnext=level.time+TICRATE;}
				else return SquadBlastChase(flags|CHF_FLEE|CHF_DONTMOVE,speedmult*1.7);
			}else{
				squadcover=squadbevgoal;
				int r=SquadRunTo(flags,speedmult);
				if(r==2){
					squadbevhas=false;
					return SquadBlastChase(flags|CHF_DONTMOVE,speedmult,true);
				}
				if(r==1)return true;
				squadbevhas=false;squadbevnext=level.time+TICRATE;
			}
		}
		SquadBlastChase(flags|CHF_FLEE,speedmult*1.7);
		SquadPushAway(th);
		return true;
	}
	//one chase call of the evacuation (route walk, covered run, hold or straight flee); hold: stand still this tic
	bool SquadBlastChase(int flags,double speedmult,bool hold=false){
		if(hold)vel.xy=(0,0);
		super.A_HDChase("squadnomelee",null,flags,speedmult);
		squadwndknown=lasttargetpos;
		return true;
	}
}
//marine stim: 8 health a second for 20 s (bodydamage lowered too, else HD's mob tick drains the extra health right back)
class SquadStimRegen:Thinker{
	HDMobBase mob;
	int age;
	override void Tick(){
		if(!mob||mob.health<1||age>=sqai_stimtime*TICRATE){Destroy();return;} //the marine's pointer to it reads null after this
		age++;
		int n=int(age*sqai_stimheal/TICRATE)-int((age-1)*sqai_stimheal/TICRATE);
		if(n>0){mob.bodydamage=max(0,mob.bodydamage-n);mob.bloodloss=max(0,mob.bloodloss-n);mob.GiveBody(n);} //blood too: HD's stim fights bleeding (blood pressure)
	}
}
//reload lengths (menu page Reload times, 0 = HD's own speed): every frame of a reload is stretched by one factor
//rolled as the reload starts, so sounds, ammo steps and HD's early exits (shoot back with a round in) keep their places
class SquadReloadTime:Thinker{
	actor mob;state last;double mult,acc;bool on;int kind;
	//st is a frame from label from up to (not incl.) label to; cap: loops (Vulcanette loadamag) walk back over themselves
	bool Seg(state st,statelabel from,statelabel to){
		state s=mob.FindState(from),e=mob.FindState(to);
		for(int i=0;s&&s!=e&&i<40;i++){if(s==st)return true;s=s.NextState;}
		return false;
	}
	//which reload st belongs to, 0 = none; a new kind (GL straight into pistol) rolls its own time
	int ReloadKind(state st){
		if(HDMobBase(mob).squadzerkend)return 0; //berserk: no reloads (Thunder's reload walk runs on into the punch frames)
		let op=HDOperator(mob);
		if(op){
			if(Seg(st,"reloadmag","reloadgl"))return op.wep<0?2:1;
			if(Seg(st,"reloadgl","pain"))return 3;
			if(Seg(st,"reloadthunder","squadnolabel"))return 4; //last in ThunderMarine's states: no end label
			if(op.wep==HDOperator.HDMW_BFG&&Seg(st,"reloadbfg","see"))return 9;
			if(op.wep==HDOperator.HDMW_ROCKET&&(Seg(st,"reloadrl","reloadmag")||Seg(st,"reloadsgloop","reloadrl")))return 5;
			return 0;
		}
		if(ZombieShotgunner(mob)){
			if(Seg(st,"reloadssg","reloadsg"))return 6;
			if(Seg(st,"reloadsg","reloadsgend")||Seg(st,"reloadsgend","pain"))return 7;
			return 0;
		}
		return VulcanetteZombie(mob)&&Seg(st,"reload","melee")?8:0;
	}
	//rolled length in tics / HD's own length in tics
	double RollMult(int k){
		let op=HDOperator(mob);
		switch(k){
		case 1:case 2:{ //23 tics, +10 when a part-used mag goes back in a pocket
			bool part=k==2?op.pistolloaded>0:((op.wep==HDOperator.HDMW_SMG||(op.wep==HDOperator.HDMW_ZM66&&!op.jammed))&&op.gunloaded>0);
			return (k==2?SquadAI.Secs(sqai_rlpis0,sqai_rlpis1):SquadAI.Secs(sqai_rlmag0,sqai_rlmag1))/(part?33.:23.);
		}
		case 3:return SquadAI.Secs(sqai_rlgl0,sqai_rlgl1)/23.;
		case 4:return SquadAI.Secs(sqai_rlthun0,sqai_rlthun1)/25.;
		case 9:return SquadAI.Secs(sqai_rlbfg0,sqai_rlbfg1)/98.;
		case 5:return op.gunmax>1?SquadAI.Secs(sqai_rlrock60,sqai_rlrock61)/64.:SquadAI.Secs(sqai_rlrock0,sqai_rlrock1)/22.; //empty
		case 6:return SquadAI.Secs(sqai_rlslay0,sqai_rlslay1)/39.;
		case 7:return SquadAI.Secs(sqai_rlhunt0,sqai_rlhunt1)/91.; //empty to 8 shells
		case 8:{ //20 tics when it saw its target, 26 per mag loaded, 16 for the last pocket check
			let vz=VulcanetteZombie(mob);
			int n=max(0,min(HDHumanoid(mob).SquadHas("HD4mMag"),(vz.thismag<0?1:0)+4-vz.mags));
			return SquadAI.Secs(sqai_rlvulc0,sqai_rlvulc1)/double((last==mob.FindState("loadamag")?0:20)+26*n+16);
		}
		}
		return 0;
	}
	override void Tick(){
		if(!mob){Destroy();return;}
		if(mob.curstate==last||mob.isfrozen())return;
		last=mob.curstate;
		int k=ReloadKind(last);
		if(k!=kind){kind=k;mult=k?RollMult(k):0;acc=0.5;} //0.5: rounds to the nearest tic
		on=mult>0;
		if(!on||mob.tics<1)return;
		int full=max(mob.tics,last.tics); //more: the frame's action added tics (SMG pocketing a mag)
		acc+=full*mult;
		int n=int(acc);
		acc-=n;
		mob.tics=max(1,n-max(0,last.tics-mob.tics)); //fewer: set from outside the mob's own tic, already lost a tic
		if(n<1)acc+=1-n;
	}
}
//hose: a full-auto marine (rolled in its beginplay, sqai_hose) stands and fires burst after burst, a short pause between, until its target dies or is out of sight.
//Two 0-tic hook states after each burst (build.py, "hose" hooks in OPERATOR and SHOTGUN_MARINE): SquadHosePause waits in place, SquadHoseFire re-checks and jumps back to the gun's shoot state.
extend class HDMobBase{
	int squadfpon,squadfpgo;vector2 squadfpspot; //firing position (SquadFirePos): 0 off, 1 walking to its spot, 2 fighting from it; when that walk started; its spot
	virtual int SquadPincerJoin(HDMobBase lead,HDMobBase pin,int side,double pa,bool blind,int next){return 0;} //marines only (SquadCover)
	//teammates seen within sqai_mrrgfar m, last time each (regroup's who-knows-whom web), looked over once a second
	transient array<HDMobBase> squadknow;transient array<int> squadknowat;int squadknownext;
	virtual bool SquadRegrouping(){return false;}
	virtual bool SquadRtBusy(){return false;} //a route's jump/ladder/climb under way (marines: SquadGap)
	virtual bool SquadRouteBack(){return SquadChWalking();} //falling back or walking a regroup/chase route: no climbs/jumps on the way (the route has its own drops)
	//chase by route: target out of sight and no straight walk to its last known spot = walks the route there (doors, lifts, teleporters)
	//instead of HD's wall-bumping chase. true = the caller runs its own chase with CHF_DONTMOVE (walk frames, shots), the walker moves it.
	//may = the caller's own rules allow moving (not holding, not at cover, no ladder trip). The walk itself: SquadRw* (marineroute.zs).
	int squadchnext,squadchgive,squadchck;bool squadchledge; //squadchledge: walk started instead of a jump/ladder (SquadWalkFirst): goes on with its target in view
	bool SquadChWalking(){return SquadRwActive(SRW_CHASE);}
	void SquadChStop(int wait,string why=""){
		let w=SquadRwOf(SRW_CHASE);
		if(w){
			if(why!="")SquadAILog.Every(self,"chaseend",5,String.Format("chase: %s after %.1f s",why,(level.time-w.began)/double(TICRATE)));
			SquadRwEnd(SRW_CHASE);
		}
		squadchnext=level.time+wait;squadchledge=false;
	}
	bool SquadRouteChase(double speedmult,int flags,bool may){
		if(SquadBustStep(speedmult))return true; //door buster under way (marinebust.zs)
		bool seen=target&&checksight(target);
		bool ledge=level.time<squadledgetil||squadchledge&&SquadRwOf(SRW_CHASE); //walking round instead of a jump/ladder: its target in view doesn't end it
		if(ledge&&seen&&level.time>=squadchck){ //a straight walk to it now (round the gap, down the stairs): the normal chase from here
			squadchck=level.time+10;
			let h=SquadRouteHandler.Get();int sw=h&&h.done?h.Walk(-1,-1,pos.xy,target.pos.xy,radius,true):-1;
			if(sw>=0&&!(sw&SquadRouteHandler.LK_DYN)){ledge=false;squadledgetil=0;}
		}
		bool zap=target&&SquadAvoid.OnLine(self,pos.xy,target.pos.xy); //a Thunder Buster blast or harmful fire between: round it by route, in view or not
		if(!sqai_rtchase&&!ledge&&!zap||!may||health<1||!target||target.health<1||!SquadFoe(target)||seen&&!ledge&&!zap||flags&CHF_FLEE||threat&&!bnofear||bfloat){
			if(SquadRwOf(SRW_CHASE))SquadChStop(0,seen?"sees its target":"other plan");
			return false;
		}
		vector2 goal=lasttargetpos.xy;double mult=clamp(speedmult,0.5,3); //rush speed on and off
		int r=SquadRwStep(SRW_CHASE,goal,mult);
		bool giveup=r==1&&level.time>=squadchgive;if(giveup)r=3;
		if(r==3&&!giveup&&SquadRwAgain()){r=1;SquadAILog.Mob(self,"chase: goes on after a pause");} //paused over a second (pain, a shot, a dodge): on to the same spot at its pace, from here (a straight stretch left must not hand it to HD's slow search)
		if(r==2){squadledgetil=0;SquadChStop(TICRATE*2,"at the spot");return false;} //there: HD's own search from there
		if(r==-1){
			int why=squadrw.why;
			if(squadchledge){if(why!=6&&why!=7&&why!=16)squadwkoff=level.time+20*TICRATE;squadledgetil=0;} //no way after all: ladders and jumps as before for 20 s; full/busy is only for now
			SquadChStop(why>=1&&why<=5?TICRATE*10:TICRATE*3,String.Format("gave up (%s)",SquadAILog.RouteWhy(why)));return false;} //no way there: don't search again every second
		if(r>=3)SquadChStop(0,r==3?"restarts":"new spot"); //another behaviour had it for a while / heard or told of a new spot: look again from here
		if(r!=1){
			if(level.time<squadchnext||SquadRwClaimed(SRW_CHASE))return false; //another behaviour's walk under way, even paused (pain frames, a shot): never taken over
			squadchnext=level.time+TICRATE; //looked over once a second
			if(!SquadRwPlan(goal))return false; //close, or a straight walk there: HD's own chase
			SquadRwGo(SRW_CHASE,squadrwto,mult);squadrwspot=goal;squadchgive=level.time+TICRATE*60;squadchledge=ledge;squadchck=level.time+10;
			SquadAILog.Every(self,"chase",5,String.Format("chase: route to its target's last spot, %.0f m straight",squadrwd/HDCONST_ONEMETRE));
		}
		let rs=FindState("roam");if(rs&&InStateSequence(curstate,rs))SetStateLabel("see"); //HD's unseen-target search walks at a third and stops to look round for seconds (no chase calls): the walk would stall and lose its turn at lifts and doors
		return true;
	}
	void SquadSeeMates(){
		if(level.time<squadknownext||!sqai_mrrg||squadselfish||health<1)return;
		squadknownext=level.time+TICRATE+random(0,4);
		for(int i=squadknow.size()-1;i>=0;i--)if(!squadknow[i]||squadknow[i].health<1||level.time-squadknowat[i]>TICRATE*120){squadknow.delete(i);squadknowat.delete(i);}
		double r=sqai_mrrgfar*HDCONST_ONEMETRE;
		let it=BlockThingsIterator.Create(self,r);
		while(it.next()){
			let m=HDMobBase(it.thing);
			if(!m||m==self||m.bfriendly!=bfriendly||!m.SquadTeammate()||distance3d(m)>r||!checksight(m))continue;
			int k=squadknow.find(m);
			if(k<squadknow.size())squadknowat[k]=level.time;else{squadknow.push(m);squadknowat.push(level.time);}
		}
	}
	bool SquadMateNear(double r,actor skip=null){
		let it=BlockThingsIterator.Create(self,r);
		while(it.next()){let m=HDMobBase(it.thing);if(m&&m!=self&&m!=skip&&m.bfriendly==bfriendly&&m.SquadTeammate()&&!m.squadselfish&&distance3d(m)<=r)return true;}
		return false;
	}
	//nearest living player (or HD bot) but skip; seen: only one it may target in sight, any direction
	actor SquadNearestPlayer(actor skip=null,bool seen=false){
		actor best=null;double bd=0;
		for(int i=0;i<MAXPLAYERS;i++){
			let p=playeringame[i]?BotBot.GetPMoOrBot(i):null;
			if(!p||p==skip||p.health<1||seen&&!ValidTarget(p,true,180))continue;
			double d=distance3dsquared(p);
			if(!best||d<bd){best=p;bd=d;}
		}
		return best;
	}
	//the nearest one in sight becomes the target; false = none
	bool SquadToNearestPlayer(actor skip=null){
		let best=SquadNearestPlayer(skip,true);
		if(!best)return false;
		lastenemy=target;target=best;
		lasttargetpos=best.pos;lasttargetradius=best.radius;lasttargetheight=best.height;lasttargetdist=distance3d(best);
		return true;
	}
	int squadworkat; //last tic it ran like that only for work (SquadWorkChase), not away from anyone (AI log)
	int squadfleeat; //last tic HD's chase ran away (CHF_FLEE or frightened; build.py NO_SPRINT list)
	int squadnobackat; //last tic SquadFaceGuard turned it side-on
	virtual bool SquadBusyMove(){return level.time-squadfleeat<12;} //running away, to cover, to reload, to help: may show the player its back (SquadFaceGuard)
	//marines never turn on a teammate: its stray shots (or frags) don't make it a target (hits from other monsters keep HD's retarget rolls)
	bool SquadMateOf(actor o){return o&&o!=self&&o.bfriendly==bfriendly&&SquadLadder.IsMarine(self)&&SquadLadder.IsMarine(o);}
	override bool OkayToSwitchTarget(actor other){
		if(SquadMateOf(other))return false;
		if(other is "HERPBot"&&other.bfriendly==bfriendly&&SquadLadder.IsMarine(self))return false; //nor on their own side's HERPs
		return super.OkayToSwitchTarget(other);
	}
	//a teammate as its target anyway (any other path): back to its last foe, else the nearest player (allies: HD's look picks the next monster)
	void SquadDropMate(){
		if(!SquadMateOf(target))return;
		actor back=lastenemy&&lastenemy.health>0&&!SquadMateOf(lastenemy)?lastenemy:null;
		if(!back&&!bfriendly)back=SquadNearestPlayer();
		target=back;lastenemy=null;
		if(back){lasttargetpos=back.pos;lasttargetradius=back.radius;lasttargetheight=back.height;}
	}
	int squadzerkgo; //berserk run starts then (level.time), before it stands injecting
	bool squadmpunch; //punching after a shove till the target is 2 m+ away (SquadCover.SquadShoveRoll)
	int squadzerkend; //last stand berserk: drops dead then (level.time), 0 = not berserk (SquadCover.SquadZerk)
	bool squadselfish; //ShellShade + chainsaw marines (+ berserk): no cover, no helping or being helped, no spotting tells, no ladders, no DERP kicks, no rushes (crossfire sidestep stays); shoves teammates out of its way
	int squadshoveat;
	//selfish: a teammate standing in its path within touching distance slides 1-1.5 m sideways off it (once per 0.5 s); called at the top of its chase
	void SquadSelfishShove(){
		if(!squadselfish||SquadLoner()||health<1||level.time<squadshoveat)return;
		vector2 fwd=AngleToVector(angle);
		let it=BlockThingsIterator.Create(self,radius+64);
		while(it.next()){
			let a=HDMobBase(it.thing);
			if(!a||a==self||a.health<1||a.bfriendly!=bfriendly||a.bdontthrust||a.pos.z>pos.z+height||pos.z>a.pos.z+a.height)continue;
			vector2 d=level.Vec2Diff(pos.xy,a.pos.xy);
			double ahead=d dot fwd,side=fwd.x*d.y-fwd.y*d.x; //side > 0 = on its left
			if(ahead<=0||ahead>radius+a.radius+16||abs(side)>=radius+a.radius)continue;
			vector2 away=side>=0?(-fwd.y,fwd.x):(fwd.y,-fwd.x);
			a.vel.xy=(away+fwd*0.3).unit()*frandom(1.,1.5)*HDCONST_ONEMETRE*SquadShove.SLIDE;
			A_StartSound("weapons/smack",CHAN_WEAPON,CHANF_OVERLAP,0.6);
			squadshoveat=level.time+TICRATE/2;
			return;
		}
	}
	bool squadhose,squadhoseon;double squadhoseval;
	bool SquadHoseRoll(){squadhoseval=frandom(0,10);return true;} //kept: morale moves the bar (sqai_hose at normal)
	bool SquadHoseOk(bool ammo){return squadhose&&squadhoseval<SquadMoodV(sqai_hose,"sqai_mrhose")&&!squadzerkend&&ammo&&!threat&&target&&target.health>0&&SquadSees(target)&&!SquadHoseStop();}
	void SquadHosePause(bool ammo){
		squadhoseon=SquadHoseOk(ammo);
		if(squadhoseon)A_SetTics(max(1,SquadAI.Secs(sqai_hose0,sqai_hose1)));
	}
	bool SquadHoseFire(bool ammo,statelabel st){
		if(!squadhoseon||!SquadHoseOk(ammo))return false;
		A_LeadTarget(lasttargetdist/getdefaultbytype("HDB_426").speed); //re-aim: the shotgun's shoot state has none
		setstatelabel(st);
		return true;
	}
}
//last stand berserk: yells like HD's berserk player (see/pain/death sound) every 2-4 s, keeps it unafraid, drops it dead at squadzerkend
class SquadPunchLatch:Thinker{ //per tic: the marine may be shooting, not chasing, when the target backs off
	HDMobBase mob;
	override void Tick(){
		if(mob&&mob.squadmpunch&&mob.health>0&&mob.target&&mob.target.health>0&&mob.distance3d(mob.target)<=2*HDCONST_ONEMETRE)return;
		if(mob)mob.squadmpunch=false;
		Destroy();
	}
}
class SquadZerkTimer:Thinker{
	HDMobBase mob;int yell;
	override void Tick(){
		if(!mob)Destroy();
		else if(mob.health<1){mob.squadzerkend=0;mob.bnopain=mob.default.bnopain;mob.squadselfish=mob is "ShellShadeMarine"||mob.SquadLoner();Destroy();}
		else if(level.time>=mob.squadzerkend){
			int blood=mob.maxbloodloss>0?mob.maxbloodloss:mob.spawnhealth();
			mob.DamageMobj(null,null,max(mob.health,blood-mob.bloodloss)+1,"bleedout",DMG_FORCED|DMG_NO_ARMOR|DMG_THRUSTLESS); //HD's bleed-out death, no last-second incap
		}else{
			mob.bfrightened=false;mob.threat=null;mob.stunned=0;
			static const statelabel ZERKOK[]={"see","squadzerk","squadzerkinj","falldown","standup"}; //anything else (aim, fire, reload, shove) = gun code: back to the run
			bool ok=false;for(int i=0;i<ZERKOK.size()&&!ok;i++){let st=mob.FindState(ZERKOK[i]);ok=st&&mob.InStateSequence(mob.curstate,st);}
			if(!ok)mob.setstatelabel("see");
			if(level.time>=yell){
				int w=random(0,2);
				mob.A_StartSound(w==0?mob.seesound:w==1?mob.painsound:mob.deathsound,CHAN_VOICE);
				yell=level.time+random(70,140);
			}
		}
	}
}
//the melee state for the SquadQuickChase marines (Thunder/BFG/chainsaw have their own); a mixin can't hold a state another mixin's class also defines
mixin class SquadMeleeState{
	states{
	melee:
		#### A 0 A_JumpIf(SquadShoveRoll(),"squadmshove");
		goto super::melee;
	}
}
//gun side (sqai_gunside): a shot leaving beside the body is turned to the spot the marine aims at (its eye line at the target's distance), so it still converges
class SquadMuzzle play{
	static vector2 Turn(actor me,vector3 from){
		let m=hdmobbase(me);
		if(!m||!m.SquadGunRight())return (0,0);
		double d=clamp(m.lasttargetdist,64,8192);
		vector3 aim=m.pos+(0,0,m.gunheight)+(cos(m.pitch)*cos(m.angle),cos(m.pitch)*sin(m.angle),-sin(m.pitch))*d;
		vector3 dd=level.Vec3Diff(from,aim);
		return (Actor.deltaangle(m.angle,VectorAngle(dd.x,dd.y)),-VectorAngle(dd.xy.length(),dd.z)-m.pitch);
	}
	static void Aim(actor me,actor shot){
		if(!shot)return;
		vector2 t=Turn(me,shot.pos);
		shot.angle+=t.x;shot.pitch+=t.y;
		let m=hdmobbase(me);
		if(m&&m.squaddownlock>level.time)m.SquadDownShot(shot,t);
	}
}
//you down in its view (sqai_downaim): A_StartAim waits sqai_downwind (DOWN_AIM hook), then till 3 s without a shot every bullet goes into
//your body's middle, bullet drop allowed for; shotgun pellets keep their spread round that point
extend class HDMobBase{
	int squaddownlock; //lock-on lasts till (level.time, 0 = none)
	virtual bool SquadExecuting(){return false;} //finishing off a downed foe (quickreact.zs)
	int SquadDownWind(int lag){
		squaddownlock=0;
		let p=HDPlayerPawn(target);
		if(!sqai_downaim||!SquadTeammate()||!p||p.incapacitated<1||p.health<1||!SquadSees(p))return lag;
		if(!SquadExecuting())lag=max(lag,int(SquadLatComp.Downwind(p)*TICRATE)); //finishing you off: HD's own aim time, its sprint does the rest
		squaddownlock=level.time+lag+3*TICRATE;
		return lag;
	}
	void SquadDownShot(actor shot,vector2 t){
		let p=HDPlayerPawn(target);
		if(!p||p.incapacitated<1||p.health<1){squaddownlock=0;return;}
		if(!SquadSees(p))return; //behind a corner, smoke or the dark: the shot goes where the marine aims, and the lock runs out
		squaddownlock=level.time+3*TICRATE; //held while it keeps shooting (hose bursts)
		vector3 d=level.Vec3Diff(shot.pos,p.pos+(0,0,p.height*0.5));
		double dist=max(1,d.xy.length()),wp=-VectorAngle(dist,d.z);
		if(shot.gravity&&shot.speed>0&&dist>shot.speed){ //the same drop sum as HD's DropAdjust
			int n=int(dist/shot.speed);if(shot.pushfactor)n=int(n*(1+shot.pushfactor));
			wp-=min(atan(n*(n+1)*0.5*shot.gravity/dist),80);
		}
		shot.angle+=deltaangle(angle+t.x,VectorAngle(d.x,d.y)); //marine's own aim line -> the body, offsets (pellets) kept
		shot.pitch+=wp-(pitch+t.y);
	}


}
//HD's Second Flesh crackle and scream on a marine: ends itself when that marine is gone (HD's own stops the game then)
class SquadFleshBeast:SecondFleshBeast{override void Tick(){if(!target){Destroy();return;}super.Tick();}}
