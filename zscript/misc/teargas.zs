// Tear gas grenade: thrown like the smoke grenade (slot 0, pops 2 s after the spoon), the can hisses a thin amber-yellow
// cloud for sqai_gassecs (30 s) in a wall sqai_gassize m long, both ways from the can (same plume as smoke.zs,
// thinner: 3 m of gas on a line hides what 1.5 m of smoke does).
// Breathing it builds a dose (SquadGasDose, 0-100). You: watery, blurry, darker view (never fully shut), coughing that
// marines hear, wobbling aim and lost breath when heavy. Marines and zombies: cough, shoot wide, see less far, walk out
// of the cloud and never into one, heavy = stumble out hands at face. Demons: cough, see less far and aim a little worse.
// A cough = its own whole pain sound, a little higher (you: DSOOF/DSNOWAY/DSPLPAIN).
// Robots, skeletons, Lost Souls and ghosts don't breathe it. HD's radsuit worn = no dose.
// Out of the cloud the dose fades over sqai_gaslight (light) to sqai_gasheavy (heavy) seconds, sqai_gasstim shorter
// while HD's stim works. Found in place of some map-start frags (sqai_gasfind), HD backpacks by refid "tgs".

class SquadGasGrenades:SquadSmokeGrenades{
	default{
		weapon.selectionorder 1022;
		tag "Tear gas grenade";
		hdgrenadethrower.ammotype "SquadGasGrenadeAmmo";
		hdgrenadethrower.throwtype "SquadGasGrenade";
		inventory.icon "SQTGA0";
		hdgrenadethrower.wiretype "SquadTripwireGas";
	}
	override bool HasColour(){return false;}
	override bool HasWire(){return true;}
	override string,double getpickupsprite(){return "SQTGA0",0.6;}
	override string GetStatusIcon(){
		return (weaponstatus[0]&FRAGF_SPOONOFF)?"SQTGB0D0":(weaponstatus[0]&FRAGF_PINOUT)?"SQTGF0":"SQTGA0";
	}
	states{
	zoom: //tripwire, as HD's frag
		TNT1 A 0;
		goto HDGrenadeThrower::zoom;
	}
}
//tear gas tripwire: HD's own tripwire with the gas can on the wall
class SquadTripwireGas:Tripwire{
	default{
		weapon.selectionorder 1023;
		tripwire.ammotype "SquadGasGrenadeAmmo";
		tripwire.throwtype "SquadTrippingGas";
		tripwire.spoontype "HDFragSpoon";
		tripwire.weptype "SquadGasGrenades";
	}
	override string,double getpickupsprite(){return "SQTGA0",0.6;}
	override void DrawHUDStuff(HDStatusBar sb,HDWeapon hdw,HDPlayerPawn hpl){
		int have=hpl.countinv(grenadeammotype);
		if(sb.hudlevel==1){
			sb.drawimage("SQTGA0",(-52,-4),sb.DI_SCREEN_CENTER_BOTTOM,scale:(0.6,0.6));
			sb.drawnum(have,-45,-8,sb.DI_SCREEN_CENTER_BOTTOM);
		}
		sb.drawwepnum(have,(HDCONST_MAXPOCKETSPACE/ENC_FRAG));
		sb.drawwepnum(hdw.weaponstatus[FRAGS_FORCE],50,posy:-10,alwaysprecise:true);
		if(!(hdw.weaponstatus[0]&FRAGF_SPOONOFF)){
			sb.drawrect(-21,-19,5,4);
			if(!(hdw.weaponstatus[0]&FRAGF_PINOUT))sb.drawrect(-25,-18,3,2);
		}
	}
}
class SquadTrippingGas:TrippingGrenade{
	default{
		scale 0.3;
		trippinggrenade.rollertype "SquadGasRoller";
		trippinggrenade.spoontype "HDFragSpoon";
		trippinggrenade.droptype "SquadGasGrenadeAmmo";
		hdupk.pickuptype "SquadGasGrenadeAmmo";
	}
	override void postbeginplay(){
		super.postbeginplay();
		pickupmessage=getdefaultbytype(droptype).pickupmessage();
	}
	states{
	spawn:
		SQTG A 1 nodelay A_TrackStuckHeight();
		wait;
	}
}

