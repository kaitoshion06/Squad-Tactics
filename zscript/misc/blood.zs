// Squad Tactics: blood from bleeding wounds stays on the floor (sqai_bloodkeep) and marines follow yours (sqai_bloodtrail, marinesearch.zs).
// HD's spawnblood (wounds.zs, build.py BLOOD_DROP) hands each falling drop of a player or a human here. Once it lands it is swapped
// for a SquadBloodPool that holds its look for sqai_bloodstay s (players) or sqai_bloodstaym s (humans), then fades over 10 s.
// At most sqai_bloodmax pools at once: the oldest starts fading first. Monster blood and bullet-hit spray keep HD's own fade.
class SquadBloodPool:Actor{
	actor bleeder;int made,til;double a0;
	default{
		+NOINTERACTION +NOBLOCKMAP +FLATSPRITE +MOVEWITHSECTOR +NOTONAUTOMAP +DONTSPLASH
		radius 1;height 1;renderstyle "Translucent";
	}
	override void Tick(){
		if(isfrozen()||level.time<til)return;
		alpha-=a0/(10.*TICRATE);
		if(alpha<=0.01)destroy();
	}
	void FadeNow(){if(til>level.time)til=level.time;}
	states{spawn:BLUD A -1;stop;}
}

class SquadBloodHandler:EventHandler{
	array<actor> drops,from; //falling drops and whose
	array<SquadBloodPool> pools; //every pool, oldest first
	array<SquadBloodPool> trail; //players' pools, oldest first (what marines follow)
	static SquadBloodHandler Get(){return SquadBloodHandler(EventHandler.Find("SquadBloodHandler"));}
	//HD's spawnblood: a drop from a bleeding wound
	static void Drop(actor bleeder,actor blood){
		if(!sqai_bloodkeep||!bleeder||!blood)return;
		if(!HDMobBase.SquadIsPlayer(bleeder)&&!(bleeder is "HDHumanoid"))return;
		let h=Get();if(!h)return;
		h.drops.push(blood);h.from.push(bleeder);
	}
	override void WorldTick(){
		for(int i=drops.size()-1;i>=0;i--){
			let d=drops[i];
			if(!d||!from[i]){drops.delete(i);from.delete(i);continue;}
			if(!d.bflatsprite)continue; //still falling (HD's BloodSplatSilent lays it flat on landing)
			Land(d,from[i]);
			drops.delete(i);from.delete(i);
		}
		if(level.time%TICRATE)return;
		for(int i=pools.size()-1;i>=0;i--)if(!pools[i])pools.delete(i);
		for(int i=trail.size()-1;i>=0;i--)if(!trail[i])trail.delete(i);
		if(trail.size()){let it=ThinkerIterator.Create("Baron");Baron m;while(m=Baron(it.Next()))m.SquadBlIdle();} //mobblood.zs
		int over=-max(0,sqai_bloodmax);for(int i=0;i<pools.size();i++)if(pools[i].til>level.time)over++; //drops still holding over the limit
		for(int i=0;over>0&&i<pools.size();i++)if(pools[i].til>level.time){pools[i].FadeNow();over--;}
	}
	void Land(actor d,actor who){
		let p=SquadBloodPool(Actor.Spawn("SquadBloodPool",d.pos,NO_REPLACE));
		if(!p)return;
		bool pl=HDMobBase.SquadIsPlayer(who);
		p.sprite=d.sprite;p.frame=d.frame;p.scale=d.scale;p.roll=d.roll;p.angle=d.angle;p.translation=d.translation;p.brollsprite=d.brollsprite;p.brollcenter=d.brollcenter;
		p.alpha=max(d.alpha,0.6);p.a0=p.alpha;p.bleeder=who;p.made=level.time; //HD fades a drop while it falls: kept at least at the 0.6 of its floor blood trails
		p.til=level.time+int((pl?sqai_bloodstay:sqai_bloodstaym)*TICRATE);
		p.SetZ(p.floorz);
		d.destroy();
		pools.push(p);
		if(pl)trail.push(p);
		if(pools.size()>max(0,sqai_bloodmax)+32){if(pools[0])pools[0].destroy();pools.delete(0);} //way over the limit before the next 1 s sweep: oldest goes at once
	}
}
