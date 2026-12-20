// Squad Tactics: Thunderbuster marine (summon ThunderMarine). HD's operator code runs it (wep HDMW_THUNDER);
// build.py hooks the shoot/reload dispatch, ammo, sprite (Allied Marines ALY8) and translation (light blue).
class ThunderMarine:HDOperator{
	mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap; //attack first on sight (quickreact.zs)
	override void beginplay(){super.beginplay();SquadStockFrags();}
	default{
		health 100; //real health + painchance rolled at spawn from the menu (SquadStats, quickreact.zs)
		painchance 120;
		//$Category "Monsters/Hideous Destructor/Operators"
		//$Title "Thunderbuster Marine"
		//$Sprite "PLAYA1"
		-friendly
		-activatepcross
		hdoperator.user_weapon HDMW_THUNDER;
	}
	bool tbscatter; //last aim chose scattershot (target under 16 m), else detonator
	bool tbteamscat; //scattershot only because a teammate is near the detonator spot: back to detonator once clear
	int tbzaps; //zaps left in this burst
	double tbaimz; //aim height above the target's feet for this burst
	int tbheat; //like the gun's own heat: no zap above 20, cools 1 per tic
	int tbclosesince; //level.time the target first came within 3.3 m; kept till the Thunder Buster is back out (no reset by stepping out)
	int tbfleefire; //backing off within 3.3 m: next pistol shot allowed at this level.time
	bool tbpistol; //pistol out (within 3.3 m: backs off 2.5 s shooting it, then stands)
	int tbpistoltil; //pistol stays out at least till then
	int shovedtil; //after a shove: no walking closer till then
	int lastshove; //level.time of the last shove that landed
	bool shovepunch; //2 shoves within 2 s (no room): punches till the target is over 2 m away
	bool tbkamikaze; //won the 10% roll: kamikaze from now on (pistol counts as spent)
	int tbkamiroll; //next kamikaze roll not before then
	override void Tick(){
		super.Tick();
		if(isfrozen())return;
		if(tbheat>0)tbheat--;
		//10% kamikaze roll every 4 s while the player is within 6 m and in sight
		if(
			!tbkamikaze
			&&!squadraised
			&&!squadzerkend //last stand berserk: guns gone
			&&level.time>=tbkamiroll
			&&SquadIsPlayer(target)
			&&target.health>0
			&&distance3d(target)<sqai_tbkamirange*HDCONST_ONEMETRE
			&&checksight(target)
		){
			tbkamiroll=level.time+140;
			tbkamikaze=SquadAI.Roll(SquadLatComp.Tbkami(target));
			if(tbkamikaze){ //pistol away now, mid-burst or mid-reload too
				tbpistol=false;
				wep=abs(wep);
				if(gunloaded>0&&(
					InStateSequence(curstate,ResolveState("shootpistol"))
					||InStateSequence(curstate,ResolveState("firepistol"))
					||InStateSequence(curstate,ResolveState("reloadmag"))
				))setstatelabel("missile");
			}
		}
		//backing off within 3.3 m: HD's pistol fire stands still, so keep stepping back (~2.5 m/s) between and during shots
		if(
			tbpistol&&tbclosesince&&level.time-tbclosesince<88
			&&target&&pos.z<=floorz
			&&(InStateSequence(curstate,ResolveState("shootpistol"))||InStateSequence(curstate,ResolveState("firepistol")))
		){
			vector2 away=level.Vec2Diff(target.pos.xy,pos.xy);
			double l=away.length();
			if(l>0&&SquadStepOk(pos.xy+away/l*(radius+8),0))vel.xy=away/l*2.5;
		}
		if(shovepunch&&(!target||target.health<1||distance3d(target)>2*HDCONST_ONEMETRE))shovepunch=false;
		//any ammo left: shove a target in punching reach to make room for the gun (dry = punches instead)
		if(
			!squadraised
			&&!squadzerkend
			&&HDMobBase.inpainablesequence(self)
			&&!InStateSequence(curstate,ResolveState("squadshove"))
			&&SquadShove.InReach(self)
			&&!SquadAllDry()
			&&!shovepunch
			&&!SquadBusy() //let the shot or reload finish: a shove here cancelled it
		)setstatelabel("squadshove");
	}
	bool SquadPistolOK(){return !tbkamikaze&&(pistolloaded>0||SquadHas("HD9mMag15")>0);}
	//pistol spent (or won the kamikaze roll) and the target within 6 m (sqai_tbkamirange after the roll): detonator at it, own blast or not
	bool SquadKamikaze(){return target&&distance3d(target)<(tbkamikaze?sqai_tbkamirange:6)*HDCONST_ONEMETRE&&!SquadPistolOK();}
	override bool SquadFragExempt(){return tbkamikaze;} //kamikaze: keeps charging through frags
	void SquadPistolOut(){
		tbpistol=true;
		tbpistoltil=level.time+105;
		wep=-abs(wep);
	}
	//detonator: aim at the floor just in front of the target's feet, never its body. Spots only add up to a blast
	//while they stay together (HD's BeamSpot); on a body they move with it or get eaten by a wet hit
	void SquadAimFloor(double maxturn){
		A_FaceLastTargetPos(maxturn);
		vector2 to=lasttargetpos.xy-pos.xy;
		double d=to.length();
		if(d<1)return;
		double s=min(lasttargetradius*1.5+16,d*0.5);
		pitch=clamp(hdmath.pitchto((pos.xy,pos.z+gunheight),(pos.xy+to*(1-s/d),lasttargetpos.z)),-90,90);
	}
	bool SquadBusy(){
		static const statelabel S[]={"missile","aiming","shoot","shootpistol","firepistol","shootthunder","firethunder","firethunderend","reload","reloadmag","reloadthunder","squadshoveshot","squadreloadrun"};
		for(int i=0;i<S.size();i++)if(InStateSequence(curstate,ResolveState(S[i])))return true;
		return false;
	}
	override void A_HDChase(
		statelabel meleestate,
		statelabel missilestate,
		int flags,
		double speedmult
	){
		if(squadgapfly||!SquadHolding()&&squadtc<2&&SquadClimbWall())return; //mid gap jump / wall climb (not while holding or at cover): nothing else may steer it (cover/sidestep/ladder steps cut jumps short into the pit)
		SquadNextPlayer(); //co-op: lost its player = onto the next one in view (marinecover.zs)
		if(!target)for(int i=0;i<15;i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return; //reload states: no target = HD's chase goes idle mid-reload
		if(missilestate&&SquadFragFleeRun(flags,speedmult))return; //a live frag near it: runs from it first, every other plan waits
		SquadSelfishShove(); //berserk Thunder: teammates in its way get shoved aside (marinecover.zs)
		if(SquadZerk(!!missilestate,flags))return; //last stand berserk (marinecover.zs)
		if(SquadFumbleStep())return; //gun knocked out of its hands by a fall: back to it after 1.6 s (marinegap.zs)
		if(SquadReloadChase())return; //reload started in the player's view: run to cover first (marinecover.zs)
		if(missilestate&&SquadDerpFight(missilestate,flags,speedmult))return; //enemy DERPs as targets + crossfire cover (marinederp.zs)
		bool tbflee=false;
		if(!squadraised&&meleestate!=NULL){ //not reloading
			bool close=
				target
				&&target.health>0
				&&distance3d(target)<3.3*HDCONST_ONEMETRE
				&&checksight(target)
			;
			//back to the Thunder Buster 3 s after the swap, once the target is over 3.3 m away (or the pistol is spent)
			if(
				tbpistol
				&&(
					(!close&&level.time>=tbpistoltil)
					||!SquadPistolOK()
				)
			){tbpistol=false;tbclosesince=0;} //Thunder Buster back out: next time up close backs off again
			if(close&&SquadPistolOK()){ //within 3.3 m: pistol out, back away for 2.5 s shooting it, then stand (pistol spent = no running away, SquadKamikaze)
				if(!tbpistol)SquadPistolOut();
				if(!tbclosesince)tbclosesince=level.time;
				if(level.time-tbclosesince<88){
					flags|=CHF_FLEE;
					speedmult=max(speedmult,1.);
					if(level.time<tbfleefire)missilestate=null; //shots 0.5-1 s apart, running in between
					tbflee=true;
				}
			}
			//no punching while any ammo is left (unless cornered, shovepunch): no such state, so HD's chase skips melee but still reads "not reloading"
			if(!SquadAllDry()&&!shovepunch)meleestate="squadnomelee";
			if(SquadDerpRunAt(flags,speedmult))return; //picked to go kick a DERP (marinederp.zs)
			if(!tbkamikaze&&SquadPinFlee(flags,speedmult))return; //heard a pin pulled past 8 m (kamikaze ones stay)
			if(SquadHerpHide(flags,speedmult))return; //heard a player HERP and it sees it: get out of its view (marineherp.zs)
			if(SquadSmokeStep(meleestate,missilestate,flags,speedmult))return; //smoke grenade (marinesmoke.zs)
			if(SquadWounded(flags,speedmult))return; //wounded: flee/heal/stim (marinecover.zs)
			if(SquadHelpDowned(flags,speedmult))return; //downed teammate near, player out of sight: get it up (marinecover.zs)
			if(SquadHerpBoom())return; //enemy HERP it knows of (or a DERP picked for explosives): detonator at it first (marineherp.zs)
			if(SquadLadderStep(SquadHolding()))return; //marine ladder: to it, setting it up, climbing (marinegap.zs)
			if(SquadTacReload())return; //quiet moment: part-used mag swapped for a fuller one (marinecover.zs)
			if(SquadReactFirst(missilestate))return;
		if(SquadFireUrge(missilestate))return; //seen too long without a shot: fire now (quickreact.zs)
		if(missilestate&&SquadSmokeFace(meleestate,missilestate,flags,speedmult))return; //smoke hides you (marinesmoke.zs)
		if(!tbflee&&SquadHurtHunt(speedmult)){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;SquadReanchor();return;} //hurt target lost: hunt its last spot by route; a shut door on it gets the buster roll (marinebust.zs)
		if(missilestate&&SquadTakeCover(missilestate,flags,speedmult))return; //scoot to cover near the player (marinecover.zs)
			if(SquadSidestep(missilestate,flags,speedmult))return; //ally in the line of fire: step sideways (quickreact.zs)
		}
		if(SquadGapJump(SquadHolding()))return; //gap jump (marinegap.zs)
		speedmult=SquadRush(speedmult); //hit the player, lost sight: may rush (quickreact.zs)
		bool hold=SquadHolding(); //heard the player: stay put (quickreact.zs)
		if(!tbflee&&SquadSmokeShy())hold=true; //shaken/broken: no step into smoke (marinesmoke.zs)
		if(!hold&&!tbflee&&SquadSrMove(meleestate,missilestate,flags,speedmult))return; //search for you (marinesearch.zs)
		if(SquadRouteChase(speedmult,flags,!hold&&!tbflee&&squadtc<2&&!SquadLadBusy())){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;SquadReanchor();return;} //out of sight, walls between: walk the route to its last spot (marinecover.zs)
		state before=curstate;
		super.A_HDChase(meleestate,missilestate,hold?flags|CHF_DONTMOVE:SquadLeash(flags),speedmult);
		if(tbflee&&curstate!=before)tbfleefire=level.time+random(18,35); //went to shoot: run 0.5-1 s before the next
		squadwndknown=lasttargetpos; //HD's own chase moves it (search drift, lingering sector sound): not a fresh hearing
		if(hold)SquadHoldPose(before);
		else SquadHerpStep(); //no step into a heard HERP's view
		//after a shove: no step toward the target (HD's flee can run at it when backed into a wall); sideways/away is fine
		if(level.time<shovedtil&&target){
			vector2 to=target.pos.xy-pos.xy;
			if(to!=(0,0)){
				to=to.unit();
				double c=vel.xy dot to;
				if(c>0)vel.xy-=to*c;
			}
		}
		if(tbpistol&&!squadraised)wep=-abs(wep); //HD's chase re-draws the main gun whenever it has charge
	}
	override bool CanDoMissile(
		bool targsight,
		double targdist,
		out statelabel missilestate
	){
		if(tbpistol&&!squadraised)wep=-abs(wep);
		return super.CanDoMissile(targsight,targdist,missilestate);
	}
	override void deathdrop(){
		if(getage()>=35&&!bhasdropped){ //the Thunder Buster with the charge it has left (-1 = mid-swap, no battery)
			let tb=DropNewWeapon("ThunderBuster");
			if(tb){
				tb.weaponstatus[TBS_BATTERY]=max(gunloaded,-1);
				if(tbscatter)tb.weaponstatus[0]|=TBF_ALT;
				else tb.weaponstatus[0]&=~TBF_ALT;
			}
		}
		super.deathdrop(); //pistol
	}
	states{
	squadshove:
		#### CD 2 A_FaceTarget(30,30);
		#### E 4{
			if(!SquadShove.Push(self))return;
			shovedtil=level.time+SquadAI.Secs(sqai_shove0,sqai_shove1); //3-5 s
			if(lastshove&&level.time-lastshove<=70)shovepunch=true;
			lastshove=level.time;
			//the shove made the space: pistol out and shoot now, no more running away
			if(SquadPistolOK())SquadPistolOut();
			tbclosesince=level.time-88; //space made: no more backing off, stand and shoot
			if(level.time>=squadmshotcd){ //quick shot: first round 0.35-0.5 s after the push, then 3-4.5 s before the next quick one
				squadmshot=level.time+random(13,17);
				squadmshotcd=level.time+random(105,158);
			}
		}
		#### E 3;
		#### E 0 A_JumpIf(squadmshot&&level.time-lastshove<11,"squadshoveshot");
		#### E 0 A_JumpIf(level.time-lastshove<11&&((tbpistol&&pistolloaded>0)||(SquadKamikaze()&&gunloaded>0)),"missile"); //<11 tics = this shove landed (a shove takes 11)
		goto see;
	squadshoveshot: //aim held on the shoved target till the quick shot is due
		#### E 1 A_FaceTarget(15,15);
		#### E 0 A_JumpIf(level.time<squadmshot,"squadshoveshot");
		#### E 0{
			squadmshot=0;
			if(!target||target.health<1){setstatelabel("see");return;}
			A_FaceTarget(0,0);
			if(tbpistol&&pistolloaded>0){A_AvoidArmour();setstatelabel("firepistol");}
			else if(SquadKamikaze()&&gunloaded>0){tbscatter=false;tbteamscat=false;setstatelabel("shootthunder");}
			else setstatelabel("missile");
		}
		goto see;
	melee: //also gates HD's A_Watch (roam2), which punches anything in reach without going through A_HDChase
		#### A 0 A_JumpIf(!squadraised&&!SquadAllDry()&&!shovepunch,"see");
		goto super::melee;
	aiming:
		#### E 1{
			bool near=level.Vec3Diff(pos,lasttargetpos).length()<14*HDCONST_ONEMETRE&&!SquadKamikaze(); //the spot it aims at (lasttargetdist goes stale: HD resets it to max range)
			tbteamscat=!near&&SquadBlastTeam(lasttargetpos,11*HDCONST_ONEMETRE); //teammate near the blast spot: scattershot
			tbscatter=near||tbteamscat;
			if(SquadKamikaze())A_StartSound("squad/kamikaze",CHAN_VOICE); //battle cry
			bool det=wep==HDMW_THUNDER&&!tbscatter;
			tbaimz=lasttargetheight*0.7; //scattershot: body
			if(det)SquadAimFloor(0);
			A_StartAim(
				rate:0.88,
				mintics:random(0,timesdied),
				leadtype:randompick(0,0,0,2),
				inaccuracy:max(8+timesdied,(spawnhealth()-health)>>2)
			);
			if(det)tics+=10; //detonator: 300 ms more
		}
		goto shoot;
	shootthunder:
		#### E 0{
			if(!SquadKamikaze()&&target&&distance3d(target)<3.3*HDCONST_ONEMETRE){ //never the Thunder Buster up close: pistol, else back to running away
				if(SquadPistolOK())SquadPistolOut();
				if(tbpistol&&pistolloaded>0)setstatelabel("shootpistol");
				else setstatelabel("see");
				return;
			}
			tbzaps=tbscatter?99:random(6,12); //scattershot: till the gun is too hot
			if(!tbscatter)SquadAimFloor(0); //A_StartAim's lead/throw-off can put it back on the body
		}
	firethunder:
		#### F 1 bright{
			if(gunloaded<1||tbzaps<1||tbheat>20||(tbscatter&&!SquadKamikaze()&&target&&distance3d(target)<3.3*HDCONST_ONEMETRE)){
				setstatelabel("firethunderend");
				return;
			}
			double sa=angle,sp=pitch;
			if(tbscatter&&tbteamscat&&!SquadBlastTeam(lasttargetpos,11*HDCONST_ONEMETRE)){ //teammates clear of the spot again: detonator (checked below before it fires)
				tbscatter=false;tbteamscat=false;tbzaps=random(6,12);
				SquadAimFloor(0);
			}
			flinetracedata d;
			linetrace(angle,8000,pitch,TRF_NOSKY,offsetz:gunheight,data:d);
			//detonator: no spot within 12 m (the blast reaches 11 m, its lingering lightning killed the marine in a test)
			if(!tbscatter){
				if(d.hittype!=TRACE_HitNone&&SquadBlastTeam(d.hitlocation,11*HDCONST_ONEMETRE)){ //teammate near where the beam lands: scattershot till clear
					tbscatter=true;tbteamscat=true;tbzaps=99;
					angle=sa;pitch=sp; //back on the body aim, not the floor spot
					linetrace(angle,8000,pitch,TRF_NOSKY,offsetz:gunheight,data:d);
				}else if(!SquadKamikaze()&&d.hittype!=TRACE_HitNone&&d.distance<12*HDCONST_ONEMETRE){ //spot too close (ledge, step, low cover in the way): scattershot at the body instead
					tbscatter=true;tbzaps=99;
					A_FaceLastTargetPos(0,targetheight:tbaimz);
					linetrace(angle,8000,pitch,TRF_NOSKY,offsetz:gunheight,data:d);
				}
			}
			if(tbscatter&&d.hittype!=TRACE_HitNone&&(d.hittype!=TRACE_HitActor||SquadAI.Prop(d.hitactor,target))&&d.distance<max(level.Vec3Diff(pos,lasttargetpos).length()-2*HDCONST_ONEMETRE,6*HDCONST_ONEMETRE)){ //scattershot: beam stops at a wall or solid prop 2+ m short of the player (gone behind it) or within 6 m (its lightning arcs back): stop
				setstatelabel("firethunderend");
				return;
			}
			tbzaps--;
			A_StartSound("weapons/plasidle",CHAN_WEAPON);
			ThunderBuster.ThunderZap(self,gunheight,tbscatter,gunloaded);
			SquadFired(); //tell the team (quickreact.zs)
			SquadShotMade(); //AI log: shot fired
			//drain and heat as the player's gun does
			if(tbscatter){
				if(!random(0,4))gunloaded--;
				tbheat+=6;
				A_MonsterMuzzleClimb(frandom(0.05,0.3),frandom(-0.2,0.2));
			}else if(!random(0,6))gunloaded--;
			tbheat+=random(0,3);
			if(gunloaded<1)A_StartSound("weapons/plasmas",CHAN_WEAPON);
		}
		#### E 2{
			if(tbscatter)A_FaceLastTargetPos(3,targetheight:tbaimz);
			else SquadAimFloor(3);
		}
		loop;
	firethunderend:
		#### E 2 A_ShoutAlert(1.,SAF_SILENT);
		#### E 0 A_CheckKeepShooting("shootthunder");
		goto see;
	reloadthunder: //spent battery drops, fullest spare goes in
		#### A 3 A_StartSound("weapons/plasopen",8);
		#### AB 3 A_HDChase(null,null,CHF_FLEE);
		#### C 2{
			A_HDChase(null,null,CHF_FLEE);
			if(gunloaded>0){SquadPocket("HDBattery",gunloaded);A_StartSound("weapons/pocket",9);} //part-used (tactical reload): pocketed
			else if(gunloaded>=0){
				HDMagAmmo.SpawnMag(self,"HDBattery",max(0,gunloaded));
				A_StartSound("weapons/pocket",9);
			}
			gunloaded=-1;
		}
		#### DAB 3 A_HDChase(null,null,CHF_FLEE);
		#### C 2 A_StartSound("weapons/plasload",8);
		#### D 3{
			A_StartSound("weapons/plasclose",8,CHANF_OVERLAP);
			A_HDChase(null,null);
			gunloaded=max(SquadTakeMag("HDBattery",20),0);
		}
		---- A 0 setstatelabel("see");
	}
}