class SquadGasGrenadeAmmo:HDAmmo{
	default{
		//$Category "Ammo/Hideous Destructor/"
		//$Title "Tear Gas Grenade"
		//$Sprite "SQTGA0"
		+forcexybillboard
		inventory.icon "SQTGA0";
		inventory.amount 1;
		scale 0.3;
		inventory.maxamount 50;
		inventory.pickupmessage "Picked up a tear gas grenade.";
		inventory.pickupsound "weapons/pocket";
		tag "Tear gas grenade";
		hdpickup.refid "tgs";
		hdpickup.bulk ENC_FRAG;
	}
	override void GetItemsThatUseThis(){itemsthatusethis.push("SquadGasGrenades");}
	override bool IsUsed(){return true;}
	override void AttachToOwner(actor other){
		super.AttachToOwner(other);
		if(other&&other.player&&!other.FindInventory("SquadGasGrenades"))other.A_GiveInventory("SquadGasGrenades");
	}
	states{
	spawn:
		SQTG A -1;stop;
	}
}

class SquadGasGrenade:SquadSmokeGrenade{
	default{
		hdfraggrenade.rollertype "SquadGasRoller";
		obituary "%o was hit by %k's tear gas can.";
	}
	states{
	spawn:
		SQTG BCD 2;
		loop;
	}
}

class SquadGasRoller:SquadSmokeRoller{
	default{
		obituary "%o was hit by %k's tear gas can.";
	}
	states{
	spawn:
		SQTG A 0 nodelay{if(!popped||cloud&&cloud.age<cloud.emit){HDMobAI.Frighten(self,512);SquadSmoke.Unscare(self);SquadGas.Unscare(self);}} //a burnt-out can scares nobody; big demons never fear it
		goto spawn2;
	}
}

