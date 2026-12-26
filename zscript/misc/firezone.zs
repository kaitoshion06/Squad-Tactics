// Harmful lingering fire: a marine keeps out of the heat a burning thing currently gives off. This is not a timer:
// the source is live while HD's Heat can still hurt that marine, including residual heat after its flames are gone.
class SquadFireHandler:EventHandler{
	array<Actor> hot; //actors with Heat: burning things and things still hot after the flames went out
	array<Actor> fires; //live HDFire actors: their target is set just after they spawn, so read it each tick
	int nextscan;
	array<Actor> logm,logs; //last source a marine was logged walking out of
	static SquadFireHandler Get(){return SquadFireHandler(EventHandler.Find("SquadFireHandler"));}
	void Add(Actor a){
		if(!a||a is "HDFire"||a.bmissile)return;
		for(int i=0;i<hot.size();i++)if(hot[i]==a)return;
		hot.push(a);
	}
	void AddFire(Actor f){
		for(int i=0;i<fires.size();i++)if(fires[i]==f)return;
		fires.push(f);
	}
	void TrackFires(){
		for(int i=fires.size()-1;i>=0;i--){
			let f=fires[i];
			if(!f){fires.delete(i);continue;}
			let s=HDFire(f).target;
			if(s)Add(s); //a player's HDFire changes target to its corpse on death
		}
	}
	//HDFire target + a map-wide Heat scan picks up heat that was inflicted without HDFire too.
	override void WorldLoaded(WorldEvent e){
		nextscan=0;hot.clear();fires.clear();logm.clear();logs.clear();
		if(sqai_fireavoid)Scan();
	}
	override void WorldThingSpawned(WorldEvent e){
		if(!sqai_fireavoid||!e.Thing)return;
		if(e.Thing is "HDFire")AddFire(e.Thing);
	}
	void Scan(){
		for(int i=hot.size()-1;i>=0;i--)if(!hot[i]||hot[i] is "HDFire"||Heat.GetAmount(hot[i])<=0)hot.delete(i);
		ThinkerIterator it=ThinkerIterator.Create("Actor",Thinker.STAT_DEFAULT);
		actor a;
		while(a=Actor(it.Next())){
			if(a is "HDFire"){AddFire(a);let t=HDFire(a).target;if(t)Add(t);continue;}
			if(a.bmissile)continue;
			if(Heat.GetAmount(a)>0)Add(a);
		}
	}
	void Refresh(){
		TrackFires();
		if(level.time<nextscan)return;
		nextscan=level.time+TICRATE;
		Scan();
	}
	//whether a source has become a fire hazard for m, for the route walker's log
	bool WalkLogged(Actor m,Actor s){
		for(int i=0;i<logm.size();i++)if(logm[i]==m){if(logs[i]==s)return true;logs[i]=s;return false;}
		logm.push(m);logs.push(s);return false;
	}
	override void WorldTick(){
		if(!sqai_fireavoid)return;
		Refresh();
		if(!(level.time%TICRATE)){ //forget walk-out log state once that source no longer holds the marine
			for(int i=logm.size()-1;i>=0;i--)if(!logm[i]||!logs[i]||!SquadFire.Holds(logs[i],logm[i].pos,logm[i])){logm.delete(i);logs.delete(i);}
		}
		//AI steps (HD chase, rushes) move by velocity: cut the part carrying a marine into heat it keeps out of.
		for(int i=0;i<hot.size();i++){
			let s=hot[i];
			if(!s||Heat.GetAmount(s)<=40)continue;
			let it=BlockThingsIterator.CreateFromPos(s.pos.x,s.pos.y,s.pos.z,192,192,false);
			while(it.Next()){
				let m=HDMobBase(it.thing);
				if(!m||m==s||m.vel.xy dot m.vel.xy<0.01||!SquadFire.On(m))continue;
				if(!SquadFire.Holds(s,m.pos+(m.vel.xy*3,0),m))continue;
				vector2 d=level.Vec2Diff(m.pos.xy,s.pos.xy);double l=d.length();
				if(l<1)continue;
				d/=l;double into=m.vel.xy dot d;
				if(into>0)m.vel.xy-=d*into;
			}
		}
	}
}

