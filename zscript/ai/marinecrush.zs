//Marines and crushers (sector ceilings worked by a Ceiling mover, never doors). A planned route has its own wait (UnderCrusher, marineroute.zs);
//this covers every other move on foot: a marine stops at the edge unless there is time to get across. Berserk, kamikaze and running from a live
//frag ignore it. One that got hit by a crusher runs out from under it as soon as it can move, before any shooting.
extend class HDMobBase{
	int squadcrushat;bool squadcrushgo,squadcrushsoon; //hit by a crusher or about to be (level.time); running out from under it; not hit yet
	vector2 squadcrushto,squadcrushsafe;bool squadcrushhas,squadcrushsafeok;int squadcrushpick; //the spot out, last spot it stood clear of crushers, next look for a spot
	SquadRouteWalker squadcrushw;
	int squadcrwsec,squadcrwn,squadcrwt; //planned walks: the crusher it waits at (sector + 1), tics waited so far, last one
	bool SquadCrushSpot(vector2 v,double r=0){return SquadCrushHandler.Crushed(v,(r?r:radius)+8);} //no place to stop at or to put anything down
	//a post under a crusher: the nearest spot clear of it he can walk to from there, else the post as it is
	vector3 SquadPostClear(vector3 post){
		if(!SquadCrushSpot(post.xy))return post;
		let h=SquadRouteHandler.Get();if(!h||!h.done)return post;
		int from=h.Near(post.xy);if(from<0)return post;
		for(int k=1;k<=16;k++)for(int a=0;a<12;a++){
			vector2 v=post.xy+Actor.AngleToVector(a*30.,k*32.);
			if(SquadCrushSpot(v))continue;
			int p=h.PatchAt(v.x,v.y);
			if(p>=0&&h.SameWay(from,p,false)){
				SquadAILog.Every(self,"crushpost",10,String.Format("crusher: its post is under one, moves it %.1f m",level.Vec2Diff(post.xy,v).length()/HDCONST_ONEMETRE));
				return (v,h.FloorOf(p));
			}
		}
		return post;
	}
	virtual bool SquadCrushReckless(){return squadzerkend!=0;}
	virtual void SquadCrushOut(){setstatelabel("see");} //free to move again: drops what it was doing
}
class SquadCrushHandler:EventHandler{
	array<Sector> cs;array<Ceiling> cm;array<double> bx0,by0,bx1,by1; //every sector with a ceiling mover, and its box
	array<HDMobBase> ms;
	static SquadCrushHandler Get(){return SquadCrushHandler(EventHandler.Find("SquadCrushHandler"));}
	void Scan(){
		cs.clear();cm.clear();bx0.clear();by0.clear();bx1.clear();by1.clear();
		let it=ThinkerIterator.Create("Ceiling",Thinker.STAT_SECTOREFFECT);Ceiling c;
		while(c=Ceiling(it.Next())){
			let s=c.GetSector();if(!s||Locked(c))continue;
			double x0=1e9,y0=1e9,x1=-1e9,y1=-1e9;
			for(int i=0;i<s.lines.size();i++){let l=s.lines[i];x0=min(x0,l.v1.p.x,l.v2.p.x);x1=max(x1,l.v1.p.x,l.v2.p.x);y0=min(y0,l.v1.p.y,l.v2.p.y);y1=max(y1,l.v1.p.y,l.v2.p.y);}
			cs.push(s);cm.push(c);bx0.push(x0);by0.push(y0);bx1.push(x1);by1.push(y1);
		}
	}
	//the box of half width r at p touches sector i
	bool Touch(int i,vector2 p,double r){
		if(p.x+r<bx0[i]||p.x-r>bx1[i]||p.y+r<by0[i]||p.y-r>by1[i])return false;
		for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++)if(level.PointInSector(p+(x*r,y*r))==cs[i])return true;
		return false;
	}
	bool Clear(vector2 p,double r){for(int i=0;i<cs.size();i++)if(cm[i]&&Touch(i,p,r))return false;return true;}
	//a body lying or standing under a crusher, running or paused (never a ceiling that moves once and stays)
	static bool Under(Actor a){
		let h=Get();if(!h||!a)return false;
		for(int i=0;i<h.cs.size();i++)if(h.cm[i]&&h.cm[i].IsCrusher()&&h.Touch(i,a.pos.xy,a.radius))return true;
		return false;
	}
	//a body of half width r at p would be under a crusher, running or paused
	static bool Crushed(vector2 p,double r){
		let h=Get();if(!h)return false;
		for(int i=0;i<h.cs.size();i++)if(h.cm[i]&&h.cm[i].IsCrusher()&&h.Touch(i,p,r))return true;
		return false;
	}
	//tics until ceiling i is too low for a body this tall: 0 = now, -1 = never (stopped, or going up for good)
	double Left(int i,double tall){
		let c=cm[i];int d=c.getDirection();double room=cs[i].CenterCeiling()-cs[i].CenterFloor()-tall-4;
		if(room<=0)return 0;
		if(!d||d>0&&!c.IsCrusher())return -1;
		if(d<0)return cs[i].CenterFloor()+tall+4<=c.m_BottomHeight?-1:room/max(c.m_Speed,0.01);
		double top=max(c.m_TopHeight-cs[i].CenterCeiling(),0);
		return top/max(c.m_Speed,0.01)+(room+top)/max(c.m_Speed1,0.01);
	}
	//would a step by v take it under a crusher with too little time to get across? Every crusher sector on the way counts (one made of several
	//sectors side by side); separate pieces of one joined sector are separate: only floor its body really passes over is looked at
	bool StopsAt(HDMobBase m,vector2 v){
		double l=v.length();if(l<0.01)return false;
		vector2 u=v/l,np=m.pos.xy+v+u*6;
		if(Clear(np,m.radius))return false;
		for(int i=0;i<cs.size();i++)if(cm[i]&&Left(i,m.height)>=0&&Touch(i,m.pos.xy,m.radius))return false; //already under one: on it goes
		array<double> far;for(int i=0;i<cs.size();i++)far.push(-1);
		for(double d=0;d<1024;d+=16){
			bool any=false;
			for(int i=0;i<cs.size();i++)if(cm[i]&&Touch(i,np+u*d,m.radius)){any=true;far[i]=d+16;}
			if(!any)break;
		}
		double pace=clamp(l,1,max(m.speed,1)*0.29); //as fast as it goes now
		for(int i=0;i<cs.size();i++){
			if(far[i]<0)continue;
			double t=Left(i,m.height);if(t<0)continue;
			if(!m.target||t<far[i]/pace*1.3+8)return true; //no target: nothing to cross for
		}
		return false;
	}
	//a jump or climb along u that ends at p: a crusher there comes down before it has landed and walked on out from under it
	static bool LandEarly(HDMobBase m,vector2 p,vector2 u){
		let h=Get();if(!h||!h.cs.size()||m.SquadCrushReckless()||h.Clear(p,m.radius))return false;
		array<double> far;for(int i=0;i<h.cs.size();i++)far.push(-1);
		for(double d=0;d<1024;d+=16){
			bool any=false;
			for(int i=0;i<h.cs.size();i++)if(h.cm[i]&&h.Touch(i,p+u*d,m.radius)){any=true;far[i]=d+16;}
			if(!any)break;
		}
		for(int i=0;i<h.cs.size();i++){
			if(far[i]<0)continue;
			double t=h.Left(i,m.height);if(t>=0&&t<30+far[i]/(max(m.speed,1)*0.29)*1.3+8)return true; //30: about a second in the air
		}
		return false;
	}
	//sector s is too low before need tics are over (planned routes, marineroute.zs)
	static bool Early(Sector s,double tall,double need){
		let h=Get();if(!h)return false;
		for(int i=0;i<h.cs.size();i++)if(h.cs[i]==s&&h.cm[i]){double t=h.Left(i,tall);return t>=0&&t<need;}
		return false;
	}
	static bool Runs(Sector s){let c=Ceiling(s.ceilingdata);return c&&c.getDirection()!=0&&!Locked(c);}
	static bool Locked(Ceiling c){return c.m_Speed<=0&&c.m_Speed1<=0;} //never moves: what HD leaves on a busted door
	static bool Stops(HDMobBase m,vector2 v){let h=Get();return h&&h.cs.size()&&!m.SquadCrushReckless()&&h.StopsAt(m,v);}
	static bool Ready(HDMobBase m){
		return HDMobBase.inpainablesequence(m)&&!m.InStateSequence(m.curstate,m.FindState("pain"))&&!m.InStateSequence(m.curstate,m.FindState("standup"))&&(m.pos.z<=m.floorz||m.bonmobj);
	}
	//nearest spot clear of every crusher it can walk straight to. Looks at half its height: the ceiling may still be on it
	bool PickOut(HDMobBase m){
		double full=m.height,best=1e9;bool ta=m.bTHRUACTORS;m.bTHRUACTORS=true;m.A_SetSize(-1,min(full,16));
		for(int a=0;a<24;a++){
			vector2 u=Actor.AngleToVector(a*15.);double z=m.pos.z;
			for(double d=8;d<min(best,1024.);d+=8){
				vector2 p=m.pos.xy+u*d;
				if(!m.CheckMove(p,PCM_DROPOFF))break;
				double fz=level.PointInSector(p).floorplane.ZAtPoint(p);
				if(abs(fz-z)>m.maxstepheight)break;
				z=fz;
				if(Clear(p,m.radius+8)){best=d;m.squadcrushto=p;break;}
			}
		}
		m.A_SetSize(-1,full);m.bTHRUACTORS=ta;
		return best<1e9;
	}
	//standing or fighting under one: only just enough time left to reach the nearest way out
	bool Soon(HDMobBase m){
		double t=1e9;
		for(int i=0;i<cs.size();i++)if(cm[i]){double q=Left(i,m.height);if(q>=0&&q<t&&Touch(i,m.pos.xy,m.radius))t=q;}
		if(t>TICRATE*5||!PickOut(m))return false;
		m.squadcrushhas=true;m.squadcrushpick=level.time+10;
		return t<level.Vec2Diff(m.pos.xy,m.squadcrushto).length()/(max(m.speed,1)*0.29)*1.3+20;
	}
	void Done(HDMobBase m){
		m.squadcrushat=0;m.squadcrushgo=false;m.squadcrushsoon=false;m.squadcrushhas=false;m.squadcrushpick=0;
		if(m.squadcrushw)m.squadcrushw.Destroy();
	}
	void RunOut(HDMobBase m){
		if(Clear(m.pos.xy,m.radius+4)){
			if(m.squadcrushgo){m.vel.xy*=0.3;SquadAILog.Mob(m,String.Format("crusher: out from under it after %.1f s",(level.time-m.squadcrushat)/double(TICRATE)));}
			Done(m);return;
		}
		if(!Ready(m))return; //hurt, down or getting up
		if(!m.squadcrushgo){m.squadcrushgo=true;SquadAILog.Mob(m,m.squadcrushsoon?"crusher: about to come down on it, runs out":"crusher: hit by it, runs out from under it");m.SquadCrushOut();}
		if(m.squadcrushw&&(m.squadcrushw.status<0||m.squadcrushw.status==2)){m.squadcrushw.Destroy();m.squadcrushpick=level.time+TICRATE;} //gave up: tries again in 1 s
		if(level.time>=m.squadcrushpick){
			m.squadcrushpick=level.time+10;m.squadcrushhas=PickOut(m);
			if(m.squadcrushhas){if(m.squadcrushw)m.squadcrushw.Destroy();}
			else if(!m.squadcrushw&&m.squadcrushsafeok)m.squadcrushw=SquadRouteWalker.Go(m,m.squadcrushsafe,1.,true); //round a bend: back the way it came
		}
		if(!m.squadcrushhas)return;
		vector2 to=level.Vec2Diff(m.pos.xy,m.squadcrushto);double l=to.length();
		if(l<1){m.squadcrushpick=0;return;}
		m.vel.xy=to/l*min(max(m.speed,1)*0.29,l);
		m.angle+=clamp(Actor.deltaangle(m.angle,atan2(to.y,to.x)),-20,20);
	}
	override void WorldTick(){
		if(!(level.time%8)){
			Scan();
			if(!cs.size())for(int i=0;i<ms.size();i++)if(ms[i]&&ms[i].squadcrushat)Done(ms[i]); //the last one stopped for good: free again
			ms.clear();
			if(cs.size()){let it=ThinkerIterator.Create("HDMobBase");HDMobBase m;while(m=HDMobBase(it.Next()))if(m.health>0&&m.SquadTough())ms.push(m);}
		}
		if(!cs.size())return;
		for(int i=0;i<ms.size();i++){
			let m=ms[i];if(!m)continue;if(m.health<1){if(m.squadcrushat)Done(m);continue;}if(m.bdormant)continue;
			bool near=false;
			for(int k=0;k<cs.size()&&!near;k++)near=cm[k]&&m.pos.x>bx0[k]-64&&m.pos.x<bx1[k]+64&&m.pos.y>by0[k]-64&&m.pos.y<by1[k]+64;
			if(!near){if(m.squadcrushat)Done(m);continue;}
			if(Clear(m.pos.xy,m.radius+4)){m.squadcrushsafe=m.pos.xy;m.squadcrushsafeok=true;}
			if(!m.squadcrushat)for(int k=0;k<cs.size();k++)if(cm[k]&&cs[k].ceilingplane.ZAtPoint(m.pos.xy)<m.pos.z+m.height-1&&Touch(k,m.pos.xy,m.radius)){ //it came down on him (armour can soak up all of the damage, so no damage event)
				m.squadcrushat=level.time;m.squadcrushpick=0;m.squadcrushhas=false;break;
			}
			if(!m.squadcrushat&&(level.time+i)%8==0&&!m.SquadCrushReckless()&&!m.SquadRwActive()&&Ready(m)&&Soon(m)){m.squadcrushat=level.time;m.squadcrushsoon=true;}
			if(m.squadcrushat){RunOut(m);continue;}
			vector2 v=m.vel.xy;
			if(v==(0,0)||v.length()>12||!Ready(m)||m.SquadRwActive()||m.SquadCrushReckless())continue; //flung, or walking a planned route (waits by itself)
			if(!StopsAt(m,v))continue;
			if(v.x&&!StopsAt(m,(v.x,0)))m.vel.xy=(v.x,0); //along its edge
			else if(v.y&&!StopsAt(m,(0,v.y)))m.vel.xy=(0,v.y);
			else m.vel.xy=(0,0);
			SquadAILog.Every(m,"crushwait",5,"crusher: no time to get across, stays out from under it");
		}
	}
}