//how much gas one actor has breathed: 0-100, given by the clouds (SquadSmokeCloud.GasTick), fades out of them
class SquadGasDose:Inventory{
	double dose,fall;
	int lastin; //last time a cloud dosed it
	int trailat; //last time a kicked can's trail dosed it (one trail dose per 5 tics, however many puffs overlap)
	bool wasin;
	SquadSmokeCloud cloud; //the cloud that last dosed it (walk-out direction)
	int nextcough,stumble,pick,logat,chaseat;
	bool stumbled;
	const COUGHCH=23; //own channel: a cough never cuts off a real pain scream
	double wa,wp; //player aim wobble already applied (degrees)
	default{
		+inventory.undroppable +inventory.untossable
		inventory.maxamount 1;
	}
	bool Inside(){return level.time-lastin<=6;}
	static sound PlayerCough(){
		switch(random(0,2)){
		case 0:return "squad/coughoof";
		case 1:return "squad/coughnoway";
		}
		return "squad/coughpain";
	}
	override void AttachToOwner(Actor other){
		super.AttachToOwner(other);
		nextcough=level.time+random(50,120); //2-3 s of breathing it before the first cough
		lastin=level.time;
		let h=SquadGasHandler.Get();
		if(h&&h.doses.find(self)==h.doses.size())h.doses.push(self);
	}
	override void Travelled(){ //next map: its clock starts again and the cloud stayed behind, so the dose fades as if you had just walked out
		super.Travelled();
		lastin=level.time-100;trailat=logat=chaseat=stumble=0;cloud=null;wa=wp=0;
		nextcough=level.time+random(50,120);
	}
	//what its body does while it breathes the gas and takes no chase step: busy = shooting on its feet (shuffles out), idle = nobody to
	//fight (starts walking, SquadGas.Chase does the rest). Down, getting up, hurt, on a ladder or in the air: neither
	bool,bool Stance(){
		let m=HDMobBase(owner);
		if(!m||m.bdormant||m.bnointeraction||m.bnogravity||m.pos.z>m.floorz+1&&!m.bonmobj||!HDMobBase.inpainablesequence(m)||m.SquadDownPose())return false,false;
		let ps=m.FindState("pain");
		if(ps&&m.InStateSequence(m.curstate,ps))return false,false;
		let id=m.FindState("idle");
		bool idle=!m.target&&(m.InStateSequence(m.curstate,m.SpawnState)||id&&m.InStateSequence(m.curstate,id));
		return m.target&&m.target.health>0,idle;
	}
	override void DoEffect(){
		super.DoEffect();
		if(!owner){Destroy();return;}
		if(!Inside()){
			if(wasin){ //just left: fall rate from the dose it left with (light 30 s .. heavy 60 s)
				wasin=false;
				double t=(sqai_gaslight+(sqai_gasheavy-sqai_gaslight)*clamp(dose/100.,0,1))*TICRATE;
				fall=dose/max(1,t);
			}
			double f=fall;
			if(owner.CountInv("HDStim")>0)f/=max(0.05,1-sqai_gasstim/100.); //stim working: fades sooner
			dose-=f;
			if(dose<=0){Destroy();return;}
		}else wasin=true;
		if(SquadAILog.LogOn()&&level.time>=logat){
			logat=level.time+TICRATE*5;
			string s=String.Format("tear gas dose %.0f, %s",dose,Inside()?"in the cloud":String.Format("out, clears in %.0f s",fall>0?dose/fall/TICRATE:0));
			if(owner.player)SquadAILog.Log("gas | you: "..s);else SquadAILog.Mob(owner,s);
		}
		if(owner.health<1)return;
		if(sqai_gascough&&dose>=3&&level.time>=nextcough){ //from every 6 s (light) to every 1.5 s (heavy)
			sound snd=owner.player?PlayerCough():owner.PainSound;
			if(snd){ //the whole pain sound, a little higher
				owner.A_StartSound(snd,COUGHCH,0,owner.player?0.8:1.,ATTN_NORM,frandom(1.1,1.25));
				if(owner.player)owner.A_AlertMonsters(SquadNoise.Made(owner,SquadNoise.NS_COUGH)); //coughing gives your spot away
			}
			nextcough=level.time+int((6-4.5*clamp(dose/100.,0,1))*TICRATE*frandom(0.8,1.2));
		}
		if(owner.player){
			double amp=sqai_gasshake*2*clamp((dose-25)/75.,0,1),t=level.time; //aim sway from medium dose, up to 2 degrees
			double oa=amp*(sin(t*4.)+0.5*sin(t*7.3+40))/1.5,op=amp*0.6*(sin(t*3.1+90)+0.5*sin(t*5.7))/1.5;
			if(oa!=wa||op!=wp){owner.A_SetAngle(owner.angle+oa-wa,SPF_INTERPOLATE);owner.A_SetPitch(clamp(owner.pitch+op-wp,-89,89),SPF_INTERPOLATE);}
			wa=oa;wp=op;
			let hdp=HDPlayerPawn(owner); //heavy: out of breath, HD's own sprint limit kicks in
			if(hdp&&dose>60&&!(level.time%10)&&hdp.fatigue<HDCONST_SPRINTFATIGUE+int(10*(dose-60)/40))hdp.fatigue++;
		}else if(!SquadGas.Big(owner)){
			//busy shooting (no chase step for a while): shuffles out of the cloud while it fights
			if(Inside()&&dose>=5&&level.time-chaseat>4){
				bool busy,idle;[busy,idle]=Stance();
				if(idle&&owner.FindState("see")){chaseat=level.time;owner.SetStateLabel("see");}
				else if(busy&&!owner.TryMove(owner.pos.xy+SquadGas.ExitDir(self,owner)*max(1,owner.speed)*0.25,false))pick++;
			}
			if(dose>=60&&Inside()&&!stumbled){
				stumbled=true;stumble=level.time+random(70,140); //hands at face, stumbles out 2-4 s
				SquadAILog.Mob(owner,"tear gas: blinded, stumbles out");
			}else if(dose<50)stumbled=false;
		}
	}
	override void OnDestroy(){
		if(owner&&owner.player&&(wa||wp)){owner.A_SetAngle(owner.angle-wa,SPF_INTERPOLATE);owner.A_SetPitch(owner.pitch-wp,SPF_INTERPOLATE);}
		super.OnDestroy();
	}
}