class SquadFire play{
	static const double TURNS[]={0,45,-45,90,-90,135,-135}; //same walk-out tries as Thunder Buster blast zones
	static double DmgFloor(Actor m){return (100.+m.mass/8.)*0.4;} //lowest HD Heat damage threshold for this marine
	//HD conducts heat out to realamount*0.04, never past the 141-unit distance cutoff. Include body clearance.
	static double Reach(Actor m,Actor s){
		double r=Heat.GetAmount(s);
		if(r<=DmgFloor(m))return 0;
		return min(r*0.04,141.)+m.radius+16;
	}
	static bool On(Actor m){
		return sqai_fireavoid&&m&&m.health>0&&!m.countinv("ImmunityToFire")&&SquadLadder.IsMarine(m);
	}
	static bool Still(Actor m,Actor s){return s&&s!=m&&Heat.GetAmount(s)>DmgFloor(m);}
	//where s is hot enough to hurt m now: within its current Heat reach. HD heat also conducts through walls.
	static bool Holds(Actor s,vector3 p,Actor m){
		if(!On(m)||!Still(m,s))return false;
		vector3 d=level.Vec3Diff(s.pos,p);
		return d.length()<=Reach(m,s);
	}
	static bool At(Actor m,vector3 p,out Actor src){
		src=null;
		if(!On(m))return false;
		let h=SquadFireHandler.Get();
		if(!h)return false;
		h.Refresh();
		for(int i=0;i<h.hot.size();i++){
			let s=h.hot[i];
			if(!s||s==m)continue;
			if(Holds(s,p,m)){src=s;return true;}
		}
		return false;
	}
	//from SquadAvoid.Chase: 2 = walking out of harmful heat (nothing else this step), else 0
	static int Chase(HDMobBase m,double speedmult){
		if(!On(m))return 0;
		Actor s;
		if(!At(m,m.pos,s))return 0;
		let h=SquadFireHandler.Get();
		if(!h.WalkLogged(m,s))SquadAILog.Mob(m,String.Format("fire: walks out (heat %.0f, %s)",Heat.GetAmount(s),s.GetClassName()));
		vector2 o=level.Vec2Diff(s.pos.xy,m.pos.xy);
		double a0=o.length()<1?m.angle+180:atan2(o.y,o.x);
		double sp=max(1,m.speed)*speedmult;
		for(int i=0;i<7;i++){
			double a=a0+SquadFire.TURNS[i];
			if(m.TryMove(m.pos.xy+Actor.AngleToVector(a,sp),false)){m.angle+=clamp(Actor.deltaangle(m.angle,a),-30,30);break;}
		}
		return 2;
	}
	//a straight walk a->b crosses harmful heat (one it stands in doesn't count: it walks out of that)
	static bool OnLine(Actor m,vector2 a,vector2 b){
		if(!On(m))return false;
		Actor s;
		if(At(m,m.pos,s))return false;
		return Cut(m,a,b,s);
	}
	//the straight walk a->b crosses harmful heat, with the source responsible returned
	static bool Cut(Actor m,vector2 a,vector2 b,out Actor src){
		src=null;
		if(!On(m))return false;
		let h=SquadFireHandler.Get();
		if(!h)return false;
		h.Refresh();
		for(int i=0;i<h.hot.size();i++){
			let f=h.hot[i];
			if(!f||f==m||!Still(m,f)||abs(f.pos.z-m.pos.z)>Reach(m,f))continue;
			double rr=Reach(m,f);
			if(level.Vec2Diff(f.pos.xy,a).length()<rr||SquadZap.SegDist(f.pos.xy,a,b)>=rr)continue;
			src=f;
			return true;
		}
		return false;
	}
}

