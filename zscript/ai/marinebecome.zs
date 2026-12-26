//Squad Tactics: a marine that ran dry and now holds a loaded gun is a full marine again (packed as zscript/squad_marinebecome.zs).
//His own kind of gun: the same body goes on with it. Another kind: he turns into the marine type that uses it (a new body takes his place,
//SquadBecomeDone carries over everything that makes him the same man). Engineers stay engineers. Raised enemies stay scavengers,
//except Thunder Buster marines that get a Thunder Buster (SquadOwnTake, thunder.zs).
//Pistol: operators have their own pistol, it is loaded again; the others become a rifle marine without a main gun.
//The swap takes one tic: the new body spawns hidden, gets its spawn setup, then takes over at the next WorldTick.
class SquadKeep{ //what the marine mixins remember, handed from the old body to the new
	int qr,forcehp,react,spotted,anchorsaw,sawsince,stims,wndnext,wndhp,wndbl,wndhurt,wndsaw,wndheard;
	vector2 anchor;SquadStimRegen regen;
	array<HERPBot> herp;array<int> hp,hurt,due;array<DERPBot> derp;
	int engnext,engmet,engsmkat;vector3 home;bool eng,homeon,selfish;SquadEngiTag engtag;
}
extend class HDMobBase{
	virtual void SquadKeptGun(HDWeapon w){} //a gun it drops, before its rounds are set (build.py SCAV_MOB)
}
extend class HDHumanoid{
	HDHumanoid squadbecof;bool squadbecwait,squadbecgo; //new body: the old one, waiting to take over; old body: being replaced
	bool squadnopistol; //never had one: none dropped, no trips for its mags
	bool squadsphere; //was a ShellShade marine: his Blur Sphere drops when he dies
	class<HDWeapon> squadkept;int squadkeptws[HDWEP_STATUSSLOTS]; //the gun he took, dropped again with its own fittings
	virtual void SquadKeepOut(SquadKeep k){}
	virtual void SquadKeepIn(SquadKeep k){}
	virtual bool SquadBecomeBusy(){return false;}
	virtual void SquadDriedUp(){} //just went dry
	virtual void SquadDropOldGun(){}
	virtual void SquadMainGone(bool gone){}
	virtual bool SquadOwnGun(HDWeapon w){return false;} //a gun only his own gun code fires: first pick, a full marine again with it
	virtual void SquadOwnTake(HDWeapon w){}
	bool squadpistollost; //his pistol fell out when he died
	override void SquadKeptGun(HDWeapon w){
		if(!squadkept||w.GetClass()!=squadkept)return;
		for(int i=0;i<HDWEP_STATUSSLOTS;i++)w.weaponstatus[i]=squadkeptws[i];
		SquadSetRounds(w,SquadGunType(w),0);
		squadkept=null;
	}
	bool SquadEngi(){return self is "EngineerMarine"||self is "EngineerHunterMarine"||self is "EngineerThunderMarine";}
	bool SquadMayBecome(){
		if(!squadraised||!squaddried||!squadgun||squadbecgo||health<1||!SquadTough()||SquadDry()||squadzerkend||!bshootable||pos.z>floorz+1)return false;
		if(SquadRtBusy()||SquadBecomeBusy()||!inpainablesequence(self)||InStateSequence(curstate,ResolveState("standup"))||InStateSequence(curstate,ResolveState("squadaim")))return false;
		return !InStateSequence(curstate,ResolveState("squadtake"))||InStateSequence(curstate,ResolveState("squadmissile"));
	}
	//the marine type for the gun he holds; null = the body he has uses it already
	class<Actor> SquadBecomeClass(){
		bool op=self is "HDOperator",en=SquadEngi();
		if(squadtype==SHG_VULC)return null;
		if(squadtype==SHG_PISTOL){if(op)return null;if(en)return "EngineerMarine";return "ZM66Marine";}
		bool sg=squadtype==SHG_HUNTER||squadtype==SHG_SLAYER;
		if(squadally&&op&&squadtype!=SHG_SLAYER)return null;
		if(self is "ShellShadeMarine"&&squadtype==SHG_HUNTER)return null;
		class<Actor> c="SMGMarine";
		if(en){if(sg)c="EngineerHunterMarine";else c="EngineerMarine";}
		else if(sg)c="ShotgunMarine";
		else if(squadtype==SHG_ZM66)c="ZM66Marine";
		if(GetClass()==c)return null;
		return c;
	}
	//true = this body is done for the tic
	bool SquadBecome(){
		if(squadbecgo)return true;
		if(!SquadMayBecome())return false;
		let c=SquadBecomeClass();
		let op=HDOperator(self);
		if(!c){
			SquadAILog.Mob(self,"has a loaded gun again: a full marine once more");
			if(!op||squadtype!=SHG_PISTOL)SquadDropOldGun();
			SquadSettle();
			return true;
		}
		let n=HDHumanoid(Spawn(c,pos,NO_REPLACE));
		if(!n)return false;
		squadsphere=squadsphere||self is "ShellShadeMarine"&&bshadow;
		SquadDropOldGun();
		n.squadbecof=self;n.squadbecwait=true;
		n.bsolid=n.bshootable=false;n.binvisible=true;n.tics=10; //hidden and asleep till it takes over
		n.angle=angle;n.squadorigin=squadorigin;
		squadbecgo=true;
		return true;
	}
	//the held gun becomes the body's own
	void SquadSettle(){
		let op=HDOperator(self);
		int t=squadtype;bool gone=bhasdropped;
		if(t==SHG_PISTOL){
			if(!op)return;
			op.pistolloaded=clamp(squadmag,0,15);op.wep=-abs(op.wep);squadnopistol=false;
			SquadUnraise();
			bhasdropped=gone; //main gun lost earlier: still lost
			return;
		}
		if(!SquadNative())return;
		squadkept=squadgun;
		for(int i=0;i<HDWEP_STATUSSLOTS;i++)squadkeptws[i]=squadws[i];
		if(op){
			bool gl=t==SHG_ZM66&&!(squadws[0]&ZM66F_NOLAUNCHER);
			op.squadnogl=!gl;op.squadsmggl=false;op.glloaded=gl&&(squadws[0]&ZM66F_GRENADELOADED);op.jammed=false;
		}
		SquadMainGone(false);
		SquadUnraise();
	}
	//new body, one tic old: takes over from squadbecof
	void SquadBecomeDone(){
		let o=squadbecof;
		squadbecwait=false;squadbecof=null;
		if(!o||o.health<1){ClearCounters();Destroy();return;} //he died in that tic: his body stays as it is
		//the man
		if(o.bfriendly||!o.bcountkill)ClearCounters(); //before he is friendly: friends are not counted, so nothing would come off
		bfriendly=o.bfriendly;FriendPlayer=o.FriendPlayer;squadally=o.squadally;
		if(bfriendly)SetTag(o.GetTag());
		SetOrigin(o.pos,false);vel=o.vel;pitch=o.pitch;angle=o.angle;
		seesound=o.seesound;painsound=o.painsound;deathsound=o.deathsound;voicepitch=o.voicepitch;
		translation=SquadThermalHandler.TrueColours(o);
		StartHealth=o.StartHealth;A_SetHealth(o.health);bNOFEAR=o.bNOFEAR;
		stunned=o.stunned;bodydamage=o.bodydamage;bloodloss=o.bloodloss;timesdied=o.timesdied;
		int inj,sav;double ij;
		let oo=HDOperator(o);let os=ZombieShotgunner(o);
		if(oo){inj=oo.lastinginjury;sav=oo.squadsaves;ij=oo.squadinj;}else if(os){inj=os.lastinginjury;sav=os.squadsaves;ij=os.squadinj;}
		let no=HDOperator(self);let ns=ZombieShotgunner(self);
		if(no){no.lastinginjury=inj;no.squadsaves=sav;no.squadinj=ij;}else if(ns){ns.lastinginjury=inj;ns.squadsaves=sav;ns.squadinj=ij;}
		//what he knows
		target=o.target;lastheard=o.lastheard;lastenemy=o.lastenemy;goal=o.goal;bambush=o.bambush;
		lasttargetpos=o.lasttargetpos;lasttargetdist=o.lasttargetdist;targetinsight=o.targetinsight;reactiontime=0;threat=null;
		squadhurtat=o.squadhurtat;squaddbs=o.squaddbs;squaddbset=o.squaddbset;
		let k=new("SquadKeep");
		o.SquadKeepOut(k);SquadKeepIn(k);
		if(k.regen)k.regen.mob=self;
		//map specials
		special=o.special;for(int i=0;i<5;i++)args[i]=o.args[i];
		int id=o.tid;o.ChangeTid(0);ChangeTid(id);o.special=0;
		spawnpoint=o.spawnpoint;spawnangle=o.spawnangle;spawnflags=o.spawnflags;
		//what he carries: only his own things, not the new type's spawn kit
		HDArmourWorn.RemoveAll(self);
		for(int i=0;o.inv&&i<200;i++){let v=o.inv;o.RemoveInventory(v);AddInventory(v);}
		squadpc.Copy(o.squadpc);squadpn.Copy(o.squadpn);squadpp.Copy(o.squadpp);squadneeds.Clear();
		squadnadecarrier=o.squadnadecarrier;squadsmokecarrier=o.squadsmokecarrier;squadgascarrier=o.squadgascarrier;
		squadsphere=o.squadsphere;squadnopistol=!oo||o.squadnopistol;
		if(no){no.pistolloaded=oo?oo.pistolloaded:0;no.glloaded=false;no.squadnogl=true;no.squadsmggl=false;}
		//the gun
		squadgun=o.squadgun;squadammo=o.squadammo;squadtype=o.squadtype;squadkind=o.squadkind;squadmag=o.squadmag;squadcap=o.squadcap;
		for(int i=0;i<HDWEP_STATUSSLOTS;i++)squadws[i]=o.squadws[i];
		squadspare.Copy(o.squadspare);
		o.squadgun=null;
		if(squadtype==SHG_PISTOL&&no){no.gunloaded=0;bhasdropped=true;SquadMainGone(true);}
		SquadSettle();
		//everyone who meant the old body means this one
		let it=ThinkerIterator.Create("Actor");Actor a;
		while(a=Actor(it.Next())){
			if(a==self||a==o)continue;
			if(a.target==o)a.target=self;
			if(a.tracer==o)a.tracer=self;
			if(a.master==o)a.master=self;
			if(a.lastheard==o)a.lastheard=self;
			if(a.lastenemy==o)a.lastenemy=self;
		}
		let wi=ThinkerIterator.Create("HDBleedingWound");HDBleedingWound w;
		while(w=HDBleedingWound(wi.Next())){if(w.bleeder==o)w.bleeder=self;if(w.source==o)w.source=self;}
		for(int i=0;i<MAXPLAYERS;i++)if(playeringame[i]&&players[i].attacker==o)players[i].attacker=self;
		string was=o.GetClassName();
		o.bsolid=o.bshootable=false;
		o.ClearCounters();o.Destroy();
		bsolid=default.bsolid;bshootable=default.bshootable;binvisible=default.binvisible;
		SquadAILog.Mob(self,String.Format("was a %s, took a loaded gun: now a %s, %d loaded, %d health",was,GetClassName(),SquadLoaded(),health));
		tics=1;
		if(target&&target.health>0)SetStateLabel("see");
	}
	void SquadSphereDrop(){
		if(!squadsphere)return;
		squadsphere=false;
		if(SquadAI.Roll(sqai_shadesphere))A_DropItem("HDBlurSphere");
	}
}
extend class SquadRushHandler{
	void BecomeTick(){
		for(int i=0;i<aimees.size();i++){
			let m=HDHumanoid(aimees[i]);
			if(!m)continue;
			if(m.squadbecwait)m.SquadBecomeDone();
			else if(!((level.time+i)%TICRATE)&&m.squaddried)m.SquadBecome(); //standing idle with it; else his chase asks (build.py A_SquadChase)
		}
	}
}
