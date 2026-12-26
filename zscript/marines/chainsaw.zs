// Squad Tactics: chainsaw marine (summon ChainsawMarine). Own HDHumanoid, Allied Marines ALY7 sprites (Doomguy frame layout),
// dark green suit (TRNSLATE SquadSawGreen). Always sprints, death scream 250 ms after first seeing the player, saw idles nonstop,
// in reach = full rev then a kill after 1 s, 50% leap (up to 5 m) on coming within 12 m, fearless, selfish, 1 in 16 hits staggers him (stops dead 0.5-0.8 s, cancels a rev).
// Killed it drops its Lumberjack; raised again without it in hand (taken, gone, or more than 5 m off) it fights on bare-handed
// in ALY1 art, same chase, its punches as hard as a berserk marine's. The dropped saw is only gone back for within 5 m and with charge in its battery.
class ChainsawMarine:HDHumanoid{
	mixin SquadGap; //gap jumps (marinegap.zs)
	default{
		//$Category "Monsters/Hideous Destructor/Operators"
		//$Title "Chainsaw Marine"
		//$Sprite "ALY7A1"
		monster;
		-friendly
		+quicktoretaliate
		+nofear
		+hdmobbase.hashelmet
		health 200; //real health + painchance rolled at spawn from the menu (SquadStats, quickreact.zs)
		speed 15;
		painchance 16; //1 in 16 hits staggers him
		meleerange 40; //+ target radius*1.41 = Doom's 64-unit saw reach
		mass 150;
		maxdropoffheight 64;
		maxstepheight 30;
		seesound "";
		painsound "operatorn/pain";
		deathsound "operatorn/death";
		tag "chainsaw marine";
	}
	const SAWIDLE=23; //own sound slot for the idle sound
	int idletic; //tics since the idle sound (re)started, -1 = off
	int screamat; //level.time of the death scream (0 = player not seen yet)
	bool screamed;
	bool leaprolled; //already rolled the leap since the target came within 12 m
	int sawtics; //tics into the current full rev
	int airtics;
	double leapdist; //planned leap length
	vector2 leapfrom;
	bool sawless; //no saw in hand (it was dropped and is not back yet): bare-handed, ALY1 art, berserk-strength punches
	HDWeapon sawseek; //the dropped saw it is walking to
	HDWeapon sawgaveup; //the dropped saw it could not reach: left alone for good
	override bool SquadTough(){return true;} //half stun, stays fast when hurt (build.py TOUGH_DAMAGE)
	override void beginplay(){squadselfish=true;super.beginplay();} //selfish (marinecover.zs): ignores teammates, shoves them out of its way
	override void postbeginplay(){
		super.postbeginplay();
		A_SetTranslation("SquadSawGreen");
		givearmour(1.,0.5,0.6); //worn armour: 50% battle, else garrison; durability 60-100% like HD's operators
	}
	override void Tick(){
		super.Tick();
		if(!self||isfrozen())return;
		bfrightened=false;
		SquadSawMain();
		if(!(level.time&3))SawDerpLook();
		bnoblockmonst=SquadIsPlayer(target)&&target.health>0; //after the player: monster-blocking map lines don't hold it in (they do otherwise)
		if(screamat&&!screamed&&level.time>=screamat&&health>0){
			screamed=true;
			A_StartSound("squad/kamikaze",CHAN_VOICE,attenuation:0.5);
		}
		bool sawing=curstate==ResolveState("sawgrind");
		if(!sawing&&IsActorPlayingSound(CHAN_WEAPON,"squad/sawfull"))A_StopSound(CHAN_WEAPON);
		bool idle=health>0&&!sawing&&!squadraised&&!squadfumbled&&!sawless //no saw in its hands: silent
			&&!InStateSequence(curstate,ResolveState("falldown"))
			&&!InStateSequence(curstate,ResolveState("standup"));
		//Doom's held chainsaw: DSSAWIDL restarted every 8 tics (cut off mid-sound), not looped whole
		if(!idle){
			if(idletic>=0)A_StopSound(SAWIDLE);
			idletic=-1;
		}else if(idletic<0||++idletic>=8){
			idletic=0;
			A_StartSound("squad/sawidle",SAWIDLE);
		}
	}
	//Main target: the first one it sees is held till dead or unseen for 10 s (then HD's own targeting may pick anyone);
	//a hostile that takes over 15% of its max health in total off it becomes the new main. No main = 10% max health back every 5 s.
	actor sawmain;int sawseen,sawregen;vector3 sawmainpos;
	array<actor> sawhitby;array<int> sawhit;
	void SquadSawMain(){
		if(health<1)return;
		if(sawmain&&(sawmain.health<1||IsFriend(sawmain)||level.time-sawseen>10*TICRATE)){let lost=sawmain;sawmain=null;if(!bfriendly)SquadToNearestPlayer(lost);} //lost: nearest player in view, else HD's own targeting
		if(!sawmain&&target&&target.health>0&&!IsFriend(target)&&checksight(target))sawmain=target;
		if(sawmain){
			if(SquadSees(sawmain))sawseen=level.time;
			if(target!=sawmain){target=sawmain;lasttargetpos=sawmainpos;} //HD's chase or a hit turned it: back on its main
			sawmainpos=lasttargetpos;sawregen=0;
			return;
		}
		sawhitby.clear();sawhit.clear();
		if(health<spawnhealth()&&++sawregen>=5*TICRATE){sawregen=0;A_SetHealth(min(health+spawnhealth()/10,spawnhealth()));}
	}
	override bool OkayToSwitchTarget(actor other){
		if(sawmain&&other!=sawmain)return false; //SquadSawMain/DamageMobj decide
		return super.OkayToSwitchTarget(other);
	}
	override int DamageMobj(actor inflictor,actor source,int damage,name mod,int flags,double angle){
		int hp=health;
		int r=super.DamageMobj(inflictor,source,damage,mod,flags,angle);
		if(!sawmain||!source||source==sawmain||source==self||health<1||hp<=health||mod=="bleedout"||mod=="invisiblebleedout"||source is "HERPBot"&&source.bfriendly==bfriendly||!ValidTarget(source,false))return r;
		int i=sawhitby.find(source);
		if(i>=sawhitby.size()){sawhitby.push(source);sawhit.push(0);}
		sawhit[i]+=hp-health;
		if(sawhit[i]>spawnhealth()*0.15){sawmain=source;target=source;lasttargetpos=source.pos;sawmainpos=source.pos;sawseen=level.time;sawhitby.clear();sawhit.clear();}
		return r;
	}
	//Enemy DERP spotted (in sight within sqai_derprush m, checked every 4 tics; asleep = not yet): closer than the nearest player
	//at that moment = always runs over and kicks it (sqai_kickr reach, sqai_kickkill chance to wreck it, flies sqai_kickdist m;
	//sqai_derprushtime cap). Farther = left alone till it is out of sight and spotted again.
	actor sawderp;int sawderptil;array<actor> sawdseen;
	void SawDerpLook(){
		if(sawderp||squadraised||health<1||sqai_derprush<=0||sqai_kickr<=0||InStateSequence(curstate,ResolveState("spawn")))return;
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!h)return;
		for(int i=sawdseen.size()-1;i>=0;i--)if(!sawdseen[i])sawdseen.delete(i);
		for(int i=0;i<h.derps.size();i++){
			let d=h.derps[i];
			if(!d||d.health<1||d.bfriendly==bfriendly)continue;
			double dd=distance3d(d);
			int k=sawdseen.find(d);
			if(dd>sqai_derprush*HDCONST_ONEMETRE||!checksight(d)){if(k<sawdseen.size())sawdseen.delete(k);continue;}
			if(k<sawdseen.size())continue; //decided at this sighting already
			sawdseen.push(d);
			actor p=SquadNearestPlayer();
			if(p&&distance3d(p)<=dd)continue;
			sawderp=d;sawderptil=level.time+int(sqai_derprushtime*TICRATE);
			return;
		}
	}
	bool SawDerpRun(){
		let d=sawderp;
		if(!d)return false;
		if(d.health<1||d.bfriendly==bfriendly||level.time>=sawderptil){sawderp=null;return false;}
		if(distance3d(d)<=sqai_kickr*HDCONST_ONEMETRE&&checksight(d)){setstatelabel("sawkick");return true;}
		angle=AngleTo(d);
		if(floorz>=pos.z&&checksight(d)&&!SquadCrushHandler.Stops(self,AngleToVector(angle,speed))&&TryMove(pos.xy+AngleToVector(angle,speed),false)){CheckFootStepSound();return true;}
		actor tg=target;vector3 lp=lasttargetpos;
		target=d; //blocked or out of sight: HD's pathing toward it, no sawing on the way
		A_HDChase("squadnomelee",null);
		if(tg!=d){target=tg;lasttargetpos=lp;}
		return true;
	}
	void SawKickIt(){
		let d=sawderp;sawderp=null;
		if(!d||d.health<1||distance3d(d)>(sqai_kickr+0.5)*HDCONST_ONEMETRE){A_StartSound("misc/fwoosh",CHAN_WEAPON,CHANF_OVERLAP,0.3);return;} //it crawled off during the wind-up
		A_StartSound("weapons/smack",CHAN_WEAPON,CHANF_OVERLAP);
		if(SquadAI.Roll(sqai_kickkill))d.DamageMobj(self,self,d.health+1,"bashing",DMG_FORCED|DMG_NO_FACTOR|DMG_NO_ARMOR);
		SquadKickFly.Away(d,self);
	}
	//heard a player use Second Flesh (sqai_fleshhear m; always, no roll) or go down (sqai_exec, sqai_exechear m) (SquadRushHandler.Heard):
	//runs to where it heard them. Never leaves a live main target for it (SquadSawMain: held till dead or unseen for 10 s)
	override void SquadHeardFlesh(actor p){SawHeard(p,"use Second Flesh");}
	override void SquadHeardDown(actor p){if(sqai_exec)SawHeard(p,"go down");}
	void SawHeard(actor p,string what){
		if(health<1||squadraised||!SquadFoe(p)||p.health<1)return;
		if(sawmain&&sawmain!=p&&sawmain.health>0)return;
		if(target&&target!=p&&target.health>0&&checksight(target))return;
		SquadHeardIt(p);target=p;lasttargetpos=p.pos;
		sawmain=p;sawmainpos=p.pos;sawseen=level.time;
		SquadAILog.Mob(self,String.Format("heard you %s at %.0f m, goes for you",what,distance3d(p)/HDCONST_ONEMETRE));
		if(SquadAsleep()||SquadInIdle("roam"))setstatelabel("see"); //mid-leap, mid-rev, hurt or down: that finishes first
	}
	void A_SawChase(){
		if(squadcrushgo){A_HDChase("squadnomelee",null,CHF_DONTMOVE);return;} //running out from under a crusher (marinecrush.zs)
		if(squadfumbled)SawBare(); //saw knocked out of its hands (SquadFumble): bare-handed from now on
		SquadSelfishShove();
		if(SquadGapJump())return; //gap jump (marinegap.zs)
		if(SawFragFlee())return; //a live frag near it: runs from it first, everything else waits
		if(SawFetchStep())return; //its dropped saw lies within 5 m: walk over and pick it up
		if(SawDerpRun())return; //an enemy DERP closer than you when it spotted it: run over and kick it
		if(SquadSawDown())return; //target below a ledge: safe jump down (marinegap.zs)
		if(SquadSawUp())return; //target up a ledge: jump up onto it
		if(target&&target.health>0){
			if(!screamat&&SquadIsPlayer(target)&&SquadSees(target))screamat=level.time+9; //250 ms
			double d=distance3d(target);
			if(d>(sqai_sawleaprange+1)*HDCONST_ONEMETRE)leaprolled=false;
			else if(
				d<sqai_sawleaprange*HDCONST_ONEMETRE
				&&!leaprolled
				&&floorz>=pos.z
				&&SquadSees(target)
				&&!SquadCrushHandler.LandEarly(self,pos.xy+AngleToVector(AngleTo(target),clamp(distance2d(target)-HDCONST_ONEMETRE,HDCONST_ONEMETRE,5*HDCONST_ONEMETRE)),AngleToVector(AngleTo(target))) //never under a running crusher
				&&(abs(target.floorz-floorz)<=maxstepheight||!SquadWalkFirst()) //off or up a ledge at it: only with no walking route there (marineroute.zs)
			){
				leaprolled=true;
				if(SquadAI.Roll(SquadLatComp.Sawleap(target))&&d>meleerange+target.radius*2){
					setstatelabel("leap");
					return;
				}
			}
			//in sight: straight at it, never HD's keep-your-distance chase; HD's pathing only when blocked or out of sight
			if(floorz>=pos.z&&SquadSees(target)){
				//sawless: HD's humanoid punch line is meleerange long (the saw's reach is longer): close in before swinging
				if(d<(sawless?meleerange+target.radius-4:meleerange+radius+target.radius)){angle=AngleTo(target);setstatelabel("melee");return;}
				if(!SquadChWalking()){ //walking round a ledge/gap instead of jumping (SquadWalkFirst): the walker steers
					angle=AngleTo(target);
					if(SquadCrushHandler.Stops(self,AngleToVector(angle,speed))){vel.xy=(0,0);A_HDChase("squadnomelee",null,CHF_DONTMOVE);return;} //waits at the edge
					if(TryMove(pos.xy+AngleToVector(angle,speed),false)){CheckFootStepSound();return;}
				}
			}
		}
		if(SquadRouteChase(1,0,!SquadLadBusy())){A_HDChase(missilestate:null,flags:CHF_DONTMOVE);return;} //out of sight, walls between: walk the route to its last spot (marinecover.zs)
		A_HDChase(missilestate:null);
	}
	//live frag near (SquadRushHandler.FragScan): runs straight away from its blast centre (40/80/120 deg round corners, else HD's flee)
	//till it blows or it is past 512+2 m; a gap jump, leap or kick finishes first
	actor sawfleefrag;
	override actor SquadFragFleeing(){return sawfleefrag;}
	override void SquadFragScan(){
		if(health<1||squadgapfly||!inpainablesequence(self))return; //down or being raised: stays down
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!h)return;
		if(sawfleefrag&&SquadRushHandler.FragLive(sawfleefrag))return; //running already, from every frag in reach (SquadFragDir)
		let best=h.NearestFrag(pos,radius);
		if(best)SquadFragFlee(best);
	}
	override void SquadFragFlee(actor g){
		if(!g||g.bnointeraction||health<1||sawfleefrag==g)return;
		if(sawfleefrag&&sawfleefrag.pos==g.pos){sawfleefrag=g;return;} //HD swapped the flying frag for its roller at the same spot
		if(squadgapfly||InStateSequence(curstate,ResolveState("leap"))||InStateSequence(curstate,ResolveState("fly"))||InStateSequence(curstate,ResolveState("land"))||InStateSequence(curstate,ResolveState("sawkick")))return; //jump or kick finishes first
		sawfleefrag=g;threat=null;sawderp=null;
		SquadAILog.Mob(self,String.Format("frag flee: %.1f m from a frag, runs",level.Vec3Diff(pos,SquadRushHandler.FragCentre(g)).length()/HDCONST_ONEMETRE));
		setstatelabel("see");
	}
	override bool SquadCrushReckless(){return sawfleefrag!=null;} //running from a frag: crushers or not
	bool SawFragFlee(){
		let g=sawfleefrag;
		if(!g)return false;
		if(health<1){sawfleefrag=null;return false;}
		vector3 c=SquadRushHandler.FragCentre(g);
		bool live=!g.bnointeraction&&(g is "HDFragGrenade"||g is "HDFragGrenadeRoller");
		if(live){int f=g is "HDFragGrenade"?HDFragGrenade(g).fuze:HDFragGrenadeRoller(g).fuze;if(f>=140)live=false;}
		if(!live||level.Vec3Diff(pos,c).length()>512+HDCONST_ONEMETRE*2){
			sawfleefrag=null;
			SquadAILog.Mob(self,"frag flee: ends, clear of the frag");
			return false;
		}
		vector2 to=level.Vec2Diff(c.xy,pos.xy);double l=to.length();
		to=l>0?to/l:AngleToVector(angle);
		if(SquadFragDir(512+HDCONST_ONEMETRE*2,speed*0.5)&&squadfrgdirsc>0)to=squadfrgdir; //another frag in reach
		for(int k=0;k<=3;k++)for(int sg=-1;sg<=1;sg+=2){
			if(k==0&&sg>0)break; //k = 0: straight away
			double a=VectorAngle(to.x,to.y)+(k?sg*k*40:0);
			vector2 v=AngleToVector(a,1);
			if(!CheckMove(pos.xy+v*(radius+8)))continue;
			if(k&&level.Vec2Diff(c.xy,pos.xy+v*(radius+8)).length()<=l)continue; //detours must gain distance
			angle=a;
			if(TryMove(pos.xy+AngleToVector(a,speed),false)){CheckFootStepSound();threat=null;return true;}
		}
		A_HDChase("squadnomelee",null,CHF_FLEE); //cornered: HD's flee from the target
		threat=null;
		return true;
	}
	//jump up after its target (1 step to sqai_sawjump m higher, within 20 m): picks a ledge edge toward it with room to land, walks to the
	//take-off spot in front of it, then jumps (no re-checks; only something in the way mid-air stops it). Walk fails = spot banned 60 s (SquadLadReach)
	int sawup; //1 = walking to its take-off spot
	int sawscan; //plan again from (level.time)
	vector2 sawfoot,sawland;double sawtop,sawapex;
	bool SquadSawUp(){
		let t=target;
		double m=HDCONST_ONEMETRE,maxup=sqai_sawjump*m;
		if(sawup){
			if(!t||t.health<1||IsFriend(t)||t.floorz<sawtop-maxstepheight||floorz>sawtop-maxstepheight){sawup=0;return false;} //target came down / it is up that ledge already
			if(pos.z>floorz+1)return false; //pushed / falling: wait
			if(level.Vec2Diff(pos.xy,sawfoot).length()>12){
				if(SquadLadderWalkTo(sawfoot))return true;
				sawup=0;squadladbad=sawfoot;squadladbadtil=level.time+60*TICRATE;sawscan=level.time+TICRATE;
				return false;
			}
			if(SquadCrushHandler.LandEarly(self,sawland,level.Vec2Diff(pos.xy,sawland).unit())){sawup=0;sawscan=level.time+TICRATE;return false;} //a crusher over the ledge: not now
			sawup=0;
			SawJump(sawland,sawtop,sawapex);
			return true;
		}
		if(!t||t.health<1||IsFriend(t)||maxup<=0||level.time<squadgapcd||level.time<sawscan||pos.z>floorz+1||t.floorz-floorz<=maxstepheight||Distance2D(t)>20*m)return false;
		sawscan=level.time+TICRATE;
		if(SquadWalkFirst())return false; //a walking route up to it: the chase by route walks it (marineroute.zs)
		if(!SquadSawUpPlan(t,maxup))return false;
		sawup=1;squadladt=level.time;squadladbest=1e9; //SquadLadderWalkTo's 3 s no-progress timer
		return SquadSawUp();
	}
	//at the take-off spot: straight up till above the ledge, then over to the landing spot (SquadGapLand)
	void SawJump(vector2 land,double top,double apex){
		vector2 to=level.Vec2Diff(pos.xy,land);double l=to.length();
		double g=GetGravity(),vz=sqrt(2*g*max(apex-floorz,1.)),z=floorz,v=vz;int above=0;
		for(int i=0;i<200&&(v>0||z>top);i++){z+=v;v-=g;if(z>=top+2)above++;}
		angle=VectorAngle(to.x,to.y);
		vel=(0,0,vz);
		squadgapcd=level.time+TICRATE;
		squadgapfly=new("SquadGapLand");squadgapfly.mob=self;
		squadgapfly.upz=top+2;squadgapfly.updir=to/max(l,1.);squadgapfly.upspd=min(l/max(above-2,1),24.);
		bnodropoff=false; //as the gap jump: HD's no-ledge rule also stops a mid-air move across the ledge's edge
		if(!bdropoff){bdropoff=true;squadgapfly.undrop=true;}
	}
	//a route's jump up (marineroute.zs step 9): arc under the lowest ceiling between take-off and landing, as SquadSawUpPlan
	override bool SquadSawUpGo(vector2 foot,vector2 land,double top){
		double apex=min(top+20,min(SquadCeilAt(foot),SquadCeilAt(land))-height-1);
		if(apex<top+4)return false;
		SawJump(land,top,apex);
		return true;
	}
	//from its target's spot, out in 12 directions (toward the marine first) to the platform's edge: rise 1 step to maxup above the marine's floor,
	//room to land (the engine's own move check at ledge height: its square box, wall ends, monster-blocking lines), straight walk to the take-off spot; nearest wins
	bool SquadSawUpPlan(actor t,double maxup){
		double m=HDCONST_ONEMETRE,pz=t.floorz,gz=floorz,best=40*m,z1=pos.z;
		vector2 hp=t.pos.xy;
		double a0=VectorAngle(pos.x-hp.x,pos.y-hp.y);
		for(int k=0;k<12;k++){
			vector2 d=AngleToVector(a0+((k+1)/2)*(k%2?30.:-30.));
			//down from its target's floor, ledge by ledge, to the marine's floor: the last drop is the one to jump (a step in between = a later jump from there)
			double edge=-1,cur=pz,ez=pz;
			for(double s=8;s<=40*m;s+=8){
				vector2 p=hp+d*s;
				double fz=SquadFloorAt(p);
				if(SquadCeilAt(p)<=fz+1)break; //shut (IsPointInLevel answers wrong over a floor that has moved)
				if(fz>cur+maxstepheight){edge=-1;break;} //wall
				if(fz<cur-maxstepheight){edge=s;ez=cur;}
				cur=fz;
				if(edge>0&&abs(fz-gz)<=maxstepheight)break;
			}
			if(edge<0||abs(cur-gz)>maxstepheight)continue;
			double lo=edge-8,hi=edge;
			for(int i=0;i<4;i++){double md=(lo+hi)*0.5;if(SquadFloorAt(hp+d*md)<ez-maxstepheight)hi=md;else lo=md;}
			vector2 e=hp+d*hi,foot=e+d*(radius+0.5*m); //take-off: half a metre out from the wall
			double top=SquadFloorAt(hp+d*lo),lz=SquadFloorAt(foot);
			if(abs(lz-gz)>maxstepheight||abs(SquadFloorAt(e+d)-lz)>8||top-lz<=maxstepheight||top-lz>maxup)continue;
			double fd=level.Vec2Diff(pos.xy,foot).length();
			if(fd>=best)continue;
			//landing: furthest in up to a body length with its box on the ledge (shallow shelf: centre may stay over the drop, as in Doom); path clear at ledge height
			double cz=SquadCeilAt(foot),land=-1;
			FCheckPosition tm;
			SetZ(top+2);
			for(double s=radius+4;s>=2;s-=2){
				if(SquadCheckWalls(e-d*s,0,tm)&&abs(tm.floorz-top)<=8){land=s;cz=min(cz,tm.ceilingz);break;}
			}
			bool clear=land>=0;
			vector2 lp=e-d*land;
			double pl=level.Vec2Diff(foot,lp).length();
			for(double s=4;clear&&s<pl;s+=4){clear=SquadCheckWalls(foot-d*s,0,tm);cz=min(cz,tm.ceilingz);}
			SetZ(z1);
			double apex=min(top+20,cz-height-1); //arc under the lowest ceiling on the way (low alcove: its head would hit and it drops back)
			if(!clear||apex<top+4||!SquadLadReach(foot))continue;
			best=fd;sawfoot=foot;sawland=lp;sawtop=top;sawapex=apex;
		}
		return best<40*m;
	}
	void A_SawLeap(){
		A_FaceTarget(0,0);
		if(!target)return;
		//land 1 m short of the target, at most 5 m on, ~10 tics in the air; fly stops it at the planned length
		leapdist=clamp(distance2d(target)-HDCONST_ONEMETRE,HDCONST_ONEMETRE,5*HDCONST_ONEMETRE);
		leapfrom=pos.xy;
		vel=(AngleToVector(angle,leapdist/10.),GetGravity()*5.);
		airtics=0;
	}
	//HD's chainsaw (Lumberjack) drops the moment he dies, its battery at 1-20 of 20; HD's later deathdrop() adds nothing.
	//Sawing never drains it, and a saw he picks up again keeps its charge
	bool sawdropped;
	int sawcharge; //0 = not rolled yet
	void A_DropSaw(){
		A_StopSound(SAWIDLE);
		if(sawdropped)return;
		sawdropped=true;
		if(sawcharge<1)sawcharge=random(1,20);
		let w=DropNewWeapon("Lumberjack");
		if(w)w.weaponstatus[CSAWS_BATTERY]=sawcharge;
	}
	//bare-handed: no saw in hand, ALY1 art (forced sprite), no idle/rev sound, HD's humanoid melee at berserk strength
	void SawBare(){
		sawless=true;sawtics=0;sawseek=null;
		squadfumbled=false;squadfum=null;
		if(bplayingid)squadskinspr=GetSpriteIndex("ALY1");
	}
	//raised after its saw left its hands (death/gib drop, or a fumble): it does not come back with a saw
	override void SquadRaise(){
		super.SquadRaise();
		if(sawdropped||sawless)SawBare();
	}
	//its dropped saw (squadlost) is only fetched again while it lies within 5 m; farther off, taken, unreachable or without a charged battery it is left alone.
	//true = walking to it this tic (the caller skips the rest of its chase)
	bool SawFetchStep(){
		if(!sawless)return false;
		let g=HDWeapon(squadlost);
		if(!g||g.owner||g==sawgaveup||g.weaponstatus[CSAWS_BATTERY]<1){sawseek=null;return false;} //no battery in it or a drained one: useless, left alone
		if(distance3d(g)>5*HDCONST_ONEMETRE){sawseek=null;return false;}
		if(distance2d(g)<radius+g.radius+12&&abs(g.pos.z-pos.z)<height){
			sawcharge=g.weaponstatus[CSAWS_BATTERY];
			g.Destroy();sawseek=null;sawless=false;sawdropped=false;squadlost=null;squadskinspr=0;sawtics=0;
			sprite=GetSpriteIndex("ALY7"); //squadskinspr forced ALY1; the engine keeps the sprite field when newstate and prevstate are both ALY7 (the spawn sprite): put the saw art back by hand
			return false;
		}
		if(sawseek!=g){sawseek=g;squadbest=distance2d(g);squadstuck=0;squadskip.clear();}
		SquadWalk(g);
		if(squadskip.find(g)<squadskip.size()){sawgaveup=g;sawseek=null;}
		return true;
	}
	//bare-handed punches hit like a last stand berserk marine's (SquadZerkPunch): sqai_zerkpunch x HD's humanoid punch, 1.4 for a downed target
	override void A_HumanoidMeleeAttack(double hitheight,double mult){
		if(sawless){bool low=target&&target.pos.z+target.height<pos.z+height*0.6;mult=(low?1.4:1.)*sqai_zerkpunch;}
		super.A_HumanoidMeleeAttack(hitheight,mult);
	}
	void A_SawGrind(){
		if(squadfumbled){setstatelabel("see");return;} //saw knocked out of its hands mid-rev: the rev is lost
		frame=(sawtics&2)?5:4; //E/F flicker while revving
		if(!(sawtics&3))A_StartSound("squad/sawfull",CHAN_WEAPON); //Doom's A_Saw: DSSAWFUL restarted every 4 tics
		if(!target||target.health<1){setstatelabel("see");return;}
		A_FaceTarget(0,0);
		double gap=distance2d(target)-radius-target.radius;
		if(gap>4&&floorz>=pos.z)vel.xy=AngleToVector(angle,min(gap,speed*0.5)); //keep up while revving
		if(++sawtics<35)return;
		if(
			distance3d(target)<meleerange+target.radius*HDCONST_SQRTTWO+16
			&&checksight(target)
		){
			A_StartSound("squad/sawhit",CHAN_WEAPON);
			target.damagemobj(self,self,max(target.health,1)*10,"cutting",DMG_FORCED|DMG_NO_ARMOR|DMG_NO_FACTOR|DMG_NO_PROTECT);
		}
		setstatelabel("see");
	}
	states{
	spawn:
		ALY7 A 0;
	idle:
		ALY7 AB 6 A_HDLook();
		loop;
	see:
		ALY7 A 0 A_JumpIf(squadraised,"squadsee"); //saw taken: fists + scavenges like a dry marine (HDHumanoid squad* states)
		ALY7 ABCD 2 A_SawChase();
		ALY7 A 0 A_JumpIf((target&&target.health>0)||squadfumbled||sawderp,"see");
	roam:
		ALY7 ABCD 2 A_HDChase(missilestate:null,flags:CHF_LOOK);
		ALY7 A 0 A_JumpIf((target&&target.health>0)||sawderp,"see");
		loop;
	sawkick: //HD's kick timing (mob.zs meleekick) on its walk frames, like the other marines' DERP kick
		ALY7 B 3 A_Face(sawderp,30,30);
		ALY7 C 3 A_Face(sawderp,30,30);
		ALY7 A 6 SawKickIt();
		goto see;
	melee:
		ALY7 E 0 A_JumpIf(!squadraised&&!sawless,"sawmelee");
		goto super::melee; //sawless: HD's humanoid punches/kicks at berserk strength
	sawmelee:
		ALY7 E 0{
			sawtics=0;
			A_StopSound(SAWIDLE);
		}
	sawgrind:
		ALY7 E 1 A_SawGrind();
		loop;
	leap:
		ALY7 E 2 A_FaceTarget(0,0);
		ALY7 F 0 A_SawLeap();
	fly:
		ALY7 F 1{
			if((pos.xy-leapfrom).length()>=leapdist)vel.xy=(0,0);
			if(++airtics>2&&(floorz>=pos.z||bonmobj||airtics>35))setstatelabel("land");
		}wait;
	land:
		ALY7 A 1{vel.xy*=0.2;}
		goto see;
	pain: //stagger: stops dead, cry, a rev in progress is lost
		ALY7 G 3{
			vel.xy=(0,0);
			sawtics=0;
			A_Vocalize(painsound);
		}
		ALY7 G 1{vel.xy=(0,0);A_SetTics(random(15,25));} //0.5-0.8 s in all
		goto see;
	falldown: //HD's knockdown frames on ALY1 (weaponless set, like every marine down or dead): ALY7's are a gory death
		ALY1 H 5;
		ALY1 I 5 A_Vocalize(deathsound);
		ALY1 JJKKK 2 A_SetSize(-1,max(deathheight,height-10));
		ALY1 L 0 A_SetSize(-1,deathheight);
		ALY1 L 10 A_KnockedDown();
		wait;
	standup:
		ALY1 K 6;
		ALY1 J 0 A_Jump(160,2);
		ALY1 J 0 A_Vocalize(seesound);
		ALY1 JI 4 A_Recoil(-0.3);
		ALY1 HE 6;
		ALY7 A 0 setstatelabel("see");
	death:
		ALY1 H 5 A_DropSaw(); //ALY1 = same body without the saw (ALY7's death frames keep it in hand)
		ALY1 I 5 A_Vocalize(deathsound);
		ALY1 JK 5;
	dead:
		ALY1 K 3 canraise A_JumpIf(abs(vel.z)<2.,1);
		loop;
		ALY1 LMN 5 canraise A_JumpIf(abs(vel.z)>=2.,"dead");
		wait;
	raise:
		ALY1 MLK 7;
		ALY1 JHE 4{screamat=0;screamed=false;} //saw back in hand from see on (dropped only once)
		goto see;
	gib:
		ALY1 O 5 A_DropSaw();
		ALY1 P 5{
			A_GibSplatter();
			A_XScream();
		}
		ALY1 Q 5 A_GibSplatter();
		ALY1 R 5 A_GibSplatter();
		ALY1 STUV 5;
	gibbed:
		ALY1 W -1 canraise;
		stop;
	ungib:
		ALY1 W 16;
		ALY1 VUT 7;
		ALY1 SRQ 5;
		ALY1 PO 4;
		ALY1 H 4;
		goto see;
	}
}