class SquadGas play{
	//not affected: robots, skeletons, Lost Souls, ghosts, Cyberdemon, Spider Mastermind (DERP/HERP aren't monsters to begin with)
	static bool Immune(Actor a){
		return a is "Boner"||a is "BoneDrone"||a is "Hatchling"||a is "GhostlyNecromancer"||a is "SatanRobo"||a is "Spiderdemon"||a.bghost||a.bnoblood&&!(a is "HDHumanoid");
	}
	//demons heavier than an imp (Baron, Knight, Mancubus, Arachnotron, Cacodemon, Pain Elemental,
	//Arch-vile, Spectre; Cyberdemon and Spider are immune): still cough, see less and shoot wide, but walk on through the gas to reach you
	static bool Big(Actor a){
		return a is "HDMobBase"&&!(a is "HDHumanoid")&&a.mass>GetDefaultByType("FighterImp").mass;
	}
	static void Unscare(Actor can){ //big demons don't run from a gas can: drop HD's Frighten threat on it
		if(!can)return;
		let it=BlockThingsIterator.Create(can,520);
		while(it.Next()){let m=HDMobBase(it.thing);if(m&&m.threat==can&&Big(m))m.threat=null;}
	}
	static bool Breathes(Actor a){
		if(!a||a.health<1||!a.bshootable||Immune(a))return false;
		if(!a.player&&!(a is "HDMobBase"))return false;
		return !a.FindInventory("WornRadsuit");
	}
	static vector3 Eye(Actor a){return a.player?(a.pos.xy,a.player.viewz):a.pos+(0,0,a.height*0.8);}
	//a kicked tear gas can's trail puff (smoke.zs SquadSmokeTrail), every 5 tics: whoever has their eyes in it breathes a little.
	//At most 0.3x sqai_gasrate a second in a fresh puff, less as it fades; only builds a light dose (up to 25), never counts as
	//being in the cloud (no walking out, the dose starts fading right away)
	const TRAILRATE=0.3;
	const TRAILMAX=25.;
	static void TrailDose(Actor pf,double r,double thick){
		if(!sqai_gas||!pf||thick<=0)return;
		vector3 c=pf.pos+(0,0,r);
		let it=BlockThingsIterator.CreateFromPos(c.x,c.y,c.z,r+16,r+64,false);
		while(it.Next()){
			let a=it.thing;
			if(!Breathes(a))continue;
			vector3 e=Eye(a),o=level.Vec3Diff(c,e);
			if(o.xy.length()>r+8||abs(o.z)>r+8)continue;
			bool uw;double wt;[uw,wt]=SquadSmoke.WaterTop(e);
			if(uw)continue; //head under water: holds its breath
			if(!SquadSmokeCloud.Passes(c.xy,e.xy))continue;
			let d=SquadGasDose(a.FindInventory("SquadGasDose"));
			bool fresh=!d;
			if(fresh){a.GiveInventory("SquadGasDose",1);d=SquadGasDose(a.FindInventory("SquadGasDose"));}
			if(!d||level.time-d.trailat<5)continue;
			if(fresh)d.lastin=level.time-100; //never "in a cloud": starts fading at once
			d.trailat=level.time;
			if(d.dose<TRAILMAX)d.dose=min(TRAILMAX,d.dose+sqai_gasrate*TRAILRATE*thick*5/TICRATE);
			if(!d.Inside()){ //out of every cloud: fade rate from the new dose (same rule as walking out of a cloud)
				d.wasin=false;
				d.fall=d.dose/max(1,(sqai_gaslight+(sqai_gasheavy-sqai_gaslight)*clamp(d.dose/100.,0,1))*TICRATE);
			}
		}
	}
	static double Dose(Actor a){
		let d=a?SquadGasDose(a.FindInventory("SquadGasDose")):null;
		return d?d.dose:0;
	}
	static SquadSmokeCloud CloudAt(vector3 p){ //the gas cloud p is in
		if(!sqai_gas)return null;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(!h)return null;
		for(int i=0;i<h.clouds.size();i++){let c=h.clouds[i];if(c&&c.gas&&c.Holds(p))return c;}
		return null;
	}
	//p in the strip the wind carries gas from spot along
	static bool Strip(vector2 spot,vector2 p){
		double m=HDCONST_ONEMETRE,len=max(4.,sqai_gassize)*m*1.3;
		let sh=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		vector2 wd=Actor.AngleToVector(sh?sh.windang:0),wp=(wd.y,-wd.x);
		double wup=sqai_smokeold?3*m:max(3*m,len*SquadSmokeCloud.UPWIND);if(!sqai_smokeold)len*=1.-SquadSmokeCloud.UPWIND; //the gas spreads both ways
		vector2 o=level.Vec2Diff(spot,p);double u=o dot wd;
		return u>-wup&&u<len&&abs(o dot wp)<4*m+abs(u)*0.15;
	}
	//gassed eyes see less far: 40 m (light) down to 8 m (heavy), every monster alike
	static bool SightCut(Actor looker,Actor target,bool log){
		if(!sqai_gas||!looker||!target||looker.player)return false;
		let d=SquadGasDose(looker.FindInventory("SquadGasDose"));
		if(!d||d.dose<5)return false;
		double lim=(40-32*min(1.,d.dose/80.))*HDCONST_ONEMETRE;
		if(looker.Distance3D(target)<=lim)return false;
		if(log&&SquadAILog.LogOn()&&level.time>=d.logat-TICRATE*4)SquadAILog.Mob(looker,String.Format("tear gas: can't see %s past %.0f m",target.player?"you":SquadAILog.Name(target),lim/HDCONST_ONEMETRE));
		return true;
	}
	//any monster: its next step (toward you, or where it's going) would be into gas = holds
	static bool Ahead(Actor m){
		if(!sqai_gas||!m||!(m is "HDMobBase")||Big(m))return false;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(!h||!h.clouds.size())return false;
		double mm=HDCONST_ONEMETRE;
		vector3 e=Eye(m);
		if(CloudAt(e))return false; //already inside: walks out (Chase)
		for(int i=0;i<2;i++){
			vector2 dv=i?(m.target?level.Vec2Diff(m.pos.xy,m.target.pos.xy):(0,0)):m.vel.xy;
			double l=dv.length();
			if(l<(i?mm:0.3))continue;
			if(CloudAt((m.pos.xy+dv/l*1.5*mm,e.z)))return true;
		}
		return false;
	}
	//way out of the cloud: straight out across the wind, else upwind, the other side, downwind (d.pick = next try)
	static vector2 ExitDir(SquadGasDose d,Actor m){
		let c=d.cloud;
		if(!c||!d.Inside())return Actor.AngleToVector(m.angle);
		vector2 pp=(c.wdir.y,-c.wdir.x);
		vector2 o=level.Vec2Diff(c.at.xy,m.pos.xy);
		double side=(o dot pp)>=0?1:-1;
		switch(d.pick%4){
		case 0:return pp*side;
		case 1:return c.both&&(o dot c.wdir)>0?c.wdir:-c.wdir; //spread both ways: the nearer end
		case 2:return -pp*side;
		}
		return c.both&&(o dot c.wdir)>0?-c.wdir:c.wdir;
	}
	//one hook in HD's A_HDChase (build.py GAS_CHASE) + the top of our marines' chase: 2 = walking out of gas or
	//stumbling (nothing else this step), 1 = next step is into gas (no move), 0 = nothing
	static int Chase(HDMobBase m,double speedmult){
		int zap=SquadAvoid.Chase(m,speedmult);if(zap)return zap; //Thunder Buster blast zaps or harmful fire
		if(!sqai_gas||!m||m.health<1||Big(m))return 0;
		let d=SquadGasDose(m.FindInventory("SquadGasDose"));
		bool stum=d&&d.stumble>level.time;
		if(d&&d.dose>=5&&(d.Inside()||stum)){
			d.chaseat=level.time;
			vector2 dir=ExitDir(d,m);
			double a=atan2(dir.y,dir.x)+(stum?frandom(-35,35):0);
			m.angle+=clamp(Actor.deltaangle(m.angle,a),-30,30);
			double sp=max(1,m.speed)*speedmult*(stum?0.6:1);
			if(!m.TryMove(m.pos.xy+Actor.AngleToVector(a,sp),false))d.pick++;
			if(stum){let ps=m.FindState("pain");if(ps)m.frame=ps.frame;} //frame only: HD pain states are "#### G", their sprite is the empty keep-sprite placeholder (copying it = invisible for good)
			return 2;
		}
		return Ahead(m)?1:0;
	}
}