//Route-walker methods: a large route must not be passed through a static function on every walking tic.
extend class SquadRouteWalker{
	//route walking moves on its own, so its walker also leaves heat and waits outside heat it already knows about
	bool FireOwnStep(){
		if(!rt||!SquadFire.On(mo))return false;
		Actor s;
		if(SquadFire.At(mo,mo.pos,s)){mo.vel.xy=(0,0);SquadFire.Chase(mo,1.);Hold();return true;}
		double l=mo.vel.xy.length();
		if(l<0.3)return false;
		vector2 v=mo.pos.xy+mo.vel.xy/l*1.5*HDCONST_ONEMETRE;
		if(!SquadFire.Cut(mo,mo.pos.xy,v,s))return false;
		if(SquadFire.Holds(s,(rt.to.x,rt.to.y,mo.pos.z),mo)){mo.vel.xy=(0,0);Hold();return true;} //its destination is in heat: wait at the edge
		return false;
	}
	//next step would go into harmful heat that this route has not accounted for: plan again
	bool FireAhead(){
		if(!rt||!SquadFire.On(mo))return false;
		Actor s;
		if(SquadFire.At(mo,mo.pos,s))return false; //already inside: walk out
		double l=mo.vel.xy.length();
		if(l<0.3)return false;
		vector2 v=mo.pos.xy+mo.vel.xy/l*1.5*HDCONST_ONEMETRE;
		if(!SquadFire.Cut(mo,mo.pos.xy,v,s))return false;
		for(int i=0;i<rt.firewho.size();i++)if(rt.firewho[i]==s){
			//A route whose destination is in this fire approaches until FireOwnStep stops it at the edge.
			if(SquadFire.Holds(s,(rt.to.x,rt.to.y,mo.pos.z),mo))return false;
			//already planned round, not grown or moved since, and the way to the next point stays clear of it: keeps this route
			double rr=SquadFire.Reach(mo,s);vector2 nx=wi<rt.wx.size()?(rt.wx[wi],rt.wy[wi]):rt.to;
			if(rr<=rt.firerr[i]+1&&(s.pos.xy-(rt.firexx[i],rt.fireyy[i])).length()<8&&SquadZap.SegDist(s.pos.xy,mo.pos.xy,nx)>=rr-8)return false;
		}
		SquadAILog.Every(mo,"fireroute",10,String.Format("fire: a burning thing on its route, plans round it (heat %.0f, %s)",Heat.GetAmount(s),s.GetClassName()));
		return true;
	}
	//a fire the route walked round no longer hurts: stop taking the old detour
	bool FireStale(){
		if(!rt||!SquadFire.On(mo))return false;
		for(int i=0;i<rt.firewho.size();i++)if(!SquadFire.Still(mo,rt.firewho[i])){
			SquadAILog.Mob(mo,"fire: no longer harmful, plans straight through again");
			return true;
		}
		return false;
	}
}

//The movement and route code asks one place, whichever kind of danger applies.
class SquadAvoid play{
	static int Chase(HDMobBase m,double speedmult){int z=SquadZap.Chase(m,speedmult);return z?z:SquadFire.Chase(m,speedmult);}
	static bool OnLine(Actor m,vector2 a,vector2 b){return SquadZap.OnLine(m,a,b)||SquadFire.OnLine(m,a,b);}
}

extend class SquadRouteHandler{
	//route-search circles for harmful heat, with a snapshot for live changes while walking (cf. ZapLoad)
	void FireLoad(SquadRoute r){
		let m=r.who;
		if(!SquadFire.On(m))return;
		let h=SquadFireHandler.Get();
		if(!h)return;
		h.Refresh();
		for(int i=0;i<h.hot.size();i++){
			let s=h.hot[i];
			if(!s||s==m)continue;
			double rr=SquadFire.Reach(m,s);
			if(rr<=0||abs(s.pos.z-m.pos.z)>rr)continue;
			r.firewho.push(s);r.firexx.push(s.pos.x);r.fireyy.push(s.pos.y);r.firerr.push(rr);
			if(level.Vec2Diff(s.pos.xy,r.from).length()<rr||level.Vec2Diff(s.pos.xy,r.to).length()<rr)continue; //start/goal may be inside; do not fail every route ask
			zcx.push(s.pos.x);zcy.push(s.pos.y);zcr.push(rr);
		}
	}
	//keep only the snapshot entries that touch the finished path: irrelevant distant fires must not churn this route
	void FireDone(SquadRoute r){
		for(int i=r.firewho.size()-1;i>=0;i--){
			bool hit=false;vector2 p=r.from;
			double pad=r.firerr[i]+128; //a route planned round the circle passes just outside it; still remember that fire
			for(int k=0;k<r.wx.size();k++){
				vector2 q=(r.wx[k],r.wy[k]);
				if(!(r.wflag[k]&(LK_TELE|LK_TELEOUT))&&SquadZap.SegDist((r.firexx[i],r.fireyy[i]),p,q)<pad){hit=true;break;}
				p=q;
			}
			if(!hit&&!(r.wflag.size()&&(r.wflag[r.wflag.size()-1]&(LK_TELE|LK_TELEOUT)))&&SquadZap.SegDist((r.firexx[i],r.fireyy[i]),p,r.to)<pad)hit=true;
			if(!hit){r.firewho.delete(i);r.firexx.delete(i);r.fireyy.delete(i);r.firerr.delete(i);}
		}
	}
}
