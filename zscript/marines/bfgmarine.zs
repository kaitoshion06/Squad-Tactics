// Squad Tactics: BFG marine (summon BFGMarine). HD's operator code runs it (wep HDMW_BFG, gunloaded = BFG shots left, 3-4, never reloaded);
// build.py hooks the shoot dispatch, sprite (Allied Marines AL10), translation (white-silver), pistol mags and armour.
// Keeps 10 m from the target, BFG at any range, pistol only once the BFG is spent, shoves like the Thunderbuster marine (SquadShove, thunder.zs).
class BFGMarine:HDOperator{
	mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap; //attack first on sight (quickreact.zs)
	default{maxdropoffheight 48; //HD wall climb limit (CheckClimb reads the default)
		health 100; //real health + painchance rolled at spawn from the menu (SquadStats, quickreact.zs)
		painchance 120;
		//$Category "Monsters/Hideous Destructor/Operators"
		//$Title "BFG Marine"
		//$Sprite "PLAYA1"
		-friendly
		-activatepcross
		hdoperator.user_weapon HDMW_BFG;
	}
	int laughtil; //next laugh not before then
	bool alerted; //has gone after the player once: laughs further apart
	bool nolaugh; //fell below 80% health once: never laughs again
	int shovedtil; //after a shove: no walking closer till then
	int lastshove; //level.time of the last shove that landed
	bool shovepunch; //2 shoves within 2 s (no room): punches till the target is over 2 m away
	int bfgnext; //next BFG shot not before then
	int bfgfleetil,bfgfleeend; //2+ marines in the ball's line: running for cover till then (0 = not), never past bfgfleeend
	//marines (own side) in the ball's path: HD's BFGBalle (radius 6, rips through everything, straight once SquadStraighten has it) from the gun past the target to the first wall
	int SquadBfgLineMarines(){
		if(!target||target.health<1)return 0;
		vector3 from=pos+(0,0,height*0.8); //ShootBall's spawn height
		vector3 dd=level.Vec3Diff(from,target.pos+(0,0,target.height*0.5));
		double l=dd.length();
		if(l<1)return 0;
		dd/=l;
		FLineTraceData t;
		LineTrace(VectorAngle(dd.x,dd.y),8192,-asin(dd.z),TRF_THRUACTORS,height*0.8,data:t);
		l=t.Distance;
		vector3 mid=from+dd*(l*0.5);
		let it=BlockThingsIterator.CreateFromPos(mid.x,mid.y,mid.z-l*0.5,l,l*0.5+64,false);
		int n=0;
		while(it.Next()){
			let m=HDMobBase(it.thing);
			if(!m||m==self||m.health<1||m.bfriendly!=bfriendly||!m.SquadTough())continue; //SquadTough: every SQUAD marine
			vector3 v=level.Vec3Diff(from,m.pos+(0,0,m.height*0.5));
			vector3 c=v-dd*clamp(v dot dd,0,l); //line to the marine's middle
			if(c.xy.length()<=m.radius+6+4&&abs(c.z)<=m.height*0.5+6)n++;
		}
		return n;
	}
	//2+ marines in the line: no shot, run to the nearest spot the target can't see (SquadFindCover, marinecover.zs), then back to normal
	bool SquadBfgCrowd(int flags,double speedmult){
		if(!target||target.health<1){bfgfleetil=0;return false;}
		if(!bfgfleetil){
			if(abs(wep)!=HDMW_BFG||gunloaded<1||!checksight(target)||sqai_bfgcrowd<1||SquadBfgLineMarines()<sqai_bfgcrowd)return false;
			bfgfleetil=level.time+TICRATE*2;bfgfleeend=level.time+TICRATE*5;squadcovert=0;squadhascover=false;
		}
		if(level.time>=bfgfleetil||!checksight(target)){bfgfleetil=0;return false;} //hidden (or gave up): HD's AI again, the line is checked again before any shot
		if(level.time>=squadcovert){ //re-picked every second in case the target moves
			squadcovert=level.time+TICRATE;
			if(SquadFindCover())bfgfleetil=clamp(level.time+SquadRunTics(level.Vec2Diff(pos.xy,squadcover).length())+10,bfgfleetil,bfgfleeend);
		}
		if(squadhascover&&SquadRunTo(flags,speedmult))return true;
		//nowhere hidden close by: HD's flee + straight away, as the wounded flee
		super.A_HDChase("squadnomelee",null,flags|CHF_FLEE,speedmult*1.7);
		squadwndknown=lasttargetpos;
		SquadPushAway(target);
		return true;
	}
	override void Tick(){
		super.Tick();
		if(isfrozen())return;
		SquadLaugh();
		if(shovepunch&&(!target||target.health<1||distance3d(target)>2*HDCONST_ONEMETRE))shovepunch=false;
		//any ammo left: shove a target in punching reach (dry = punches instead)
		if(
			!squadraised
			&&HDMobBase.inpainablesequence(self)
			&&!InStateSequence(curstate,ResolveState("squadshove"))
			&&SquadShove.InReach(self)
			&&!SquadAllDry()
			&&!shovepunch
			&&!SquadBusy() //let the shot or reload finish
		)setstatelabel("squadshove");
	}
	void SquadLaugh(){
		if(nolaugh)return;
		if(health<spawnhealth()*0.8||squadraised){
			nolaugh=true;
			A_StopSound(CHAN_7);
			return;
		}
		if(SquadIsPlayer(target))alerted=true;
		if(level.time<laughtil)return;
		//clips last 3.8, 4.6 and 5.4 s; the gap counts from the end of the clip
		static const int LEN[]={133,161,189};
		int i=random(0,2);
		A_StartSound(i==0?"squad/bfglaugh1":i==1?"squad/bfglaugh2":"squad/bfglaugh3",CHAN_7);
		laughtil=level.time+LEN[i]+(alerted?random(140,280):105); //4-8 s once alerted, else 3 s
	}
	bool SquadBusy(){
		static const statelabel S[]={"missile","aiming","shoot","shootpistol","firepistol","shootbfg","reload","reloadmag","squadshoveshot","squadreloadrun"};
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
		if(SquadFumbleStep())return; //gun knocked out of its hands by a fall: back to it after 1.6 s (marinegap.zs)
		if(SquadReloadChase())return; //reload started in the player's view: run to cover first (marinecover.zs)
		bool backoff=false;
		if(!squadraised&&meleestate!=NULL){ //not reloading
			if(SquadDerpRunAt(flags,speedmult))return; //picked to go kick a DERP (marinederp.zs)
			if(SquadPinFlee(flags,speedmult))return; //heard a pin pulled past 8 m
			if(SquadHerpHide(flags,speedmult))return; //heard a player HERP and it sees it: get out of its view (marineherp.zs)
			if(SquadWounded(flags,speedmult))return; //wounded: flee/heal/stim (marinecover.zs)
			if(SquadHelpDowned(flags,speedmult))return; //downed teammate near, player out of sight: get it up (marinecover.zs)
			if(SquadBfgCrowd(flags,speedmult))return; //2+ marines in the ball's line: cover instead of shooting
			if(SquadLadderStep(SquadHolding()))return; //marine ladder: to it, setting it up, climbing (marinegap.zs)
			if(SquadTacReload())return; //quiet moment: part-used mag swapped for a fuller one (marinecover.zs)
			if(SquadReactFirst(missilestate))return; //first sight hold beats the own BFG timer
			if(SquadHurtHunt(speedmult)){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;SquadReanchor();return;} //hurt target lost: hunt its last spot by route; a shut door on it gets the buster roll (marinebust.zs)
			if(missilestate&&SquadTakeCover(missilestate,flags,speedmult))return; //scoot to cover near the player (marinecover.zs)
			if(SquadSidestep(missilestate,flags,speedmult))return; //ally in the line of fire: step sideways first, the BFG timer waits (quickreact.zs)
			//own BFG rhythm: HD's shot check needs him facing the target (or a 22% roll) and he often faces away while backing off
			if(
				abs(wep)==HDMW_BFG
				&&gunloaded>0
				&&level.time>=bfgnext
				&&target
				&&target.health>0
				&&checksight(target)
			){
				lasttargetpos=target.pos;
				wep=HDMW_BFG;
				setstatelabel("missile");
				return;
			}
			//keep 10 m from the target (still shooting)
			backoff=
				target
				&&target.health>0
				&&distance3d(target)<10*HDCONST_ONEMETRE
				&&checksight(target)
			;
			//no punching while any ammo is left (unless cornered, shovepunch): no such state, so HD's chase skips melee but still reads "not reloading"
			if(!SquadAllDry()&&!shovepunch)meleestate="squadnomelee";
		}
		if(SquadGapJump(SquadHolding()))return; //gap jump (marinegap.zs)
		speedmult=SquadRush(speedmult); //hit the player, lost sight: may rush (quickreact.zs)
		bool hold=SquadHolding(); //heard the player: stay put (quickreact.zs)
		if(hold)backoff=false;
		if(backoff)SquadReanchor();
		if(!hold&&!backoff&&SquadSrMove(meleestate,missilestate,flags,speedmult))return; //search for you (marinesearch.zs)
		if(SquadRouteChase(speedmult,flags,!hold&&!backoff&&squadtc<2&&!SquadLadBusy())){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);squadwndknown=lasttargetpos;SquadReanchor();return;} //out of sight, walls between: walk the route to its last spot (marinecover.zs)
		state before=curstate;
		super.A_HDChase(meleestate,missilestate,hold?flags|CHF_DONTMOVE:backoff?flags:SquadLeash(flags),speedmult);
		squadwndknown=lasttargetpos; //HD's own chase moves it (search drift, lingering sector sound): not a fresh hearing
		if(hold)SquadHoldPose(before);
		//HD's CHF_FLEE only turns away on 1 in 4 of its rare move picks: back straight off instead (walls: HD's own sidestep)
		if(backoff&&target)SquadPushAway(target,4);
		//after a shove: no step toward the target; sideways/away is fine
		if(level.time<shovedtil&&target){
			vector2 to=target.pos.xy-pos.xy;
			if(to!=(0,0)){
				to=to.unit();
				double c=vel.xy dot to;
				if(c>0)vel.xy-=to*c;
			}
		}
		if(!hold)SquadHerpStep(); //no step into a heard HERP's view (marineherp.zs)
	}
	override void deathdrop(){
		if(getage()>=35&&!bhasdropped){ //the BFG: charged if a shot is left, else both batteries flat
			let g=DropNewWeapon("BFG9K");
			if(g){
				int c=gunloaded>0?20:0;
				g.weaponstatus[BFGS_CHARGE]=c;
				g.weaponstatus[BFGS_BATTERY]=c;
			}
		}
		super.deathdrop(); //pistol
	}
	//HD's ball corkscrews (fireball.zs A_Corkscrew, 45 degrees a tic): its velocity circles a centre that sits off the aim,
	//about 1.2 units a tic low, so it sinks ~11 degrees and lands short. Take that centre off the start velocity.
	static void SquadStraighten(actor b){
		vector3 acc=(0,0,0),sum=(0,0,0);
		int c=0;
		for(int k=0;k<16;k++){
			vector2 t=Actor.AngleToVector(-c,c?1.:0.5); //A_Corkscrew halves the first step (corkscrew 0)
			acc+=(sin(b.pitch)*t.y,t.x,cos(b.pitch)*t.y); //forward, left, up (A_ChangeVelocity CVF_RELATIVE)
			if(k>=8)sum+=acc; //steady state: average over one full turn
			c+=45;
		}
		sum/=8;
		b.vel-=(sum.x*cos(b.angle)-sum.y*sin(b.angle),sum.x*sin(b.angle)+sum.y*cos(b.angle),sum.z);
	}
	states{
	squadshove:
		#### CD 2 A_FaceTarget(30,30);
		#### E 4{
			if(!SquadShove.Push(self))return;
			shovedtil=level.time+SquadAI.Secs(sqai_shove0,sqai_shove1); //3-5 s
			if(lastshove&&level.time-lastshove<=70)shovepunch=true;
			lastshove=level.time;
			if(level.time>=squadmshotcd){ //quick shot: first round 0.35-0.5 s after the push, then 3-4.5 s before the next quick one
				squadmshot=level.time+random(13,17);
				squadmshotcd=level.time+random(105,158);
			}
		}
		#### E 3;
		#### E 0 A_JumpIf(squadmshot&&level.time-lastshove<11,"squadshoveshot");
		#### E 0 A_JumpIf(level.time-lastshove<11&&(gunloaded>0||pistolloaded>0),"missile"); //<11 tics = this shove landed: shoot now
		goto see;
	squadshoveshot: //aim held on the shoved target till the quick shot is due
		#### E 1 A_FaceTarget(15,15);
		#### E 0 A_JumpIf(level.time<squadmshot,"squadshoveshot");
		#### E 0{
			squadmshot=0;
			if(!target||target.health<1){setstatelabel("see");return;}
			A_FaceTarget(0,0);
			if(gunloaded>0)setstatelabel("shootbfg");
			else if(pistolloaded>0){wep=-abs(wep);A_AvoidArmour();setstatelabel("firepistol");}
			else setstatelabel("see");
		}
		goto see;
	melee: //also gates HD's A_Watch (roam2), which punches anything in reach without going through A_HDChase
		#### A 0 A_JumpIf(!squadraised&&!SquadAllDry()&&!shovepunch,"see");
		goto super::melee;
	aiming:
		#### E 1{
			A_StartAim(
				rate:0.88,
				mintics:random(0,timesdied),
				leadtype:randompick(0,0,0,2),
				inaccuracy:max(8+timesdied,(spawnhealth()-health)>>2)
			);
		}
		goto shoot;
	shootbfg:
		#### E 0 A_JumpIf(SquadBfgLineMarines()>=2,"see"); //chase sends him to cover
		#### E 0{
			A_StartSound("weapons/bfgf",CHAN_WEAPON);
			hdmobai.frighten(self,512);
		}
		#### E 3{ //charge-up like the player's gun: sparks, then the shot
			A_StartSound("weapons/bfgcharge",CHAN_AUTO);
			BFG9k.Spark(self,1,gunheight-2);
			A_FaceLastTargetPos(2);
		}
		#### EEEEEEEEEE 2{
			BFG9k.Spark(self,1,gunheight-2);
			A_FaceLastTargetPos(2);
		}
		#### E 8{
			A_AlertMonsters();
			hdmobai.frighten(self,1024);
		}
		#### E 0 A_JumpIf(SquadBfgLineMarines()>=2,"see"); //walked into the line while charging: hold the shot (not spent)
		#### F 2 bright{
			A_FaceLastTargetPos(2);
			let g=BFG9K(spawn("BFG9K",pos)); //HD's own ShootBall (instance method): borrow a gun for it
			if(g){
				let b=g.ShootBall(self,self);
				g.destroy();
				if(b){
					b.vel-=vel; //ShootBall adds the shooter's speed: backing off at ~6 a tic would stall the ball (speed 6)
					SquadStraighten(b);
					SquadShotMade(); //AI log: shot fired
				}
			}
			gunloaded--;
			bfgnext=level.time+SquadAI.Secs(sqai_bfgnext0,sqai_bfgnext1); //next BFG shot 3-5 s after this one
		}
		#### E 12;
		goto see;
	}
}

