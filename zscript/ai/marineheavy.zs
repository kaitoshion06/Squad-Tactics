// Squad Tactics: defensive preparations against a player with the Thunder Buster, Vulcanette or BFG9K.
// Knowledge is per player and lasts sqai_hvmem minutes per confirmed weapon. Footsteps update a known location,
// never the weapon. Combat state is derived from sight, contact, and the group's known positions.
class SquadHeavyThreat{
	actor p;
	double kx,ky,kz;
	bool havepoint;
	array<double> sx,sy,sd;
	array<bool> sseen;
	int sampleAt;
	bool advancing;
	int lastAdv,episode,epLaunches,nextRoll,lastLaunch;
	array<int> launches;
	actor pending;
	int pendingTic;
	actor sortie;
	int sortieUntil,sortieStart,sortieProbe,probeNext,probePos,sortieLogged;
	int pickNext;
	int nhunt,nflank,nrush,ncover;
}

class SquadHeavyKnowledge{
	HDMobBase m;actor p;
	int tAt,vAt,bAt,lastCue;
	bool presT,presV,presB;
	int tClear,vClear,bClear;
}

class SquadHeavyHandler:EventHandler{
	array<SquadHeavyThreat> ts;
	array<SquadHeavyKnowledge> ks;
	static SquadHeavyHandler Get(){return SquadHeavyHandler(EventHandler.Find("SquadHeavyHandler"));}
	override void WorldLoaded(WorldEvent e){ts.clear();ks.clear();coolm.clear();coolt.clear();}
	override void WorldUnloaded(WorldEvent e){ts.clear();ks.clear();coolm.clear();coolt.clear();}
	override void WorldThingDied(WorldEvent e){
		if(!e.Thing||!(e.Thing is "HDPlayerPawn"))return;
		int i=Index(e.Thing);if(i>=0)ts.delete(i);
	}
	override void WorldThingRevived(WorldEvent e){
		if(!e.Thing||!(e.Thing is "HDPlayerPawn"))return;
		int i=Index(e.Thing);if(i>=0)ts.delete(i);
	}
	int Index(actor p){
		for(int i=0;i<ts.size();i++)if(ts[i].p==p)return i;
		return -1;
	}
	SquadHeavyThreat FindRecord(actor p){
		if(!p)return null;
		int i=Index(p);if(i<0){let t=new("SquadHeavyThreat");t.p=p;ts.push(t);return t;}
		return ts[i];
	}
	int KIndex(HDMobBase m,actor p){
		for(int i=0;i<ks.size();i++)if(ks[i].m==m&&ks[i].p==p)return i;
		return -1;
	}
	SquadHeavyKnowledge K(HDMobBase m,actor p,bool make=false){
		if(!m||!p)return null;
		int i=KIndex(m,p);
		if(i<0){if(!make)return null;let k=new("SquadHeavyKnowledge");k.m=m;k.p=p;ks.push(k);return k;}
		return ks[i];
	}
	bool RememberedK(SquadHeavyKnowledge k){
		return k&&(k.tAt>0&&level.time-k.tAt<=SquadHeavy.MemTics()||k.vAt>0&&level.time-k.vAt<=SquadHeavy.MemTics()||k.bAt>0&&level.time-k.bAt<=SquadHeavy.MemTics());
	}
	bool ActiveK(SquadHeavyKnowledge k){
		return k&&RememberedK(k)&&(level.time-k.lastCue<=5*TICRATE||k.m&&level.time-k.m.squadhvcue<=5*TICRATE);
	}
	//A marine seeing the weapon, seeing a different weapon, or hearing the player's own heavy shot.
	void Learn(HDMobBase m,actor p,int kind){
		let k=K(m,p,true);k.lastCue=level.time;
		if(kind==0){k.tAt=level.time;k.presT=true;k.tClear=0;if(k.presV&&!k.vClear)k.vClear=level.time+3*TICRATE;if(k.presB&&!k.bClear)k.bClear=level.time+3*TICRATE;}
		else if(kind==1){k.vAt=level.time;k.presV=true;k.vClear=0;if(k.presT&&!k.tClear)k.tClear=level.time+3*TICRATE;if(k.presB&&!k.bClear)k.bClear=level.time+3*TICRATE;}
		else if(kind==2){k.bAt=level.time;k.presB=true;k.bClear=0;if(k.presT&&!k.tClear)k.tClear=level.time+3*TICRATE;if(k.presV&&!k.vClear)k.vClear=level.time+3*TICRATE;}
		else{if(k.presT&&!k.tClear)k.tClear=level.time+3*TICRATE;if(k.presV&&!k.vClear)k.vClear=level.time+3*TICRATE;if(k.presB&&!k.bClear)k.bClear=level.time+3*TICRATE;}
	}
	//The existing shared-spotting web hands this knowledge from one link to the next.
	void Tell(HDMobBase from,HDMobBase to){
		let a=K(from,from?from.target:null,false);if(!a||!to||to.target!=a.p)return;
		let b=K(to,a.p,true);
		if(a.tAt>b.tAt&&level.time-a.tAt<=SquadHeavy.MemTics()){b.tAt=a.tAt;if(level.time-a.tAt<=SquadHeavy.MemTics()&&a.presT){b.presT=true;b.tClear=0;}}
		if(a.vAt>b.vAt&&level.time-a.vAt<=SquadHeavy.MemTics()){b.vAt=a.vAt;if(level.time-a.vAt<=SquadHeavy.MemTics()&&a.presV){b.presV=true;b.vClear=0;}}
		if(a.bAt>b.bAt&&level.time-a.bAt<=SquadHeavy.MemTics()){b.bAt=a.bAt;if(level.time-a.bAt<=SquadHeavy.MemTics()&&a.presB){b.presB=true;b.bClear=0;}}
		if(RememberedK(b)){b.lastCue=level.time;to.squadhvcue=level.time;}
	}
	//every marine that has the player as its target within 50 m hears the weapon kind (0 Thunder Buster, 1 Vulcanette, 2 BFG)
	void NoteWeapon(actor p,int kind){
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(!rh)return;
		for(int i=0;i<rh.aimees.size();i++){
			let m=rh.aimees[i];if(!m||m.health<1||m.bfriendly||m.target!=p||m.distance2d(p)>50*HDCONST_ONEMETRE)continue;
			Learn(m,p,kind);m.squadhvcue=level.time;
		}
	}
	void NoteShot(actor p,bool vulc){NoteWeapon(p,vulc?1:0);}
	void NoteBFG(actor p){NoteWeapon(p,2);}
	vector2 GroupCentre(actor p){ //geometric centre of the live defending gun marines (the player's spot when none)
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));double x=0,y=0;int n=0;
		if(rh)for(int i=0;i<rh.aimees.size();i++){
			let m=rh.aimees[i];if(!m||m.health<1||m.bfriendly||m.target!=p||!SquadHeavy.InStance(m))continue;
			x+=m.pos.x;y+=m.pos.y;n++;
		}
		return n?(x/n,y/n):(p.pos.x,p.pos.y);
	}
	override void WorldTick(){
		for(int i=0;i<MAXPLAYERS;i++)if(playeringame[i]&&players[i].mo&&players[i].mo.health>0)FindRecord(players[i].mo);
		for(int i=ks.size()-1;i>=0;i--){
			let k=ks[i];
			if(!k.m||k.m.health<1||!k.p||k.p.health<1){ks.delete(i);continue;}
			if(k.tClear&&level.time>=k.tClear){k.presT=false;k.tClear=0;}
			if(k.vClear&&level.time>=k.vClear){k.presV=false;k.vClear=0;}
			if(k.bClear&&level.time>=k.bClear){k.presB=false;k.bClear=0;}
		}
		//record launches even when the thrower has already been interrupted or killed
		for(int i=ts.size()-1;i>=0;i--){
			let t=ts[i];
			if(!t.p||t.p.health<1){ts.delete(i);continue;}
			if(t.pending&&level.time>t.pendingTic+60)t.pending=null;
			for(int k=t.launches.size()-1;k>=0;k--)if(level.time-t.launches[k]>60*TICRATE)t.launches.delete(k);
		}
		if(level.time%5)return;
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(!rh)return;
		//Each marine learns only what it personally sees. The firing web below spreads the knowledge.
		if(level.time%15==0)for(int j=0;j<rh.aimees.size();j++){
			let m=rh.aimees[j];if(!m||m.health<1||m.bfriendly||m.target==null||!m.target.player||!m.SquadSees(m.target))continue;
			let p=m.target;int kind=-1;let w=p.player.readyweapon;
			if(w is "ThunderBuster")kind=0;else if(w is "Vulcanette")kind=1;else if(w is "BFG9K")kind=2;
			Learn(m,p,kind);
		}
		//A heard advance is tracked from a point the squad actually knows, never from the player's hidden pos.
		for(int i=0;i<ts.size();i++){
			let t=ts[i];if(!t.p||t.p.health<1){if(t){t.sx.clear();t.sy.clear();t.sd.clear();t.sseen.clear();t.advancing=false;}continue;}
			bool seen=false;actor heard=null;int n=0;
			for(int j=0;j<rh.aimees.size();j++){
				let m=rh.aimees[j];if(!m||m.health<1||m.bfriendly||m.target!=t.p)continue;
				let k=K(m,t.p,false);if(!ActiveK(k))continue;
				n++;
				if(m.SquadSees(t.p))seen=true;
				if(m.squadhvcue>=level.time-15*TICRATE||k.lastCue>=level.time-15*TICRATE)heard=m;
			}
			if(!n){t.advancing=false;continue;}
			if(seen){t.havepoint=true;t.kx=t.p.pos.x;t.ky=t.p.pos.y;t.kz=t.p.pos.z;}
			else if(heard&&heard.lastheard==t.p){t.havepoint=true;t.kx=HDMobBase(heard).lasttargetpos.x;t.ky=HDMobBase(heard).lasttargetpos.y;t.kz=HDMobBase(heard).lasttargetpos.z;}
			else {t.havepoint=false;}
			if(!t.havepoint)continue;
			if(level.time<t.sampleAt+8)continue;
			if(level.time-t.sampleAt>2*TICRATE){t.sx.clear();t.sy.clear();t.sd.clear();t.sseen.clear();} //nobody knew where you were for a while: starts over
			t.sampleAt=level.time;
			vector2 gc=GroupCentre(t.p);
			t.sx.push(t.kx);t.sy.push(t.ky);t.sd.push(Level.Vec2Diff((t.kx,t.ky),gc).length()/HDCONST_ONEMETRE);t.sseen.push(seen);
			while(t.sd.size()>16){t.sx.delete(0);t.sy.delete(0);t.sd.delete(0);t.sseen.delete(0);}
			int z=t.sd.size();bool adv=false;
			if(seen&&z>=7&&t.sseen[z-1]&&t.sd[z-7]-t.sd[z-1]>=3.0&&t.sd[z-1]<t.sd[z-2])adv=true;
			if(!seen&&z>=13&&t.sd[z-13]-t.sd[z-1]>=6.0&&t.sd[z-1]<t.sd[z-2]&&t.sd[z-2]<t.sd[z-3])adv=true;
			if(adv){
				if(!t.advancing||level.time-t.lastAdv>15*TICRATE){t.episode++;t.epLaunches=0;if(!t.nextRoll)t.nextRoll=level.time;}
				t.advancing=true;t.lastAdv=level.time;
			}else if(t.advancing&&level.time-t.lastAdv>15*TICRATE)t.advancing=false;
		}
	}
}

