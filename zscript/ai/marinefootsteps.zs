// Squad Tactics: hostile marines hear the player's footsteps by movement speed.
// The baseline is the actor speed of a completely healthy player at 800 bulk (default strength, hands free):
// sprint 2.0 -> 13 m, jog 0.96 -> 7 m, walk 0.36 -> 2 m, never farther. HD lowers that speed with wounds, fatigue,
// encumbrance and gear; the hearing radius follows the current speed and never drops below 9 / 5 / 1 m.
// On liquid floors (HD's own check, the one that picks its wet step sound) they carry farther: 18 / 12 / 5 m, never below 12 / 8 / 3 m.
// A working Blur Sphere halves the final radius, minimums included (SQUAD_FOOT_BLUR).
// Real walking stays under 2 units a tic (about 1.6), which counts as standing still below: walking is silent, on purpose.
// The walking radii only matter if something makes a walker faster. Crouched and stationary steps make no sound. Only hostile Squad marines receive the noise; stock monsters do not.
const SQUAD_FOOT_SPRINT=13.;
const SQUAD_FOOT_JOG=7.;
const SQUAD_FOOT_WALK=2.;
const SQUAD_FOOT_SPRINT_MIN=9.;
const SQUAD_FOOT_JOG_MIN=5.;
const SQUAD_FOOT_WALK_MIN=1.;
const SQUAD_FOOT_SPRINT_WET=18.;
const SQUAD_FOOT_JOG_WET=12.;
const SQUAD_FOOT_WALK_WET=5.;
const SQUAD_FOOT_SPRINT_WET_MIN=12.;
const SQUAD_FOOT_JOG_WET_MIN=8.;
const SQUAD_FOOT_WALK_WET_MIN=3.;
const SQUAD_FOOT_SPRINT_BASE=2.;
const SQUAD_FOOT_JOG_BASE=0.96;
const SQUAD_FOOT_WALK_BASE=0.36;
const SQUAD_FOOT_BLUR=0.5;
const SQUAD_FOOT_JITTER=76.8; // HD's hearing placement: 0.3 * HDCONST_MOBSOUNDRANGE
const SQUAD_FOOT_AUDIO=1200.; // UZDoom's default sound rolloff cutoff, map units
extend class HDPlayerPawn{
	static double SquadFootReach(double share,double least,double most){return clamp(most*share,least,most);}
	double SquadFootRadius(){
		if(!player||player.crouchfactor<0.7)return 0;
		if(abs(vel.x)<2&&abs(vel.y)<2)return 0; // no actual movement, even with a movement key held
		if(speed<=0)return 0;
		int gait=runwalksprint;bool wet=HDMath.CheckLiquidTexture(self);
		double m=HDCONST_ONEMETRE*(bshadow?SQUAD_FOOT_BLUR:1.);
		if(gait>0)return m*SquadFootReach(speed/SQUAD_FOOT_SPRINT_BASE,wet?SQUAD_FOOT_SPRINT_WET_MIN:SQUAD_FOOT_SPRINT_MIN,wet?SQUAD_FOOT_SPRINT_WET:SQUAD_FOOT_SPRINT);
		if(gait==0)return m*SquadFootReach(speed/SQUAD_FOOT_JOG_BASE,wet?SQUAD_FOOT_JOG_WET_MIN:SQUAD_FOOT_JOG_MIN,wet?SQUAD_FOOT_JOG_WET:SQUAD_FOOT_JOG);
		return m*SquadFootReach(speed/SQUAD_FOOT_WALK_BASE,wet?SQUAD_FOOT_WALK_WET_MIN:SQUAD_FOOT_WALK_MIN,wet?SQUAD_FOOT_WALK_WET:SQUAD_FOOT_WALK);
	}
	double SquadFootAttenuation(){
		double r=SquadFootRadius();
		return r>0&&runwalksprint<0?SQUAD_FOOT_AUDIO/r:1.;
	}
	void SquadPlayerStep(double mult){
		double r=SquadFootRadius();
		if(r<=0)return;
		HDHumanoid.FootStepSound(self,mult,attenuation:SquadFootAttenuation());
		bool any=false;
		let it=BlockThingsIterator.Create(self,r);
		while(it.Next()&&!any){
			let m=HDMobBase(it.thing);
			if(m&&m.health>0&&m.SquadTough()&&m.SquadFoe(self)&&m.distance3d(self)<=r)any=true;
		}
		if(!any)return;
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(!rh)return;
		rh.AlertWho(self,r);
		for(int i=0;i<rh.alertheard.size();i++){
			let a=rh.alertheard[i];let m=HDMobBase(a);
			if(!m||m.health<=0||!m.SquadTough()||!m.SquadFoe(self)||!m.SquadHearsQuiet(self,r))continue;
			m.SquadHeardIt(self);m.squadstepat=level.time;
			if(SquadAILog.LogOn()&&!(m.target==self&&m.targetinsight))SquadAILog.Every(m,"foot",10,String.Format("heard your footsteps at %.0f m (%s, heard up to %.0f m%s%s)",m.distance3d(self)/HDCONST_ONEMETRE,
				runwalksprint>0?"sprinting":runwalksprint==0?"jogging":"walking",r/HDCONST_ONEMETRE,bshadow?", blurred":"",HDMath.CheckLiquidTexture(self)?", on liquid":""));
			m.squadhvcue=level.time; //contact for the heavy weapon stance (marineheavy.zs); the step does not identify a weapon
			if(m.target==self&&!m.targetinsight)
				m.lasttargetpos=(pos.x+frandom(-1,1)*SQUAD_FOOT_JITTER,pos.y+frandom(-1,1)*SQUAD_FOOT_JITTER,pos.z+(bfloat?frandom(-1,1)*SQUAD_FOOT_JITTER:0));
		}
	}
}
extend class HDMobBase{transient int squadstepat;} //last heard a player's step (level.time)
