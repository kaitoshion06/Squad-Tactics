// Squad Tactics marine grenades: frag kamikaze, camping grenades, lobs, throwing the player's frags back (mixed in by SquadQuickReact)
extend class HDMobBase{virtual void SquadNadeHurt(){}} //hurt (not bleeding), from SquadRushHandler.WorldThingDamaged
mixin class SquadNades{
	//grenade kamikaze: holding a frag, under 25% health, the player within 12 m and in sight = 15% roll every 4 s.
	//A win: 0.6 s still in the throw pose (pocket rustle), then pin + spoon + Thunder's kamikaze cry (SquadKamiFrag)
	//and a run at them (SquadDerpRunAt); no shooting till it goes off. true = winding up (hold still)
	SquadKamiFrag squadkami;
	int squadkamiroll; //next roll not before then
	bool SquadFragKami(){
		if(squadkami){
			if(!squadkami.pinned){
				if(squadkami.arm>0){
					frame=4;
					if(target)A_Face(target,20,0);
					return true;
				}
				if(SquadTakeRounds("HDFragGrenadeAmmo",1)<1){squadkami.Destroy();return false;}
				squadkami.pinned=true;
				A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
				A_StartSound("weapons/fragpinout",CHAN_WEAPON,CHANF_OVERLAP,attenuation:0.5);
				A_StartSound("squad/kamikaze",CHAN_VOICE); //same cry as the Thunder Buster kamikaze
			}
			if(!squadderpgo&&SquadFoe(target)&&target.health>0){squadderpgo=target;squadderpgotil=level.time+140;} //keep running at the player (a 2 m stop or another plan clears it)
			return false;
		}
		if(
			SquadZed()||health<1||health>=spawnhealth()*sqai_kamihealth/10||level.time<squadkamiroll
			||!SquadFoe(target)||target.health<1||distance3d(target)>sqai_kamirange*HDCONST_ONEMETRE
			||SquadHas("HDFragGrenadeAmmo")<1||!checksight(target)
		)return false;
		squadkamiroll=level.time+int(sqai_kamiroll*TICRATE);
		if(!SquadAI.Roll(sqai_kamichance))return false;
		squadkami=new("SquadKamiFrag");
		squadkami.mob=self;squadkami.arm=21;
		A_StartSound("weapons/pocket",CHAN_WEAPON);
		squadnadeat=0;squadholdtil=-1;squadrushtil=0;squadderpgo=null; //drop every other plan
		frame=4;
		return true;
	}
	//camping grenades: 2 in 5 ZM66/SMG/shotgun/Vulcanette marines spawn with 1-2 frags (unthrown ones drop on death)
	void SquadStockFrags(){if(SquadAI.Roll(sqai_campfragchance))SquadPocket("HDFragGrenadeAmmo",SquadAI.Rnd(sqai_campfrags0,sqai_campfrags1),true);}
	vector3 squadcampspot; //where the player settled
	int squadcampsince; //level.time they settled there, 0 = not tracked yet
	int squadnadeat; //throw due (level.time), 0 = not winding up
	int squadnaderoll; //next roll (level.time)
	vector3 squadnadespot;
	int squadnadeknew; //level.time it first knew the player was at the current camp spot, 0 = not yet
	//flushing out: the player stays within 6 m (moving inside it counts) and the marine has known they are there for 8 s (saw them, or heard them:
	//its last known spot within 6 m of them; no line of sight needed after) = every 3 s a 1 in 3 roll to lob a frag there
	//if 8-30 m away and the arc is clear; wind-up like HD's frag zombie (shout, pocket sound, 30 tics)
	bool SquadCampNade(){
		if(SquadZed()||!SquadFoe(target)||target.health<1||SquadHas("HDFragGrenadeAmmo")<1){squadnadeat=0;SquadShowFrag(false);return false;}
		double m=HDCONST_ONEMETRE;
		if(!squadcampsince||level.Vec3Diff(squadcampspot,target.pos).length()>sqai_camprad*m){squadcampspot=target.pos;squadcampsince=level.time;squadnadeknew=0;}
		bool seen=checksight(target);
		if(!squadnadeknew&&(seen||level.Vec3Diff(lasttargetpos,target.pos).length()<=sqai_camprad*m))squadnadeknew=level.time;
		if(squadnadeat){
			if(level.time>squadnadeat+10){squadnadeat=0;SquadShowFrag(false);return false;} //another plan took over: frag back in the pocket (hurt = SquadNadeHurt drops it)
			if(level.time<squadnadeat){
				frame=4;
				angle+=clamp(deltaangle(angle,VectorAngle(squadnadespot.x-pos.x,squadnadespot.y-pos.y)),-20,20);
				return true;
			}
			squadnadeat=0;
			SquadShowFrag(false);
			if(!SquadBlastTeam(squadnadespot,sqai_teamfrag*m))SquadThrowFrag(squadnadespot); //teammate walked near the spot: keep the frag, rolls again in 3 s
			return false;
		}
		if(!squadnadeknew||level.time-squadnadeknew<sqai_campknow*TICRATE||level.time<squadnaderoll)return false;
		squadnaderoll=level.time+int(sqai_camproll*TICRATE);
		vector3 spot=seen?target.pos:level.Vec3Diff(lasttargetpos,target.pos).length()<=sqai_camprad*m?lasttargetpos:squadcampspot; //freshest spot it knows
		double d=level.Vec2Diff(pos.xy,spot.xy).length();
		if(d<sqai_campmin*m||d>sqai_campmax*m||!SquadAI.Roll(sqai_campchance)||SquadBlastTeam(spot,sqai_teamfrag*m)||!SquadArcClear(spot))return false; //frag kills within 6-8 m
		squadnadespot=spot;
		squadnadeat=level.time+30;
		SquadShowFrag(true,40);
		A_Vocalize(seesound);
		A_StartSound("weapons/pocket",CHAN_WEAPON);
		return true;
	}
	//the lob to spot doesn't hit a wall, floor or ceiling on the way (8 straight pieces of the arc, actors ignored)
	bool SquadArcClear(vector3 spot){
		vector3 lv=SquadLob(spot);
		if(lv==(0,0,0))return false;
		vector3 from=pos+(0,0,height-6);
		double g=GetDefaultByType("HDFragGrenade").gravity*level.gravity*0.00125;
		double tt=level.Vec2Diff(from.xy,spot.xy).length()/max(lv.xy.length(),1.)*0.95; //stop short of the landing
		let tr=new("SquadArcTracer");
		vector3 a=from;
		for(int i=1;i<=8;i++){
			double t=tt*i/8;
			vector3 b=from+lv*t-(0,0,0.5*g*t*t);
			vector3 dd=level.Vec3Diff(a,b);
			double l=dd.length();
			if(l>0&&tr.Trace(a,level.PointInSector(a.xy),dd/l,l,0)&&tr.results.HitType!=TRACE_HitNone&&tr.results.HitType!=TRACE_HitActor)return false;
			a=b;
		}
		return true;
	}
	//lob velocity to land at spot: arc kept under the lower of the two ceilings, 10-50 degrees; (0,0,0) = can't reach
	vector3 SquadLob(vector3 spot){
		vector3 from=pos+(0,0,height-6);
		vector2 dv=level.Vec2Diff(from.xy,spot.xy);
		double d=max(dv.length(),1.),h=spot.z+4-from.z;
		double roof=min(ceilingz,level.PointInSector(spot.xy).ceilingplane.ZAtPoint(spot.xy))-from.z-8;
		double th=clamp(atan(4*max(roof,0.)/d),10.,50.);
		if(d*tan(th)-h<8)th=min(atan((h+8)/d)+5,70.); //higher spot: steeper
		double den=2*cos(th)*cos(th)*(d*tan(th)-h);
		if(den<=0)return (0,0,0);
		double v=sqrt(GetDefaultByType("HDFragGrenade").gravity*level.gravity*0.00125*d*d/den);
		vector2 u=dv/d;
		return (u*v*cos(th),v*sin(th));
	}
	void SquadThrowFrag(vector3 spot,bool burst=false){ //burst: goes off as it lands (a HERP doesn't move)
		spot.xy+=(frandom(-1,1),frandom(-1,1))*HDCONST_ONEMETRE*(burst?0.3:1.); //not a perfect throw
		vector3 lv=SquadLob(spot);
		if(lv==(0,0,0)||SquadTakeRounds("HDFragGrenadeAmmo",1)<1)return;
		angle=VectorAngle(lv.x,lv.y);
		A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
		let gg=spawn("HDFragGrenade",pos+(0,0,height-6),ALLOW_REPLACE);
		if(!gg)return;
		gg.target=self;
		gg.angle=angle;
		gg.vel=lv;
		//cooked: goes off about 1.5 s after landing instead of rolling for up to 4 s (HD fuze 140 tics)
		let fg=HDFragGrenade(gg);
		if(fg)fg.fuze=clamp(140-(burst?3:52)-int(level.Vec2Diff(pos.xy,spot.xy).length()/max(lv.xy.length(),1.)),0,140);
	}
	//player frag near it (SquadRushHandler.NadeScan sends the closest free marine that sees it, 8-14 tics after one first does):
	//it misjudges the fuze (thinks 75-160% of the real time is left) and goes only if that looks enough to run there, pick it
	//up and throw it back; overrating it = it can still go off in the hand. Caught in flight too. Knocked out of the throw
	//(pain etc.) or killed = drops it with the fuze still running
	bool squadheld; //a live frag in hand
	int squadheldfuze; //its fuze, HD's 0-140 tic count
	actor squadheldby; //who threw it (credit if it goes off on him)
	override int SquadNadeGo(actor g,int left){ //0 busy, 1 judged no time, 2 going
		if(SquadZed()||squadzerkend||(squadderpgo&&!SquadRushee(squadderpgo))||squadheld||squadkami)return 0; //a player rush gives way to a throw-back
		for(int i=0;i<SQUADNOKICK.size();i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return 0;
		if(InStateSequence(curstate,ResolveState("squadgrab")))return 0;
		int need=SquadRunTics(max(distance2d(g)-SQUADGRABR,0.))+4+SQUADGRABT; //4 = getting going
		if(left*frandom(sqai_fuzeguess0,sqai_fuzeguess1)<need)return 1;
		squadderpgo=g;squadderpgotil=level.time+left; //SquadDerpRunAt does the run
		if(squadholdtil>0)squadholdtil=-1;
		if(!target||target.health<1){target=g.target;lasttargetpos=g.target.pos;}
		setstatelabel("see");
		return 2;
	}
	override bool SquadNadeTick(actor g){ //every tic while it runs at it or holds it; false = done
		if(squadheld){
			squadheldfuze++;
			if(squadheldfuze>=140||health<1||!InStateSequence(curstate,ResolveState("squadgrab")))SquadNadeDrop(); //140: goes off in the hand
			return squadheld;
		}
		if(!g||g.bnointeraction||health<1||!squadderpgo){squadderpgo=null;return false;}
		squadderpgo=g; //landed: the handler swapped in HD's roller
		threat=null; //HD's Frighten made the frag its threat: no fleeing from it
		if(distance3d(g)>SQUADGRABR)return true;
		for(int i=0;i<SQUADNOKICK.size();i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return true;
		let a=HDFragGrenade(g);let b=HDFragGrenadeRoller(g);
		squadheldfuze=a?a.fuze:b?b.fuze:140;
		squadheldby=g.target;
		squadheld=true;squadderpgo=null;
		g.Destroy();
		SquadShowFrag(true,SQUADGRABT+10);
		A_StartSound("weapons/fragpickup",CHAN_WEAPON,CHANF_OVERLAP);
		setstatelabel("squadgrab");
		return true;
	}
	void SquadNadeDrop(){ //fuze 140 = HD's roller blows on its next tic
		squadheld=false;
		vector3 at=squadshown?squadshown.pos:pos+(0,0,height*(health>0?0.6:0.2)); //leaves from the hand
		SquadShowFrag(false);
		let gr=HDFragGrenadeRoller(spawn("HDFragGrenadeRoller",at,ALLOW_REPLACE));
		if(!gr)return;
		gr.target=squadheldby;gr.fuze=min(squadheldfuze,140);gr.vel=vel;
	}
	actor squadshown; //the frag in its hand while winding up a throw or throwing one back (SquadHeldFrag)
	void SquadShowFrag(bool on,int tics=0){
		if(squadshown)squadshown.Destroy();
		if(!on)return;
		let f=SquadHeldFrag(spawn("SquadHeldFrag",SquadHeldFrag.Hand(self)));
		if(f){f.master=self;f.follow=true;f.endtic=level.time+tics;}
		squadshown=f;
	}
	//hurt mid-throw (camping wind-up or a thrown-back frag in hand) = lets go: live frag at its feet, spoon off
	override void SquadNadeHurt(){
		if(squadheld){SquadNadeDrop();return;} //thrown-back frag: its fuze keeps counting
		if(!squadnadeat)return;
		squadnadeat=0;
		if(SquadTakeRounds("HDFragGrenadeAmmo",1)<1){SquadShowFrag(false);return;}
		A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
		squadheld=true;squadheldfuze=0;squadheldby=self; //full 4 s fuze from the drop
		SquadNadeDrop();
	}
	vector3 SquadBackSpot(){ //the thrower if it sees them, else where it last knew its target was
		let p=squadheldby;
		if(p&&checksight(p))return p.pos;
		if(target)return lasttargetpos;
		return pos+(AngleToVector(angle,HDCONST_ONEMETRE*12),0);
	}
	void SquadNadeThrow(){ //the fuze keeps its count: a late throw goes off in the air
		if(!squadheld)return;
		squadheld=false;
		SquadShowFrag(false);
		vector3 lv=SquadLob(SquadBackSpot());
		if(lv==(0,0,0))lv=(AngleToVector(angle,10),5); //no arc fits: just away
		else angle=VectorAngle(lv.x,lv.y);
		let fg=HDFragGrenade(spawn("HDFragGrenade",pos+(0,0,height-6),ALLOW_REPLACE));
		if(!fg)return;
		fg.target=self;fg.angle=angle;fg.vel=lv;fg.fuze=squadheldfuze;
	}
	const SQUADGRABR=HDCONST_ONEMETRE*1.6; //HD's walk circles a target at about 1.4 m
	const SQUADGRABT=18; //squadgrab: 10 picking up + 8 turning, thrown on the 19th tic
	states{
	squadgrab: //picked up a frag (SquadNadeTick): straighten, turn to the thrower, throw
		#### E 10;
		#### EEEEEEEE 1{let s=SquadBackSpot();angle+=clamp(deltaangle(angle,VectorAngle(s.x-pos.x,s.y-pos.y)),-20,20);}
		#### F 4 SquadNadeThrow();
		#### A 0 setstatelabel("see");
	}
}
//grenade kamikaze frag in hand (SquadFragKami): wind-up, then pin out and HD's full 4 s fuze runs (no early
//blast near the player); the marine killed first = drops it live (rolls on, blows when the fuze is up)
class SquadKamiFrag:Thinker{
	HDMobBase mob;
	int arm; //wind-up tics left
	bool pinned; //pin out, fuze running
	int age;
	vector3 at;
	actor shown; //the frag in hand (SquadHeldFrag), floats at chest height in front
	override void OnDestroy(){if(shown)shown.Destroy();super.OnDestroy();}
	bool Ins(statelabel l){state s=mob.FindState(l);return s&&mob.InStateSequence(mob.curstate,s);}
	override void Tick(){
		if(mob&&mob.health>0&&HDMobBase.inpainablesequence(mob)&&!Ins("see")&&!Ins("pain")&&!Ins("standup"))mob.setstatelabel("see"); //no shooting: HD's pain jumps straight to missile
		if(mob&&mob.health>0){
			vector3 hp=SquadHeldFrag.Hand(mob);
			if(!shown)shown=Actor.Spawn("SquadHeldFrag",hp);
			else shown.SetOrigin(hp,true);
		}
		if(!pinned){ //the marine's chase pulls the pin once arm is up
			if(!mob||mob.health<1){Destroy();return;} //died before the pin: the frag stays in its pocket (death drop)
			if(arm>0)arm--;
			return;
		}
		age++;
		if(mob)at=mob.pos+(0,0,mob.height*(mob.health>0?0.6:0.2));
		bool dropped=!mob||mob.health<1;
		if(!dropped&&age<140)return;
		if(shown)at=shown.pos; //leaves from the hand
		let gr=HDFragGrenadeRoller(Actor.Spawn("HDFragGrenadeRoller",at,ALLOW_REPLACE));
		if(gr){gr.target=mob;gr.fuze=dropped?min(age,140):140;if(mob)gr.vel=mob.vel;} //fuze 140 = blows on its next tic
		Destroy();
	}
}
class SquadHeldFrag:Actor{ //display only: moved by SquadKamiFrag, or follows its master's hand (follow) till endtic
	bool follow;int endtic;
	static vector3 Hand(actor mob){return mob.Vec3Angle(mob.radius+4,mob.angle-20,mob.height*0.55);}
	override void Tick(){
		if(follow){
			if(!master||master.health<1||level.time>endtic){Destroy();return;}
			SetOrigin(Hand(master),true);
		}
		super.Tick();
	}
	default{+nointeraction +forcexybillboard scale 0.3;}
	states{spawn:FRAG A -1;stop;}
}
class SquadArcTracer:LineTracer{
	override ETraceStatus TraceCallback(){
		if(results.HitType==TRACE_HitActor)return TRACE_Skip;
		if(results.HitType==TRACE_HitWall&&results.Tier==TIER_Middle&&results.HitLine.sidedef[1])return TRACE_Skip; //see-through middle texture (grate)
		return TRACE_Stop;
	}
}