class SquadHeavy play{
	//how long a marine remembers a heavy weapon it saw, heard or was told about
	static clearscope int MemTics(){return int(sqai_hvmem*60*TICRATE);}
	static bool InStance(HDMobBase m){
		if(!sqai_hv||!m||m.health<1||m.bfriendly||m.target==null||!HDMobBase.SquadIsPlayer(m.target)||m.target.health<1)return false;
		if(m is "ChainsawMarine")return false;
		let h=SquadHeavyHandler.Get();if(!h)return false;
		let k=h.K(m,m.target,false);if(!h.ActiveK(k))return false;
		return true;
	}
	static bool Presented(HDMobBase m){
		if(!m||!HDMobBase.SquadIsPlayer(m.target))return false;
		let h=SquadHeavyHandler.Get();if(!h)return false;
		let k=h.K(m,m.target,false);if(!k)return false;
		return k.presT&&level.time-k.tAt<=SquadHeavy.MemTics()||k.presV&&level.time-k.vAt<=SquadHeavy.MemTics()||k.presB&&level.time-k.bAt<=SquadHeavy.MemTics();
	}
	//A spacing walk already under way is a committed order: it outlives the active cue and the presented state, but not
	//the loss of the target, the option, or the whole remembered threat.
	static bool CanFinishSpacing(HDMobBase m){
		if(!sqai_hv||!m||m.health<1||m.bfriendly||!m.target||!HDMobBase.SquadIsPlayer(m.target)||m.target.health<1)return false;
		let h=SquadHeavyHandler.Get();if(!h)return false;
		let k=h.K(m,m.target,false);return k&&h.RememberedK(k);
	}
	static string LossReason(HDMobBase m){
		if(!m||m.health<1||m.bfriendly)return "marine down";
		if(!sqai_hv)return "option off";
		if(!m.target||!HDMobBase.SquadIsPlayer(m.target)||m.target.health<1)return "target lost";
		let h=SquadHeavyHandler.Get();if(!h)return "handler missing";
		let k=h.K(m,m.target,false);if(!k||!h.RememberedK(k))return "heavy knowledge expired";
		if(!h.ActiveK(k))return "no fresh cue for 5 s";
		return "weapon no longer presented";
	}
	static void Tell(HDMobBase from,HDMobBase to){
		let h=SquadHeavyHandler.Get();if(h)h.Tell(from,to);
	}
	static actor Probe(actor p){
		let h=SquadHeavyHandler.Get(),rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!h||!rh)return null;
		let t=h.FindRecord(p);if(!t)return null;
		int n=rh.aimees.size();
		for(int k=1;k<=n;k++){
			int i=(t.probePos+k)%n;let m=rh.aimees[i];
			if(m&&m.health>0&&m.target==p&&InStance(m)&&!m.squadhvmoving&&m.squadhvnosortie<=level.time&&!m.SquadStaysPut()){t.probePos=i+1;return m;}
		}
		return null;
	}
	static void NoteShot(actor p,bool vulc){
		let h=SquadHeavyHandler.Get();if(h)h.NoteShot(p,vulc);
	}
	static void Shot(actor p,bool vulc){
		let pp=HDPlayerPawn(p);if(!pp||!pp.player)return;
		NoteShot(pp,vulc);
	}
	static void ShotBFG(actor p){
		let pp=HDPlayerPawn(p);if(!pp||!pp.player)return;
		let h=SquadHeavyHandler.Get();if(h)h.NoteBFG(pp);
	}
	static void NoteBFG(actor p){let h=SquadHeavyHandler.Get();if(h)h.NoteBFG(p);}
	static void FragLeft(HDMobBase m){
		if(!m||!m.target||!HDMobBase.SquadIsPlayer(m.target))return;
		let h=SquadHeavyHandler.Get();if(!h)return;
		let t=h.FindRecord(m.target);if(!t||t.pending!=m)return;
		t.pending=null;t.lastLaunch=level.time;t.launches.push(level.time);t.epLaunches++;
		SquadAILog.Mob(m,"advance frag: thrown");
	}
	static bool OtherWatcher(HDMobBase m,actor p){
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(!h)return false;
		for(int i=0;i<h.aimees.size();i++){
			let o=h.aimees[i];if(!o||o==m||o.health<1||o.target!=p||!InStance(o))continue;
			return true;
		}
		return false;
	}
	static bool Cool(HDMobBase m){
		let h=SquadHeavyHandler.Get();if(!h)return false;
		for(int i=0;i<h.coolm.size();i++)if(h.coolm[i]==m)return level.time<h.coolt[i];
		return false;
	}
	static double FragChance(int mood){return clamp(sqai_hvnadechance+(mood>=3?2:mood==2?1:0),0,10);}
}

extend class HDMobBase{
	transient int squadhvcue,squadhvfragep,squadhvmoveend,squadhvlogat,squadhvcheckat,squadhvnosortie,squadhvneedn;
	transient bool squadhvneed;
	transient bool squadhvactive,squadhvmoving;
	transient bool squadhvgoalclear;
	transient vector2 squadhvgoal;
	transient int squadhvgoaln,squadhvgoalcur;
	transient double squadhvcurgap,squadhvgoalgap;
	transient int squadhvtried,squadhvtotal,squadhvlowest;
	transient double squadhvfarthest;
}

extend class SquadHeavyHandler{
	array<actor> coolm;array<int> coolt;
	void Cool(actor m,int endt){
		for(int i=0;i<coolm.size();i++)if(coolm[i]==m){coolt[i]=endt;return;}
		coolm.push(m);coolt.push(endt);
	}
	bool IsCool(actor m){for(int i=0;i<coolm.size();i++)if(coolm[i]==m)return level.time<coolt[i];return false;}
}
