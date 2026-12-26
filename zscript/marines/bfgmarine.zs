// Squad Tactics: BFG marine (summon BFGMarine). HD's operator code runs it (wep HDMW_BFG, gunloaded = 1 with both batteries full, 0 fired, open: -1 empty, -2 one fresh battery in, -3 both in; two batteries a ball);
// build.py hooks the shoot dispatch, sprite (Allied Marines AL10), translation (white-silver), pistol mags and armour.
// Keeps 10 m from the target, BFG at any range, reloads after every ball, pistol only once the batteries are spent, shoves like the Thunderbuster marine (SquadShove, thunder.zs).
class BFGMarine:HDOperator{
	mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase; //attack first on sight (quickreact.zs)
	default{maxdropoffheight 48; //HD wall climb limit (CheckClimb reads the default)
		health 130; //real health + painchance rolled at spawn from the menu (SquadStats, quickreact.zs)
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
		vector3 from=pos+(0,0,height*0.8); //ShootBall's spawn height
		bool seen=target&&target.health>0&&!SquadBlurred(target)&&SquadSees(target);
		vector3 dd=level.Vec3Diff(from,seen?target.pos+(0,0,target.height*0.5):lasttargetpos+(0,0,lasttargetheight*0.5)); //out of sight: the ball goes to its last spot (SquadBfgTrack)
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
	bool SquadBfgBlocked(){return sqai_bfgcrowd>0&&SquadBfgLineMarines()>=sqai_bfgcrowd;} //0 = always fires
	//2+ marines (sqai_bfgcrowd) in the line: no shot, run to the nearest spot the target can't see (SquadFindCover, marinecover.zs), then back to normal
	bool SquadBfgCrowd(int flags,double speedmult){
		if(!target||target.health<1){bfgfleetil=0;return false;}
		if(!bfgfleetil){
			if(abs(wep)!=HDMW_BFG||gunloaded<1||!SquadSees(target)||!SquadBfgBlocked())return false;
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
		if(nolaugh||bdormant)return; //asleep till a script wakes it: silent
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
		static const statelabel S[]={"missile","aiming","shoot","shootpistol","firepistol","shootbfg","shootbfgcharge","shootbfgball","reload","reloadmag","reloadbfg","squadshoveshot","squadreloadrun"};
		for(int i=0;i<S.size();i++)if(InStateSequence(curstate,ResolveState(S[i])))return true;
		return false;
	}
	//exceptions to the shared decision list (quickreact.zs SquadChaseBody)
	override bool SquadSkips(int step){
		switch(step){
		case SKP_URGE:return SquadBfgWaits()||SquadCanMain(); //its next ball isn't due, or it has to reload
		case SKP_ZERK:case SKP_KAMIFRAG:case SKP_SMOKE:case SKP_NADESHOOT:case SKP_EXEC:case SKP_PUNCH:case SKP_HERPBOOM:case SKP_COVERFIRE:case SKP_FLANK:case SKP_CAMPNADE:case SKP_SCAVENGING:return true;
		}
		return false;
	}
	bool SquadBfgWaits(){return abs(wep)==HDMW_BFG&&gunloaded>0&&level.time<bfgnext;}
	override int SquadOwnMode(out statelabel meleestate,out statelabel missilestate,out int flags,out double speedmult){
		//no punching while any ammo is left (unless cornered, shovepunch): no such state, so HD's chase skips melee but still reads "not reloading"
		if(!SquadAllDry()&&!shovepunch)meleestate="squadnomelee";
		//keep 10 m from the target (still shooting)
		return target&&target.health>0&&distance3d(target)<10*HDCONST_ONEMETRE&&checksight(target)?SOWN_BACK:0;
	}
	override bool SquadOwnPlan(int flags,double speedmult){
		if(SquadBfgCrowd(flags,speedmult))return true; //2+ marines in the ball's line: cover instead of shooting
		if(squadraised||!SquadCanMain()||squadwph||SquadLadBusy()||SquadRtBusy()||threat&&threat!=self)return false;
		SquadBfgAway(); //knocked out of his run or his reload: goes on with it
		return true;
	}
	//after a ball: runs to the nearest spot within 20 m that his target can't see, reloads there, then HD's AI again. No such spot: reloads backing away.
	//Batteries spent: only the run.
	void SquadBfgAway(){
		if(threat==self)threat=null; //HD's frighten spooks the shooter too: that blocks reloads
		bool re=SquadCanMain();
		state back=ResolveState("see");
		if(SquadBlastAway()){setstate(back);return;} //gets clear of the blast first, reloads after
		if(re)back=ResolveState("reloadbfg");
		if(re)wep=HDMW_BFG;
		double rr=max(sqai_reloadcover,20.)*HDCONST_ONEMETRE;
		if(health>0&&!squadraised&&!squadwndstate&&SquadFoe(target)&&target.health>0&&SquadPlayerSeesMe()){
			SquadCrStop();
			if(SquadFindCover(null,rr)||SquadCrStart(target,rr,2)){
				squadrlskip=level.time+TICRATE*2;
				squadrlback=back;
				squadrlgive=SquadRwOf(SRW_COVER)?squadcrend:level.time+SquadRunTics(level.Vec2Diff(pos.xy,squadcover).length())*2+TICRATE;
				setstatelabel("squadreloadrun");
				return;
			}
		}
		setstate(back);
	}
	//batteries spent: looks for more like the other marines do for their ammo. Full ones only, a ball takes two
	override int SquadMagFloor(class<HDAmmo> c){class<HDAmmo> b="HDBattery";return c==b?20:1;}
	override bool SquadKeepsAmmo(class<HDAmmo> c){class<HDAmmo> b="HDBattery";return c==b;} //never drops batteries on death
	int bfgcharge,bfgpulse,bfgpulseat; //tics into the charge, pulses so far, next pulse due
	//charge as long as the player's gun with both batteries full (wep_bfg.zs): chargeend 15 pulses, 6 tics down to 2 = 65 tics,
	//then shoot 14 pulses = 34 tics; with the 8 tics before the ball 107 = 3.1 s
	void SquadBfgCharge(){
		if(squadfumbled){setstatelabel("see");return;} //gun knocked out of its hands
		if(bfgcharge>=bfgpulseat){
			if(bfgpulse>=29){setstatelabel("shootbfgball");return;}
			if(bfgpulse==15){A_StartSound("weapons/bfgf",CHAN_WEAPON);hdmobai.frighten(self,512);}
			A_StartSound("weapons/bfgcharge",bfgpulse<7?CHAN_WEAPON:CHAN_AUTO);
			BFG9k.Spark(self,1,gunheight-2);
			bfgpulseat+=bfgpulse<15?max(1,6-int(bfgpulse*0.3)):bfgpulse<21?3:2;
			bfgpulse++;
		}
		bfgcharge++;
		SquadBfgTrack(1);
	}
	void SquadBfgTrack(double turn){ //keeps turning after a target he sees (HD leaves the aim where he last saw it); lost or blurred: that spot
		if(target&&target.health>0&&!SquadBlurred(target)&&SquadSees(target)){lasttargetpos=target.pos;lasttargetheight=target.height;}
		A_FaceLastTargetPos(turn);
	}
	void SquadBfgBattery(int stage){ //one fresh battery from the pockets into the gun
		A_StartSound("weapons/bfgbattpop",8);
		if(SquadTakeMag("HDBattery",20)<0){setstatelabel("see");return;}
		gunloaded=stage;
	}
	//own BFG rhythm: HD's shot check needs him facing the target (or a 22% roll) and he often faces away while backing off
	override bool SquadOwnShot(out statelabel missilestate,bool early){
		if(abs(wep)!=HDMW_BFG||gunloaded<1||squadfumbled||level.time<bfgnext||!target||target.health<1||!SquadSeesBlurred(target))return false;
		if(early&&!CanDoMissile(true,distance3d(target),missilestate))return false;
		lasttargetpos=target.pos;
		wep=HDMW_BFG;
		setstatelabel("missile");
		return true;
	}
	override void SquadOwnHunt(){SquadReanchor();}
	override void SquadOwnAfter(int own,state before){
		//HD's CHF_FLEE only turns away on 1 in 4 of its rare move picks: back straight off instead (walls: HD's own sidestep)
		if(own&&target)SquadPushAway(target,4);
		//after a shove: no step toward the target (no room for the ball); sideways/away is fine
		if(level.time<shovedtil&&target){
			vector2 to=target.pos.xy-pos.xy;
			if(to!=(0,0)){
				to=to.unit();
				double c=vel.xy dot to;
				if(c>0)vel.xy-=to*c;
			}
		}
	}
	override bool SquadBlindShot(statelabel missilestate){return abs(wep)!=HDMW_BFG||gunloaded<1&&!SquadCanMain()?super.SquadBlindShot(missilestate):false;} //3-4 balls in all: only at someone it sees
	override void deathdrop(){
		if(getage()>=35&&!bhasdropped){ //the BFG: charged, both batteries flat, or none in it (mid-reload)
			let g=DropNewWeapon("BFG9K");
			if(g){
				g.weaponstatus[BFGS_CHARGE]=gunloaded>0||gunloaded<-1?20:gunloaded;
				g.weaponstatus[BFGS_BATTERY]=gunloaded>0||gunloaded<-2?20:gunloaded<0?-1:0;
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
		#### E 0 A_JumpIf(squadfumbled,"see"); //gun on the floor: goes to get it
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
	missile: //running from a blast: no ball and no reload till he is clear (HD's pain ends in an attack)
		#### A 0 A_JumpIf(SquadBlastAway()&&(gunloaded>0||SquadCanMain()),"see");
		//any attack with the BFG empty and batteries left: reloads instead of drawing the pistol
		#### A 0 A_JumpIf(!squadraised&&SquadCanMain(),"reload");
		goto super::missile;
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
		#### E 0 A_JumpIf(SquadBlastAway()||squadfumbled,"see");
		#### E 0 A_JumpIf(SquadBfgBlocked(),"see"); //chase sends him to cover
		#### E 0{bfgcharge=bfgpulse=bfgpulseat=0;SquadAILog.Mob(self,"charges its BFG");}
	shootbfgcharge:
		#### E 1 SquadBfgCharge();
		loop;
	shootbfgball:
		#### E 8{
			SquadBfgTrack(8);
			A_AlertMonsters();
			hdmobai.frighten(self,1024);
		}
		#### E 0 A_JumpIf(squadfumbled||SquadBfgBlocked(),"see"); //walked into the line while charging: hold the shot (not spent)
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
			if(gunloaded<1&&!SquadCanMain())SquadAILog.Mob(self,"BFG batteries spent");
			bfgnext=level.time+SquadAI.Secs(sqai_bfgnext0,sqai_bfgnext1); //next BFG shot 3-5 s after this one
		}
		#### E 4;
		#### E 0 SquadBfgAway(); //straight into cover from his own blast, reloads there
		goto see;
	reloadbfg:
		#### A 0 A_JumpIf(SquadBlastAway(),"see");
		//both batteries out, two fresh ones in, HD's own BFG sounds (98 tics, SquadReloadTime sets the length); cut short, he goes on from the stage he reached
		#### AB 3 A_HDChase(null,null,CHF_FLEE);
		#### A 0{
			if(gunloaded==-3)setstatelabel("reloadbfg4");
			else if(gunloaded==-2)setstatelabel("reloadbfg3");
			else if(gunloaded==-1)setstatelabel("reloadbfg2");
		}
		#### C 6 A_StartSound("weapons/bfgclick2",8);
		#### D 6{
			A_HDChase(null,null,CHF_FLEE);
			A_StartSound("weapons/bfgopen",8);
			for(int i=0;i<2;i++)HDMagAmmo.SpawnMag(self,"HDBattery",0);
			gunloaded=-1;
		}
	reloadbfg2:
		#### A 0 A_JumpIf(SquadBlastAway(),"see");
		#### AB 4 A_HDChase(null,null,CHF_FLEE);
		#### C 6 A_StartSound("weapons/pocket",9);
		#### C 8 A_StartSound("weapons/bfgbattout",8);
		#### D 8 SquadBfgBattery(-2);
	reloadbfg3:
		#### A 0 A_JumpIf(SquadBlastAway(),"see");
		#### AB 4 A_HDChase(null,null,CHF_FLEE);
		#### C 8 A_StartSound("weapons/bfgbattout",8);
		#### D 8 SquadBfgBattery(-3);
	reloadbfg4:
		#### A 0 A_JumpIf(SquadBlastAway(),"see");
		#### AB 4 A_HDChase(null,null,CHF_FLEE);
		#### C 8 A_StartSound("weapons/bfgopen",8);
		#### D 10{
			A_StartSound("weapons/bfgclick2",8);
			gunloaded=1;
			SquadAILog.Mob(self,"BFG reloaded"..(SquadHas("HDBattery")<SquadBfgNeed()?", no more after this ball":""));
		}
		goto see;
	}
}