class SquadGasHandler:EventHandler{
	array<SquadGasDose> doses;
	array<Actor> missiles;
	double shown; //this PC's screen effect, eased (drawing only)
	static SquadGasHandler Get(){return SquadGasHandler(EventHandler.Find("SquadGasHandler"));}
	array<double> pendx,pendy;array<int> pendt; //marines' gas cans thrown in the last 6 s: where they aimed (one cloud at a time on you)
	void Mark(vector2 p){pendx.push(p.x);pendy.push(p.y);pendt.push(level.time);}
	bool Pending(vector2 p,double r){
		for(int i=pendt.size()-1;i>=0;i--){
			if(level.time-pendt[i]>TICRATE*6){pendx.delete(i);pendy.delete(i);pendt.delete(i);continue;}
			if(level.Vec2Diff(p,(pendx[i],pendy[i])).length()<r)return true;
		}
		return false;
	}
	SquadGasDose Shooter(Actor b){ //a gassed monster right where a shot starts
		for(int i=0;i<doses.size();i++){
			let d=doses[i];
			if(!d||!d.owner||d.owner.player||d.dose<5)continue;
			let g=d.owner;
			if(level.Vec2Diff(g.pos.xy,b.pos.xy).length()<=g.radius+32&&b.pos.z>=g.pos.z-8&&b.pos.z<=g.pos.z+g.height+8)return d;
		}
		return null;
	}
	double Spread(SquadGasDose d){return sqai_gasaim*min(1.,d.dose/80.);}
	override void WorldThingSpawned(WorldEvent e){
		let t=e.thing;
		if(!t||!sqai_gas||!doses.size())return;
		if(t is "HDBulletActor"){ //this event comes once HD's FireBullet has aimed it: turn its flight (vel) and facing
			SquadGasDose d=null;
			if(t.target){if(!t.target.player)d=SquadGasDose(t.target.FindInventory("SquadGasDose"));}
			else d=Shooter(t);
			if(!d||d.dose<5)return;
			double s=Spread(d),da=frandom(-s,s),dp=frandom(-s,s)*0.5;
			t.angle+=da;t.pitch+=dp;
			vector3 v=t.vel;double sp=v.length();
			if(sp>0.001){
				double a=atan2(v.y,v.x)+da,pz=atan2(v.z,v.xy.length())-dp;
				t.vel=(cos(a)*cos(pz),sin(a)*cos(pz),sin(pz))*sp;
			}
		}else if(t.bmissile)missiles.push(t); //projectiles: turned next tic, once their shooter is set
	}
	override void WorldTick(){
		for(int i=0;i<missiles.size();i++){
			let m=missiles[i];
			if(!m||!m.bmissile||!m.target||m.target.player)continue;
			let d=SquadGasDose(m.target.FindInventory("SquadGasDose"));
			if(!d||d.dose<5)continue;
			double s=Spread(d),a=frandom(-s,s);
			m.vel.xy=Actor.RotateVector(m.vel.xy,a);m.angle+=a;
		}
		missiles.clear();
		if(!(level.maptime%35))for(int i=doses.size()-1;i>=0;i--)if(!doses[i])doses.delete(i);
		//screen: this PC's own view only
		let mo=players[consoleplayer].mo;
		double want=sqai_gas&&mo&&mo.health>0?SquadGas.Dose(mo)/100.:0;
		shown+=(want-shown)*0.1;
		if(abs(want-shown)<0.002)shown=want;
		bool on=shown>0.003;
		PPShader.SetEnabled("SquadTearGas",on);
		if(on){
			PPShader.SetUniform1f("SquadTearGas","u_dose",shown);
			PPShader.SetUniform1f("SquadTearGas","u_time",level.maptime/35.);
		}
	}
}
