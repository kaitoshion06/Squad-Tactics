//Squad Tactics: AI log lines about any enemy's movement, and the key that logs a snapshot. Only reads the game: no random numbers, no CheckMove, so PCs with the log on and off stay the same
class SquadMobLog:StaticEventHandler{
	const STEPT=7;const STUCKT=70; //looks every 0.2 s; 2 s of trying
	array<HDMobBase> mon;array<double> sx,sy;array<int> tried,since;array<bool> told;
	int scanat,marks;
	static bool SeqIs(HDMobBase m,statelabel s){let st=m.FindState(s);return st&&m.InStateSequence(m.curstate,st);}
	static string Doing(HDMobBase m){
		if(m.health<1)return "dead";
		if(m.bdormant)return "dormant";
		if(SeqIs(m,"melee"))return "melee";
		if(SeqIs(m,"missile"))return "attacking";
		if(SeqIs(m,"pain"))return "in pain";
		if(SeqIs(m,"falldown"))return "down";
		if(SeqIs(m,"roam"))return "roaming";
		if(SeqIs(m,"see"))return "chasing";
		if(SeqIs(m,"spwander"))return "wandering";
		if(SeqIs(m,"spawn"))return "idle";
		return "other state";
	}
	static string Plan(HDMobBase m){
		let p=m.squadpainp;if(!p)return "";
		switch(p.kind){
		case SquadPainPlan.PN_PANIC:return "panic";
		case SquadPainPlan.PN_CHARGE:return "charge";
		case SquadPainPlan.PN_BACK:return "falling back";
		case SquadPainPlan.PN_ORDER:return "Pain order";
		case SquadPainPlan.PN_ROOM:return "holding the room";
		case SquadImpPlan.PI_CORPSE:return "going for a corpse";
		case SquadImpPlan.PI_BEHIND:return "staying behind a friend";
		case SquadImpPlan.PI_HIDE:return "hiding";
		case SquadImpPlan.PI_POUNCE:return "leap";
		case SquadImpPlan.PI_DUCK:return "ducking";
		case SquadImpPlan.PI_KEEP:return "keeping its distance";
		case SquadImpPlan.PI_SIDE:return "coming from the side";
		case SquadImpPlan.PI_STALK:return "stalking";
		case SquadImpPlan.PI_FOLLOW:return "following a friend";
		}
		return "plan "..p.kind;
	}
	//what stopped its last step
	static string Blk(HDMobBase m){
		if(m.blockingmobj)return m.blockingmobj.GetClassName()..String.Format(" at %d,%d",int(m.blockingmobj.pos.x),int(m.blockingmobj.pos.y));
		let l=m.blockingline;if(!l)return "nothing";
		string s=String.Format("line %d (%d,%d to %d,%d) ",l.Index(),int(l.v1.p.x),int(l.v1.p.y),int(l.v2.p.x),int(l.v2.p.y));
		if(!l.backsector)return s.."wall";
		vector2 c=(l.v1.p+l.v2.p)*0.5;
		double fa=l.frontsector.floorplane.ZAtPoint(c),fb=l.backsector.floorplane.ZAtPoint(c),ca=l.frontsector.ceilingplane.ZAtPoint(c),cb=l.backsector.ceilingplane.ZAtPoint(c);
		return s..String.Format("floors %d/%d, opening %d",int(fa),int(fb),int(min(ca,cb)-max(fa,fb)))..(l.flags&Line.ML_BLOCKING?", blocks everything":l.flags&Line.ML_BLOCKMONSTERS?", blocks monsters":"");
	}
	static string About(HDMobBase m){
		string s=Doing(m);
		string p=Plan(m);if(p!="")s=s..", plan: "..p..String.Format(" (step %d%s)",m.squadpainp.ph,m.squadpainp.straight?", straight":"");
		if(m.squadmw&&m.squadmw.on)s=s..String.Format(", way round to %d,%d%s",int(m.squadmw.to.x),int(m.squadmw.to.y),level.time<m.squadmw.off?" (paused)":"");
		let r=m.squadrw;
		if(r&&r.rt&&r.wi<r.rt.wx.size())s=s..String.Format(", route to %d,%d (point %d of %d)",int(r.rt.wx[r.wi]),int(r.rt.wy[r.wi]),r.wi+1,r.rt.wx.size());
		s=s..(m.target?", after "..(m.target.player?"a player":m.target.GetClassName().."")..(m.CheckSight(m.target,SF_IGNOREVISIBILITY)?" in view":" out of view"):", no target");
		return s..String.Format(", faces %d, moves %.1f m/s, last blocked by ",int(Actor.Normalize180(m.angle)),m.vel.xy.length()*TICRATE/HDCONST_ONEMETRE)..Blk(m);
	}
	//on its feet and meant to be getting nearer to a player now; shooting, clawing, flinching and roaming don't count either way
	static bool Trying(HDMobBase m){
		if(m.bdormant||m.isFrozen()||m.speed<=0||!m.target||!m.target.player||m.target.health<1||m.goal||m.bfrightened||!SeqIs(m,"see")||SeqIs(m,"roam"))return false;
		let p=m.squadpainp;
		if(p&&p.kind!=SquadPainPlan.PN_PANIC&&p.kind!=SquadPainPlan.PN_CHARGE&&p.kind!=SquadPainPlan.PN_ORDER)return false;
		if(m.SquadGrip())return false;
		return m.Distance2D(m.target)>m.meleerange+m.radius+m.target.radius+8;
	}
	void Clear(){mon.clear();sx.clear();sy.clear();tried.clear();since.clear();told.clear();scanat=0;}
	override void WorldLoaded(WorldEvent e){Clear();if(!e.IsSaveGame)marks=0;}
	override void WorldTick(){
		if(level.time%STEPT)return;
		if(!SquadAILog.LogOn()){if(mon.size())Clear();return;}
		if(gamestate!=GS_LEVEL)return;
		if(level.time>=scanat){ //our marines have their own lines
			scanat=level.time+TICRATE*2;
			let it=ThinkerIterator.Create("HDMobBase");HDMobBase m;
			while(m=HDMobBase(it.Next()))if(m.health>0&&m.bismonster&&!m.bfriendly&&!SquadLadder.IsMarine(m)&&mon.find(m)==mon.size()){mon.push(m);sx.push(m.pos.x);sy.push(m.pos.y);tried.push(0);since.push(level.time);told.push(false);}
		}
		for(int i=mon.size()-1;i>=0;i--){
			let m=mon[i];
			if(!m||m.health<1){mon.delete(i);sx.delete(i);sy.delete(i);tried.delete(i);since.delete(i);told.delete(i);continue;}
			if(level.Vec2Diff((sx[i],sy[i]),m.pos.xy).length()>(told[i]?37:15)){
				if(told[i])SquadAILog.Every(m,"unstuck",10,String.Format("moves again after %.1f s",(level.time-since[i])/double(TICRATE)));
				sx[i]=m.pos.x;sy[i]=m.pos.y;tried[i]=0;since[i]=level.time;told[i]=false;continue;
			}
			if(told[i]||!Trying(m))continue;
			tried[i]+=STEPT;
			if(tried[i]>=STUCKT){told[i]=true;SquadAILog.Every(m,"stuck",10,"STUCK, wants to reach "..(m.target==players[consoleplayer].mo?"you":"player "..(m.target.PlayerNumber()+1))..": "..About(m));}
		}
	}
	override void WorldThingDied(WorldEvent e){
		let m=HDMobBase(e.thing);if(!m||!SquadAILog.LogOn()||SquadLadder.IsMarine(m))return;
		int i=mon.find(m);bool st=i<mon.size()&&told[i];
		string p=Plan(m);if(p==""&&!st)return;
		SquadAILog.Mob(m,"died"..(p!=""?", plan: "..p:"")..(st?String.Format(", stuck for %.1f s",(level.time-since[i])/double(TICRATE)):""));
	}
	override void NetworkProcess(ConsoleEvent e){
		if(e.Name!="sqlog_mark"||e.Player!=consoleplayer||!playeringame[e.Player])return;
		if(!SquadAILog.LogOn()){Console.Printf("The AI log is off: turn it on in Squad Tactics AI.");return;}
		let p=players[e.Player].mo;if(!p)return;
		FLineTraceData t;double vh=players[e.Player].viewz-p.pos.z;
		p.LineTrace(p.angle,8000,p.pitch,TRF_NOSKY,offsetz:vh,data:t);
		let aim=HDMobBase(t.HitActor);
		array<HDMobBase> l;array<double> ld;
		let it=ThinkerIterator.Create("HDMobBase");HDMobBase m;
		while(m=HDMobBase(it.Next())){
			double d=m==aim?-1:p.Distance3D(m);
			if(m.health<1||!m.bismonster||d>30*HDCONST_ONEMETRE)continue;
			int k=0;while(k<l.size()&&ld[k]<=d)k++;
			l.insert(k,m);ld.insert(k,d);
		}
		marks++;
		SquadAILog.Log(String.Format("MARK %d | you at %d,%d,%d facing %d, aiming at %s %d,%d,%d | %d within 30 m",marks,int(p.pos.x),int(p.pos.y),int(p.pos.z),int(Actor.Normalize180(p.angle)),
			aim?aim.GetClassName().."":"the spot",int(t.HitLocation.x),int(t.HitLocation.y),int(t.HitLocation.z),l.size()));
		for(int i=0;i<min(l.size(),25);i++)SquadAILog.Mob(l[i],String.Format("MARK %d%s: ",marks,l[i]==aim?" (aimed at)":"")..About(l[i]));
		Console.Printf("Marked in the AI log (%d).",marks);
	}
}