//Cap: at most sqai_capbfg BFG marines, sqai_capsaw chainsaw marines and sqai_capsniper sniper marines each per sqai_capper monsters on a map (rounded; menu, default 10 / 10 / 10 / 100). Map-start extras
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
	//natural spawns: turns HD's pick into a marine at these odds; final, so nothing later changes it
	override void CheckReplacement(ReplaceEvent e){
		if(!e.replacee)return;
		name r=e.replacee.GetClassName();
		if(!loaded&&(r=="CellRandom"||r=="CellPackReplacer")){CellReplace(e,"SquadCellSpot");return;}
		if(!loaded&&r=="RocketBoxRandom"){CellReplace(e,"SquadBoxSpot");return;} //boxes only, never single rocket grenades
		name p=e.replacement?e.replacement.GetClassName():'None';
		if(p=='NullSpawner')return; //this spawn was removed on purpose
		name q=e.replacement?p:r;
		class<HDMobBase> a="SquadAlly"..q; //allied bots get the marine AI: SquadAlly<class> in allies.zs, null for every other class
		if(a){e.replacement=a;e.isfinal=true;return;}
		if(p=='plutochaingunner')e.replacement="SquadPlutoChaingunner";
		if(r=='ChaingunGuy'||r=='ShotgunGuy'){ //no Undead Operators or ZM66 Burst Guys: lock in HD's own spawner, patched without them
			if(!e.replacement||p=='UndeadRifleman'||p=='UndeadJackbootman')e.replacement=r=='ChaingunGuy'?"HDChainReplacer":"HideousJackbootReplacer";
			e.isfinal=true;
		}
		if(r=='ShellShade'){e.replacement="ShellShadeMarine";e.isfinal=true;return;} //every HD ShellShade spawn (its odds stay HD's)
		int bk=BigSlot(r);if(bk>=0){bignat[bk]++;return;} //stays itself, may get a BFG marine near it (BigEscorts)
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
		double c=0;int mix=0; //mix 0 Zombieman, 1 Chaingunner, 2 chainsaw, 4 Shotgun Guy, 5 Imp
		switch(r){
			case 'ZombieMan':c=sqai_spzombie;break;
			case 'ShotgunGuy':c=sqai_spshotgun;mix=4;break;
			case 'WolfensteinSS':if(!sqai_ssmarines)return null;c=10;break; //all or none, Zombieman mix
			case 'DoomImp':c=sqai_spimp;mix=5;break;
			case 'ChaingunGuy':c=sqai_spchain;mix=1;break;
			case 'Spectre':c=sqai_spspectre;mix=2;break;
			case 'Demon':case 'StealthDemon':c=sqai_sppinky;mix=2;break; //Demon: 7% of Ninja Pirates, 5% of Babuins at 0.5
			default:return null;
		}
		if(!force&&!SquadAI.Roll(c))return null;
		name n;
		if(mix==2)n='ChainsawMarine';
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
	//Arch-Vile, Mancubus, Arachnotron, Baron: never replaced; each one the map spawns has its menu chance to get a BFG marine near it,
	//in place of a random enemy no bigger than a Ninja Pirate within sqai_bigrange metres, at least sqai_bigapart metres from every other one placed this way (those by a map BFG don't count);
	//none there: any such enemy on the map that far from them, then both again with sqai_bigapartmin; still none, or over the cap: no BFG marine; after map start only enemies no player can see
	array<actor> escorts; //the BFG marines placed for big enemies
	int bignat[4]; //map spawns seen by CheckReplacement whose monster has not appeared yet (summoned ones never roll)
	array<actor> bigs;
	array<int> bigtic;
	static int BigSlot(name r){return r=='ArchVile'?0:r=='Fatso'?1:r=='Arachnotron'?2:r=='BaronOfHell'?3:-1;}
	static int BigKind(actor a){return (a is "Necromancer")?0:(a is "Mancubus")?1:(a is "Balor")?2:(a is "Baron")?3:-1;}
	void BigSpawned(actor a){
		int k=BigKind(a);
		if(k<0||bignat[k]<1)return;
		bignat[k]--;
		if(SquadAI.Roll(k==0?sqai_spvile:k==1?sqai_spmanc:k==2?sqai_sparach:sqai_spbig)){bigs.push(a);bigtic.push(level.time);}
	}
	void BigEscorts(){
		while(bigs.size()&&level.time-bigtic[0]>=2){ //its neighbours' random spawners have turned into the real thing by then
			int n=0;while(n<bigs.size()&&level.time-bigtic[n]>=2)n++;
			int i=random(0,n-1);
			let b=bigs[i];bigs.delete(i);bigtic.delete(i);
			if(b&&b.health>0&&!b.bfriendly)BigEscort(b);
		}
	}
	static bool PlayerSees(actor a){ //any player, whichever way they face
		for(int i=0;i<MAXPLAYERS;i++){let p=playeringame[i]?players[i].mo:null;if(p&&(p.CheckSight(a)||a.CheckSight(p)))return true;}
		return false;
	}
	actor BigEscort(actor b){
		if(alive("BFGMarine")>=cap("BFGMarine"))return null;
		array<actor> all,cand;array<double> gap;int small=GetDefaultByType("NinjaPirate").health; //up to a Ninja Pirate: zombies, marines, imps, Babuins; no Revenants or Hell Knights
		bool late=level.maptime>10; //brought in by a script: nobody turns into a marine before a player's eyes
		let it=ThinkerIterator.Create("HDMobBase");actor a;
		while(a=actor(it.Next())){
			if(!a.bismonster||!a.bcountkill||a.bfriendly||a.player||a.health<1||a.bfloat||BigKind(a)>=0||a.default.health>small)continue;
			if(capped(a.GetClass())||a is "SniperMarine"||a is "EngineerMarine"||a is "EngineerHunterMarine"||a is "EngineerThunderMarine")continue; //special marines keep their job
			if(late&&PlayerSees(a))continue;
			double g=1e9; //metres to the closest other escort
			for(int i=0;i<escorts.size();i++)if(escorts[i]&&escorts[i].health>0)g=min(g,a.Distance3D(escorts[i])/HDCONST_ONEMETRE);
			all.push(a);gap.push(g);
		}
		let d=GetDefaultByType("BFGMarine");
		for(int k=0;k<(sqai_bigapart>0?4:1);k++){ //0 near it, 1 anywhere, 2 and 3 the same with the smaller distance; distance off: only near it
		double need=k<2?sqai_bigapart:min(sqai_bigapart,sqai_bigapartmin);
		cand.clear();
		for(int i=0;i<all.size();i++)if(all[i]&&gap[i]>=need&&(k&1||all[i].Distance3D(b)<=sqai_bigrange*HDCONST_ONEMETRE))cand.push(all[i]);
		while(cand.size()){
			int i=random(0,cand.size()-1);a=cand[i];cand.delete(i);
			if(!a.A_SetSize(d.radius,d.height,true))continue; //no room for a marine there
			string an=a.GetClassName();double m=a.Distance3D(b)/HDCONST_ONEMETRE;double g=gap[all.Find(a)];
			let n=Swap(a,"BFGMarine",NO_REPLACE);
			if(!n)continue;
			if(marines.Find(n)==marines.size()){marines.push(n);originclass.push(null);}
			escorts.push(n);
			SquadAILog.Mob(n,String.Format("%s a %s, took the place of the %s, %.1f m from it%s",k&1?"spawned far from":"spawned alongside",b.GetClassName(),an,m,g<1e9?String.Format(", closest other one by a big enemy %.1f m",g):""));
			return n;
		}
		}
		SquadAILog.Mob(b,late?"no BFG marine for it: no small enemy out of sight and far enough from the others":"no BFG marine for it: no small enemy far enough from the others");
		return null;
	}
	array<double> cellx,celly,cellz;
	array<double> boxx,boxy,boxz; //the same for map rocket boxes
	override void WorldThingSpawned(WorldEvent e){
		if(!e.thing)return;
		BigSpawned(e.thing);
		if(!capped(e.thing.GetClass())||marines.Find(e.thing)<marines.size())return;
		marines.push(e.thing);
		originclass.push(pending.size()?pending[0]:null);
		if(pending.size()){pending.delete(0);pendcls.delete(0);pendtic.delete(0);}
	}
	override void WorldLoaded(WorldEvent e){
		loaded=true;
		if(e.issavegame||e.isreopen)return; //back on a hub map: its monsters had their rolls
		if(sv_nomonsters)return; //no marines on cell and rocket piles either
		nearwep=true;
		EngiGuns();
	}
	//map start: marines over their limit go back to a fresh roll of the monster they replaced. On the second tic: before it neither these
	//marines (WorldThingSpawned) nor the monster count the limit goes by (HD's random spawners) are complete. True = swapped some, they need a tic
	bool TrimCaps(){
		bool any=false;
		for(int k=0;k<2;k++){
			class<actor> c=k?"ChainsawMarine":"BFGMarine";
			int most=cap(c); //fixed: the count dips while the swapped ones are still spawners
			while(alive(c)>most){
				array<int> idx;
				for(int i=0;i<marines.size();i++)if(marines[i]&&marines[i].GetClass()==c&&marines[i].health>0&&originclass[i])idx.push(i);
				if(!idx.size())break;
				int i=idx[random(0,idx.size()-1)];
				let m=marines[i];
				let o=originclass[i];
				marines[i]=null;
				Swap(m,o,ALLOW_REPLACE);any=true;
			}
		}
		return any;
	}
	bool nearwep,trimmed;
	override void WorldTick(){
		while(pendtic.size()&&level.time-pendtic[0]>2){pending.delete(0);pendcls.delete(0);pendtic.delete(0);} //a replacement that never spawned stops counting
		if(nearwep&&!trimmed&&level.maptime>=2){trimmed=true;if(TrimCaps())return;}
		if(level.maptime>=2)BigEscorts();
		if(nearwep&&level.maptime>=2){nearwep=false;NearWeapons();EngiSpawn();CellThunder();BoxRocket();TopUp();snguarwait=true;} //HD's random spawners (imps, BFG, chainsaw) only turn into the real thing on the first tic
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
			if(a is "EngineerMarine"||a is "EngineerHunterMarine"||a is "EngineerThunderMarine")continue; //stays an engineer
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
			n.angle=m.angle;n.bambush=m.bambush;if(m.bdormant)n.Deactivate(null); //asleep till a script wakes it: the flag alone would leave it walking and unhurtable
			if(m.bfriendly&&!n.bfriendly){n.ClearCounters();n.bfriendly=true;} //a map can place friendly ones, they don't count as kills
			n.special=m.special;for(int a=0;a<5;a++)n.args[a]=m.args[a];
			n.ChangeTid(m.tid);n.spawnpoint=m.spawnpoint;n.spawnangle=m.spawnangle;n.spawnflags=m.spawnflags;
			let hn=HDMobBase(n);let hm=HDMobBase(m);if(hn&&hm)hn.squadorigin=hm.squadorigin; //still stands in for a custom enemy (customs.zs)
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
		for(int need=int(ceil(total*(sqai_topup+SquadAdapt.TopUp())/100.))-mar;need>0&&cand.size();){
			int i=random(0,cand.size()-1);
			class<actor> c=Marine(from[i],true);
			if(c&&capped(c)&&alive(c)>=cap(c)){name n=MixPick(1,true,false);if(n=='')c=null;else c=n;if(n=='SniperMarine')snmix=1;} //over its limit: another type (only the any-type Chaingunner list has these two)
			let n=Swap(cand[i],c,NO_REPLACE);
			if(n){
				need--;
				if(capped(c)&&marines.Find(n)==marines.size()){marines.push(n);originclass.push(null);}
			}
			cand.delete(i);from.delete(i);
		}
	}
	//BFG marines by a map BFG: at most sqai_nearbfgmax within sqai_nearbfgarea metres of any of them (those placed for big enemies don't count)
	array<actor> gunners;
	int GunsBy(actor a){
		int n=0;
		for(int i=0;i<gunners.size();i++)if(gunners[i]&&gunners[i]!=a&&gunners[i].health>0&&a.Distance3D(gunners[i])<=sqai_nearbfgarea*HDCONST_ONEMETRE)n++;
		return n;
	}
	bool GunRoom(actor m){
		if(GunsBy(m)>=sqai_nearbfgmax)return false;
		for(int i=0;i<gunners.size();i++)if(gunners[i]&&gunners[i].health>0&&m.Distance3D(gunners[i])<=sqai_nearbfgarea*HDCONST_ONEMETRE&&GunsBy(gunners[i])+1>=sqai_nearbfgmax)return false; //nor one too many for him
		return true;
	}
	static bool RoomFor(actor m,class<actor> c){ //would c fit where m stands (low crawl rooms)
		let d=GetDefaultByType(c);double r=m.radius,h=m.height;bool th=m.bthruactors,ok;
		m.bthruactors=true;ok=m.A_SetSize(d.radius,d.height,true);m.bthruactors=th; //walls and ceiling only: a neighbour it touches is no reason
		if(ok)m.A_SetSize(r,h);
		return ok;
	}
	//map-placed BFG / chainsaw: each monster on foot (flying ones never) within sqai_near*range metres of one has a sqai_near* in 10 chance (menu, default 25 m, 0.5) to become that marine at map start, cap still counts
	void NearWeapons(){
		array<actor> bfgs,saws,mobs;
		let it=ThinkerIterator.Create("Actor");actor a;
		while(a=actor(it.Next())){
			if(a is "Inventory"&&!Inventory(a).owner){if(a is "BFG9K")bfgs.push(a);else if(a is "Lumberjack")saws.push(a);}
			else if(a.bismonster&&a.bcountkill&&!a.bfriendly&&!a.player&&a.health>0&&!a.bfloat&&!capped(a.GetClass())
				&&!(a is "SatanRobo")&&!(a is "Necromancer")&&!(a is "Spiderdemon")
			)mobs.push(a);
		}
		if(!bfgs.size()&&!saws.size())return;
		while(mobs.size()){ //random order, so the limit below favours nobody
			int i=random(0,mobs.size()-1);let m=mobs[i];mobs.delete(i);
			class<actor> c=null;
			if(BigKind(m)<0&&Near(m,bfgs,sqai_nearbfgrange)&&SquadAI.Roll(sqai_nearbfg)&&alive("BFGMarine")<cap("BFGMarine")&&GunRoom(m))c="BFGMarine";
			else if(!(m is "Baron")&&!(m is "Knave")&&Near(m,saws,sqai_nearsawrange)&&SquadAI.Roll(sqai_nearsaw)&&alive("ChainsawMarine")<cap("ChainsawMarine"))c="ChainsawMarine";
			if(!c||!RoomFor(m,c))continue;
			let n=Swap(m,c,NO_REPLACE);
			if(n&&marines.Find(n)==marines.size()){marines.push(n);originclass.push(null);}
			if(n&&c=="BFGMarine"){gunners.push(n);SquadAILog.Mob(n,"spawned near a map BFG");}
		}
	}
	//map cells: a pile of sqai_cellpile+ cell / cell pack spots within sqai_cellpilerange m has a sqai_cellthunder in 10 chance (AI menu, default 5 / 5 m / 1) to get a Thunder marine standing on one,
	//at most sqai_cellmax of these within sqai_cellarea m of each other (default 2 / 50 m); the hitbox check keeps them out of each other and of monsters/walls
	//map rocket boxes: the same with a Rocket marine and their own settings (sqai_box*)
	array<actor> cellmarines,boxmarines;
	class<actor> cellpick;
	//map cell / cell pack / rocket box: the spawner may never exist as an actor to see, so keep
	//the pick (or HD's spawner) and put a SquadCellSpot / SquadBoxSpot there instead; that records the spot and spawns the same pick
	void CellReplace(ReplaceEvent e,class<actor> spot){
		cellpick=e.replacement?e.replacement:e.replacee;
		e.replacement=spot;e.isfinal=true;
	}
	void CellThunder(){PileMarines(cellx,celly,cellz,cellmarines,"ThunderMarine",sqai_cellthunder,sqai_cellpile,sqai_cellpilerange,sqai_cellmax,sqai_cellarea);}
	void BoxRocket(){PileMarines(boxx,boxy,boxz,boxmarines,"RocketMarine",sqai_boxrocket,sqai_boxpile,sqai_boxpilerange,sqai_boxmax,sqai_boxarea);}
	vector3 openat; //what OpenSpot found
	//room for one of cls at p, or (round) within 2 m of it: nearest first, in plain view of p, at most a step higher or lower
	bool OpenSpot(vector3 p,class<actor> cls,bool round){
		let d=GetDefaultByType(cls);
		if(!round){openat=p;return SquadEngiProbe.Fits(p,d.radius,d.height);}
		double a0=frandom(0,360);
		for(int i=0;i<48;i++){
			vector2 v=level.Vec2Offset(p.xy,Actor.AngleToVector(a0+i%12*30,(1+i/12)*0.5*HDCONST_ONEMETRE));
			double z=level.PointInSector(v).floorplane.ZAtPoint(v);
			if(abs(z-p.z)>24||!level.IsPointInLevel((v,z))||!SquadWire.Sees(p+(0,0,28),(v,z+28),1e9)||!SquadEngiProbe.Fits((v,z),d.radius,d.height))continue;
			openat=(v,z);return true;
		}
		return false;
	}
	void PileMarines(array<double> px,array<double> py,array<double> pz,array<actor> made,class<actor> cls,double chance,int least,double range,int most,double area){
		int n=px.size();
		array<bool> used;used.resize(n);
		for(int i=0;i<n;i++){
			if(used[i])continue;
			vector3 c=(px[i],py[i],pz[i]);
			array<int> pile;
			for(int j=0;j<n;j++)if(!used[j]&&level.Vec3Diff(c,(px[j],py[j],pz[j])).length()<=range*HDCONST_ONEMETRE)pile.push(j);
			if(pile.size()<least)continue;
			int held=pile.size();
			for(int j=0;j<pile.size();j++)used[pile[j]]=true;
			if(!SquadAI.Roll(chance))continue;
			int close=0;
			for(int j=0;j<made.size();j++)if(made[j]&&level.Vec3Diff(c,made[j].pos).length()<=area*HDCONST_ONEMETRE)close++;
			if(close>=most)continue;
			array<int> left;left.copy(pile);
			for(int ring=0;ring<2;ring++){ //on the pile itself, else an open spot beside it
			if(ring)pile.copy(left);
			bool got=false;
			while(pile.size()){
				int k=random(0,pile.size()-1);int j=pile[k];pile.delete(k);
				if(!OpenSpot((px[j],py[j],pz[j]),cls,ring))continue; //blocked: try the next spot in the pile
				let m=actor.Spawn(cls,openat,NO_REPLACE);
				if(!m)break;
				got=true;
				m.angle=frandom(0,360);
				made.push(m);
				if(SquadAILog.LogOn())SquadAILog.Mob(m,String.Format("spawned on a pile of %d %s",held,cls=="RocketMarine"?"rocket boxes":"cells"));
				break;
			}
			if(got)break;
			}
		}
		px.clear();py.clear();pz.clear();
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
		Note(h);
	}
	virtual void Note(SquadMarineCapHandler h){h.cellx.push(pos.x);h.celly.push(pos.y);h.cellz.push(pos.z);}
	override void PostBeginPlay(){
		super.PostBeginPlay();
		if(pick)SquadMarineCapHandler.Swap(self,pick,ALLOW_REPLACE);else Destroy();
	}
}
class SquadBoxSpot:SquadCellSpot{
	override void Note(SquadMarineCapHandler h){h.boxx.push(pos.x);h.boxy.push(pos.y);h.boxz.push(pos.z);}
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
