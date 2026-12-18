// Darkness: monsters see you less far when you stand in the dark.
// Light at your spot = the sector's light (the 3D floor layer you stand under if it shades), or more when a map light
// (DynamicLight thing) or a bright burning/glowing thing nearby lights you up. Bands (sqai_darklit/dim/dark):
// lit = full range, dim/dark/pitch black = sqai_darkrdim/rdark/rblack metres; non-humans see sqai_darkdemon times that.
// Moving fast stretches it (sqai_darkfast), crouching shrinks it (sqai_darkcrouch), standing still too (sqai_darkstill; crouched counts first).
// Your muzzle flash shows you as lit for sqai_darkflash seconds; any light keeps counting sqai_darklinger seconds after it goes.
// Hooks: HD's CheckTargetInSight (through SquadSmoke.Hides, so our own "does it see you" checks agree) and HD's
// ValidTarget sight check (DARK_LOOK patch: noticing you in the first place). Only players are hidden this way.

extend class HDMobBase{
	int squaddarklog; //next AI log line about darkness
}

class SquadDarkHandler:EventHandler{
	array<double> light;  //light reading at each player's spot (0-255)
	array<int> raw;       //band from the light alone
	array<int> held;      //band in use (flash + linger applied): 0 lit, 1 dim, 2 dark, 3 pitch black
	array<int> holdtil;   //held band stays till then unless the light gets better
	array<int> flashat;   //last tic the player's muzzle flash showed
	array<DynamicLight> lamps;

	static SquadDarkHandler Get(){return SquadDarkHandler(EventHandler.Find("SquadDarkHandler"));}
	void Fit(){
		if(held.size()>=MAXPLAYERS)return;
		light.resize(MAXPLAYERS);raw.resize(MAXPLAYERS);held.resize(MAXPLAYERS);holdtil.resize(MAXPLAYERS);flashat.resize(MAXPLAYERS);
		for(int i=0;i<MAXPLAYERS;i++){light[i]=255;flashat[i]=-1000;}
	}
	static int BandOf(double l){return l>=sqai_darklit?0:l>=sqai_darkdim?1:l>=sqai_darkdark?2:3;}

	override void WorldThingSpawned(WorldEvent e){
		let dl=DynamicLight(e.thing);
		if(dl)lamps.push(dl);
	}

	//light 0-255 at the middle of this actor
	static double LightAt(Actor mo,SquadDarkHandler h=null){
		Sector s=mo.cursector;
		double z=mo.pos.z+mo.height*0.5;
		double l=s.lightlevel,lowest=double.infinity;
		for(int i=0;i<s.Get3DFloorCount();i++){ //under a shading 3D floor: its own light
			let f=s.Get3DFloor(i);
			if(!f||!(f.flags&F3DFloor.FF_EXISTS)||(f.flags&F3DFloor.FF_NOSHADE)||!f.model)continue;
			double bz=f.bottom.ZAtPoint(mo.pos.xy);
			if(bz>=z&&bz<lowest){lowest=bz;l=f.model.lightlevel;}
		}
		double add=0;
		if(h)for(int i=0;i<h.lamps.size();i++){ //map lights: their colour's strength, fading out to their radius
			let dl=h.lamps[i];
			if(!dl||dl.bDormant)continue;
			double r=dl.args[DynamicLight.LIGHT_INTENSITY];
			if(r<1)continue;
			double d=mo.Distance3D(dl);
			if(d>=r||!dl.CheckSight(mo,SF_IGNOREVISIBILITY|SF_IGNOREWATERBOUNDARY))continue;
			add=max(add,max(dl.args[0],dl.args[1],dl.args[2])*(1-d/r));
		}
		double reach=5*HDCONST_ONEMETRE;
		let it=BlockThingsIterator.Create(mo,reach);
		while(it.Next()){ //fires, fireballs, glowing things: up to 255 right next to you, nothing at 5 m
			let a=it.thing;
			if(a==mo||!a.curstate||!a.curstate.bFullbright||a.bInvisible||a.alpha<0.05||a.sprite==a.GetSpriteIndex("TNT1")||a is "HDBulletActor")continue;
			string cn=a.GetClassName();
			if(cn.Left(5)=="Squad")continue; //our laser dots, beams, smoke
			double d=mo.Distance3D(a);
			if(d>=reach||!a.CheckSight(mo,SF_IGNOREVISIBILITY|SF_IGNOREWATERBOUNDARY))continue;
			add=max(add,255*min(1.,a.alpha)*(1-d/reach));
		}
		return max(l,add);
	}

