// Squad Tactics: chainsaw marine (summon ChainsawMarine). Own HDHumanoid, Allied Marines ALY7 sprites (Doomguy frame layout),
// dark green suit (TRNSLATE SquadSawGreen). Always sprints, death scream 250 ms after first seeing the player, saw idles nonstop,
// in reach = full rev then a kill after 1 s, 50% leap (up to 5 m) on coming within 12 m, fearless, 1 in 16 hits staggers him (stops dead 0.5-0.8 s, cancels a rev).
class ChainsawMarine:HDHumanoid{
	mixin SquadGap; //gap jumps (quickreact.zs)
	default{
		//$Category "Monsters/Hideous Destructor/Operators"
		//$Title "Chainsaw Marine"
		//$Sprite "ALY7A1"
		monster;
		-friendly
		+quicktoretaliate
		+nofear
		+hdmobbase.hashelmet
		health 200; //2x HD's marines (HDHumanoid's 100)
		speed 15;
		painchance 16; //1 in 16 hits staggers him
		meleerange 40; //+ target radius*1.41 = Doom's 64-unit saw reach
		mass 150;
		maxdropoffheight 64;
		maxstepheight 30;
		seesound "";
		painsound "operatorn/pain";
		deathsound "operatorn/death";
		obituary "%o was sawn apart by a chainsaw marine.";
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
	override bool SquadTough(){return true;} //half stun, stays fast when hurt (build.py TOUGH_DAMAGE)
	override bool SquadTold(actor p,vector3 spot){if(squadraised&&!squaddried)return false;if(!targetinsight)lasttargetpos=spot;return true;} //shared spotting (quickreact.zs SquadFired)
	override void postbeginplay(){
		super.postbeginplay();
		A_SetTranslation("SquadSawGreen");
		givearmour(1.,0.5,0.6); //worn armour: 50% battle, else garrison; durability 60-100% like HD's operators
	}
	override void Tick(){
		super.Tick();
		if(!self||isfrozen())return;
		bfrightened=false;
		if(screamat&&!screamed&&level.time>=screamat&&health>0){
			screamed=true;
			A_StartSound("squad/kamikaze",CHAN_VOICE,attenuation:0.5);
		}
		bool sawing=curstate==ResolveState("sawgrind");
		if(!sawing&&IsActorPlayingSound(CHAN_WEAPON,"squad/sawfull"))A_StopSound(CHAN_WEAPON);
		bool idle=health>0&&!sawing&&!squadraised&&!squadfumbled //no saw in its hands: silent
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
	void A_SawChase(){
		if(SquadGapJump())return; //gap jump (quickreact.zs)
		if(SquadFumbleStep())return; //saw knocked out of its hands by a fall: back to it after 1.6 s
		if(SquadSawDown())return; //target below a ledge: safe jump down (marinegap.zs)
		if(target&&target.health>0){
			if(!screamat&&target.player&&checksight(target))screamat=level.time+9; //250 ms
			double d=distance3d(target);
			if(d>(sqai_sawleaprange+1)*HDCONST_ONEMETRE)leaprolled=false;
			else if(
				d<sqai_sawleaprange*HDCONST_ONEMETRE
				&&!leaprolled
				&&floorz>=pos.z
				&&checksight(target)
			){
				leaprolled=true;
				if(SquadAI.Roll(sqai_sawleap)&&d>meleerange+target.radius*2){
					setstatelabel("leap");
					return;
				}
			}
			//in sight: straight at it, never HD's keep-your-distance chase; HD's pathing only when blocked or out of sight
			if(floorz>=pos.z&&checksight(target)){
				angle=AngleTo(target);
				if(d<meleerange+radius+target.radius){setstatelabel("melee");return;}
				if(TryMove(pos.xy+AngleToVector(angle,speed),false)){CheckFootStepSound();return;}
			}
		}
		A_HDChase(missilestate:null);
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
	//HD's chainsaw (Lumberjack, its own full battery) drops the moment he dies; HD's later deathdrop() adds nothing
	bool sawdropped;
	void A_DropSaw(){
		A_StopSound(SAWIDLE);
		if(sawdropped)return;
		sawdropped=true;
		DropNewWeapon("Lumberjack");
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
		ALY7 A 0 A_JumpIf((target&&target.health>0)||squadfumbled,"see");
	roam:
		ALY7 ABCD 2 A_HDChase(missilestate:null,flags:CHF_LOOK);
		ALY7 A 0 A_JumpIf(target&&target.health>0,"see");
		loop;
	melee:
		ALY7 E 0 A_JumpIf(!squadraised,"sawmelee");
		goto super::melee; //sawless: HD's humanoid punches/kicks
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
		ALY7 JHE 4{screamat=0;screamed=false;} //comes back sawing; the saw drops only once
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
		ALY7 H 4;
		goto see;
	}
}
