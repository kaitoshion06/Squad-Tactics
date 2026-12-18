// Squad Tactics: a marine running away from its target (wounded/panic flee, backing off, reload or cover run, morale fall back,
// HD's own flee) that has just come out of a door turns round and shuts it behind it (sqai_doorshut): stops about half a second,
// faces the door, the door closes as if pressed. Only repeatable, unlocked use doors the target can open again from its side; never
// on anyone in the doorway, with a teammate running close behind, on a door buster's door or on a door marines are taking turns at.
// The engine never lets monsters close a door by pressing it, so the door's own mover is stopped and Door_Close runs on it.
extend class HDMobBase{
	int squaddoorchk; //next door look (level.time)
	int squaddoorhold; //busy shutting one till then (level.time)
	int squaddoorlast,squaddoorlastat; //door sector it last shut + when: not that one again for 10 s
	int squaddoorskip,squaddoorskipat; //AI log: door it last logged a skip for + when (once per door per 10 s)
	int squadsecnow,squadleft0,squadleft1,squadleft2,squadleftat0,squadleftat1,squadleftat2; //sector it stands in + the last 3 it left, and when
	virtual bool SquadAwayRun(){return level.time-squadfleeat<12;} //running away from its target (marinecover.zs adds the mod's own runs)
	bool SquadLeftLately(int si){
		int t=level.time-TICRATE*3;
		return squadleft0==si&&squadleftat0>=t||squadleft1==si&&squadleftat1>=t||squadleft2==si&&squadleftat2>=t;
	}
	//every tic from SquadRushHandler's marine loop
	void SquadDoorTick(){
		if(!squaddoorchk)squadsecnow=-1;
		int si=cursector.Index();
		if(si!=squadsecnow){
			squadleft2=squadleft1;squadleftat2=squadleftat1;squadleft1=squadleft0;squadleftat1=squadleftat0;
			squadleft0=squadsecnow;squadleftat0=level.time;squadsecnow=si;
		}
		if(!sqai_doorshut||health<1||level.time<squaddoorchk||level.time<squaddoorhold){if(!squaddoorchk)squaddoorchk=1;return;}
		squaddoorchk=level.time+3;
		if(!target||target.health<1||!SquadAwayRun()||SquadIsDown(self))return;
		double reach=radius+1.5*HDCONST_ONEMETRE;
		let it=BlockLinesIterator.Create(self,reach);
		while(it.Next()){
			Line ln=it.curline;
			Sector ds=ln.backsector;
			if(!ds||ds==cursector||!SquadDoorShut.Kind(ln))continue;
			int di=ds.Index();
			if(di==squaddoorlast&&level.time-squaddoorlastat<TICRATE*10||!SquadLeftLately(di))continue; //only a door it just came through
			if(level.PointOnLineSide(pos.xy,ln)||SquadDoorShut.SegDist(pos.xy,ln)>reach||!SquadDoorShut.Open(ds))continue;
			bool far=level.PointOnLineSide(target.pos.xy,ln)!=0;
			if(!far&&target.CheckSight(self)){SquadDoorNoShut(di,"its target is on its side and sees it");continue;} //no point
			if(far&&!SquadDoorShut.Reopens(ds,ln)){SquadDoorNoShut(di,"its target could not open it again from its side");continue;}
			if(SquadBustMateDoor(ln)){SquadDoorNoShut(di,"a teammate's door buster is on it");continue;}
			if(SquadDoorShut.Blocked(ds,ln,self)){SquadDoorNoShut(di,"someone in the doorway");continue;}
			if(SquadDoorMateBehind(ln)){SquadDoorNoShut(di,"a teammate running close behind");continue;}
			let h=SquadRouteHandler.Get();
			if(h){let q=h.Q(di,false);bool other=false;if(q)for(int k=0;k<q.mo.size()&&!other;k++)other=q.mo[k]&&q.mo[k]!=self;if(other){SquadDoorNoShut(di,"other marines taking turns at it");continue;}} //its own walk signs it up too
			SquadDoorShut.Start(self,ln);
			return;
		}
	}
	//AI log only: why it left an open door it just ran through as it was
	void SquadDoorNoShut(int di,string why){
		if(!SquadAILog.LogOn()||di==squaddoorskip&&level.time-squaddoorskipat<TICRATE*10)return;
		squaddoorskip=di;squaddoorskipat=level.time;
		SquadAILog.Mob(self,"no door shut: "..why);
	}
	//a teammate running away too within 3 m of the door on the far side: it would be shut out
	bool SquadDoorMateBehind(Line ln){
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!h)return false;
		for(int i=0;i<h.aimees.size();i++){
			let t=h.aimees[i];
			if(!t||t==self||t.health<1||t.bfriendly!=bfriendly||!level.PointOnLineSide(t.pos.xy,ln))continue;
			if(SquadDoorShut.SegDist(t.pos.xy,ln)<=3*HDCONST_ONEMETRE+t.radius&&t.SquadAwayRun())return true;
		}
		return false;
	}
}
class SquadDoorShut:Thinker{
	HDMobBase mo;int li,t;
	const PRESS=8; //tics to turn to the door before it shuts
	const HOLD=18; //tics it stands still in all
	//a repeatable, unlocked, non-secret use door line that opens the sector behind it (Door_Animated left out: Door_Close can't run it)
	static bool Kind(Line ln){
		if(!(ln.activation&SPAC_Use)||!(ln.flags&Line.ML_REPEAT_SPECIAL)||ln.locknumber||(ln.flags&Line.ML_SECRET))return false;
		int s=ln.special;
		if(s==11||s==12||s==105)return true; //Door_Open, Door_Raise (incl. Boom turbo), Door_WaitRaise
		if(s==13)return !ln.args[3]; //Door_LockedRaise with no lock
		if(s==202)return !ln.args[4]&&(ln.args[2]&3)<=1; //Generic_Door: open-wait-close, open-stay
		return false;
	}
	static int LightTag(Line ln){int s=ln.special;return s==11?ln.args[2]:s==12?ln.args[3]:s==13?ln.args[4]:0;}
	static double SegDist(vector2 p,Line ln){
		vector2 a=ln.v1.p,d=ln.delta;double l2=d dot d;
		double u=l2>0?clamp(((p-a) dot d)/l2,0,1):0;
		return (p-(a+d*u)).length();
	}
	//open (or opening / waiting to close), and nothing but its door mover on its ceiling
	static bool Open(Sector ds){
		let m=ds.ceilingdata;
		if(m){let d=Door(m);if(!d||d.m_Direction==Door.dirDown)return false;}
		return ds.CenterCeiling()-ds.CenterFloor()>4;
	}
	//another door line of this door faces the other side: the target can open it again
	static bool Reopens(Sector ds,Line ln){
		for(int i=0;i<ds.lines.size();i++){
			let l=ds.lines[i];
			if(l==ln||l.backsector!=ds||!Kind(l))continue;
			if(level.PointOnLineSide((l.v1.p+l.v2.p)*0.5,ln))return true;
		}
		return false;
	}
	//anyone (solid or a player) with its body over the door's floor
	static bool Blocked(Sector ds,Line ln,Actor me){
		vector2 m=(ln.v1.p+ln.v2.p)*0.5;
		let it=BlockThingsIterator.CreateFromPos(m.x,m.y,ds.CenterFloor(),ds.CenterCeiling()-ds.CenterFloor(),ln.delta.length()+128,false);
		while(it.Next()){
			let o=it.thing;
			if(!o||o==me||!o.bsolid&&!o.player||o is "SquadWireBlock")continue;
			if(SquadRouteQ.BodyOn(ds,o.pos.xy,o.radius))return true;
		}
		let bi=ThinkerIterator.Create("DoorBusterPlanted");DoorBusterPlanted db;
		while(db=DoorBusterPlanted(bi.Next()))if(db.stuckline&&(db.stuckline.frontsector==ds||db.stuckline.backsector==ds))return true; //a buster stuck on it
		return false;
	}
	static void Start(HDMobBase mo,Line ln){
		let s=new("SquadDoorShut");s.ChangeStatNum(STAT_ACTORMOVER);s.mo=mo;s.li=ln.Index();
		mo.squaddoorhold=level.time+HOLD;
	}
	override void Tick(){
		if(!mo||mo.health<1||mo.InStateSequence(mo.curstate,mo.FindState("falldown"))){if(mo)mo.squaddoorhold=0;Destroy();return;}
		let ln=level.lines[li];
		t++;
		mo.vel.xy=(0,0); //after every actor moved: it stays put next tic
		vector2 d=level.Vec2Diff(mo.pos.xy,(ln.v1.p+ln.v2.p)*0.5);
		mo.angle+=clamp(Actor.deltaangle(mo.angle,VectorAngle(d.x,d.y)),-30,30);
		if(t==PRESS){
			Sector ds=ln.backsector;
			if(!ds||!Open(ds)||Blocked(ds,ln,mo)){ //someone stepped in: back to running, may try again
				if(SquadAILog.LogOn())SquadAILog.Mob(mo,"door shut called off: someone stepped in or it closed");
				mo.squaddoorhold=0;Destroy();return;
			}
			Shut(mo,ln,ds);
		}
		if(t>=HOLD){mo.SquadWireDoor(ln);Destroy();} //may wire its own side now (marinewire.zs)
	}
	static void Shut(HDMobBase mo,Line ln,Sector ds){
		int spd=ln.args[1];
		let d=Door(ds.ceilingdata);
		if(d){spd=int(d.m_Speed*8);d.Destroy();ds.ceilingdata=null;} //its open/wait mover: Door_Close won't start while it runs
		if(ln.args[0]){
			let si=level.CreateSectorTagIterator(ln.args[0]);int k;
			while((k=si.Next())>=0){let s=level.sectors[k];let dd=Door(s.ceilingdata);if(dd&&dd.m_Direction!=Door.dirDown){dd.Destroy();s.ceilingdata=null;}}
		}
		if(spd<=0)spd=16;
		level.ExecuteSpecial(Door_Close,mo,ln,false,ln.args[0],spd,LightTag(ln));
		mo.squaddoorlast=ds.Index();mo.squaddoorlastat=level.time;
		SquadAILog.Mob(mo,"shut a door behind it");
	}
}
