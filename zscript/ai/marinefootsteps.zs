// Squad Tactics: hostile marines hear the player's footsteps by movement speed.
// The baseline is the actor speed of a completely healthy player at 800 bulk (default strength, hands free):
// sprint 2.0 -> 22 m, jog 0.96 -> 12 m, walk 0.36 -> 3 m. HD lowers that speed with wounds, fatigue,
// encumbrance and gear; the hearing radius follows the current speed and never drops below 16 / 8 / 2 m.
// A working Blur Sphere halves the final radius, minimums included (SQUAD_FOOT_BLUR).
// Crouched and stationary steps make no sound. Only hostile Squad marines receive the noise; stock monsters do not.
const SQUAD_FOOT_SPRINT=22.;
const SQUAD_FOOT_JOG=12.;
const SQUAD_FOOT_WALK=3.;
const SQUAD_FOOT_SPRINT_MIN=16.;
const SQUAD_FOOT_JOG_MIN=8.;
const SQUAD_FOOT_WALK_MIN=2.;
const SQUAD_FOOT_SPRINT_BASE=2.;
const SQUAD_FOOT_JOG_BASE=0.96;
const SQUAD_FOOT_WALK_BASE=0.36;
const SQUAD_FOOT_BLUR=0.5;
const SQUAD_FOOT_JITTER=76.8; // HD's hearing placement: 0.3 * HDCONST_MOBSOUNDRANGE
const SQUAD_FOOT_AUDIO=1200.; // UZDoom's default sound rolloff cutoff, map units
extend class HDPlayerPawn{
	double SquadFootRadius(){
		if(!player||player.crouchfactor<0.7)return 0;
		if(abs(vel.x)<2&&abs(vel.y)<2)return 0; // no actual movement, even with a movement key held
		if(speed<=0)return 0;
		int gait=runwalksprint;
		double m=HDCONST_ONEMETRE*(bshadow?SQUAD_FOOT_BLUR:1.);
		if(gait>0)return m*max(SQUAD_FOOT_SPRINT_MIN,SQUAD_FOOT_SPRINT*speed/SQUAD_FOOT_SPRINT_BASE);
		if(gait==0)return m*max(SQUAD_FOOT_JOG_MIN,SQUAD_FOOT_JOG*speed/SQUAD_FOOT_JOG_BASE);
		return m*max(SQUAD_FOOT_WALK_MIN,SQUAD_FOOT_WALK*speed/SQUAD_FOOT_WALK_BASE);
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
			if(!m||m.health<=0||!m.SquadTough()||!m.SquadFoe(self)||m.distance3d(self)>r)continue;
			a.lastheard=self;m.squadstepat=level.time;
			if(SquadAILog.LogOn()&&!(m.target==self&&m.targetinsight))SquadAILog.Every(m,"foot",10,String.Format("heard your footsteps at %.0f m (%s, heard up to %.0f m%s)",m.distance3d(self)/HDCONST_ONEMETRE,
				runwalksprint>0?"sprinting":runwalksprint==0?"jogging":"walking",r/HDCONST_ONEMETRE,bshadow?", blurred":""));
			m.squadhvcue=level.time; //contact for the heavy weapon stance (marineheavy.zs); the step does not identify a weapon
			if(m.target==self&&!m.targetinsight)
				m.lasttargetpos=(pos.x+frandom(-1,1)*SQUAD_FOOT_JITTER,pos.y+frandom(-1,1)*SQUAD_FOOT_JITTER,pos.z+(bfloat?frandom(-1,1)*SQUAD_FOOT_JITTER:0));
		}
	}
}
extend class HDMobBase{transient int squadstepat;} //last heard a player's step (level.time)