//Squad Tactics: shove for any HD monster. Its Tick checks InReach + a cooldown and jumps to a short state that calls Push.
class SquadShove play{
	//target alive, in sight and in punching reach (the same reach HD's chase uses to start a melee)
	static bool InReach(actor mob,double slack=0){
		let t=mob.target;
		return
			t
			&&t.health>0
			&&mob.distance3d(t)<mob.meleerange+mob.radius+t.radius+slack
			&&mob.checksight(t)
		;
	}
	//target slides 2-3 m straight away from mob; false = whiffed (it stepped out of reach during the wind-up)
	static bool Push(actor mob){
		if(!InReach(mob,8)){
			mob.A_StartSound("misc/fwoosh",CHAN_WEAPON,CHANF_OVERLAP,0.3);
			return false;
		}
		let t=mob.target;
		mob.A_StartSound("weapons/smack",CHAN_WEAPON,CHANF_OVERLAP);
		if(t.bdontthrust)return true;
		vector2 dir=t.pos.xy-mob.pos.xy;
		dir=dir==(0,0)?Actor.AngleToVector(mob.angle):dir.unit();
		t.vel.xy=dir*frandom(2.,3.)*HDCONST_ONEMETRE*SLIDE*SquadPushResist.Mult(t); //less on a loaded player (pushresist.zs)
		return true;
	}
	const SLIDE=0.08; //start speed per metre of slide, measured on an HD player standing still (12.5 units of slide per unit of speed)
}