	override void WorldTick(){
		if(!sqai_dark)return;
		Fit();
		int now=level.maptime;
		for(int i=0;i<MAXPLAYERS;i++){
			if(!playeringame[i])continue;
			let mo=players[i].mo;
			if(!mo)continue;
			let psp=players[i].FindPSprite(PSP_FLASH);
			if(psp&&psp.curstate||mo.curstate&&mo.curstate.bFullbright)flashat[i]=now; //muzzle flash: HD's flash layer, or the bright shooting frame its flash puts the body in
			if((now+i)&1)continue; //light every other tic
			light[i]=LightAt(mo,self);
			raw[i]=BandOf(light[i]);
			int b=now-flashat[i]<=sqai_darkflash*TICRATE?0:raw[i];
			if(b<=held[i]||now>=holdtil[i]){held[i]=b;holdtil[i]=now+int(sqai_darklinger*TICRATE);}
		}
		if(!(now%TICRATE))for(int i=lamps.size()-1;i>=0;i--)if(!lamps[i])lamps.delete(i);
	}

	//band for this player now (0 lit .. 3 pitch black); lit when the feature is off
	static int Band(Actor p){
		if(!sqai_dark||!p||!p.player)return 0;
		let h=Get();
		if(!h||h.held.size()<MAXPLAYERS)return 0;
		return h.held[p.PlayerNumber()];
	}
	//how far this looker sees this player now (map units), 0 = no limit
	static double Range(Actor looker,Actor p,int b){
		if(b<=0)return 0;
		double r=(b==1?sqai_darkrdim:b==2?sqai_darkrdark:sqai_darkrblack)*HDCONST_ONEMETRE;
		if(!(looker is "HDHumanoid"))r*=sqai_darkdemon;
		double sp=p.vel.xy.length();
		if(p.player&&p.player.crouchfactor<0.75)r*=sqai_darkcrouch;
		else if(sp<0.5)r*=sqai_darkstill;
		else if(sp>5)r*=sqai_darkfast;
		return r;
	}
	//true = this monster can't make you out in the dark
	static bool Hides(Actor looker,Actor target,bool log=true){
		if(!sqai_dark||!looker||!target||looker.player||!target.player)return false;
		let h=Get();
		if(!h||h.held.size()<MAXPLAYERS)return false;
		int pn=target.PlayerNumber(),b=h.held[pn];
		double d=looker.Distance3D(target);
		let hm=HDMobBase(looker);
		bool say=log&&hm&&SquadAILog.LogOn()&&level.time>=hm.squaddarklog;
		if(b<=0){
			if(say&&h.raw[pn]>0){ //only the flash (or the last light) shows you
				double rr=Range(looker,target,h.raw[pn]);
				if(d>rr){hm.squaddarklog=level.time+TICRATE*5;SquadAILog.Mob(looker,String.Format("darkness: sees you by your gun flash or the last light at %.0f m",d/HDCONST_ONEMETRE));}
			}
			return false;
		}
		double r=Range(looker,target,b);
		if(d<=r)return false;
		if(say){hm.squaddarklog=level.time+TICRATE*5;SquadAILog.Mob(looker,String.Format("darkness: can't make you out at %.0f m (light %.0f, sees %.0f m)",d/HDCONST_ONEMETRE,h.light[pn],r/HDCONST_ONEMETRE));}
		return true;
	}
}
