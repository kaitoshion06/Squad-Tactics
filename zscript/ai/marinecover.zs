// Squad Tactics wounded marines (flee, stims, Second Flesh) and fighting from cover (mixed in by SquadQuickReact)
mixin class SquadCover{
	//straight push away from a: HD's CHF_FLEE barely turns (wounded flee, pin flee, BFG backing off)
	void SquadPushAway(actor a,double minspeed=5){
		vector2 away=pos.xy-a.pos.xy;
		if(away==(0,0))return;
		away=away.unit();
		if(CheckMove(pos.xy+away*(radius+8)))vel.xy=away*max(vel.xy.length(),minspeed);
	}
	//wounded (bleeding, or under 60% health past 15 m / under 70% within 15 m): rolls on every hit from anything (you, frags, DERPs, teammates, falls), sqai_wndcool s apart.
	//Any distance (not ShellShade/chainsaw), 3 in 10 flee, only if a hiding spot is within 3 s run (else the stim roll instead) (to the nearest hiding spot 2-10 m away, else straight away): out of sight for 1 s = 5-15 m farther away out of sight (stim on the way if it would bleed out first), then Second Flesh till no wound or lasting injury is left, then a stim; still seen after 2.5-3.5 s = stim and fight.
	//No flee, within 15 m: 3 in 10 stim at once. Hit while healing = rolls again. 2 own stims (no item, HD's sounds + spent stim); a stim ends stun and pain flinches for 2 min.
	//Bleeding (or a closed wound under half health), player out of sight: Second Flesh (no stim after) once it has not heard the player closer than
	//its last known spot for 5 s and not seen the player for 5 s (not during an ambush hold unless bleeding); heard closer within 12 m while sealing = stops, 5 in 10 ambush; closer than 18 m it first backs off out of sight to 18 m (nowhere to go = heals there).
	bool squadpanicrun; //this run is a panic (teammates killed in view): no heal or stim at the end, straight back to fighting
	int squadwndstate; //0 none, 1 fleeing, 2 Second Flesh, 3 stim, 4 stim injected, 5 Second Flesh in a quiet moment, 6 building distance
	int squadwndsaw; //last tic it saw the player (0 = never: SquadAgo)
	int SquadAgo(int t){return t?level.time-t:1<<30;} //tics since t; 0 = never (a map's first seconds must not count as just seen/heard)
	int squadwndheard; //last tic it saw the player or heard them closer than its last known spot
	vector3 squadwndknown; //lasttargetpos last tic, to spot a hearing that moved it closer (moves under 8 units = HD's search drift)
	int squadwndtil; //flee give-up / next step time (level.time)
	int squadwndseen; //fleeing: last tic the player saw it
	int squadwndhp; //health last tic: a drop = hit by anything (HD's bleeding doesn't lower monster health)
	int squadwndnext; //next wound roll allowed (level.time)
	bool squadwndquiet; //backing off for a quiet heal: no stim after
	actor squadwndfrom; //what hurt it (newest wound's hostile source, else its target): flees out of its sight
	int squadwndout; //last wound roll (log): 1 fled to cover, 2 flee roll won but no cover in reach, 3 stim, 4 fights on, 5 not hurt enough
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
	int squadwndheardstop; //log: tic it stopped healing on hearing the player close
	vector2 squadpickfrom; //building distance: player spot when the route was picked
	//Cover while fleeing: walk out 12 ways in steps like HD's own path check (CheckMove, no drop or climb past step height),
	//take the first spot 2-10 m out the player's eyes can't see (head height, centre and both sides) that isn't much closer to the player; nearest wins.
	//route/walk step from the current (setxyz) spot, no drop past step height: CheckMove only catches straddling a ledge, a near-body-width step can land wholly in a pit
	bool SquadStepOk(vector2 np,int fl=PCM_DROPOFF|PCM_NOACTORS){
		vector2 mid=(pos.xy+np)*0.5;
		return checkmove(np,fl)&&min(getzat(np.x,np.y,0,GZF_ABSOLUTEPOS),getzat(mid.x,mid.y,0,GZF_ABSOLUTEPOS))>=pos.z-maxstepheight;
	}
	bool SquadFindCover(actor threat=null,double range=0,bool closer=false,actor also=null){ //threat: the player (target) by default, or a HERP (its own view cone); closer: spots nearer the player allowed (not within 4 m); also: hidden from this one too
		squadhascover=false;
		let herp=HERPBot(threat);
		if(!threat)threat=target;
		if(!threat)return false;
		vector3 eye=SquadEyeOf(threat);
		double mydist=distance2d(threat);
		vector3 p0=pos;
		double mdoh=maxdropoffheight;
		maxdropoffheight=maxstepheight;
		double step=radius*1.99,best=range>0?range:(herp?20:10)*HDCONST_ONEMETRE; //a HERP's cone is wide: look farther
		double a0=frandom(0,30);
		for(int a=0;a<12;a++){
			vector2 dir=angletovector(a0+a*30,1);
			vector2 p=p0.xy;
			for(double d=step;d<=best;d+=step){
				vector2 np=p0.xy+dir*d;
				setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS))); //step checks are against the floor it stands on
				if(!SquadStepOk(np))break;
				p=np;
				double td=level.Vec2Diff(np,threat.pos.xy).length();
				if(d<2*HDCONST_ONEMETRE||(closer?td<4*HDCONST_ONEMETRE:(!herp&&td<mydist*0.7)))continue; //a HERP can be flanked: behind it is out of view
				vector3 pt=(np,getzat(np.x,np.y,0,GZF_ABSOLUTEPOS)+height*0.85);
				if(herp?SquadHerpSees(herp,pt):SquadAnySees(eye,pt,threat))continue;
				if(also&&SquadPointSeen(also.pos+(0,0,also.height*0.5),pt,also))continue;
				best=d;squadcover=np;squadhascover=true;
				break;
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
			if(pd>squadwalkd){squadwalkd=pd;squadwalkspot=np;}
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
			if(!from.LineTrace(VectorAngle(dd.x,dd.y),dd.length(),-VectorAngle(dd.xy.length(),dd.z),TRF_THRUACTORS,eye.z-from.pos.z,data:t))return true;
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
			if(p&&p.health>0&&absangle(p.angle,p.AngleTo(self))<=65&&p.CheckSight(self))return true;
		}
		return false;
	}
	bool SquadPlayerSeesMe(){
		if(bfriendly)return SquadFoe(target)&&target.health>0&&target.checksight(self);
		for(int i=0;i<MAXPLAYERS;i++){
			let p=playeringame[i]?BotBot.GetPMoOrBot(i):null;
			if(p&&p.health>0&&checksight(p))return true;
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
		if(level.time>=squadmshovecd)return SquadAI.Roll(sqai_shove);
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
	int SquadRunTo(int flags,double speedmult,statelabel melee="squadnomelee"){ //melee null = HD's chase can't start a reload (reload run)
		super.A_HDChase(melee,null,flags|CHF_FLEE|CHF_DONTMOVE,speedmult*1.7);
		squadwndknown=lasttargetpos; //HD's own chase moves it (search drift, lingering sector sound): not a fresh hearing
		vector2 to=level.Vec2Diff(pos.xy,squadcover);
		double l=to.length();
		if(l<=radius){vel.xy*=0.5;return 2;}
		to/=l;
		if(!SquadStepOk(pos.xy+to*min(l,radius+8),0)){vel.xy=(0,0);squadcovert=0;squadhascover=false;return 0;} //another monster in the way
		double v=vel.xy.length()+speed*speedmult*1.7*0.16; //HD's own push per chase call
		vel.xy=to*min(v,l*0.12); //ease in so it stops on the spot
		A_FaceMovementDirection(0,20,20);
		return 1;
	}
	//Fighting from cover: player in sight = scoot (gun up, HD's chase still shoots on the way) to the nearest spot within 16 m
	//(one turn allowed) the player can't see, nearer to them or not (not within 4 m of them), then stay within 3 m of it (SquadLeash).
	//Hidden 1-3 s = peek: step out (up to 3 m) to the nearest spot with a line to where it last knew the player, shoot, scoot back.
	//Player sees the spot (flanked) = scoot to another, none = HD's AI till one turns up. Leaves cover after 35-60 s without seeing or hearing the player.
	int squadtc; //0 none, 1 running to cover, 2 at cover, 3 peeking
	vector2 squadtcpeekspot;
	int squadtcnext; //next peek (level.time)
	int squadtcpeekend; //peek gives up then (level.time)
	bool squadtcshot; //peek: went to attack
	vector2 squadtcspot;
	int squadtcpick; //next cover check (level.time)
	int squadtcgive; //running: give this spot up then (level.time)
	int squadtcforget; //tics without seeing/hearing the player before it leaves cover
	int squadtcknew; //last tic it saw or heard the player (SquadWounded)
	vector2 squadtcvia;bool squadtchasvia; //corner to run to first (SquadTcTurn)
	bool SquadTcFind(){
		squadtc=0;squadtchasvia=false;
		double l;
		if(SquadFindCover(null,sqai_coverrange*HDCONST_ONEMETRE*SquadAdapt.CoverX(),true))l=level.Vec2Diff(pos.xy,squadcover).length();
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
		double step=radius*1.99,best=sqai_coverrange*HDCONST_ONEMETRE*SquadAdapt.CoverX(),a0=frandom(0,30),got=0;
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
		if(squadtc==3){squadtc=1;squadtcgive=level.time+TICRATE*3;} //peeking: back behind cover
		return true;
	}
	bool SquadNadeSafe(actor g){
		vector2 spot;double run;
		if(squadtc){spot=squadtcspot;run=squadtc==1&&squadtchasvia?level.Vec2Diff(pos.xy,squadtcvia).length()+level.Vec2Diff(squadtcvia,spot).length():level.Vec2Diff(pos.xy,spot).length();}
		else if(squadwndstate==1&&squadhascover){spot=squadcover;run=level.Vec2Diff(pos.xy,spot).length();}
		else if(squadwndstate==2||squadwndstate==5){spot=pos.xy;run=0;} //healing where it stands
		else return false;
		let a=HDFragGrenade(g);let b=HDFragGrenadeRoller(g);
		int left=140-(a?a.fuze:b?b.fuze:140);
		if(SquadRunTics(run)+TICRATE/2>left)return false;
		//where it blows: here or rolled out along its path (HD's ground friction ~0.9 a tic = ~10x its speed; in the air: speed x fall time first), walls stop it
		double v=g.vel.xy.length(),d=v*10;
		if(a&&g.pos.z>g.floorz){double gr=max(g.GetGravity(),0.1);d+=v*(g.vel.z+sqrt(max(0,g.vel.z*g.vel.z+2*gr*(g.pos.z-g.floorz))))/gr;}
		d=min(d,v*left);
		if(d>8){FLineTraceData t;if(g.LineTrace(VectorAngle(g.vel.x,g.vel.y),d,0,TRF_THRUACTORS,1,data:t))d=max(0,t.Distance-4);}
		vector2 dir=v>0?g.vel.xy/v:(0,0);
		for(int i=0;i<3;i++){ //now, halfway, stop
			vector2 bxy=g.pos.xy+dir*d*i*0.5;
			if(SquadBlastReaches((bxy,i?getzat(bxy.x,bxy.y,0,GZF_ABSOLUTEPOS)+1:g.pos.z+g.height*0.5),spot))return false;
			if(d<=8)break;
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
		if(SquadFightLog.AttackedNear(self,target,sqai_lonehear*HDCONST_ONEMETRE)){SquadLoneStop(1);return;} //someone else shot at you or hit you: courage back at once
		if(level.time<squadlonecheck)return;
		squadlonecheck=level.time+TICRATE;
		if(SquadMateNear(sqai_lonenear*HDCONST_ONEMETRE)){SquadLoneStop(3);return;}
		if(SquadFightLog.FoughtNear(self,target,sqai_lonehear*HDCONST_ONEMETRE)){
			squadlonestep=squadlonestep>0?squadlonestep*2:1./((1<<clamp(int(sqai_lonebrave),1,20))-1);
			squadlonec+=squadlonestep;
			if(squadlonec>=0.999){SquadLoneStop(1);return;}
		}else squadlonestep=0; //a quiet second: the build-up starts small again (what it has gathered stays)
	}
	bool SquadMateNear(double r,actor skip=null){
		let it=BlockThingsIterator.Create(self,r);
		while(it.next()){let m=HDMobBase(it.thing);if(m&&m!=self&&m!=skip&&m.bfriendly==bfriendly&&m.SquadTeammate()&&!m.squadselfish&&distance3d(m)<=r)return true;}
		return false;
	}
	bool SquadTakeCover(statelabel missilestate,int flags,double speedmult){
		if(squadtc==2&&SquadOnBarrel())return false; //at cover, shooting a barrel by you: stays there (leashed to it); on the way to cover = HD's AI shoots it, cover picked again after
		if(sqai_coverrange<=0||squadraised||health<1||!SquadFoe(target)||target.health<1){squadtc=0;return false;}
		if(squadrushtil||level.time<squadrushcool){squadtc=0;return false;} //rushing the player, or rushed within sqai_rushnocover s: no cover
		if(squadhitat&&!checksight(target))return false; //hit them, now hidden: the rush roll first (SquadRush, later this call)
		if(squadtc&&level.time-squadtcknew>squadtcforget){squadtc=0;return false;} //lost the player long enough: HD's AI
		bool seen=checksight(target);
		if(!squadtc&&!seen&&level.time-squadwndsaw>=sqai_coverengaged*TICRATE)return false; //engaged = saw the player within 3 s
		if(level.time>=squadtcpick&&(seen||!squadtc)){
			squadtcpick=level.time+TICRATE;
			if(!squadtc){if(SquadTcFind())squadtcforget=int(SquadAI.Secs(sqai_coverforget0,sqai_coverforget1)*SquadAdapt.X(SquadAdapt.SA_LONG,sqai_adlonghold));}
			else if(SquadAnySees(SquadEyeOf(target),(squadtcspot,getzat(squadtcspot.x,squadtcspot.y,0,GZF_ABSOLUTEPOS)+height*0.85)))SquadTcFind(); //flanked
		}
		if(squadtc==2){ //at cover: HD's AI (leashed to the spot) while the player is in view
			if(SquadNadeStay(squadnadesafeg)){SquadTcMove(squadtcspot,missilestate,flags,speedmult);return true;} //frag about to blow: on the spot, no wandering or peeks
			if(seen){squadtcnext=max(squadtcnext,level.time+SquadAI.Secs(sqai_peek0,sqai_peek1));return false;}
			if(squadlone)return false; //alone: no peeks
			if(level.time<squadtcnext)return false;
			if(!SquadTcPeekFind()){squadtcnext=level.time+TICRATE;return false;}
			squadtc=3;squadtcpeekend=level.time+TICRATE*3;squadtcshot=false;
		}
		if(squadtc==3){
			if(squadtcshot||level.time>=squadtcpeekend){squadtc=1;squadtcgive=level.time+TICRATE*3;} //shot (or nothing to shoot): back to cover
			else{
				statelabel ms=missilestate;
				if(!SquadGunClear())ms=null; //eyes round the corner before the gun: no shot into the cover
				int r=SquadTcMove(squadtcpeekspot,ms,flags,speedmult);
				if(r==3)squadtcshot=true;
				else if(r==0)squadtcpeekend=0;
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
		static const string GSPR[]={"PLAY","ALY3","ALY5","ALY9","AL11","ALY8","ALY6"}; //Doomguy, ZM66/SMG, Hunter, rocket, Slayer, Thunder Buster, Vulcanette (pistol, BFG: centred)
		static const double GPX[]={4,8,8,7,7,10,9};
		for(int i=0;i<GSPR.size();i++)if(sprite==GetSpriteIndex(name(GSPR[i])))squadgunpxv=GPX[i];
	}
	clearscope double SquadGunPx(){return sqai_gunside?squadgunpxv*scale.x:0;}
	override double SquadGunRight(){return SquadGunPx();}
	override vector3 SquadGunPos(){return (angletovector(angle-90,SquadGunRight()),gunheight);}
	override void SquadGunTick(){SquadGunLook();}
	//gun offset standing at a spot facing a point
	clearscope vector2 SquadGunAt(vector2 at,vector3 look){double s=SquadGunPx();if(!s)return (0,0);vector2 d=level.Vec2Diff(at,look.xy);return angletovector(VectorAngle(d.x,d.y)-90,s);}
	bool SquadWallNear(vector3 at){
		if(sqai_wallm<=0)return false;
		vector3 e=pos+SquadGunPos(),dd=level.Vec3Diff(e,at);
		return dd!=(0,0,0)&&SquadLineFrom(e,e+dd.unit()*sqai_wallm*HDCONST_ONEMETRE,target)==2; //wall or solid prop
	}
	bool SquadGunClear(){
		vector3 at=checksight(target)?target.pos+(0,0,target.height*0.6):lasttargetpos+(0,0,lasttargetheight*0.7);
		return SquadLineFrom(pos+SquadGunPos(),at,target)==0;
	}
	//nearest spot within 3 m of the cover (8 ways, HD's step check) with a clear line from its gun to where it last knew the player's head
	bool SquadTcPeekFind(){
		vector3 eye=lasttargetpos+(0,0,target.height*0.8);
		vector3 p0=pos;
		double mdoh=maxdropoffheight;
		maxdropoffheight=maxstepheight;
		double step=radius*1.99,best=sqai_peekrange*HDCONST_ONEMETRE,a0=frandom(0,45);
		bool got=false;
		for(int a=0;a<8;a++){
			vector2 dir=angletovector(a0+a*45,1);
			vector2 p=squadtcspot;
			for(double d=step;d<=best;d+=step){
				vector2 np=squadtcspot+dir*d;
				setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)));
				if(!SquadStepOk(np))break;
				p=np;
				if(SquadLineFrom((np+SquadGunAt(np,eye),getzat(np.x,np.y,0,GZF_ABSOLUTEPOS)+gunheight),eye,target))continue;
				best=d;squadtcpeekspot=np;got=true;
				break;
			}
		}
		setxyz(p0);
		maxdropoffheight=mdoh;
		return got;
	}
	//tics to run a distance. shortcut: 4.6 units/tic measured on a ZM66 marine (speed 16), scaled by speed; measure others if timing looks off
	int SquadRunTics(double dist){return int(dist/max(speed*0.29,1.));}
	//HD's monster bleeding: every 32 tics each open wound adds its width to bloodloss and closes by its regenrate; dead at maxbloodloss (else spawn health)
	bool SquadBleedsOut(int tics){
		array<double> dep,wid;double rr=1;
		let it=ThinkerIterator.Create("HDBleedingWound");HDBleedingWound w;
		while(w=HDBleedingWound(it.Next()))if(w.bleeder==self&&w.depth>0){dep.push(w.depth);wid.push(w.width);rr=w.regenrate;}
		int hp=(maxbloodloss>0?maxbloodloss:spawnhealth())-bloodloss;
		int rg=squadwndregen?int(sqai_stimtime*TICRATE)-squadwndregen.age:0; //a working stim puts 8 blood a second back
		for(int t=0;t<tics;t+=32){
			for(int i=0;i<dep.size();i++)if(dep[i]>0){hp-=int(wid[i]);dep[i]-=rr;}
			if(t<rg)hp+=int(sqai_stimheal*32/TICRATE);
			if(hp<1)return true;
		}
		return false;
	}
	void SquadWndStim(){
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
		let b=spawn("SecondFleshBeast",pos,ALLOW_REPLACE); //HD's crackle + scream; its player-only part ends itself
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
	HDMobBase squadhelp,squadhelpdone; int squadhelptil,squadhelplook,squadhelpgive; double squadhelpbest; //helper side
	int squadhelpplan,squadhelpend,squadhelpck;bool squadhelpstraight; //next route check (level.time), gives this patient up then (walks and waits), next "straight now?" check and its answer
	actor squadhelpby; int squadhelpbyat; //patient side: who helps it; the claim lapses then (level.time)
	override bool SquadDownedFor(actor by){
		if(squadselfish||health<1||SquadZed()||!InStateSequence(curstate,ResolveState("falldown")))return false;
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
		if(r==-1){SquadHelpWalkEnd(String.Format("gave up (why %d)",squadrw.why));return -1;}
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
			double r=sqai_helprange*HDCONST_ONEMETRE;
			let it=BlockThingsIterator.Create(self,r);
			while(it.next()){
				let m=HDMobBase(it.thing);
				if(!m||m==self||m==squadhelpdone||m.bfriendly!=bfriendly||distance3d(m)>r||!m.SquadDownedFor(self))continue;
				if(!SquadAI.Roll(sqai_helpchance)){squadhelpdone=m;continue;} //rolled once per downed teammate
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
			if(level.time>=squadhelpgive){SquadHelpWalkEnd("no closer");squadhelpdone=squadhelp;squadhelp=null;return false;} //sqai_helpgiveup s without getting closer: can't get there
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
			if(hr<0){squadhelpdone=squadhelp;squadhelp=null;return false;}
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
		squadhelpdone=squadhelp;squadhelp=null;squadcovert=0;
		return true;
	}
	bool SquadWounded(int flags,double speedmult){
		if(squadwndnopain){ //HD resets bnopain on getting up, so hold it here
			bnopain=level.time<squadwndnopain||default.bnopain;
			if(level.time>=squadwndnopain)squadwndnopain=0;
		}
		if(SquadZed()||health<1)return false;
		bool seen=SquadFoe(target)&&target.health>0&&checksight(target);
		if(seen)squadwndsaw=squadwndheard=level.time;
		//heard = the last known spot jumped 2 m+ (a sound or a teammate's tell); HD drifts an unseen spot a few units every tic, that isn't hearing
		bool jumped=level.Vec3Diff(squadwndknown,lasttargetpos).length()>2*HDCONST_ONEMETRE;
		if(!seen&&jumped&&level.Vec3Diff(pos,lasttargetpos).length()<level.Vec3Diff(pos,squadwndknown).length())squadwndheard=level.time;
		if(seen||jumped)squadtcknew=level.time; //cover: saw or heard the player
		squadwndknown=lasttargetpos;
		bool hit=health<squadwndhp;squadwndhp=health;
		if(!squadwndstate)squadpanicrun=false;
		if(SquadRwOf(SRW_COVER)&&(squadcrfor==1?squadwndstate!=1:!InStateSequence(curstate,ResolveState("squadreloadrun"))))SquadCrStop(); //its flee or reload run ended
		if(!sqai_wounded&&!squadpanicrun){squadwndstate=0;return false;} //off: the saw/heard bookkeeping above still runs (cover, flanking use it)
		if(hit&&(squadwndstate==2||squadwndstate==5)){squadwndstate=0;squadwndquiet=false;} //hurt mid-heal: decides again
		if(
			!squadwndstate&&!seen
			&&(level.time>=squadholdtil||HDBleedingWound.findbiggest(self)) //an ambush hold runs its course unless it's bleeding
			&&SquadAgo(squadwndheard)>=sqai_quietheard*TICRATE&&SquadAgo(squadwndsaw)>=sqai_quietseen*TICRATE
			&&(HDBleedingWound.findbiggest(self)||(health<spawnhealth()*sqai_quiethp/10&&HDBleedingWound.findbiggest(self,HDBW_FINDPATCHED))) //closed wounds only when badly hurt
		){
			squadwndstate=5;squadwndtil=level.time;
			if(target&&distance2d(target)<sqai_quietfar*HDCONST_ONEMETRE){squadwndstate=6;squadwndquiet=true;squadwndfar=sqai_quietfar*HDCONST_ONEMETRE;squadhascover=false;squadwndrun=level.time;} //too close: back off first
			squadholdtil=-1;squadrushtil=0;squadboomat=0; //drop other plans
		}
		if(!squadwndstate){
			if(!hit||level.time<squadwndnext)return false;
			squadwndnext=level.time+int(sqai_wndcool*TICRATE); //menu: time between wound rolls
			squadwndfrom=target;
			HDBleedingWound bw;let bi=ThinkerIterator.Create("HDBleedingWound");int ba=TICRATE*3;
			while(bw=HDBleedingWound(bi.Next()))if(bw.bleeder==self&&bw.age<=ba&&bw.source&&bw.source!=self&&bw.source.health>0&&IsHostile(bw.source)){ba=bw.age;squadwndfrom=bw.source;}
			squadwndout=5;
			bool bleeding=!!HDBleedingWound.findbiggest(self);
			bool far=!target||distance3d(target)>sqai_wndfar*HDCONST_ONEMETRE;
			if(bleeding||health<spawnhealth()*(far?sqai_wndfarhp:sqai_wndnearhp)/10){
				bool brave=SquadBrave(); //enough teammates close: no flee roll, only the stim-and-fight roll
				bool fearstim=bNOFEAR&&squadwndstims<sqai_stims&&SquadAI.Roll(sqai_wndfearstim); //fearless: own stim roll first, else the usual rolls
				bool flee=!fearstim&&!squadselfish&&!brave&&SquadAI.Roll(sqai_wndflee);
				squadwndout=flee?2:4;
				if(fearstim){squadwndout=3;SquadWndStim();}
				else if(flee&&SquadFindCover(squadwndfrom)&&SquadRunTics(level.Vec2Diff(pos.xy,squadcover).length())<=TICRATE*3){squadwndout=1;squadtc=0;squadwndstate=1;squadwndquiet=false;squadwndrun=level.time;squadwndfar=0;squadwndtil=level.time+SquadAI.Secs(sqai_wndfleet0,sqai_wndfleet1);squadwndseen=level.time;squadcovert=0;}
				else if((!far||squadselfish||flee||brave)&&SquadAI.Roll(sqai_wndstim)){squadwndout=3;SquadWndStim();} //no hiding spot in 3 s reach: stays and fights (stim roll)
			}
			if(!squadwndstate)return false;
			squadholdtil=-1;squadrushtil=0;squadboomat=0; //drop other plans
		}
		if((squadwndstate==1||squadwndstate==6)&&sqai_wndrun>0&&level.time-squadwndrun>=sqai_wndrun*TICRATE){ //ran too long: stop
			squadwndgaveup=level.time;squadwndback=0;
			actor th=squadwndfrom&&squadwndfrom.health>0?squadwndfrom:target;
			if(!(th&&th.checksight(self))){squadwndstate=2;squadwndtil=level.time;return true;} //hidden: heal here
			if(!squadwndquiet&&HDBleedingWound.findbiggest(self)&&!squadwndregen){SquadWndStim();return !!squadwndstate;} //seen and bleeding: stim, then fight
			squadwndstate=0;squadwndquiet=false;return false; //seen: fight
		}
		if(squadwndstate==1){ //flee: hiding spot if any, else HD's own flee plus a straight push away (HD's CHF_FLEE barely turns, see the BFG marine)
			actor th=squadwndfrom&&squadwndfrom.health>0?squadwndfrom:target;
			if(th&&th.checksight(self))squadwndseen=level.time;
			if(!th||!target||level.time-squadwndseen>=sqai_wndhidden*TICRATE){ //escaped: get 5-15 m farther away out of sight, then heal
				squadwndstate=6;if(squadwndfar<=0)squadwndfar=target?distance2d(target)+frandom(sqai_wndaway0,sqai_wndaway1)*HDCONST_ONEMETRE:0;squadhascover=false; //first goal kept: chasing it doesn't push it farther
				return true;
			}
			if(SquadRwOf(SRW_COVER)){ //route round corners: keeps it while the spot stays hidden, the time limit runs from the walk's length
				squadwndtil=max(squadwndtil,squadcrend+TICRATE);
				if(th&&level.time>=squadcrcheck){
					squadcrcheck=level.time+TICRATE;
					vector2 v=squadrw.goal;
					if(SquadAnySees(SquadEyeOf(th),(v,level.PointInSector(v).floorplane.ZAtPoint(v)+squadrtz),th)){SquadCrStop();squadhascover=false;squadcovert=0;} //you moved and see it now: picks again (same check height as the pick)
				}
			}
			if(level.time>=squadwndtil){if(squadpanicrun){squadwndstate=0;return false;}SquadWndStim();return true;} //panic: fights; couldn't break sight in 2.5-3.5 s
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
		if(squadwndstate==6){ //building distance out of sight: keeps its route till there or blocked, re-picks early only if the player moves 2 m
			if(!target||distance2d(target)>=squadwndfar){squadwndstate=2;squadwndtil=level.time;return true;}
			if(seen){squadwndstate=1;squadwndtil=level.time+SquadAI.Secs(sqai_wndfleet0,sqai_wndfleet1);squadwndseen=level.time;squadcovert=0;return true;} //spotted: cover again
			if(!squadhascover||level.Vec2Diff(squadpickfrom,target.pos.xy).length()>2*HDCONST_ONEMETRE){
				squadpickfrom=target.pos.xy;
				if(!SquadFindAway()){squadwndstate=2;squadwndtil=level.time;return true;} //nowhere farther out of sight: heal here
				if(SquadBleedsOut(SquadRunTics(squadwndfar-distance2d(target)))){ //would bleed out before getting there
					if(squadwndstims<sqai_stims&&!squadwndregen){squadwndback=6;SquadWndStim();return true;} //stim now, then carry on
					squadwndstate=2;squadwndtil=level.time;return true; //no stim to help: seal the wounds here
				}
			}
			int r=SquadRunTo(flags,speedmult);
			if(r==0){squadwndstate=2;squadwndtil=level.time;} //a teammate in the way: heal here, not a re-plan every tic
			else if(r==2)squadhascover=false; //leg end: pick on from here
			return true;
		}
		frame=0; //standing still while treating itself
		if((squadwndstate==2||squadwndstate==5)&&!seen&&squadwndheard==level.time&&level.Vec3Diff(pos,lasttargetpos).length()<sqai_healhear*HDCONST_ONEMETRE){ //heard you close in: stop at once
			squadwndstate=0;squadwndquiet=false;squadwndheardstop=level.time;
			if(SquadAI.Roll(sqai_healambush)){ //ambush: hold still, shoots 0.25 s after seeing you (as the hearing hold)
				squadholdtil=level.time+SquadAI.Secs(sqai_holdnear0,sqai_holdnear1);
				squadqr=1;squadspotted=0;squadforcehp=0;squadreact=SquadAI.Secs(sqai_holdsight0,sqai_holdsight1)+SquadExtraAim();
			}
			return false;
		}
		if(squadwndstate==2||squadwndstate==5){ //one Second Flesh per wound, about 1.4 s each, until none is left
			if(level.time<squadwndtil)return true;
			if(seen){squadwndstate=0;return false;} //player in sight: finish the current dose, then fight (quiet rule resumes later)
			if(!SquadSealOne()){
				if(squadwndstate==5||squadwndquiet||squadpanicrun){squadwndstate=0;squadwndquiet=false;return false;}
				SquadWndStim();return true;
			}
			squadwndtil=level.time+50;
			return true;
		}
		if(squadwndstate==3&&level.time>=squadwndtil-20){ //stim: inject at 10 tics, drop the spent one at 30 (HD's own effects)
			squadwndstate=4;
			squadwndstims++;
			SquadStimEffect();
		}else if(squadwndstate==4&&level.time>=squadwndtil){
			let s=spawn("SpentStim",pos+(0,0,height*0.5),ALLOW_REPLACE);
			if(s){s.target=self;s.angle=angle;s.vel=(RotateVector((2,0),angle+frandom(-60,60)),2);s.A_StartSound("misc/stimdrop",CHAN_VOICE);}
			squadwndstate=squadwndback;squadwndback=0;squadcovert=0;squadhascover=false;
			return !!squadwndstate; //straight back to fighting, or on with building distance
		}
		return true;
	}
	//Covering fire: a teammate that reloads, heals or flees gets one marine (within sqai_cfrange m, after the player but not seeing
	//him, a clear gun line to his last known spot) standing and shooting bursts at that spot till it's done + 1 s.
	actor squadcfby; int squadcfbyat; //needy side: who covers it; the claim lapses then (level.time)
	HDMobBase squadcffor; int squadcfend,squadcflook,squadcfshot; //covering side
	override bool SquadTeammate(){return health>0&&!SquadZed();}
	//saw 2+ teammates killed within sqai_panicwin s of each other: flee from the killer (else its target) like a wounded marine, to cover within 3 s run, else away
	override void SquadPanic(actor src,double chance){
		if(health<1||SquadZed()||squadselfish||bNOFEAR||squadwndstate||!SquadAI.Roll(chance))return;
		actor th=src&&src!=self&&src.health>0&&SquadFoe(src)?src:target&&target.health>0&&SquadFoe(target)?target:null;
		if(!th)return;
		if(SquadFindCover(th)&&SquadRunTics(level.Vec2Diff(pos.xy,squadcover).length())>TICRATE*3)squadhascover=false; //too far: runs straight away
		squadwndfrom=th;squadpanicrun=true;squadwndstate=1;squadwndquiet=false;squadwndrun=level.time;squadwndfar=0;squadwndtil=level.time+SquadAI.Secs(sqai_wndfleet0,sqai_wndfleet1);squadwndseen=level.time;squadcovert=0;squadtc=0;
		squadholdtil=-1;squadrushtil=0;squadboomat=0; //drop other plans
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
	override bool SquadNeedsCover(actor by){
		if(squadselfish||health<1||SquadZed())return false;
		bool need=squadwndstate||squadhelp||InStateSequence(curstate,ResolveState("squadreloadrun"));
		for(int i=0;!need&&i<15;i++)need=InStateSequence(curstate,ResolveState(SQUADNOKICK[i])); //reload + chamber states
		if(!need||(squadcfby&&squadcfby!=by&&squadcfby.health>0&&level.time<squadcfbyat))return false;
		squadcfby=by;squadcfbyat=level.time+TICRATE;
		return true;
	}
	//hose stops for a teammate in the line (it skips HD's friendly check and the sidestep) and while running to cover or peeking (one burst, then back)
	override bool SquadHoseStop(){return squadtc==1||squadtc==3||(target&&SquadLineFrom(pos+SquadGunPos(),target.pos+(0,0,target.height*0.6),target,0.5*HDCONST_ONEMETRE)!=0);} //teammate or wall in the line
	bool SquadCfLine(){return !SquadLineFrom(pos+SquadGunPos(),lasttargetpos+(0,0,lasttargetheight*0.67),target);} //not into a wall or a teammate
	bool SquadCoverFire(statelabel missilestate,int flags,double speedmult){
		if(sqai_cfrange<=0||squadlone||squadtc==1||squadtc==3||squadfl||squadrushtil||!SquadFoe(target)||target.health<1||SquadZed()||checksight(target)||!SquadCfLine()){squadcffor=null;return false;}
		if(level.time>=squadcflook){
			squadcflook=level.time+10;
			double r=sqai_cfrange*HDCONST_ONEMETRE*SquadAdapt.X(SquadAdapt.SA_CLEAN,sqai_adcfrange);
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
			squadcfshot=level.time+int(SquadAI.Secs(sqai_cfgap0,sqai_cfgap1)*SquadAdapt.X(SquadAdapt.SA_CLEAN,sqai_adcfgap));
			A_FaceLastTargetPos(180,gunheight,lasttargetheight*0.7);
			A_ThrowOffAim(3); //spray round the spot
			if(FindState("shoot"))setstatelabel("shoot");else setstatelabel(missilestate);
		}
		return true;
	}
	//Reload run: a reload that starts while the player can see it waits; it runs to the nearest spot within sqai_reloadcover m
	//the player's eyes can't see (not much nearer the player), then the reload goes on from the same state. No spot = reloads where it is.
	int squadrlskip; //no new reload run before then (level.time)
	int squadrlgive; //give the run up then (level.time)
	state squadrlback; //reload state to go on from
	bool squadrlin; //chase calls inside this reload already checked
	bool SquadReloadDuck(){
		if(squadselfish||sqai_reloadcover<=0||level.time<squadrlskip||squadraised||health<1||squadwndstate||!SquadFoe(target)||target.health<1||!SquadPlayerSeesMe())return false;
		squadrlskip=level.time+TICRATE*2;
		if(!SquadFindCover(null,sqai_reloadcover*HDCONST_ONEMETRE))return false;
		squadrlback=curstate;
		squadrlgive=SquadRwOf(SRW_COVER)?squadcrend:level.time+SquadRunTics(level.Vec2Diff(pos.xy,squadcover).length())*2+TICRATE;
		setstatelabel("squadreloadrun");
		return true;
	}
	//top of every marine's A_HDChase: the first chase call of a reload (HD's reload states start with a plain chase call, before any ammo moves)
	bool SquadReloadChase(){
		if(target&&checksight(target))squadtacsaw=level.time; //tactical reload: last tic it saw its target (top of every chase)
		for(int i=0;i<12;i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i]))){ //reload .. reloadthunder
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
	//sees the player holds still meanwhile, none = nobody holds. Only one of the two finds a spot = the old flank, the other holds.
	HDMobBase squadflmate; //the other half of a pincer (tests, AI log)
	int squadfl; //0 none, 1 to the corner, 2 to the spot, 3 route walk (SRW_FLANK) to the spot
	vector2 squadflspot,squadflvia;
	int squadflgive,squadflnext; //give up then, next try (level.time)
	HDMobBase squadflpin;
	double squadflroute;
	int squadflend; //why the last one ended (tests): 1 there, 2 late, 3 teammate down, 4 saw the player (last-known flank), 5 route walk gave up
	void SquadFlStop(){squadfl=0;SquadRwEnd(SRW_FLANK);}
	bool squadflblind; //flanking the last known spot
	vector3 squadflknown;int squadflheard; //lasttargetpos last call, last time it jumped 2 m+
	override bool SquadFlanking(){return squadfl&&health>0&&level.time<squadflgive;} //downed mid-walk: its chase stops, so the give-up time ends the claim
	override bool SquadFlankPin(int til){ //true = one of ours, free to hold the player's attention
		if(health<1||squadfl||squadselfish||SquadZed())return false;
		if(til>0&&til>squadholdtil)squadholdtil=til; //til 0 = only asking (0 would mean "hold not rolled yet")
		return true;
	}
	//side 0 = either way round from pa, 1/-1 = only that way (a pincer's halves)
	static bool SquadFlSide(double pa,double a,int side){return absangle(pa,a)>=sqai_flankangle&&(!side||(deltaangle(pa,a)>0)==(side>0));}
	bool SquadFlankOk(vector2 np,double pa,vector3 aim,double far,int side=0){
		vector2 d=level.Vec2Diff(aim.xy,np);
		double td=d.length();
		if(td<4*HDCONST_ONEMETRE||td>far||!SquadFlSide(pa,VectorAngle(d.x,d.y),side))return false;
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
		double step=radius*1.99,best=sqai_flankwalk*HDCONST_ONEMETRE,a0=frandom(0,30);
		squadflroute=0;
		for(int a=0;a<12;a++){
			vector2 dir=angletovector(a0+a*30,1);
			vector2 p=p0.xy;
			double leg=0;
			for(double e=step;e<best;e+=step){
				vector2 np=p0.xy+dir*e;
				setxyz((p,getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)));
				if(!SquadStepOk(np))break;
				p=np;leg=e;
				if(SquadFlankOk(np,pa,aim,far,side)){best=squadflroute=e;squadflspot=np;squadfl=2;break;}
			}
			if(leg<radius*4||leg>=best)continue;
			for(int b=0;b<8;b++){
				vector2 dir2=angletovector(a0+b*45,1);
				vector2 q=p;
				for(double e=step;leg+e<best;e+=step){
					vector2 nq=p+dir2*e;
					setxyz((q,getzat(q.x,q.y,0,GZF_ABSOLUTEPOS)));
					if(!SquadStepOk(nq))break;
					q=nq;
					if(SquadFlankOk(nq,pa,aim,far,side)){best=squadflroute=leg+e;squadflspot=nq;squadflvia=p;squadfl=1;break;}
				}
			}
		}
		setxyz(p0);
		maxdropoffheight=mdoh;
		return squadflroute>0;
	}
	bool SquadFlank(int flags,double speedmult){
		if(sqai_flankrange<=0||SquadZed()||health<1||squadwndstate||!SquadFoe(target)||target.health<1||HDBleedingWound.findbiggest(self)){SquadFlStop();return false;} //hurt is fine, bleeding (unpatched) is not, also mid-walk
		if(squadflknown!=(0,0,0)&&level.Vec3Diff(squadflknown,lasttargetpos).length()>2*HDCONST_ONEMETRE)squadflheard=level.time; //HD's drift of an unseen spot is a few units a tic: not "heard"
		squadflknown=lasttargetpos;
		if(!squadfl){
			if(squadlone)return false; //alone in cover: no flank
			bool sees=checksight(target),fresh=sees||level.time-squadwndsaw<=TICRATE*3;
			bool known=sqai_flanklast>0&&level.time-max(squadwndsaw,squadflheard)<=sqai_flanklast*TICRATE;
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
			if(!pin)pin=blind;
			if(!pin)return false;
			squadflnext=level.time+SquadAI.Secs(sqai_flankwait0,sqai_flankwait1);
			if(!SquadAI.Roll(SquadAdapt.Add(SquadAdapt.SA_LONG,sqai_flankchance,sqai_adlongflank))||!SquadFlankFind(pin)){squadfl=0;return false;}
			squadflpin=pin;squadtc=0;squadholdtil=-1;
			squadflgive=level.time+SquadRunTics(squadflroute)*2+TICRATE*2;
		}
		if(level.time>=squadflgive||squadflpin&&squadflpin.health<1){squadflend=level.time>=squadflgive?2:3;if(squadfl==3)SquadAILog.Mob(self,String.Format("flank: route walk %s",squadflend==2?"too late":"teammate down"));SquadFlStop();return false;} //late or teammate down
		if(squadflblind&&checksight(target)){squadflend=4;SquadFlStop();return false;} //came round onto the player: HD's AI fights
		if(!squadflblind&&squadflpin)squadflpin.SquadFlankPin(level.time+10); //last known spot: the teammate keeps closing in too
		if(squadfl==3){
			int w=SquadRwStep(SRW_FLANK,squadflspot,clamp(speedmult,0.5,3));
			if(w==3){SquadRwAgain();w=1;} //another behaviour had it for a while: a fresh route from here
			if(w<=0){SquadAILog.Mob(self,String.Format("flank: route walk gave up (why %d)",w<0&&squadrw?squadrw.why:0));squadflend=5;SquadFlStop();return false;}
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
			double sm=1.7*1.35; //HD's hurry (like the DERP rush run), 35% faster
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
			||distance3d(target)>sqai_zerkrange*HDCONST_ONEMETRE||!HDBleedingWound.findbiggest(self)||!checksight(target)
		)return false;
		squadzerkroll=level.time+int(sqai_zerkroll*TICRATE);
		let op=HDOperator(self);
		if(!SquadAI.Roll((self is "VulcanetteMarine"||(op&&abs(op.wep)==HDOperator.HDMW_ROCKET))?sqai_zerkchance2:sqai_zerkchance))return false;
		A_StartSound("misc/injection",CHAN_WEAPON,CHANF_OVERLAP);
		let s=spawn("SpentZerk",pos+(0,0,height*0.5),ALLOW_REPLACE);
		if(s){s.target=self;s.angle=angle;s.vel=(RotateVector((2,0),angle+frandom(-60,60)),2);s.A_StartSound("misc/stimdrop",CHAN_VOICE);}
		deathdrop(); //HD's own gun drop (sets bhasdropped, so death only drops the leftovers)
		let it=BlockThingsIterator.Create(self,radius+32);
		while(it.Next()){let w=HDWeapon(it.thing);if(w&&!w.owner&&w.GetAge()<1)w.vel=(vel.xy+RotateVector((frandom(2,5),0),angle+frandom(-70,70)),frandom(1,3));} //tossed aside 1-3 m (HD's drop barely moves it)
		bsolid=true; //the shotgunner's deathdrop starts with A_NoBlocking
		if(self is "ShotgunMarine")squadskin=GetSpriteIndex("ALY1");
		squadselfish=true; //no cover, helping, ladders, DERP kicks or rushes (the ShellShade gates)
		health=spawnhealth();bloodloss=0;stunned=0;bnopain=true;bfrightened=false;
		squadzerkgo=level.time+random(39,49); //stands still 1.1-1.4 s injecting
		squadzerkend=squadzerkgo+SquadAI.Secs(sqai_zerktime0,sqai_zerktime1);
		let z=new("SquadZerkTimer");z.mob=self;
		squadnadeat=0;squadholdtil=-1;squadrushtil=0;squadderpgo=null;squadwndstate=0; //drop every other plan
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
	int squadfleeat; //last tic HD's chase ran away (CHF_FLEE or frightened; build.py NO_SPRINT list)
	int squadnobackat; //last tic SquadFaceGuard turned it side-on
	virtual bool SquadBusyMove(){return level.time-squadfleeat<12;} //running away, to cover, to reload, to help: may show the player its back (SquadFaceGuard)
	//marines after a live foe (players; monsters for allies): a teammate's stray shots never turn them on it (hits from other monsters keep HD's retarget rolls)
	override bool OkayToSwitchTarget(actor other){
		if(SquadFoe(target)&&target.health>0&&other&&other.bfriendly==bfriendly&&SquadLadder.IsMarine(self)&&SquadLadder.IsMarine(other))return false;
		return super.OkayToSwitchTarget(other);
	}
	int squadzerkgo; //berserk run starts then (level.time), before it stands injecting
	bool squadmpunch; //punching after a shove till the target is 2 m+ away (SquadCover.SquadShoveRoll)
	int squadzerkend; //last stand berserk: drops dead then (level.time), 0 = not berserk (SquadCover.SquadZerk)
	bool squadselfish; //ShellShade + chainsaw marines (+ berserk): no cover, no helping or being helped, no spotting tells, no ladders, no DERP kicks, no rushes (crossfire sidestep stays); shoves teammates out of its way
	int squadshoveat;
	//selfish: a teammate standing in its path within touching distance slides 1-1.5 m sideways off it (once per 0.5 s); called at the top of its chase
	void SquadSelfishShove(){
		if(!squadselfish||health<1||level.time<squadshoveat)return;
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
	bool squadhose,squadhoseon;
	bool SquadHoseOk(bool ammo){return squadhose&&!squadzerkend&&ammo&&!threat&&target&&target.health>0&&checksight(target)&&!SquadHoseStop();}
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
		else if(mob.health<1){mob.squadzerkend=0;mob.bnopain=mob.default.bnopain;mob.squadselfish=mob is "ShellShadeMarine";Destroy();}
		else if(level.time>=mob.squadzerkend){
			int blood=mob.maxbloodloss>0?mob.maxbloodloss:mob.spawnhealth();
			mob.DamageMobj(null,null,max(1,blood-mob.bloodloss)+1,"bleedout",DMG_FORCED|DMG_NO_ARMOR|DMG_THRUSTLESS); //HD's bleed-out death, no last-second incap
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
	}
}
//who is fighting you right now (a lone marine in cover finds its courage from it, SquadLoneTick)
class SquadFightLog:EventHandler{
	static SquadFightLog Get(){return SquadFightLog(EventHandler.Find("SquadFightLog"));}
	array<actor> fwho;array<int> fat; //monsters you fought lately (you hit them or they hit you)
	static void Fought(actor who){
		let h=Get();if(!h||!who)return;
		int k=h.fwho.find(who);if(k<h.fwho.size())h.fat[k]=level.time;else{h.fwho.push(who);h.fat.push(level.time);}
	}
	//you fought a monster other than m in the last second, that monster or you within r of m
	static bool FoughtNear(actor m,actor you,double r){
		let h=Get();if(!h)return false;
		bool younear=you&&m.distance3d(you)<=r;
		for(int i=0;i<h.fwho.size();i++){let w=h.fwho[i];if(w&&w!=m&&level.time-h.fat[i]<=TICRATE&&(younear||m.distance3d(w)<=r))return true;}
		return false;
	}
	array<actor> awho;array<int> aat; //monsters that shot at you or hit you lately: a lone marine near gets its courage back at once
	static void Attacked(actor who){
		let h=Get();if(!h||!who)return;
		int k=h.awho.find(who);if(k<h.awho.size())h.aat[k]=level.time;else{h.awho.push(who);h.aat.push(level.time);}
	}
	//a monster other than m shot at you or hit you in the last tic or two, that monster or you within r of m
	static bool AttackedNear(actor m,actor you,double r){
		let h=Get();if(!h)return false;
		bool younear=you&&m.distance3d(you)<=r;
		for(int i=0;i<h.awho.size();i++){let w=h.awho[i];if(w&&w!=m&&level.time-h.aat[i]<=2&&(younear||m.distance3d(w)<=r))return true;}
		return false;
	}
	//any monster hit you (HD's player damage, build.py LONE_PDMG: HD turns hits into wounds, so WorldThingDamaged misses most)
	static void PlayerHit(actor a){
		if(!a||a.player||!a.bismonster||a.bfriendly)return;
		Fought(a);Attacked(a);
	}
	array<actor> newshots; //bullets/projectiles spawned this tic: their shooter is only set after the spawn, checked next tic
	override void WorldThingSpawned(WorldEvent e){let b=e.Thing;if(b&&(b.bMISSILE||b is "HDBulletActor"))newshots.push(b);}
	override void WorldThingDamaged(WorldEvent e){
		let src=e.DamageSource;
		if(!src||src==e.Thing||e.Damage<1||e.DamageType=="bleedout"||e.DamageType=="invisiblebleedout"||e.Thing.player)return;
		if(src.player&&e.Thing.bismonster&&!e.Thing.bfriendly&&e.Thing.health>0)Fought(e.Thing);
	}
	override void WorldTick(){
		for(int i=0;i<newshots.size();i++){ //a monster's bullet or projectile while it is after a player
			let b=newshots[i];let s=b?b.target:null;
			if(s&&!s.player&&s.bismonster&&!s.bfriendly&&s.target&&s.target.player)Attacked(s);
		}
		newshots.clear();
		if(!(level.time%TICRATE)){
			for(int i=awho.size()-1;i>=0;i--)if(!awho[i]||level.time-aat[i]>TICRATE){awho.delete(i);aat.delete(i);}
			for(int i=fwho.size()-1;i>=0;i--)if(!fwho[i]||level.time-fat[i]>TICRATE*2){fwho.delete(i);fat.delete(i);}
		}
	}
}
