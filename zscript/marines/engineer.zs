//Squad Tactics: engineer marine (packed as zscript/squad_engineer.zs, included after squad_shotgunmarine.zs).
//Spawns beside enemy HERPs, map weapons, keys and key doors at map start (SquadMarineCapHandler.EngiSpawn below, called from bfgmarine.zs). Keeps his HERPs repaired, replaces a
//destroyed one in sqai_engreplacelo to sqai_engreplace s (random) and adds another every sqai_engeverylo to sqai_engevery s (random), up to sqai_engmax standing at once per engineer.
//One mixin, three bodies: Hunter (EngineerHunterMarine) and Thunder Buster (EngineerThunderMarine) spawn, half and half; SMG (EngineerMarine) is summon only. His steps run from the shared decision list
//(SquadOwnPlan: after fleeing and wound care, before every fight plan); a step cut short starts over.
class SquadEngiProbe:Actor{ //does a body fit here
	default{radius 16;height 56;+solid +nogravity}
	//z = the floor it must stand on
	static bool Fits(vector3 p,double rad,double hgt){
		if(!level.IsPointInLevel(p))return false;
		let a=actor.Spawn("SquadEngiProbe",p,NO_REPLACE);
		if(!a)return false;
		a.A_SetSize(rad,hgt);
		FCheckPosition tm; //floor and ceiling under the whole body: a fresh actor's own are those under its middle only, a crate under its edge went unseen
		bool ok=a.CheckPosition(p.xy,false,tm)&&abs(tm.floorz-p.z)<1&&tm.ceilingz-tm.floorz>=hgt;
		a.Destroy();
		return ok;
	}
}
class SquadEngiBurst:Actor{ //a HERP breaking (HD's own sounds, debris and smoke) + sparks, on the dead engineer's body; its own sound channels, his death cry plays on
	default{+nointeraction +noblockmap}
	void Follow(){if(master)SetOrigin(master.pos+(0,0,min(24,master.height*0.5)),true);}
	void Sparks(int n){
		for(int i=0;i<n;i++)A_SpawnParticle(random(0,1)?"ffd060":"ff9020",SPF_FULLBRIGHT,random(12,28),frandom(1.5,3),0,frandom(-4,4),frandom(-4,4),frandom(-2,6),
			frandom(-3.5,3.5),frandom(-3.5,3.5),frandom(1,5),0,0,-0.35,1,0);
	}
	void Puff(){
		Follow();
		A_SpawnItemEx("HDSmoke",frandom(-2,2),frandom(-2,2),frandom(-2,2),frandom(-2,2),frandom(-2,2),frandom(1,4),0,SXF_NOCHECKPOSITION|SXF_ABSOLUTEMOMENTUM);
		if(random(0,2))Sparks(random(2,6));
	}
	states{
	spawn:
		TNT1 A 1 nodelay{
			Follow();
			A_StartSound("world/shotgunfar",CHAN_BODY,CHANF_OVERLAP,0.4);
			for(int i=0;i<42;i++)A_SpawnItemEx("HugeWallChunk",frandom(-6,6),frandom(-6,6),frandom(0,6),frandom(-6,6),frandom(-6,6),frandom(4,9),0,SXF_NOCHECKPOSITION|SXF_ABSOLUTEMOMENTUM);
			Sparks(24);
		}
		TNT1 A 1 A_StartSound("weapons/bigcrack",15);
		TNT1 A 1 A_StartSound("weapons/bigcrack",16);
		TNT1 A 1{A_StartSound("weapons/bigcrack",17);A_StartSound("weapons/vulcandown",CHAN_WEAPON,CHANF_OVERLAP);}
		TNT1 AAA 1 Puff();
		TNT1 AAA 3 Puff();
		TNT1 AAA 9 Puff();
		TNT1 A 70;
		stop;
	}
}
mixin class SquadEngineer{
	array<HERPBot> engherp; //his standing HERPs
	SquadEngiTag engtag; //on every HERP he puts down: whose it is
	array<int> enghp,enghurt; //per HERP: health last seen, last time it was hit
	array<int> engdue; //one per destroyed HERP not replaced yet: when he starts on the new one
	int engnext; //next extra HERP, 0 = not alerted yet
	int engph; //0 nothing, 1 to a HERP, 2 repairing, 3 setting one up, 4 walking back to his post, 8 off to a new post under his smoke, 9 a few steps to a spot with room for a new one
	int engt0,englast,engtry,engseen;
	double engfix;
	HERPBot engon;
	vector2 engspot;
	vector3 engput;double engputa,engputp;int engwhy; //for: 0 one more, 1 a destroyed one, 2 too far from the others, 4 just found out about a player
	int engmet;actor engmeet; //players he knows of (bits); the one his first HERP is still due for
	vector3 enghome;bool enghomeon; //his post: where he spawned
	int engnoback; //no way back to his post: free to go anywhere till then (level.time)
	int engsmkat,engsmkchk; //next smoke for closing in not before; next look
	int engsmkwon,engsmkt,engshotroll;Actor engsmkby;vector3 engsmkeye;string engsmkfor; //a roll won for a smoke, till then; his last smoke, not judged yet; last shot rolled for; who, from where and what it is for
	int engthruat,engthrunext; //aims through his own smoke since; not again before
	const ENGSPRINT=6.; //m/s to a new post
	//Guards the place he spawned at: within sqai_engleash m of it he never rushes, flanks, hunts or searches. Farther off he walks
	//back at once, in your view too; only when there is no way back does he fight like any other marine
	bool squadselfroll; //rolled selfish at spawn
	override bool SquadLoner(){return squadselfroll&&!squadzerkend;}
	override bool SquadStaysPut(){
		if(health<1||squadraised||SquadZed()||squadzerkend||squadkami)return false;
		if(engph==8)return true;
		if(sqai_engleash<=0)return false;
		return SquadEngiOff()<=sqai_engleash*HDCONST_ONEMETRE||level.time>=engnoback;
	}
	double SquadEngiOff(){return enghomeon?level.Vec2Diff(pos.xy,enghome.xy).length():0;}
	bool SquadEngiHome(){return sqai_engleash<=0||level.time<engnoback||SquadEngiOff()<=sqai_engleash*HDCONST_ONEMETRE;} //HERPs go up here
	override bool SquadSkips(int step){
		switch(step){
		case SKP_KAMIFRAG:return true; //never a suicide run, holding or not
		case SKP_ZERK:case SKP_EXEC:case SKP_RUSH:case SKP_FLANK:case SKP_FIREPOS:case SKP_REGROUP:if(SquadStaysPut())return true;break;
		}
		return super.SquadSkips(step);
	}
	//Smoke over himself when you come closer within sqai_engsmokerange m, sqai_engsmkhurt in 10 when a shot of yours hurts him and
	//sqai_engsmkherp in 10 when you destroy a HERP of his. No clear throw = keeps the can; a won roll stays won for 3 s
	void SquadEngiWon(double ch,string what,actor by,vector3 eye){
		if(!sqai_smoke||!sqai_engsmoke||ch<=0||health<1||squadraised||SquadZed()||!SquadFoe(by)||level.time<engsmkwon||SquadHas("SquadSmokeGrenadeAmmo")<1)return;
		if(!SquadAI.Roll(ch)){SquadAILog.Every(self,"engsmkno",3,String.Format("engineer: %s, rolled no smoke (%.1f in 10)",what,ch));return;}
		engsmkwon=level.time+TICRATE*3;engsmkby=by;engsmkeye=eye;engsmkfor=what;engsmkchk=0;
	}
	override void SquadEngiHit(actor by,int shot){ //one roll a shot, however many pellets
		if(shot<=engshotroll)return;
		engshotroll=shot;
		SquadEngiWon(sqai_engsmkhurt,"you hurt him",by,SquadEyeOf(by));
	}
	override void SquadEngiLost(actor by,vector3 at){ //knows where you are only if he saw you, else covers himself from where the HERP stood
		SquadEngiWon(sqai_engsmkherp,"you destroyed a HERP of his",by,SquadSees(by)?SquadEyeOf(by):target==by?lasttargetpos+(0,0,by.height*0.85):at+(0,0,40));
	}
	bool SquadEngiSmoke(){
		int now=level.time;
		if(!sqai_engsmoke||now<engsmkchk||engsmkt)return false;
		engsmkchk=now+5;
		bool foe=SquadFoe(target)&&target.health>0,won=now<engsmkwon&&engsmkby;
		double was=foe?SquadSmokeCloser(sqai_engsmokerange):-1;
		if(!won&&(engph||was<0||now<engsmkat)||!SquadSmokeOK())return false;
		actor th=won?engsmkby:target;
		if(!won||SquadSees(th))engsmkeye=SquadEyeOf(th);
		if(SquadEngiCovered(squadsmokefriendly))return false; //his last one still hides him
		string what=won?engsmkfor:String.Format("you closed in to %.1f m",distance2d(th)/HDCONST_ONEMETRE);
		array<double> wx,wy,wd;wx.push(pos.x);wy.push(pos.y);wd.push(0);
		if(!SquadSmokeOver(wx,wy,wd,1,2.,8,HDMobBase(self),th,engsmkeye,OVER_STAY)||!SquadSmokeAim(squadovat,5,10)){
			engsmkchk=now+10;
			SquadAILog.Every(self,"engsmk",3,String.Format("engineer: %s, no throw that would cover him, fights on",what));
			return false;
		}
		SquadEngiStop("throws smoke");
		if(!won)engsmkat=now+int(sqai_engsmokecd*TICRATE);
		engsmkwon=0;engsmkt=now;
		SquadAILog.Mob(self,String.Format("engineer: %s: smoke over himself, lands %.1f m off, should hide him %d of the first %d s, %d left after it",what,level.Vec2Diff(pos.xy,squadovat).length()/HDCONST_ONEMETRE,squadovhid,squadovof,SquadHas("SquadSmokeGrenadeAmmo")-1));
		return true;
	}
	bool SquadEngiCovered(SquadSmokeCloud c){ //this cloud hides him from where you are (as far as he knows)
		if(!c||!SquadSmokePlanCloudLive(c))return false;
		if(target&&target.health>0)engsmkeye=SquadSees(target)?SquadEyeOf(target):lasttargetpos+(0,0,target.height*0.85);
		return c.Through(engsmkeye,level.Vec3Diff(engsmkeye,pos+(0,0,height*0.5)),1.5*HDCONST_ONEMETRE)>=1.5*HDCONST_ONEMETRE;
	}
	//his smoke covers him: once, sqai_engmove in 10 to run for a new post under it, else stays and fights from inside
	bool SquadEngiCloud(){
		if(!engsmkt||squadsmokeat)return false;
		int now=level.time;
		let c=SquadSmokePlanCloud(HDMobBase(self),engsmkt);
		if(!c){if(now-engsmkt>TICRATE*8||squadsmokethrew<engsmkt)engsmkt=0;return false;}
		squadsmokefriendly=c;
		if(!SquadEngiCovered(c)){
			if(c.age>c.emit){engsmkt=0;SquadAILog.Mob(self,"engineer: his smoke never covered him");}
			return false;
		}
		engsmkt=0;
		if(!SquadAI.Roll(sqai_engmove)){SquadAILog.Mob(self,String.Format("engineer: covered by his smoke, stays and fights (%.1f in 10 to move)",sqai_engmove));return false;}
		if(!SquadEngiPick(c)){SquadAILog.Mob(self,"engineer: covered by his smoke, no good spot to run to, stays and fights");return false;}
		SquadEngiStop("");
		engshot=pos.xy;
		SquadEngiStart(8,String.Format("covered by his smoke, runs for a new post %.0f m off, %d m of the way open to you",level.Vec2Diff(pos.xy,engspot).length()/HDCONST_ONEMETRE,engopen));
		return true;
	}
	//a new post within 40 m of walking: farther from you, never past you, out of your view; as little of the way as can be open to you, better near a HERP of his
	int engopen;
	bool SquadEngiPick(SquadSmokeCloud c){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return false;
		array<int> ps,cp;array<double> ds,cs;double m=HDCONST_ONEMETRE;
		if(h.Reach(pos.xy,40*m,ps,ds)<0||!ps.size())return false;
		vector3 eye=engsmkeye;
		double d=level.Vec2Diff(pos.xy,eye.xy).length();
		int step=max(1,ps.size()/200);
		for(int i=random(0,step-1);i<ps.size();i+=step){
			int p=ps[i];vector2 v=(h.px[p],h.py[p]);
			double far=level.Vec2Diff(v,eye.xy).length();
			if(ds[i]<8*m||far<d+5*m||h.ReachNear(p,eye.xy,d*0.7))continue;
			double sc=min(far/m,40)-ds[i]/m*0.4;
			for(int j=0;j<engherp.size();j++)if(engherp[j]&&level.Vec2Diff(v,engherp[j].pos.xy).length()<8*m){sc+=8;break;}
			if(cs.size()>=10&&sc<=cs[9])continue;
			double z=level.PointInSector(v).floorplane.ZAtPoint(v);
			if(SquadLineFrom(eye,(v,z+height*0.85),self)==0||SquadSpotBad((v,z)))continue;
			bool fits=SquadFitsAt((v,z));
			if(!fits)continue;
			int at=cs.size();while(at>0&&cs[at-1]<sc)at--;
			cs.insert(at,sc);cp.insert(at,p);
			if(cs.size()>10){cs.pop();cp.pop();}
		}
		double best=-1e9;
		for(int i=0;i<cp.size();i++){
			int open=0;double run=0;vector2 a=(h.px[cp[i]],h.py[cp[i]]);
			for(int p=cp[i];p>=0;p=h.rpar[p]){
				vector2 v=(h.px[p],h.py[p]);run+=level.Vec2Diff(a,v).length();a=v;
				if(run<m)continue;
				vector3 pt=(v,level.PointInSector(v).floorplane.ZAtPoint(v)+height*0.6);
				if(SquadLineFrom(eye,pt,self)==0&&c.Through(eye,level.Vec3Diff(eye,pt),1.5*m)<1.5*m)open+=int(run/m);
				run=0;
			}
			if(cs[i]-open>best){best=cs[i]-open;engspot=(h.px[cp[i]],h.py[cp[i]]);engopen=open;}
		}
		return cp.size()>0;
	}
	void SquadEngiMoved(){enghome=SquadPostClear(pos);engnoback=0;} //guards it from here on
	//HERPs left behind at an old post stay his and fight on, but only those round this one count toward his limit
	bool SquadEngiMine(HERPBot b){return b&&(sqai_engleash<=0||level.Vec2Diff(b.pos.xy,enghome.xy).length()<=(sqai_engleash+2)*HDCONST_ONEMETRE);}
	int SquadEngiHerps(){int n=0;for(int i=0;i<engherp.size();i++)if(SquadEngiMine(engherp[i]))n++;return n;}
	//aims at you through his own smoke, nobody else's: careful shots only, from a look the right way (as snipers do)
	bool SquadEngiThru(){
		if(!sqai_engthru||squadthru||level.time<engthrunext||!squadsmokefriendly||squadsmokefriendly.sniper!=self||!SquadFoe(target)||target.health<1||gunloaded<1||SquadNoMain())return false;
		vector2 v=level.Vec2Diff(pos.xy,lasttargetpos.xy);
		if(absangle(AngleTo(target),VectorAngle(v.x,v.y))>10||!SquadSmoke.Blocks(self,target)||!SquadSeesBlurred(target,true))return false;
		engthrunext=level.time+TICRATE/2;
		lasttargetpos=target.pos;reactiontime=0;threat=null;
		squadthru=true;engthruat=level.time;
		CheckTargetInSight(); //fresh distance for the aim
		statelabel ms="missile";
		if(!CanDoMissile(true,distance3d(target),ms)||!ms){squadthru=false;return false;}
		SquadAILog.Every(self,"engthru",5,"engineer: aims at you through his own smoke, 0.65 s longer");
		setstatelabel(ms);
		return true;
	}
	void SquadEngiThruTick(){
		if(!squadthru)return;
		if(health>0&&target&&target.health>0&&level.time-engthruat<TICRATE*5&&!InStateSequence(curstate,ResolveState("see"))&&!InStateSequence(curstate,ResolveState("pain"))&&!InStateSequence(curstate,ResolveState("reload")))return;
		squadthru=false;engthrunext=level.time+SquadAI.Secs(0.5,1.5);
	}
	array<DERPBot> engderp; //the ones he threw
	int engfleeat,enghvat,enghelpat; //last tic he was fleeing / in the heavy-weapon stance / helping a teammate
	bool engdropped;
	//entering one of these = a roll to throw a DERP; back in it within 5 s is still the same one (the states flicker)
	void SquadEngiDerps(){
		bool roll=false;int now=level.time,gap=TICRATE*5;
		if(squadwndstate==1||squadwndstate==6||squadfb||squadfleefrag||squadbev||now<squadpinfleetil){if(!engfleeat||now-engfleeat>gap)roll=true;engfleeat=now;}
		if(squadhvactive){if(!enghvat||now-enghvat>gap)roll=true;enghvat=now;}
		if(squadhelp){if(!enghelpat||now-enghelpat>gap)roll=true;enghelpat=now;}
		if(!roll||sqai_engderpmax<1||squadraised||SquadZed()||SquadIsDown(self))return;
		string dwhy=engfleeat==now?"runs":enghvat==now?"heavy-weapon stance":"helps a teammate";
		if(!SquadAI.Roll(sqai_engderp)){SquadAILog.Every(self,"engderp",5,String.Format("engineer: %s, rolled no DERP (%.1f in 10)",dwhy,sqai_engderp));return;}
		for(int i=engderp.size()-1;i>=0;i--)if(!engderp[i]||engderp[i].health<1||engderp[i].bfriendly!=bfriendly||engderp[i].ammo<1)engderp.delete(i); //an empty one no longer counts
		if(engderp.size()>=sqai_engderpmax){SquadAILog.Every(self,"engderp",5,String.Format("engineer: %s, no DERP: %d working already",dwhy,engderp.size()));return;}
		let d=DERPBot(Spawn("EnemyDERP",pos+(0,0,height*0.7),NO_REPLACE));
		if(!d)return;
		vector2 to=level.Vec2Diff(pos.xy,lasttargetpos.xy);
		double a=target&&to.length()>1?VectorAngle(to.x,to.y):angle;
		d.master=self;d.angle=a;d.bfriendly=bfriendly;
		d.ammo=15;d.user_cmd=DERP_PATROL;d.cmd=DERP_PATROL;
		d.vel=vel+(AngleToVector(a,9),3);
		A_StartSound("misc/w_pkup",CHAN_WEAPONBODY,CHANF_OVERLAP);
		engderp.push(d);
		SquadAILog.Mob(self,String.Format("engineer: %s, throws a DERP, %d working",dwhy,engderp.size()));
	}
	//dead: one broken HERP, sqai_engderpdrop in 10 a working DERP; once, also if he is raised and killed again
	void SquadEngiDrop(){
		if(engdropped)return;
		engdropped=true;
		let fx=Spawn("SquadEngiBurst",pos+(0,0,24),NO_REPLACE);if(fx)fx.master=self;
		let u=HERPUsable(Spawn("HERPUsable",pos+(0,0,24),ALLOW_REPLACE));
		if(u){
			u.angle=angle;u.vel=vel+(frandom(-1,1),frandom(-1,1),2);
			u.weaponstatus[0]|=HERPF_BROKEN;
			for(int k=0;k<3;k++)u.weaponstatus[HERP_MAG1+k]=random(0,51+randompick(0,0,0,100)); //HD's wreck
			u.weaponstatus[HERP_BATTERY]=random(-1,20);
		}
		if(!SquadAI.Roll(sqai_engderpdrop))return;
		let d=DERPUsable(Spawn("DERPUsable",pos+(0,0,24),ALLOW_REPLACE));
		if(d){
			d.angle=angle;d.vel=vel+(frandom(-1,1),frandom(-1,1),2);
			d.weaponstatus[0]&=~DERPF_BROKEN;d.weaponstatus[DERPS_AMMO]=15;
		}
	}
	SquadEngiTag SquadEngiMark(){if(!engtag){engtag=new("SquadEngiTag");engtag.eng=self;}return engtag;}
	void SquadEngiOwn(HERPBot h){h.squadengi=true;h.squadengiof=SquadEngiMark();engherp.push(h);enghp.push(h.health);enghurt.push(-9999);}
	static bool SquadEngiBroken(HERPBot h){
		return h.health<h.SpawnHealth()||!h.bnobouncesound||h.battery<1||h.ammo[0]%100<1&&h.ammo[1]%100<1&&h.ammo[2]%100<1;
	}
	void SquadEngiForget(int i){engherp.delete(i);enghp.delete(i);enghurt.delete(i);}
	override void SquadKeepOut(SquadKeep k){
		super.SquadKeepOut(k);
		k.eng=true;k.herp.Copy(engherp);k.hp.Copy(enghp);k.hurt.Copy(enghurt);k.due.Copy(engdue);k.derp.Copy(engderp);
		k.engnext=engnext;k.engmet=engmet;k.engsmkat=engsmkat;k.home=enghome;k.homeon=enghomeon;k.selfish=squadselfroll;k.engtag=engtag;
	}
	override void SquadKeepIn(SquadKeep k){
		super.SquadKeepIn(k);
		if(!k.eng)return;
		engherp.Copy(k.herp);enghp.Copy(k.hp);enghurt.Copy(k.hurt);engdue.Copy(k.due);engderp.Copy(k.derp);
		engnext=k.engnext;engmet=k.engmet;engsmkat=k.engsmkat;enghome=k.home;enghomeon=k.homeon;squadselfish=squadselfroll=k.selfish;
		engtag=k.engtag;if(engtag)engtag.eng=self; //his HERPs are still his
	}
	void SquadEngiCount(){
		for(int i=engherp.size()-1;i>=0;i--){
			let h=engherp[i];
			if(h&&h.health>0&&h.bfriendly==bfriendly){
				if(h.health<enghp[i])enghurt[i]=level.time;
				enghp[i]=h.health;
				continue;
			}
			bool mine=!h||SquadEngiMine(h);
			SquadEngiForget(i);
			if(health<1)continue;
			if(!mine){SquadAILog.Mob(self,"engineer: lost a HERP at his old post");continue;}
			engdue.push(level.time+max(0,int((frandom(min(sqai_engreplacelo,sqai_engreplace),max(sqai_engreplacelo,sqai_engreplace))-sqai_engsetup-0.2)*TICRATE)));
			SquadAILog.Mob(self,String.Format("engineer: lost a HERP, %d left",engherp.size()));
		}
	}
	override void Tick(){
		super.Tick();
		if(!enghomeon){enghomeon=true;enghome=pos;}
		if(isFrozen())return;
		SquadEngiThruTick();
		if(health<1){
			SquadEngiDrop();
			return;
		}
		SquadEngiDerps();
		if(!(level.time&3))SquadEngiCount();
		SquadEngiMeet();
		SquadEngiDue();
		if(engph!=2&&engph!=3&&(InStateSequence(curstate,ResolveState("engwork"))||InStateSequence(curstate,ResolveState("engfirst"))))setstatelabel("see"); //done or called off
	}
	//first time he knows of a player, seen or heard: with no HERP of his own, one aimed right at that player comes before his first shot and every other plan.
	//Runs from Tick in a state of its own, so his plans can't delay it; pain doesn't stop the clock. Only a frag, a blast or a knock-down does, he starts over after
	int engmetat; //AI log: when he found out about engmeet
	void SquadEngiWait(string why){ //AI log: his first HERP is held up
		if(level.time-engmetat<TICRATE)return;
		SquadAILog.Every(self,"engwait"..why,10,String.Format("engineer: first HERP waits (%.1f s so far): %s",(level.time-engmetat)/double(TICRATE),why));
	}
	void SquadEngiMeet(){
		int now=level.time;
		if(target&&target.player&&target.health>0&&SquadFoe(target)&&!(engmet&(1<<target.PlayerNumber()))){engmet|=1<<target.PlayerNumber();engmeet=target;engmetat=now;}
		if(!engmeet)return;
		if(engmeet.health<1||!sqai_engplace||sqai_engfirst<=0||engph!=3&&(engherp.size()||engdue.size())){ //has one already (spawned beside it), or its replacement is coming
			if(engph==3&&engwhy==4)SquadEngiStop("no need for it any more");
			engmeet=null;return;
		}
		bool busy=squadraised||SquadZed()||SquadIsDown(self)||squadzerkend||squadkami||squadfleefrag||squadbev||squadladfly||squadgapfly;
		if(engph!=3){
			if(busy||squadbustph||squadwph||squadnadeat||squadsmokeat||squadderpgo||squadwndstate==3||squadwndstate==4||SquadLadBusy()||abs(pos.z-floorz)>1||now<engduetry){
				if(now>=engduetry)SquadEngiWait(SquadIsDown(self)?"down":squadfleefrag||squadbev?"runs from a blast":squadladfly||squadgapfly||SquadLadBusy()||abs(pos.z-floorz)>1?"on a ladder, in a jump or falling"
					:squadnadeat||squadsmokeat?"grenade wind-up":squadwndstate==3||squadwndstate==4?"uses a stim":squadbustph||squadwph?"door buster or tripwire":squadderpgo?"after a DERP or frag":"berserk or raised");
				return;
			}
			for(int i=0;i<SQUADNOKICK.size();i++)if(i!=16&&InStateSequence(curstate,ResolveState(SQUADNOKICK[i]))){SquadEngiWait("finishes its "..SQUADNOKICK[i]);return;} //16: pain
			if(!SquadEngiPlaceFirst()){engduetry=now+5;SquadEngiWait("no room beside him");return;}
			SquadEngiStop("");
			engwhy=4;SquadEngiStart(3,"found out about you, sets up a HERP first");
		}
		if(engwhy!=4)return; //another one is going down: this one is next
		if(busy){SquadEngiStop("cut short");return;}
		englast=now;
		SquadEngiAim(engmeet);
		if(!InStateSequence(curstate,ResolveState("pain"))){
			if(!InStateSequence(curstate,ResolveState("engfirst")))setstatelabel("engfirst");
			vel.xy*=0.5;angle=engputa;
		}
		if(!random(0,7))A_StartSound("herp/repairtry",CHAN_WEAPONBODY,CHANF_OVERLAP,frandom(0.6,1.),pitch:frandom(0.7,1.4));
		if(now-engt0>=sqai_engfirst*TICRATE){engmeet=null;SquadEngiDown();}
	}
	static bool SquadEngiLine(actor a,double zo,vector3 pt){ //no wall between a (zo above its feet) and pt
		vector3 d=level.Vec3Diff(a.pos+(0,0,zo),pt);FLineTraceData t;
		return !a.LineTrace(VectorAngle(d.x,d.y),d.length(),-VectorAngle(d.xy.length(),d.z),TRF_THRUACTORS,zo,data:t);
	}
	//points the HERP going down at the middle of the body (its scan lines run from pitch -1 to +2)
	void SquadEngiAim(actor a){
		vector3 d=level.Vec3Diff(engput+(0,0,9.5),a.pos+(0,0,a.height*0.5));
		engputa=VectorAngle(d.x,d.y);
		engputp=clamp(-atan2(d.z,max(1.,d.xy.length()))-0.5,-60,60);
	}
	//the first one's spot: an arm's length off on the player's side with a clear line to him, else anywhere round him that fits
	bool SquadEngiPlaceFirst(){
		vector2 td=level.Vec2Diff(pos.xy,engmeet.pos.xy);
		double a0=td.length()>1?VectorAngle(td.x,td.y):angle;
		for(int pass=0;pass<2;pass++)for(int i=0;i<(pass?12:7);i++){
			double an=a0+((i+1)/2)*(i%2?30.:-30.);
			vector2 v=level.Vec2Offset(pos.xy,AngleToVector(an,radius+16));
			double z=level.PointInSector(v).floorplane.ZAtPoint(v);
			if(abs(z-floorz)>24||!SquadEngiLine(self,30,(v,z+21.5))||SquadCrushSpot(v,7)||!SquadEngiProbe.Fits((v,z),7,24))continue; //not through a wall
			bool near=false;
			for(int j=0;j<engherp.size()&&!near;j++)near=engherp[j]&&level.Vec2Diff(v,engherp[j].pos.xy).length()<24;
			if(near||!pass&&!SquadEngiLine(engmeet,engmeet.height*0.5,(v,z+21.5)))continue;
			engput=(v,z+12);
			return true;
		}
		return false;
	}
	void SquadEngiDown(){ //setting up done: the HERP stands
		if(engwhy!=4){ //a clear line to you: right at you, else the way SquadEngiPlace picked
			engputp=0;
			if(target&&target.health>0&&SquadSees(target)&&SquadEngiLine(target,target.height*0.5,engput+(0,0,9.5)))SquadEngiAim(target);
		}
		let b=HERPBot(Spawn("EnemyHERP",engput,NO_REPLACE));
		if(b){
			b.angle=b.startangle=engputa;b.pitch=b.startpitch=engputp;b.bfriendly=bfriendly;b.battery=20;for(int k=0;k<3;k++)b.ammo[k]=51; //HD fills these a tic later
			b.A_StartSound("herp/beepready",CHAN_VOICE);
			b.squaddrm=true;b.squadtag=SquadEngiMark();b.A_SetTranslation("WhiteEngineer"); //the orange of his suit; picked up, it keeps it
			SquadEngiOwn(b);
			if(engwhy==1&&engdue.size())engdue.delete(0);
			else if(!engwhy)engnext=SquadEngiNext();
		}
		SquadEngiStop(!b?"the HERP could not be placed":String.Format("new HERP down at %d,%d,%d, %d standing, %s",int(engput.x),int(engput.y),int(engput.z),engherp.size(),
			!target||target.health<1?"nobody to aim at":SquadEngiLine(target,target.height*0.5,engput+(0,0,9.5))?String.Format("clear line to its target at %.0f m",b.distance3d(target)/HDCONST_ONEMETRE):"no line to its target yet"));engtry=level.time;
	}
	int engduetry;
	int SquadEngiNext(){return level.time+int(frandom(min(sqai_engeverylo,sqai_engevery),max(sqai_engeverylo,sqai_engevery))*TICRATE);} //when he adds another
	//a lost HERP's replacement is due: starts it from any shooting, watching or walking state (his plans only get a turn between
	//those, seconds late). Not over staying alive, a wind-up, a jump or ladder; a reload, a hit or a fall finishes first
	void SquadEngiNoRoom(string what){SquadAILog.Every(self,"engroom",15,"engineer: no room here for "..what);}
	void SquadEngiDue(){
		int now=level.time;
		if(!engdue.size()||now<engdue[0]||now<engduetry||engph==2||engph==3||engph>7||!sqai_engplace||!SquadEngiHome()||SquadEngiHerps()>=sqai_engmax)return;
		if(!target||squadraised||SquadZed()||squadzerkend||squadkami||squadbustph||squadwph||squadnadeat||squadsmokeat||SquadLadBusy()||squadladfly||squadgapfly||squadderpgo
			||squadwndstate||squadfleefrag||squadbev||now<squadpinfleetil||abs(pos.z-floorz)>1)return;
		for(int i=0;i<SQUADNOKICK.size();i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return;
		bool here=SquadEngiPlace();
		if(!here&&!SquadEngiRoom()){engduetry=now+TICRATE;SquadEngiNoRoom("the replacement HERP");return;}
		vector2 v=engspot;SquadEngiStop("");
		if(!here){engspot=v;engwhy=1;SquadEngiStart(9,"walks to a spot with room for the replacement HERP");return;}
		engwhy=1;SquadEngiStart(3,"sets up a new HERP for the lost one");
	}
	double SquadEngiFar(){ //distance to his nearest HERP, -1 none
		double b=-1;
		for(int i=0;i<engherp.size();i++)if(engherp[i]){double d=distance2d(engherp[i]);if(b<0||d<b)b=d;}
		return b;
	}
	void SquadEngiStop(string why){
		if(!engph)return;
		if(why!="")SquadAILog.Mob(self,"engineer: stops, "..why);
		SquadRwEnd(SRW_ENGI);
		engph=0;engon=null;engtry=level.time+TICRATE*2;
	}
	void SquadEngiStart(int ph,string what){
		SquadDropPlans(DRP_FALLBACK,"engineer work");
		engph=ph;engt0=englast=level.time;
		if(ph==3&&engwhy!=4)setstatelabel("engwork"); //its own state: HD's see/roam ones would stop to watch and shoot
		SquadAILog.Mob(self,"engineer: "..what);
	}
	//1 on the way, 2 there, -1 can't get there
	int engnoway; //why the last walk gave up (AI log)
	vector2 engshot; //where he last stopped to shoot on the way back to his post
	int SquadEngiWalk(int flags,double speedmult,bool fight=false,bool shoot=true,double pace=1.3){ //fight: faces his target and, with shoot, HD's chase may shoot on the way
		int r=SquadRwStep(SRW_ENGI,engspot,pace);
		if(!r||r==4){SquadRwGo(SRW_ENGI,engspot,pace);r=1;}
		else if(r==3){SquadRwAgain();r=1;}
		if(r==1){if(fight)SquadWorkFight(flags,speedmult,shoot&&targetinsight);else SquadWorkChase(flags,speedmult);}
		else{engnoway=r<0&&squadrw?squadrw.why:0;SquadRwEnd(SRW_ENGI);}
		return r;
	}
	//a spot to stand on beside the HERP, his own side first
	bool SquadEngiBeside(HERPBot b){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return false;
		vector2 c=b.pos.xy,d=level.Vec2Diff(c,pos.xy);
		double a0=d.length()>1?VectorAngle(d.x,d.y):angle;
		int gm=d.length()>3*HDCONST_ONEMETRE?h.Near(pos.xy):-1;bool jp=sqai_rtjump&&SquadRtJumps();
		for(int i=0;i<8;i++){
			vector2 v=level.Vec2Offset(c,AngleToVector(a0+((i+1)/2)*(i%2?45.:-45.),radius+b.radius+6));
			int sw=h.Walk(-1,-1,c,v,1,true);
			if(sw<0||sw&SquadRouteHandler.LK_DYN||SquadCrushSpot(v)||!CheckPosition(v))continue;
			if(gm>=0){int gv=h.Near(v);if(gv<0||!h.SameWay(gv,gm,jp))continue;} //one he can walk to
			engspot=v;return true;
		}
		return false;
	}
	//where the new HERP goes: an arm's length off, looking at your last known spot, or the most open way on that side
	bool SquadEngiClear(vector2 v){ //3 m from his other HERPs, and none in another's way to your last known spot
		for(int j=0;j<engherp.size();j++){
			let b=engherp[j];if(!b)continue;
			vector2 d=level.Vec2Diff(v,b.pos.xy);
			if(d.length()<3*HDCONST_ONEMETRE)return false;
			if(!target)continue;
			vector2 t=level.Vec2Diff(v,lasttargetpos.xy),u=level.Vec2Diff(b.pos.xy,lasttargetpos.xy);
			double a=VectorAngle(d.x,d.y);
			if(d.length()<t.length()&&absangle(a,VectorAngle(t.x,t.y))<20||d.length()<u.length()&&absangle(a+180,VectorAngle(u.x,u.y))<20)return false;
		}
		return true;
	}
	bool SquadEngiInFire(vector2 v){ //between one of his HERPs and your last known spot
		if(target)for(int j=0;j<engherp.size();j++){
			let b=engherp[j];if(!b||b.health<1)continue;
			vector2 d=level.Vec2Diff(b.pos.xy,v),t=level.Vec2Diff(b.pos.xy,lasttargetpos.xy);
			if(d.length()<t.length()&&absangle(VectorAngle(d.x,d.y),VectorAngle(t.x,t.y))<12)return true;
		}
		return false;
	}
	//no room at arm's length: the nearest spot up to 7 m off that has it, straight ahead of him
	bool SquadEngiRoom(){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return false;
		bool hot=SquadEngiInFire(pos.xy); //in it already: any way out will do
		for(int i=0;i<48;i++){
			vector2 v=level.Vec2Offset(pos.xy,AngleToVector(angle+(i%12)*30,(2+(i/12)*1.6)*HDCONST_ONEMETRE));
			if(sqai_engleash>0&&level.time>=engnoback&&level.Vec2Diff(v,enghome.xy).length()>sqai_engleash*HDCONST_ONEMETRE)continue;
			if(target&&level.Vec2Diff(v,lasttargetpos.xy).length()<4*HDCONST_ONEMETRE)continue;
			if(!SquadEngiClear(v))continue;
			if(!hot){vector2 d=level.Vec2Diff(pos.xy,v);if(SquadEngiInFire(level.Vec2Offset(pos.xy,d*0.25))||SquadEngiInFire(level.Vec2Offset(pos.xy,d*0.5))||SquadEngiInFire(level.Vec2Offset(pos.xy,d*0.75)))continue;}
			int sw=h.Walk(-1,-1,pos.xy,v,1,true);
			if(sw<0||sw&SquadRouteHandler.LK_DYN||SquadCrushSpot(v)||!CheckPosition(v))continue;
			engspot=v;engshot=pos.xy;return true;
		}
		return false;
	}
	bool SquadEngiPlace(){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return false;
		vector2 td=level.Vec2Diff(pos.xy,lasttargetpos.xy);
		double a0=target&&td.length()>1?VectorAngle(td.x,td.y):angle;
		for(int i=0;i<12;i++){
			double an=a0+((i+1)/2)*(i%2?30.:-30.);
			vector2 v=level.Vec2Offset(pos.xy,AngleToVector(an,radius+16));
			double z=level.PointInSector(v).floorplane.ZAtPoint(v);
			if(abs(z-floorz)>24)continue;
			int sw=h.Walk(-1,-1,pos.xy,v,1,true);
			if(sw<0||sw&SquadRouteHandler.LK_DYN)continue;
			if(SquadCrushSpot(v,7)||!SquadEngiProbe.Fits((v,z),7,24))continue;
			if(!SquadEngiClear(v))continue;
			double best=-1;
			for(int k=0;k<7;k++){
				double fa=a0+((k+1)/2)*(k%2?25.:-25.);
				FLineTraceData t;
				LineTrace(fa,2048,0,TRF_THRUACTORS,z+21.5-pos.z,0,0,t);
				double far=t.HitType==TRACE_HitNone?2048:t.Distance;
				if(far>best){best=far;engputa=fa;}
				if(far>=6*HDCONST_ONEMETRE)break; //open enough: the one closest to your spot
			}
			engput=(v,z+12);
			return true;
		}
		return false;
	}
	//on a walk he keeps up while you see him: is there someone to shoot at, turned to him if so
	bool SquadEngiSees(){
		squadrlskip=max(squadrlskip,level.time+TICRATE*3); //reloads on the way, no run back to cover for it
		if(!target||target.health<1||!SquadFoe(target)||!checksight(target)||SquadSmoke.Blocks(self,target))return false;
		if(!CheckTargetInSight()){ //not looking your way yet: turns to you first, else he'd shoot at where he last saw you
			angle+=clamp(deltaangle(angle,angleto(target)),-40,40);
			CheckTargetInSight();
		}
		return true;
	}
	bool SquadEngiShoots(){return targetinsight&&(SquadReactFirst("missile")||SquadFireUrge("missile"));}
	override bool SquadOwnPlan(int flags,double speedmult){
		if(engph==3&&engwhy==4)return true; //SquadEngiMeet runs it
		if(super.SquadOwnPlan(flags,speedmult))return true;
		bool nowork=health<1||squadraised||SquadZed()||squadzerkend||squadkami||squadbustph||squadwph||squadnadeat;
		if(!nowork&&engph&&SquadLadBusy()&&squadrw&&squadrwby==SRW_ENGI&&squadrw.jgo){ //a ladder on his own way: the ladder code moves him, his work goes on after it
			SquadRwStep(SRW_ENGI,engspot,1.3);
			engt0+=level.time-englast;englast=level.time;
			return false;
		}
		if(nowork||SquadLadBusy()){if(engph==8)SquadEngiMoved();SquadEngiStop("other plan");return false;}
		int now=level.time;
		SquadEngiCount();
		if(!engnext)engnext=SquadEngiNext();
		bool seen=SquadPlayerSeesMe();
		if(seen)engseen=now;
		if((engph==4||engph==9)&&now-englast>TICRATE)engt0+=now-englast; //a shot on the way: the walk goes on after it
		else if(engph&&engph!=8&&now-englast>TICRATE){SquadEngiStop("cut short");engtry=now;} //first-sight shot, a hit: starts over at once
		englast=now;
		bool quiet=now-engseen>=TICRATE;
		if(engph!=3&&engph!=8&&SquadEngiSmoke())return true;
		if(engph!=3&&engph!=8&&SquadEngiCloud())return true;
		if(engph&&engph!=3&&engph!=4&&engph<8&&!quiet)SquadEngiStop("a player sees him"); //new HERPs go down and he walks back to his post even under your eyes
		if(engph==8){
			bool sees=SquadEngiSees(); //you came through or round the smoke: fights back on the way
			if(sees&&level.Vec2Diff(engshot,pos.xy).length()>2*HDCONST_ONEMETRE&&SquadEngiShoots()){engshot=pos.xy;return true;}
			int r=now-engt0>TICRATE*30?-1:SquadEngiWalk(flags,speedmult,sees,false,max(1.3,ENGSPRINT*HDCONST_ONEMETRE/TICRATE/max(speed*0.29,1.)));
			if(r==1)return true;
			SquadEngiMoved();engnext=min(engnext,now+TICRATE*2);
			SquadEngiStop(r<0?String.Format("can't get to the new post (%d), guards the spot he got to",engnoway):"at his new post, guards it from now on");
			return false;
		}
		if(engph>4&&engph<8)SquadEngiStop(""); //a save from before: was carrying one
		if(engph==1||engph==2){
			int i=engherp.find(engon);
			if(!engon||i==engherp.size()||!SquadEngiBroken(engon)){SquadEngiStop("nothing left to fix");return false;}
			if(now-enghurt[i]<TICRATE*2){SquadEngiStop("the HERP is under fire");return false;}
		}
		if(engph==1){
			int r=now-engt0>TICRATE*30?-1:SquadEngiWalk(flags,speedmult);
			if(r==1)return true;
			if(r<0||distance2d(engon)>radius*4+engon.radius||!checksight(engon)){SquadEngiStop(String.Format("can't get to the HERP (%d, %.1f m off)",engnoway,distance2d(engon)/HDCONST_ONEMETRE));engtry=now+TICRATE*8;return false;}
			engph=2;engt0=now;engfix=0;setstatelabel("engwork");
		}
		if(engph==2){
			vel.xy*=0.5;frame=0;angle=AngleTo(engon);
			int full=engon.SpawnHealth();
			double was=engfix;
			engfix+=full*(now-engt0)/max(1.,sqai_engfix*TICRATE);engt0=now;
			int add=int(engfix)-int(was);
			if(add>0)engon.health=min(full,engon.health+add);
			enghp[engherp.find(engon)]=engon.health;
			if(!random(0,7))A_StartSound("herp/repairtry",CHAN_WEAPONBODY,CHANF_OVERLAP,frandom(0.6,1.),pitch:frandom(0.7,1.4));
			if(engon.health<full||engfix<full*0.2)return true; //a reload or switching it back on takes a fifth of a full repair
			if(engon.ammo[0]%100<1&&engon.ammo[1]%100<1&&engon.ammo[2]%100<1)for(int k=0;k<3;k++)engon.ammo[k]=51;
			if(engon.battery<1)engon.battery=20;
			if(!engon.bnobouncesound){engon.bnobouncesound=true;engon.setstatelabel("spawn");}
			engon.A_StartSound("herp/repair",CHAN_WEAPON);
			SquadEngiStop("HERP repaired");engtry=now;
			return true;
		}
		if(engph==3){
			vel.xy*=0.5;frame=0;angle=engputa;
			if(!random(0,7))A_StartSound("herp/repairtry",CHAN_WEAPONBODY,CHANF_OVERLAP,frandom(0.6,1.),pitch:frandom(0.7,1.4));
			if(now-engt0<sqai_engsetup*TICRATE)return true;
			SquadEngiDown();
			return true;
		}
		if(engph==9){
			if(SquadEngiHerps()>=sqai_engmax||!sqai_engplace){SquadEngiStop("no need for another HERP");return false;}
			bool sees=SquadEngiSees();
			if(sees&&level.Vec2Diff(engshot,pos.xy).length()>2*HDCONST_ONEMETRE&&SquadEngiShoots()){engshot=pos.xy;return true;}
			int r=now-engt0>TICRATE*10?-1:SquadEngiWalk(flags,speedmult,sees,false);
			if(r==1)return true;
			if(r>=0&&SquadEngiPlace()){SquadRwEnd(SRW_ENGI);SquadEngiStart(3,"has room here, sets up a HERP");return true;}
			SquadEngiStop(r<0?String.Format("can't get to the spot for a HERP (%d)",engnoway):"no room at that spot after all");
			return false;
		}
		bool away=SquadEngiHome()&&sqai_engaway>0&&SquadEngiFar()>sqai_engaway*HDCONST_ONEMETRE&&sqai_engplace&&SquadEngiHerps()<sqai_engmax;
		if(engph==4&&away){SquadEngiStop("");engtry=now;} //has one to spare: sets it up here instead of walking back
		if(engph==4){
			if(SquadEngiOff()>sqai_engleash*HDCONST_ONEMETRE*0.5&&now-engt0<TICRATE*30){
				bool sees=SquadEngiSees();
				if(sees&&level.Vec2Diff(engshot,pos.xy).length()>2*HDCONST_ONEMETRE&&SquadEngiShoots()){engshot=pos.xy;return true;} //2 m between shots, else he never gets going
				int r=SquadEngiWalk(flags,speedmult,sees,false);
				if(r==1)return true;
				if(r<0){SquadEngiStop("no way back to his post");engnoback=now+TICRATE*30;engtry=now+TICRATE*8;return false;}
			}
			SquadEngiStop(now-engt0<TICRATE*30?"back at his post":"took too long back to his post");
			return false;
		}
		if(!engph&&SquadEngiThru())return true;
		if(now<engtry)return false;
		if(sqai_engplace&&SquadEngiHerps()<sqai_engmax&&SquadEngiHome()){
			bool repl=engdue.size()&&now>=engdue[0];
			bool more=!engdue.size()&&now>=engnext;
			if(repl||away||more){
				if(SquadEngiPlace()){
					engwhy=repl?1:away?2:0;
					SquadEngiStart(3,repl?"sets up a new HERP for the lost one":away?String.Format("sets up another HERP, %.0f m from the nearest",SquadEngiFar()/HDCONST_ONEMETRE):"sets up another HERP");
					return true;
				}
				if(SquadEngiRoom()){
					engwhy=repl?1:away?2:0;
					SquadEngiStart(9,"walks to a spot with room for "..(repl?"the replacement HERP":"another HERP"));
					return true;
				}
				SquadEngiNoRoom(repl?"the replacement HERP":"another HERP");engtry=now+TICRATE;
			}
		}
		if(!quiet&&SquadEngiHome())return false;
		if(quiet&&sqai_engrepair){
			HERPBot b=null;
			for(int i=0;i<engherp.size();i++)if(SquadEngiMine(engherp[i])&&SquadEngiBroken(engherp[i])&&now-enghurt[i]>=TICRATE*2&&(!b||distance2d(engherp[i])<distance2d(b)))b=engherp[i];
			if(b){
				if(!SquadEngiBeside(b))SquadAILog.Every(self,"engfix",15,String.Format("engineer: can't walk to a broken HERP %.0f m off",distance2d(b)/HDCONST_ONEMETRE));
				else{engon=b;SquadEngiStart(1,String.Format("goes to fix a HERP (health %d)",b.health));return true;}
				engtry=now+TICRATE*2;
			}
		}
		if(!SquadEngiHome()){
			enghome=SquadPostClear(enghome);engspot=enghome.xy;engshot=pos.xy;
			SquadEngiStart(4,String.Format("walks back to his post, %.0f m off",SquadEngiOff()/HDCONST_ONEMETRE));return true;
		}
		return false;
	}
	override int SquadOwnMode(out statelabel meleestate,out statelabel missilestate,out int flags,out double speedmult){
		int own=super.SquadOwnMode(meleestate,missilestate,flags,speedmult);
		if(!SquadStaysPut())return own;
		squadrushtil=0;squadhitat=0;
		if(squadsrph)SquadSrStop(5);
		if(squadfl)SquadFlStop();
		if(squadfpon)SquadFpStop(0);
		if(!squadwndstate&&!squadfb)squadtc=0;
		return own|SOWN_HOLD;
	}
	void SquadEngiSuit(){squadselfish=squadselfroll=SquadAI.Roll(sqai_engselfish);squadhose=false; //never stands and fires full-auto till empty
		if(sqai_smoke&&sqai_engsmoke)SquadPocket("SquadSmokeGrenadeAmmo",max(0,2-SquadHas("SquadSmokeGrenadeAmmo")),true);
		//always 2 smokes and 2 frags, whatever the gun and the carry rolls; no frags at all when marines carry none
		class<HDAmmo> fr="HDFragGrenadeAmmo",gs="SquadGasGrenadeAmmo";
		for(int i=squadpc.size()-1;i>=0;i--)if(squadpc[i]==fr||squadpc[i]==gs)SquadUnpocket(i);
		if(sqai_campfragchance>0)SquadPocket("HDFragGrenadeAmmo",2,true);
		//always 32 spare shells for the Hunter, 3 spare batteries for the Thunder Buster
		class<HDAmmo> sh="HDShellAmmo",bt="HDBattery";
		bool hu=self is "EngineerHunterMarine",tb=self is "EngineerThunderMarine";
		if(hu||tb)for(int i=squadpc.size()-1;i>=0;i--)if(squadpc[i]==(hu?sh:bt))SquadUnpocket(i);
		if(hu)SquadPocket(sh,32);
		if(tb)SquadStockMags(bt,3,20);
		squadgascarrier=squadnadecarrier=false; //the group smoke rule never swaps his frags
		int m=random(1,3);
		A_SetTranslation(m==1?"WhiteEngineer":m==3?"BlackEngineer":"BrownEngineer");
	}
}
class EngineerMarine:SMGMarine{ //(summon)
	mixin SquadEngineer;
	override void postbeginplay(){super.postbeginplay();SquadEngiSuit();}
	states{
	engwork:
		#### A 3 A_HDChase();
		loop;
	engfirst:
		#### A 1;
		loop;
	}
}
class EngineerHunterMarine:ShotgunMarine{ //(summon)
	mixin SquadEngineer;
	override void postbeginplay(){super.postbeginplay();SquadEngiSuit();}
	states{
	engwork:
		#### A 3 A_HDChase();
		loop;
	engfirst:
		#### A 1;
		loop;
	}
}
class EngineerThunderMarine:ThunderMarine{ //(summon)
	mixin SquadEngineer;
	override void postbeginplay(){super.postbeginplay();SquadEngiSuit();}
	override bool SquadNoKami(){return true;}
	states{
	engwork:
		#### A 3 A_HDChase();
		loop;
	engfirst:
		#### A 1;
		loop;
	}
}
extend class SquadMarineCapHandler{
	//the map's weapon spots, taken before HD's spawners there turn into the gun and vanish (guns out of ammo boxes don't count)
	array<double> gunx,guny,gunz,keyx,keyy,keyz; //and its keys
	int gunspots; //this map's count (tests read it)
	void EngiGuns(){
		let it=ThinkerIterator.Create("Actor");actor a;
		while(a=actor(it.Next())){
			if(a is "HDRedKey"||a is "Key"&&!Key(a).owner){keyx.push(a.pos.x);keyy.push(a.pos.y);keyz.push(a.pos.z);continue;} //HD's keys all come from HDRedKey
			if(!a.bWEAPONSPAWN)continue;
			if(a is "Inventory"&&(Inventory(a).owner||!(a is "Lumberjack"||SquadLaserSight.CanTake(HDWeapon(a)))))continue;
			gunx.push(a.pos.x);guny.push(a.pos.y);gunz.push(a.pos.z);
		}
		gunspots=gunx.size();
		EngiDoors();
	}
	//key doors: one spot per door (its parts within 4 m count as one), with a point 48 units in front of each side of it
	array<double> doorx,doory,doorz,sidex,sidey,sidez,sidea;array<int> sideof;
	int EngiDoor(vector2 c,double z){
		for(int i=0;i<doorx.size();i++)if(level.Vec2Diff((doorx[i],doory[i]),c).length()<4*HDCONST_ONEMETRE)return i;
		doorx.push(c.x);doory.push(c.y);doorz.push(z);return doorx.size()-1;
	}
	void EngiSide(int door,Line l,bool front){ //the point on that side of the line, facing it
		vector2 nv=(l.delta.y,-l.delta.x).unit();if(!front)nv=-nv;
		vector2 v=l.v1.p+l.delta*0.5+nv*48;
		if(!level.IsPointInLevel((v,0)))return;
		sidex.push(v.x);sidey.push(v.y);sidez.push(level.PointInSector(v).floorplane.ZAtPoint(v));
		sidea.push(atan2(-nv.y,-nv.x));sideof.push(door);
	}
	void EngiDoors(){
		array<int> secs;
		for(int i=0;i<level.lines.size();i++){
			let l=level.lines[i];
			if(!SquadRouteHandler.BustLocked(l))continue;
			if(l.args[0]&&!SquadRouteHandler.BustAcs(l.special)){
				let it=level.CreateSectorTagIterator(l.args[0]);int s;
				while((s=it.Next())>=0)if(secs.find(s)==secs.size())secs.push(s);
			}else if(l.backsector&&!SquadRouteHandler.BustAcs(l.special)){
				int s=l.backsector.Index();if(secs.find(s)==secs.size())secs.push(s);
			}else{ //a script opens it: the locked line itself
				vector2 c=l.v1.p+l.delta*0.5;
				int d=EngiDoor(c,l.frontsector.floorplane.ZAtPoint(c));
				EngiSide(d,l,true);if(l.backsector)EngiSide(d,l,false);
			}
		}
		for(int i=0;i<secs.size();i++){
			let ds=level.sectors[secs[i]];int d=-1;
			for(int j=0;j<ds.lines.size();j++){
				let l=ds.lines[j];
				if(!l.backsector||l.frontsector==l.backsector)continue;
				if(d<0)d=EngiDoor(ds.centerspot,ds.floorplane.ZAtPoint(ds.centerspot));
				EngiSide(d,l,l.backsector==ds);
			}
		}
	}
	array<double> engx,engy,engz; //engineers spawned at map start
	static double EngiDist(vector3 a,double x,double y,double z){return level.Vec3Diff(a,(x,y,z)).length();}
	//room for one more here: sqai_engapart m from every other engineer, and no weapon, key or key door within sqai_engspotrange m of here has sqai_engspotmax already
	bool EngiRoom(vector3 p){
		for(int i=0;i<engx.size();i++)if(EngiDist(p,engx[i],engy[i],engz[i])<sqai_engapart*HDCONST_ONEMETRE)return false;
		return EngiFree(p,gunx,guny,gunz)&&EngiFree(p,keyx,keyy,keyz)&&EngiFree(p,doorx,doory,doorz);
	}
	bool EngiFree(vector3 p,out array<double> x,out array<double> y,out array<double> z){
		double r=sqai_engspotrange*HDCONST_ONEMETRE;
		for(int i=0;i<x.size();i++){
			if(EngiDist(p,x[i],y[i],z[i])>r)continue;
			int c=0;
			for(int k=0;k<engx.size();k++)if(EngiDist((x[i],y[i],z[i]),engx[k],engy[k],engz[k])<=r)c++;
			if(c>=sqai_engspotmax)return false;
		}
		return true;
	}
	void EngiNote(actor a){engx.push(a.pos.x);engy.push(a.pos.y);engz.push(a.pos.z);}
	//0 none, 1 spawned, 2 too near a player's start
	int EngiAt(vector3 p,double ang,string what){
		let g=actor.Spawn("SquadEngiProbe",p,NO_REPLACE);
		if(!g)return 0;
		g.angle=ang;int r=2;
		if(!EngiAtStart(g)){let a=EngiBeside(g,self,what);r=!!a;if(a)EngiNote(a);}
		g.Destroy();
		return r;
	}
	//each live enemy HERP at map start: SquadAdapt.EngiHerp in 10 to get an engineer beside it, out of its firing arc. Then in one random order each map weapon
	//(SquadAdapt.EngiGun in 10), key (sqai_engnearkey) and key door (sqai_engneardoor), spread out by EngiRoom; the ones beside HERPs count there but are never held back.
	//All together at most sqai_engcap per sqai_capper monsters (rounded, like the other marine limits)
	void EngiSpawn(){
		array<HERPBot> hs;int n=0,per=max(1,sqai_capper),most=(level.total_monsters*sqai_engcap+per/2)/per;
		double ch=SquadAdapt.EngiHerp(),cg=SquadAdapt.EngiGun();
		let it=ThinkerIterator.Create("HERPBot");HERPBot h;
		while(h=HERPBot(it.Next()))if(!h.bfriendly&&h.health>0&&!(h is "BrokenHERP"))hs.push(h);
		engx.clear();engy.clear();engz.clear();
		int bots=0,guns=0,keys=0,doors=0,startno=0,crowd=0,herps=hs.size();
		while(hs.size()&&n<most){
			int i=random(0,hs.size()-1);let b=hs[i];hs.delete(i);
			if(!SquadAI.Roll(ch))continue;
			let a=EngiBeside(b);if(a){EngiNote(a);n++;bots++;}
		}
		int ng=gunx.size(),nk=keyx.size(),nd=doorx.size();
		array<int> pick;for(int i=0;i<ng+nk+nd;i++)pick.push(i);
		while(pick.size()&&n<most){
			int i=random(0,pick.size()-1),k=pick[i],r=0;pick.delete(i);
			if(!SquadAI.Roll(k<ng?cg:k<ng+nk?sqai_engnearkey:sqai_engneardoor))continue;
			if(k<ng)r=EngiAt((gunx[k],guny[k],gunz[k]),frandom(0,360),"a map weapon");
			else if(k<ng+nk){int q=k-ng;r=EngiAt((keyx[q],keyy[q],keyz[q]),frandom(0,360),"a key");}
			else{ //either side of the door
				array<int> sd;for(int j=0;j<sideof.size();j++)if(sideof[j]==k-ng-nk)sd.push(j);
				while(sd.size()&&r!=1){
					int j=random(0,sd.size()-1),q=sd[j];sd.delete(j);
					int was=EngiAt((sidex[q],sidey[q],sidez[q]),sidea[q],"a key door");if(was)r=was;
				}
			}
			if(r==2)startno++;else if(!r)crowd++;else{n++;if(k<ng)guns++;else if(k<ng+nk)keys++;else doors++;}
		}
		if(herps+ng+nk+nd&&SquadAILog.LogOn())SquadAILog.Log(String.Format("engineers: spawned %d of %d beside HERPs (%.1f in 10), %d of %d by map weapons (%.1f), %d of %d by keys (%.1f), %d of %d by key doors (%.1f), limit %d%s%s%s",
			bots,herps,ch,guns,ng,cg,keys,nk,sqai_engnearkey,doors,nd,sqai_engneardoor,most,n>=most?" reached":"",startno?String.Format(", %d too near your start",startno):"",crowd?String.Format(", %d without room or too close to others",crowd):""));
		gunx.clear();guny.clear();gunz.clear();keyx.clear();keyy.clear();keyz.clear();
		doorx.clear();doory.clear();doorz.clear();sidex.clear();sidey.clear();sidez.clear();sidea.clear();sideof.clear();
	}
	//within sqai_adrobotstart m of a living player who could see it by turning around (map start: players still stand where they started)
	static bool EngiAtStart(actor a){
		for(int i=0;i<MAXPLAYERS;i++){
			let p=playeringame[i]?players[i].mo:null;
			if(p&&p.health>0&&a.Distance3D(p)<=sqai_adrobotstart*HDCONST_ONEMETRE&&(a.CheckSight(p)||p.CheckSight(a)))return true;
		}
		return false;
	}
	//ch = keep to EngiRoom
	static actor EngiBeside(actor h,SquadMarineCapHandler ch=null,string what="a map weapon"){ //a HERP, or a marker on a weapon, key or door spot (may be a pedestal: beside it on another floor, last on the spot itself)
		let bot=HERPBot(h);double fz=h.floorz,step=bot?1:64;
		for(int i=0;i<(bot?27:28);i++){ //behind it first, 1.5 / 2.2 / 2.9 m off
			double an=h.angle+180+((i%9+1)/2)*(i%2?25.:-25.);
			vector2 v=level.Vec2Offset(h.pos.xy,Actor.AngleToVector(an,i>26?0:(1.5+0.7*(i/9))*HDCONST_ONEMETRE));
			double z=level.PointInSector(v).floorplane.ZAtPoint(v);
			if(abs(z-fz)>step||ch&&!ch.EngiRoom((v,z))||!SquadEngiProbe.Fits((v,z),16,56))continue;
			class<actor> c="EngineerHunterMarine";if(random(0,1))c="EngineerThunderMarine";
			let a=actor.Spawn(c,(v,z),NO_REPLACE);
			if(!a)continue;
			if(!a.checksight(h)||!bot&&EngiAtStart(a)){a.ClearCounters();a.Destroy();continue;}
			a.angle=h.angle;
			let s=EngineerMarine(a);if(s&&bot)s.SquadEngiOwn(bot);
			let g=EngineerHunterMarine(a);if(g&&bot)g.SquadEngiOwn(bot);
			let u=EngineerThunderMarine(a);if(u&&bot)u.SquadEngiOwn(bot);
			SquadAILog.Mob(a,"engineer: spawned beside "..(bot?"a HERP":what));
			return a;
		}
		return null;
	}
}
//HERPs an engineer puts down are locked: the player can pick one up, never deploy, fire or hack it or take its magazines or battery out.
//A bit in weaponstatus[0], so it stays through pickup, dropping and backpacks. The broken one he drops when he dies is a normal one
extend class HERPBot{
	bool squaddrm;
	SquadEngiTag squadtag;
	SquadEngiTag squadengiof; //whose, also the one he spawned beside
	bool squadengi; //an engineer's: put down by one, or he spawned beside it
	bool squadholdfire; //holds its fire: an engineer is in the way
	array<HDMobBase> squadengis;int squadengiat; //the engineers on its side, looked up once a second
	//is an engineer between it and its target, or so close to the line that its spread would hit him?
	bool SquadEngiInLine(){
		if(!target||!(squadengi||squaddrm))return false;
		if(level.time>=squadengiat){
			squadengiat=level.time+TICRATE;squadengis.clear();
			let it=ThinkerIterator.Create("HDMobBase",STAT_DEFAULT);HDMobBase m;
			while(m=HDMobBase(it.Next()))if(m.health>0&&m.bfriendly==bfriendly&&(m is "EngineerMarine"||m is "EngineerHunterMarine"||m is "EngineerThunderMarine"))squadengis.push(m);
		}
		vector3 td=level.Vec3Diff(pos+(0,0,6),target.pos+(0,0,target.height*0.5));
		vector2 u=AngleToVector(angle);
		double far=td.xy.length();
		for(int i=0;i<squadengis.size();i++){
			let m=squadengis[i];if(!m||m.health<1||m==target)continue;
			vector3 d=level.Vec3Diff(pos+(0,0,6),m.pos);
			double along=d.x*u.x+d.y*u.y;
			if(along<=0||along>=far)continue;
			double room=along*0.05+8,z=-along*tan(pitch); //about 3 degrees, and a step he may take
			if(abs(d.x*u.y-d.y*u.x)<m.radius+room&&z>d.z-room&&z<d.z+m.height+room){
				if(!squadholdfire)SquadAILog.Every(self,"herphold",5,"engineer's HERP holds its fire: an engineer is in the way");
				squadholdfire=true;return true;
			}
		}
		squadholdfire=false;
		return false;
	}
	bool SquadHoldOver(){ //its target got away or died while it held its fire: scans on
		if(!squadholdfire||target&&target.health>0&&checksight(target))return false;
		squadholdfire=false;target=null;
		return true;
	}
	//hit by a stray shot of a marine on its own side while firing: it keeps its target instead of turning on him
	override bool OkayToSwitchTarget(actor other){return !(other&&other.bfriendly==bfriendly&&SquadLadder.IsMarine(other))&&super.OkayToSwitchTarget(other);}
}
extend class HERPUsable{
	const SQUADDRM=1<<10;
	SquadEngiTag squadtag;
	//picked up while the engineer who put it down lives: it blows up on the player instead of staying with him
	override void actualpickup(actor other,bool silent){
		let e=squadtag?squadtag.eng:null;
		if(sqai_engboom<=0||!e||e.health<1||!other||!other.player||!e.IsHostile(other)){super.actualpickup(other,silent);return;}
		HDPickup.LogPickupMessage(other,pickupmessage());
		other.A_StartSound(pickupsound,CHAN_AUTO);
		let b=Spawn("SquadHerpBoom",other.pos,NO_REPLACE);
		if(b){b.target=e;b.tracer=other;}
		Destroy();
	}
	action bool A_SquadDRM(bool say=true){
		if(!(invoker.weaponstatus[0]&SQUADDRM))return false;
		if(say)A_Log(Stringtable.Localize("$SQUAD_HERPDRM"),true);
		return true;
	}
	//it stays orange: dropping it or taking it out of a backpack would give it the player's colour.
	//Decided by the lock bit alone, so every player's game gives it the same colour
	void SquadOrange(){if(weaponstatus[0]&SQUADDRM)A_SetTranslation("WhiteEngineer");}
	override void PostBeginPlay(){super.PostBeginPlay();if(!owner)SquadOrange();}
	override void DetachFromOwner(){super.DetachFromOwner();SquadOrange();}
}
class SquadEngiTag play{HDMobBase eng;} //shared by an engineer and his HERPs, handed on when he changes bodies
class SquadHerpBoom:Actor{ //on the player who took it: beeps faster, higher and louder for 2 s like something overloading, then it goes off
	default{+nointeraction +noblockmap}
	int fusetics,fusenext;double fusegap;
	void Fuse(){
		Follow();fusetics++;
		//from the player himself, over his other sounds; clear of the pickup sound
		if(fusetics==1){fusenext=10;fusegap=12;}
		if(tracer&&fusetics>=fusenext){
			double k=fusetics/(TICRATE*2.);
			tracer.A_StartSound("herp/beepready",23,0,0.7+0.3*k,ATTN_NORM,0.9+0.9*k*k);
			fusenext=fusetics+int(max(2,fusegap));fusegap*=0.82;
		}
		if(fusetics>=TICRATE*2+2)SetStateLabel("boom");
	}
	void Follow(){if(tracer)SetOrigin(tracer.pos+(0,0,tracer.height*0.6),true);}
	void Boom(){
		Follow();
		let x=Spawn("HDExplosion",pos,ALLOW_REPLACE);if(x&&tracer)x.vel=tracer.vel;
		DistantQuaker.Quake(self,4,20,256,10);
		for(int i=0;i<24;i++)A_SpawnItemEx("HugeWallChunk",frandom(-6,6),frandom(-6,6),frandom(0,6),frandom(-6,6),frandom(-6,6),frandom(1,8),0,SXF_NOCHECKPOSITION|SXF_ABSOLUTEMOMENTUM);
		if(!tracer||tracer.health<1)return;
		SquadAILog.Mob(HDMobBase(target),"engineer: a player took one of his HERPs, it blew up");
		tracer.A_Log(Stringtable.Localize("$SQUAD_HERPBOOM"),true);
		tracer.DamageMobj(self,target?target:Actor(self),sqai_engboom,"hot",DMG_NO_ARMOR); //it is under his armour
	}
	states{
	spawn:
		TNT1 A 1 nodelay Fuse();
		loop;
	boom:
		TNT1 A 1 Boom();
		stop;
	}
}
//the same orange for its pictures on the screen of the player who carries it
class SquadHerpInk{
	clearscope static bool Locked(inventory it){let h=HERPUsable(it);return h&&(h.weaponstatus[0]&HERPUsable.SQUADDRM);}
	clearscope static bool Stored(string entry){ //a line of a backpack: class, then the weaponstatus numbers
		array<string> s;entry.split(s,",");
		return s.size()>1&&s[0]~=="HERPUsable"&&(s[1].toint()&HERPUsable.SQUADDRM);
	}
	clearscope static int Ink(bool yes){return yes?int(Translation.GetID("WhiteEngineer")):0;}
	clearscope static int Of(inventory it){return Ink(Locked(it));}
}
