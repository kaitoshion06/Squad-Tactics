// Squad Tactics: a sleeping marine (still in its idle states, map ambush flag or not) wakes in a fight next to it (sqai_wake):
// your bullets passing or landing within sqai_wakebullet m (marinemorale.zs BulletSeg), or a teammate within sqai_wakeseen m in its
// line of sight fighting (awake with its foe in sight) or getting killed. Woken = HD's alert (see state, target, OnAlert), ambush flag
// dropped so it hears like the rest from then on.
extend class HDMobBase{
	int squadwakechk; //next teammate look (level.time)
	int squadwokeat; //last wake (level.time), 0 = never: shouts only the first time, no new wake within 10 s
	bool SquadInIdle(string l){state s=FindStateByString(l);return s&&InStateSequence(curstate,s);}
	bool SquadAsleep(){
		return health>0&&!bdormant&&!SquadIsDown(self)
			&&(SquadInIdle("spawn")||SquadInIdle("idle")||SquadInIdle("spawn2")||SquadInIdle("spawnstill")); //not roam/roam2: HD's awake marine searching for a target it lost
	}
	void SquadWake(actor foe,vector3 spot,string why){
		if(!sqai_wake||!SquadFoe(foe)||foe.health<1||(squadwokeat&&level.time-squadwokeat<TICRATE*10)||!SquadAsleep())return;
		bambush=false;
		if(target&&target!=foe)lastenemy=target;
		target=foe;lasttargetpos=spot;
		SetStateLabel("see");
		if(!squadwokeat)A_Vocalize(seesound);
		squadwokeat=level.time;
		OnAlert(true);
		SquadAILog.Mob(self,"woke up: "..why);
	}
	//your bullet near it (BulletSeg)
	void SquadWakeShot(actor by){SquadWake(by,by.pos,"your bullets landed close");}
	//every tic from SquadRushHandler's marine loop: twice a second, a teammate in view fighting
	void SquadWakeTick(){
		if(!sqai_wake||level.time<squadwakechk)return;
		squadwakechk=level.time+TICRATE/2+random(0,3);
		if(!SquadAsleep())return;
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!h)return;
		double r=sqai_wakeseen*HDCONST_ONEMETRE;
		for(int i=0;i<h.aimees.size();i++){
			let t=h.aimees[i];
			if(!t||t==self||t.health<1||t.bfriendly!=bfriendly||!SquadFoe(t.target)||t.target.health<1||!t.targetinsight||t.SquadAsleep()||distance3d(t)>r||!checksight(t))continue;
			SquadWake(t.target,t.lasttargetpos,"teammate fighting in view");
			return;
		}
	}
	//a teammate died (SquadMoraleHandler.WorldThingDied): sleeping marines that see the body wake, aimed at the killer
	static void SquadWakeDeath(HDMobBase d,actor src){
		if(!sqai_wake)return;
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!h)return;
		actor k=src;
		if(k&&(k.bmissile||k is "HDBulletActor"))k=k.target; //shot or blast: the shooter
		if(!k||!d.SquadFoe(k))k=d.target;
		if(!k||!d.SquadFoe(k)||k.health<1)return;
		double r=sqai_wakeseen*HDCONST_ONEMETRE;
		for(int i=0;i<h.aimees.size();i++){
			let m=h.aimees[i];
			if(!m||m==d||m.health<1||m.bfriendly!=d.bfriendly||m.distance3d(d)>r||!m.SquadAsleep()||!m.checksight(d))continue;
			m.SquadWake(k,k.pos,"teammate killed in view");
		}
	}
}