//Cap: at most sqai_capbfg BFG marines, sqai_capsaw chainsaw marines and sqai_capsniper sniper marines each per sqai_capper monsters on a map (rounded; menu, default 15 / 15 / 15 / 100). Map-start extras
//are swapped back to a fresh roll of the monster they replaced; later spawns over the cap stay the monster.
class SquadMarineCapHandler:EventHandler{
	int snkept; //snipers that passed the map-start spot check (sniper.zs), counts toward SnCap
	array<actor> snbad; //map-start monsters already found to have no sniper spot (hand-offs skip them)
	static int SnCap(){int per=max(1,sqai_capper);return sqai_capsniper>0?(level.total_monsters*(sqai_capsniper+SquadAdapt.SnCapAdd())+per/2)/per:0;} //Adaptive Tactics long range raises it, 0 (off) stays off
	int snmix; //mix the last picked sniper came from (MixPick; its failed spot check falls back to that mix)
	bool loaded;
	array<actor> marines;
	array<class<actor> > originclass;
	array<class<actor> > pending;
	array<class<actor> > pendcls; //what each pending replacement became: spawned this tic, not yet counted by WorldThingSpawned (fires on their first tic)
	array<int> pendtic;
	static bool capped(class<actor> c){return c=="BFGMarine"||c=="ChainsawMarine";}
	int cap(class<actor> c){int per=max(1,sqai_capper);return (level.total_monsters*(c=="BFGMarine"?sqai_capbfg:sqai_capsaw)+per/2)/per;}
	int alive(class<actor> c){
		int n=0;
		for(int i=0;i<marines.size();i++)if(marines[i]&&marines[i].GetClass()==c&&marines[i].health>0)n++;
		for(int i=0;i<pendcls.size();i++)if(pendcls[i]==c)n++; //a burst in one tic counts toward the cap at once
		return n;
	}
	//natural spawns, no HDCoreLib needed: turns HD's pick into a marine at these odds; final, so HDCoreLib (runs after us) keeps it
	override void CheckReplacement(ReplaceEvent e){
		if(!e.replacee)return;
		name r=e.replacee.GetClassName();
		if(!loaded&&(r=="CellRandom"||r=="CellPackReplacer")){CellReplace(e);return;}
		name p=e.replacement?e.replacement.GetClassName():'None';
		if(p=='NullSpawner')return; //HDCoreLib removed this spawn on purpose
		name q=e.replacement?p:r;
		class<HDMobBase> a="SquadAlly"..q; //allied bots get the marine AI: SquadAlly<class> in allies.zs, null for every other class
		if(a){e.replacement=a;e.isfinal=true;return;}
		if(p=='plutochaingunner')e.replacement="SquadPlutoChaingunner";
		if(r=='ChaingunGuy'||r=='ShotgunGuy'){ //HDCoreLib's tables (it picks after us) still list Undead Operators and ZM66 Burst Guys: lock in HD's own spawner, patched without them
			if(!e.replacement||p=='UndeadRifleman'||p=='UndeadJackbootman')e.replacement=r=='ChaingunGuy'?"HDChainReplacer":"HideousJackbootReplacer";
			e.isfinal=true;
		}
		if(r=='ShellShade'){e.replacement="ShellShadeMarine";e.isfinal=true;return;} //every HD ShellShade spawn (its odds stay HD's)
		class<actor> m=Marine(r);
		if(m&&(!loaded||!capped(m)||alive(m)<cap(m))){e.replacement=m;e.isfinal=true;} //over the cap: keep the other pick
		if(e.replacement&&capped(e.replacement)){pending.push(e.replacee);pendcls.push(e.replacement);pendtic.push(level.time);}
	}
	//Chaingunner mix: the usual four weights, or with sqai_cgall every marine type from its own list (Spawning menu)
	//sn=false: without the sniper (sniper limit reached, failed sniper spot); big=false: without chainsaw/BFG (spawns that skip their limits)
	static name CgPick(bool sn=true,bool big=true){
		if(sqai_cgall)return SquadAdapt.Pick(sqai_cgazm66,sqai_cgasmg,sqai_cgasg,sqai_cgavulc,sqai_cgarocket,sqai_cgathunder,sn?sqai_cgasniper:0,big?sqai_cgasaw:0,big?sqai_cgabfg:0);
		return SquadAdapt.Pick(0,0,0,sqai_cgvulc,sqai_cgrocket,sqai_cgthunder,sn?sqai_cgsniper:0);
	}
	//marine kind from a spawn's own mix (Spawning menu weights, adapt.zs nudges these): 0 Zombieman, 1 Chaingunner, 4 Shotgun Guy, 5 Imp
	static name MixPick(int mix,bool sn=true,bool big=true){
		if(mix==1)return CgPick(sn,big);
		if(mix==4)return SquadAdapt.Pick(sqai_sgmixzm66,sqai_sgmixsmg,sqai_sgmixsg,sqai_sgmixvulc,sqai_sgmixrocket,sqai_sgmixthunder,sn?sqai_sgmixsniper:0);
		if(mix==5)return SquadAdapt.Pick(sqai_impmixzm66,sqai_impmixsmg,sqai_impmixsg,sqai_impmixvulc,sqai_impmixrocket,sqai_impmixthunder,sn?sqai_impmixsniper:0);
		return SquadAdapt.Pick(sqai_mixzm66,sqai_mixsmg,sqai_mixsg,sqai_mixvulc,sqai_mixrocket,sqai_mixthunder,sn?sqai_mixsniper:0);
	}
	static int MixOf(actor a){return (a is "VulcanetteZombie"||a is "UndeadRifleman")?1:(a is "ZombieShotgunner")?4:0;}
	//chance in 10 (Spawning menu) that a map monster becomes a marine, then which one (each mix's weights are on the same page)
	static class<actor> Marine(name r,bool force=false){
		double c=0;int mix=0; //mix 0 Zombieman, 1 Chaingunner, 2 chainsaw, 3 BFG, 4 Shotgun Guy, 5 Imp
		switch(r){
			case 'ZombieMan':c=sqai_spzombie;break;
			case 'ShotgunGuy':c=sqai_spshotgun;mix=4;break;
			case 'DoomImp':c=sqai_spimp;mix=5;break;
			case 'ChaingunGuy':c=sqai_spchain;mix=1;break;
			case 'Spectre':c=sqai_spspectre;mix=2;break;
			case 'Demon':case 'StealthDemon':c=sqai_sppinky;mix=2;break; //Demon: 7% of Ninja Pirates, 5% of Babuins at 0.5
			case 'HellKnight':c=sqai_spknight;mix=2;break;
			case 'Arachnotron':c=sqai_sparach;mix=3;break;
			case 'Fatso':c=sqai_spmanc;mix=3;break;
			case 'BaronOfHell':c=sqai_spbig;mix=3;break;
			case 'ArchVile':c=sqai_spvile;mix=3;break;
			default:return null;
		}
		if(!force&&!SquadAI.Roll(c))return null;
		name n;
		if(mix==2)n='ChainsawMarine';
		else if(mix==3)n='BFGMarine';
		else n=MixPick(mix); //sniper: map-start spot check in sniper.zs
		if(n=='')return null; //every weight 0: no marine
		if(n=='SniperMarine'&&level.maptime>3){ //later spawns: living snipers already at the limit = pick again without one
			int ns=0;let it=ThinkerIterator.Create("SniperMarine");actor s;while(s=actor(it.Next()))if(s.health>0)ns++;
			if(ns>=SnCap()){n=MixPick(mix,false);if(n=='')return null;}
		}
		if(n=='SniperMarine'){let h=SquadMarineCapHandler(EventHandler.Find("SquadMarineCapHandler"));if(h)h.snmix=mix;} //spawned right after this pick
		class<actor> cls=n;
		return cls;
	}
	array<double> cellx,celly,cellz;
	override void WorldThingSpawned(WorldEvent e){
		if(!e.thing||!capped(e.thing.GetClass()))return;
		marines.push(e.thing);
		originclass.push(pending.size()?pending[0]:null);
		if(pending.size()){pending.delete(0);pendcls.delete(0);pendtic.delete(0);}
	}
	override void WorldLoaded(WorldEvent e){
		loaded=true;
		if(e.issavegame)return;
		for(int k=0;k<2;k++){
			class<actor> c=k?"ChainsawMarine":"BFGMarine";
			while(alive(c)>cap(c)){
				array<int> idx;
				for(int i=0;i<marines.size();i++)if(marines[i]&&marines[i].GetClass()==c&&marines[i].health>0&&originclass[i])idx.push(i);
				if(!idx.size())break;
				int i=idx[random(0,idx.size()-1)];
				let m=marines[i];
				let o=originclass[i];
				marines[i]=null;
				Swap(m,o,ALLOW_REPLACE);
			}
		}
		nearwep=true;
	}
	bool nearwep;
	override void WorldTick(){
		while(pendtic.size()&&level.time-pendtic[0]>2){pending.delete(0);pendcls.delete(0);pendtic.delete(0);} //a replacement that never spawned stops counting
		if(nearwep&&level.maptime>=2){nearwep=false;NearWeapons();CellThunder();TopUp();snguarwait=true;} //HD's random spawners (imps, BFG, chainsaw) only turn into the real thing on the first tic
		if(snguarwait&&level.maptime>=5){snguarwait=false;SnGuarantee();} //after every map-start sniper's own spot check (top-up ones check at tic 3)
	}
	bool snguarwait;
	int snslots,snguar; //this map's sniper slots and guaranteed snipers (tests read these)
	//Adaptive Tactics long range: a share of the map's sniper slots (map-start Zombieman / Shotgun Guy / Chaingunner spawns whose
	//own spot passes the sniper spot check, snipers already there included) always holds a sniper, up to the sniper limit;
	//random passing slots become snipers in place, marines first so the marine count stays put
	void SnGuarantee(){
		double share=SquadAdapt.SnGuarShare();
		snslots=0;snguar=0;
		if(share<=0)return;
		array<actor> mar,zom;int have=0;
		let it=ThinkerIterator.Create("Actor");actor a;
		while(a=actor(it.Next())){
			if(!a.bismonster||!a.bcountkill||a.bfriendly||a.player||a.health<1)continue;
			if(a is "SniperMarine"){have++;continue;}
			bool m=a is "ZM66Marine"||a is "SMGMarine"||a is "ShotgunMarine"||a is "VulcanetteMarine"||a is "RocketMarine"||a is "ThunderMarine";
			if(!m&&!(a is "ZombieStormtrooper"||a is "UndeadHomeboy"||a is "ZombieShotgunner"||a is "VulcanetteZombie"||a is "UndeadRifleman"))continue;
			let hm=HDMobBase(a);
			double d,l,f;int o;
			if(!SniperMarine.SpotTest(a,hm?hm.gunheight:a.height*0.8,d,o,l,f))continue;
			if(m)mar.push(a);else zom.push(a);
		}
		snslots=have+mar.size()+zom.size();
		snguar=min(int(ceil(snslots*share/10.-0.001)),SnCap());
		while(have<snguar&&mar.size()+zom.size()){
			bool m=mar.size()>0;
			int i=random(0,(m?mar.size():zom.size())-1);
			a=m?mar[i]:zom[i];
			if(m)mar.delete(i);else zom.delete(i);
			snmix=(a is "VulcanetteMarine"||a is "RocketMarine"||a is "ThunderMarine")?1:MixOf(a);
			string an=a.GetClassName();
			let s=SniperMarine(Swap(a,"SniperMarine",NO_REPLACE));
			if(!s)continue;
			have++;snkept++;
			double d,l,f;int o;SniperMarine.SpotTest(s,s.gunheight,d,o,l,f);
			SquadAILog.Mob(s,String.Format("sniper guaranteed (you shoot from far away): %d of %d sniper spots, took the place of the %s, %.1f m from you, widest open wedge %d degrees",snguar,snslots,an,d/HDCONST_ONEMETRE,o));
		}
		snguar=min(snguar,have);
	}
	//map-start monster -> c in its place (same facing, ambush, tag, special)
	static actor Swap(actor m,class<actor> c,int flags){
		if(!c)return null;
		m.ClearCounters();
		let n=actor.Spawn(c,m.pos,flags);
		if(n){
			n.angle=m.angle;n.bambush=m.bambush;n.bdormant=m.bdormant;
			n.special=m.special;for(int a=0;a<5;a++)n.args[a]=m.args[a];
			n.ChangeTid(m.tid);n.spawnpoint=m.spawnpoint;n.spawnangle=m.spawnangle;n.spawnflags=m.spawnflags;
		}
		m.Destroy();
		return n;
	}
	//top-up: under sqai_topup marines per 100 enemies at map start, random zombies / imps turn marine (their usual mix) until it's reached; never on MAP07, the gimmick slot of every wad
	void TopUp(){
		if(sqai_topup<=0||level.mapname~=="MAP07")return;
		int total=0,mar=0;array<actor> cand;array<name> from;
		let it=ThinkerIterator.Create("Actor");actor a;
		while(a=actor(it.Next())){
			if(!a.bismonster||!a.bcountkill||a.bfriendly||a.player||a.health<1)continue;
			total++;
			if(SquadLadder.IsMarine(a)){mar++;continue;}
			name r=(a is "ZombieStormtrooper"||a is "UndeadHomeboy")?'ZombieMan':(a is "ZombieShotgunner")?'ShotgunGuy':(a is "VulcanetteZombie"||a is "UndeadRifleman")?'ChaingunGuy':(a is "FighterImp")?'DoomImp':'None';
			if(r!='None'){cand.push(a);from.push(r);}
		}
		for(int need=int(ceil(total*(sqai_topup+sqai_adtopup*SquadAdapt.S(SquadAdapt.SA_CLEAN))/100.))-mar;need>0&&cand.size();){
			int i=random(0,cand.size()-1);
			if(Swap(cand[i],Marine(from[i],true),NO_REPLACE))need--;
			cand.delete(i);from.delete(i);
		}
	}
	//map-placed BFG / chainsaw: each monster within sqai_near*range metres of one has a sqai_near* in 10 chance (menu, default 25 m, 0.5) to become that marine at map start, cap still counts
	void NearWeapons(){
		array<actor> bfgs,saws,mobs;
		let it=ThinkerIterator.Create("Actor");actor a;
		while(a=actor(it.Next())){
			if(a is "Inventory"&&!Inventory(a).owner){if(a is "BFG9K")bfgs.push(a);else if(a is "Lumberjack")saws.push(a);}
			else if(a.bismonster&&a.bcountkill&&!a.bfriendly&&!a.player&&a.health>0&&!capped(a.GetClass())
				&&!(a is "SatanRobo")&&!(a is "Necromancer")&&!(a is "Spiderdemon")
			)mobs.push(a);
		}
		if(!bfgs.size()&&!saws.size())return;
		for(int i=0;i<mobs.size();i++){
			let m=mobs[i];
			class<actor> c=null;
			if(Near(m,bfgs,sqai_nearbfgrange)&&SquadAI.Roll(sqai_nearbfg)&&alive("BFGMarine")<cap("BFGMarine"))c="BFGMarine";
			else if(!(m is "Baron")&&Near(m,saws,sqai_nearsawrange)&&SquadAI.Roll(sqai_nearsaw)&&alive("ChainsawMarine")<cap("ChainsawMarine"))c="ChainsawMarine";
			if(!c)continue;
			let n=Swap(m,c,NO_REPLACE);
			if(n&&marines.Find(n)==marines.size()){marines.push(n);originclass.push(null);}
		}
	}
	//map cells: a pile of sqai_cellpile+ cell / cell pack spots within sqai_cellpilerange m has a sqai_cellthunder in 10 chance (AI menu, default 5 / 5 m / 1) to get a Thunder marine standing on one,
	//at most sqai_cellmax of these within sqai_cellarea m of each other (default 2 / 200 m); the hitbox check keeps them out of each other and of monsters/walls
	array<actor> cellmarines;
	class<actor> cellpick;
	//map cell / cell pack: HDCoreLib turns HD's spawner straight into the item at map load (no actor to see), so keep
	//its pick (or HD's spawner without it) and put a SquadCellSpot there instead; that records the spot and spawns the same pick
	void CellReplace(ReplaceEvent e){
		cellpick=e.replacement?e.replacement:e.replacee;
		e.replacement="SquadCellSpot";e.isfinal=true;
	}
	void CellThunder(){
		int n=cellx.size();
		array<bool> used;used.resize(n);
		for(int i=0;i<n;i++){
			if(used[i])continue;
			vector3 c=(cellx[i],celly[i],cellz[i]);
			array<int> pile;
			for(int j=0;j<n;j++)if(!used[j]&&level.Vec3Diff(c,(cellx[j],celly[j],cellz[j])).length()<=sqai_cellpilerange*HDCONST_ONEMETRE)pile.push(j);
			if(pile.size()<sqai_cellpile)continue;
			for(int j=0;j<pile.size();j++)used[pile[j]]=true;
			if(!SquadAI.Roll(sqai_cellthunder))continue;
			int close=0;
			for(int j=0;j<cellmarines.size();j++)if(cellmarines[j]&&level.Vec3Diff(c,cellmarines[j].pos).length()<=sqai_cellarea*HDCONST_ONEMETRE)close++;
			if(close>=sqai_cellmax)continue;
			while(pile.size()){
				int k=random(0,pile.size()-1);int j=pile[k];pile.delete(k);
				let m=actor.Spawn("ThunderMarine",(cellx[j],celly[j],cellz[j]),NO_REPLACE);
				if(!m)break;
				if(!m.TestMobjLocation()){m.ClearCounters();m.Destroy();continue;} //blocked: try the next cell in the pile
				m.angle=frandom(0,360);
				cellmarines.push(m);
				break;
			}
		}
		cellx.clear();celly.clear();cellz.clear();
	}
	static bool Near(actor m,array<actor> w,double metres){
		for(int i=0;i<w.size();i++)if(m.Distance3D(w[i])<=metres*HDCONST_ONEMETRE)return true;
		return false;
	}
}

class SquadCellSpot:Actor{
	class<actor> pick;
	default{+noblockmap +nointeraction}
	override void BeginPlay(){
		super.BeginPlay();
		let h=SquadMarineCapHandler(EventHandler.Find("SquadMarineCapHandler"));
		if(!h)return;
		pick=h.cellpick;h.cellpick=null;
		h.cellx.push(pos.x);h.celly.push(pos.y);h.cellz.push(pos.z);
	}
	override void PostBeginPlay(){
		super.PostBeginPlay();
		if(pick)SquadMarineCapHandler.Swap(self,pick,ALLOW_REPLACE);else Destroy();
	}
}

//Plutonia's own chaingunner mix (HD's DECORATE plutochaingunner) without Undead Operators and ZM66 Burst Guys; build.py checks HD's list is unchanged
class SquadPlutoChaingunner:RandomSpawner{
	default{
		dropitem "VulcanetteZombie",256,2;
		dropitem "ZombieStormtrooper",256,2;
		dropitem "EnemyHERP",256,1;
		dropitem "EnemyDERP",256,1;
	}
}
