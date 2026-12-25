//Big explosions: a marine caught close to one, or seeing one kill a teammate, evacuates
//far from its opponents and into cover (marinecover.zs).
class SquadBlastHandler:EventHandler{
	int nextid,lastid,lasttime,lastskip;
	actor lastactor;
	array<int> activeid; //one entry per HD blast call, including skipped calls (id 0)

	static SquadBlastHandler Get(){return SquadBlastHandler(EventHandler.Find("SquadBlastHandler"));}
	//HD uses A_HDBlast for other effects too (launch flash, burning pool, spark): mark that call as not a detonation.
	static void Skip(){
		let h=SquadBlastHandler.Get();
		if(h)h.lastskip=1;
	}
	override void WorldLoaded(WorldEvent e){
		activeid.clear();
		lastid=lasttime=lastskip=0;lastactor=null;
		nextid=max(nextid,level.time*64);
	}
	override void WorldUnloaded(WorldEvent e){
		activeid.clear();
		lastid=lasttime=lastskip=0;lastactor=null;
	}
	//HD calls this around every A_HDBlast, for both weapons and monster/barrel explosions.
	//The hook is inside HDBlast itself, so direct HDBlast calls count as well. A real detonation has a concussive or
	//fragmentation effect; a fire-only or push-only burst (barrel flames, a fire monster's death) is just an effect.
	static void Begin(actor caller,int blastdamage,double fragradius){
		let h=SquadBlastHandler.Get();
		if(!h)return;
		int id=0;
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(rh)for(int i=0;i<rh.aimees.size();i++){let m=rh.aimees[i];if(m)m.squadblastmate=m.SquadTeammate();}
		if(h.lastskip)h.lastskip=0;
		else if(caller&&(blastdamage>0||fragradius>0)){
			if(h.lastactor==caller&&h.lasttime==level.time)id=h.lastid; //an explosion made of several blast calls
			else{
				h.nextid++;id=h.nextid;h.lastid=id;h.lasttime=level.time;h.lastactor=caller;
				h.Near(id,caller);
			}
		}
		h.activeid.push(id);
	}
	static void End(){
		let h=SquadBlastHandler.Get();
		if(h&&h.activeid.size()){
			h.activeid.pop();
		}
	}
	void Request(HDMobBase m,int id,int why){
		if(!m||id<=0||m.health<1||m.squadblastseen==id)return;
		m.squadblastseen=id;
		m.squadblastgo=id;
		m.squadblastwhy=why;
		m.SquadPanic(null,-1); //only its blast branch can take chance -1
	}
	//Everyone close enough feels the blast, whether or not it can see it.
	void Near(int id,actor caller){
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!rh||!caller)return;
		double r=10*HDCONST_ONEMETRE;
		for(int i=0;i<rh.aimees.size();i++){
			let m=rh.aimees[i];
			if(!m||m.health<1||!m.SquadTeammate()||HDMobBase.SquadIsDown(m))continue;
			if(m is "BFGMarine"&&(caller==m||caller.target==m))continue; //his own ball: he runs for cover after every shot anyway (bfgmarine.zs)
			if(m.distance3d(caller)<=r)Request(m,id,1); //1: close to the blast
		}
	}
	override void WorldThingDamaged(WorldEvent e){
		let m=HDMobBase(e.Thing);
		if(!m||!m.SquadTough())return;
		int id=activeid.size()?activeid[activeid.size()-1]:0;
		if(id&&e.Damage>=1){m.squadblastvictim=id;return;}
		//Bleeding from the blast is still the blast's work. A new injury replaces that cause.
		if(e.Damage>=1&&m.squadblastvictim&&e.DamageType!="bleedout"&&e.DamageType!="invisiblebleedout"){m.squadblastvictim=0;m.squadblastmate=false;}
	}
	override void WorldThingDied(WorldEvent e){
		let d=HDMobBase(e.Thing);
		if(!d||!d.SquadTough()||!d.squadblastmate)return;
		int id=d.squadblastvictim;
		if(!id)return;
		d.squadblastvictim=0;
		d.squadblastmate=false;
		let rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));if(!rh)return;
		double r=30*HDCONST_ONEMETRE;
		for(int i=0;i<rh.aimees.size();i++){
			let m=rh.aimees[i];
			if(!m||m==d||m.bfriendly!=d.bfriendly||!m.SquadTeammate()||HDMobBase.SquadIsDown(m))continue;
			if(m.distance3d(d)<=r&&m.checksight(d)&&!SquadSmoke.Blocks(m,d))Request(m,id,2); //2: saw a teammate killed by it
		}
	}
	override void WorldThingRevived(WorldEvent e){
		let m=HDMobBase(e.Thing);
		if(!m||!m.SquadTough())return;
		m.squadblastvictim=0;m.squadblastmate=false;
		m.squadblaststop=true;
	}
}

extend class HDMobBase{
	transient int squadblastseen,squadblastvictim,squadblastgo; //last explosion answered; blast that wounded it; reaction waiting to start
	transient int squadblastwhy; //AI log: what started the evacuation (1 close to the blast, 2 saw a teammate killed by it)
	transient bool squadblastmate; //the blast hit a living squadmate, not a raised zombie
	transient bool squadblaststop; //a revival cancels a pending reaction
}
