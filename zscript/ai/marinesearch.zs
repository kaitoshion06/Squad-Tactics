// Squad Tactics: marines search for you (sqai_search). The last thing a marine does after you: it has no idea where you are and your
// last known spot was checked and found empty, by it or a teammate (SquadSearchHandler.Checked: stood on it or saw it from within 8 m).
// Every ready marine within sqai_srchgroup m of that spot joins one search: the nearest sqai_srchguard in 10 guard the spot (never a lone
// marine, always one searcher), the rest walk to the rooms round it one by one and look round in each (rooms = touching sectors joined
// unless a door or an opening under 2 m splits them, built once per map after the route map). Seeing you, hearing you, a teammate's report
// or a hit from you ends it (the normal fight). Time up by morale (sqai_srch*), then sqai_srchstay in 10 stay put and the rest walk back
// to where each lost you and wait there. Searchers bring idle teammates they see along; a marine that sees a teammate's body you made
// joins or starts one.
class SquadSearchGroup play{
	actor pl;vector3 spot;vector2 dir;int began,ring,spotroom;
	array<HDMobBase> mem;
	array<int> rooms,rlp;array<double> rdist;array<HDMobBase> rown;array<bool> rdone,rcamp; //candidate rooms: look spot (route map patch), walk from the spot, who claimed it, checked, a camp spot of yours in it
	array<double> rx,ry;transient bool mapok; //where the look spots are: a loaded save makes the map anew, with other numbers
	void Spots(SquadSearchHandler sh,SquadRouteHandler h){
		if(!mapok){
			mapok=true;
			for(int i=0;i<rlp.size();i++){
				int p=i<rx.size()?h.Near((rx[i],ry[i])):-1;
				if(p<0||p>=sh.parea.size()){rlp[i]=0;rdone[i]=true;continue;}
				rlp[i]=p;rooms[i]=sh.parea[p];
			}
			spotroom=sh.RoomAt(spot.xy);
		}
		rx.clear();ry.clear();for(int i=0;i<rlp.size();i++){rx.push(h.px[rlp[i]]);ry.push(h.py[rlp[i]]);}
	}
	int Live(){int n=0;for(int i=0;i<mem.size();i++){let m=mem[i];if(m&&m.health>0&&m.SquadSrGroupOf()==self)n++;}return n;}
	int Guards(){int n=0;for(int i=0;i<mem.size();i++){let m=mem[i];if(m&&m.health>0&&m.SquadSrGroupOf()==self&&m.SquadSrPhase()==1)n++;}return n;}
	static int WantGuards(int n){return n<2?0:clamp(int(n*sqai_srchguard/10.+0.5),0,n-1);} //rounded, a lone marine never guards, always one searcher
	int RoleFor(){return Guards()<WantGuards(Live()+1)?1:2;} //a late joiner guards while the group is short of guards
	void Add(HDMobBase m,int role){if(mem.find(m)>=mem.size())mem.push(m);m.SquadSrJoin(self,role);}
	void Release(HDMobBase m){for(int i=0;i<rown.size();i++)if(rown[i]==m)rown[i]=null;}
	//best room for m: nearest walk from the spot first, a camp spot of yours first, the way you were heading a little earlier, then near m
	int Claim(HDMobBase m){
		let sh=SquadSearchHandler.Get();let h=SquadRouteHandler.Get();
		if(!sh||!h||!h.done||!sh.roomsok)return -1;
		int gm=h.Near(m.pos.xy);if(gm<0)return -1;
		bool jp=sqai_rtjump&&m.SquadRtJumps();double mt=HDCONST_ONEMETRE;
		int best=-1;double bs=0;
		for(int i=0;i<rooms.size();i++){
			if(rdone[i]||GasOn(i)||m.SquadSrAsk(HDMobBase.SRA_SKIPS,i))continue; //gas in it: left alone till it's gone
			let o=rown[i];if(o&&o!=m&&o.health>0&&o.SquadSrGroupOf()==self&&o.SquadSrPhase()==2)continue;
			int lp=rlp[i];if(!h.SameWay(gm,lp,jp))continue;
			vector2 at=(h.px[lp],h.py[lp]);
			double s=rdist[i]+level.Vec2Diff(m.pos.xy,at).length()*0.5;
			if(rcamp[i])s-=15*mt;
			if(dir!=(0,0)){vector2 d=level.Vec2Diff(spot.xy,at);double l=d.length();if(l>1&&(d/l)dot dir>0.5)s-=4*mt;}
			if(best<0||s<bs){best=i;bs=s;}
		}
		if(best>=0)rown[best]=m;
		return best;
	}
	bool AllDone(){for(int i=0;i<rooms.size();i++)if(!rdone[i]&&!GasOn(i))return false;return true;}
}

//a last known spot of you with smoke on it: who waits outside for it, and the one marine that walks in to look
class SquadSmokeSpot play{
	actor pl;vector3 at;HDMobBase walker;int next,seen; //next: earliest next roll; seen: last time a marine waited for it
	array<HDMobBase> mem;
	bool Busy(HDMobBase m){return walker&&walker!=m&&walker.health>0&&walker.SquadSrAsk(HDMobBase.SRA_CHECKING);}
}

class SquadSearchHandler:EventHandler{
	array<SquadSmokeSpot> smks;
	SquadSmokeSpot SmokeSpot(actor pl,vector3 p){
		for(int i=0;i<smks.size();i++){let s=smks[i];if(s&&s.pl==pl&&level.Vec2Diff(s.at.xy,p.xy).length()<8*HDCONST_ONEMETRE)return s;}
		let s=new("SquadSmokeSpot");s.pl=pl;s.at=p;s.seen=level.time;s.next=level.time+TICRATE*5;smks.push(s); //the first 5 s: each rolls by itself (SquadSmokeFace)
		return s;
	}
	//every 5 s without a marine in there: the nearest willing one of those waiting goes in (high and normal morale only)
	void SmokeTick(){
		for(int i=smks.size()-1;i>=0;i--){
			let s=smks[i];
			if(s.walker&&!s.Busy(null)){s.walker=null;s.next=max(s.next,level.time+TICRATE*5);} //dead, back out or there
			for(int k=s.mem.size()-1;k>=0;k--){let m=s.mem[k];if(!m||m.health<1||m.target!=s.pl||!m.SquadSrAsk(HDMobBase.SRA_WAITS))s.mem.delete(k);}
			if(!s.pl||s.pl.health<1||!s.walker&&!s.mem.size()&&level.time-s.seen>TICRATE*5){smks.delete(i);continue;}
			if(s.walker||level.time<s.next||!s.mem.size())continue;
			s.next=level.time+TICRATE*5;
			array<HDMobBase> o;array<double> od;
			for(int k=0;k<s.mem.size();k++){
				let m=s.mem[k];if(!m.SquadSrAsk(HDMobBase.SRA_CHECKOK))continue;
				double d=level.Vec2Diff(m.pos.xy,m.lasttargetpos.xy).length();int j=0;while(j<od.size()&&od[j]<=d)j++;
				o.insert(j,m);od.insert(j,d);
			}
			for(int k=0;k<o.size();k++)if(o[k].SquadSrAsk(HDMobBase.SRA_ROLL)){s.walker=o[k];o[k].SquadSrAsk(HDMobBase.SRA_GO);break;}
		}
	}
	array<SquadSearchGroup> groups;
	array<actor> cpl;array<double> cx,cy,cz;array<int> cat; //last known spots checked empty: whose, where (floor height), when
	array<actor> bodies,killers; //marines you killed (a body seen later starts or joins a search)
	transient array<int> roomof,parea;transient array<double> rmx,rmy;transient bool roomsok;transient int nrooms,nareas; //per sector: its room; per route patch: its search area; per area: the middle of its walkable ground
	static SquadSearchHandler Get(){return SquadSearchHandler(EventHandler.Find("SquadSearchHandler"));}
	static double FloorAt(vector2 v){return level.PointInSector(v).floorplane.ZatPoint(v);}
	void Checked(actor pl,vector3 p){
		double fz=FloorAt(p.xy);
		for(int i=0;i<cpl.size();i++)if(cpl[i]==pl&&level.Vec2Diff(p.xy,(cx[i],cy[i])).length()<2*HDCONST_ONEMETRE&&abs(cz[i]-fz)<SquadRouteHandler.RT_STEP){cat[i]=level.time;return;}
		cpl.push(pl);cx.push(p.x);cy.push(p.y);cz.push(fz);cat.push(level.time);
	}
	//p checked empty at or after since (within 4 m, same floor)
	bool IsChecked(actor pl,vector3 p,int since){
		double fz=FloorAt(p.xy);
		for(int i=0;i<cpl.size();i++)if(cpl[i]==pl&&cat[i]>=since&&level.Vec2Diff(p.xy,(cx[i],cy[i])).length()<4*HDCONST_ONEMETRE&&abs(cz[i]-fz)<SquadRouteHandler.RT_STEP*2)return true;
		return false;
	}
	//a search for pl round a spot within sqai_srchgroup m of p
	SquadSearchGroup Near(actor pl,vector3 p){
		for(int i=0;i<groups.size();i++){let g=groups[i];if(g&&g.pl==pl&&level.Vec2Diff(g.spot.xy,p.xy).length()<=sqai_srchgroup*HDCONST_ONEMETRE)return g;}
		return null;
	}
	int blindat; //level.time a marine that can't see you shouted your spot (a blind burst at where you showed: no news for searchers)
	static void Shout(HDMobBase m){if(m.targetinsight)return;let sh=Get();if(sh)sh.blindat=level.time;}
	int RoomAt(vector2 v){if(!roomsok)return -1;let h=SquadRouteHandler.Get();int p=h?h.Near(v):-1;return p>=0&&p<parea.size()?parea[p]:-1;} //its search area
	//new search from m's last known spot: every ready marine within sqai_srchgroup m joins, the nearest ones guard (alone: m only)
	SquadSearchGroup Start(HDMobBase m,bool alone=false){
		let g=new("SquadSearchGroup");g.mapok=true;
		g.pl=m.target;g.spot=m.lasttargetpos;g.began=level.time;g.spotroom=RoomAt(g.spot.xy);
		vector2 v=m.SquadSrSeenVel();if(v.length()>1)g.dir=v.unit();
		groups.push(g);
		array<HDMobBase> got;array<double> gd;
		got.push(m);gd.push(level.Vec2Diff(m.pos.xy,g.spot.xy).length());
		if(!alone){
			double r=sqai_srchgroup*HDCONST_ONEMETRE;
			let it=BlockThingsIterator.CreateFromPos(g.spot.x,g.spot.y,g.spot.z,0,r,false);
			while(it.Next()){
				let o=HDMobBase(it.thing);
				if(!o||o==m||o.health<1||o.bfriendly!=m.bfriendly||got.find(o)<got.size())continue;
				double d=level.Vec2Diff(o.pos.xy,g.spot.xy).length();
				if(d>r||!o.SquadSrJoinOk(g.pl))continue;
				int k=0;while(k<gd.size()&&gd[k]<=d)k++;
				got.insert(k,o);gd.insert(k,d);
			}
		}
		int ng=SquadSearchGroup.WantGuards(got.size());
		for(int i=0;i<got.size();i++){vector3 c=got[i].SquadSrCampAt();if(c!=(0,0,0)){int rc=RoomAt(c.xy);if(rc>=0&&campr.find(rc)>=campr.size())campr.push(rc);}}
		Fill(g);
		for(int i=0;i<got.size();i++)g.Add(got[i],i<ng?1:2);
		SquadAILog.Mob(m,String.Format("search: starts (%d marines, %d guard, %d rooms near)",got.size(),ng,g.rooms.size()));
		campr.clear();
		return g;
	}
	array<int> campr; //rooms holding a camp spot of yours (filled by Start for Fill)
	//candidate rooms: walking ground within sqai_srchreach m of walking (x ring) from the spot, not the spot's own room (the guards have it);
	//look spot = the reached spot nearest the room's middle (always one it can walk to from your last spot)
	void Fill(SquadSearchGroup g){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done||!roomsok)return;
		array<int> op;array<double> od,bd;
		double maxd=sqai_srchreach*HDCONST_ONEMETRE*(g.ring+1);
		if(h.Reach(g.spot.xy,maxd,op,od,8000)<0)return;
		int n0=g.rooms.size();
		for(int i=0;i<op.size();i++){
			int p=op[i];if(p>=parea.size())continue;
			int r=parea[p];if(r<0||r==g.spotroom)continue;
			double d=(h.px[p]-rmx[r],h.py[p]-rmy[r]).length();
			int k=g.rooms.find(r);
			if(k<n0)continue; //from an earlier ring: kept as it was
			if(k<g.rooms.size()){if(d<bd[k-n0]){bd[k-n0]=d;g.rlp[k]=p;g.rdist[k]=od[i];}continue;}
			g.rooms.push(r);g.rlp.push(p);g.rdist.push(od[i]);g.rown.push(null);g.rdone.push(false);g.rcamp.push(campr.find(r)<campr.size());bd.push(d);
		}
	}
	//rooms: touching sectors join unless a door or blocking line splits them or their opening (all lines between the two) is under 2 m
	//wide or too low to walk; leftovers under 4 square metres (door frames) join their biggest neighbour. Middle: of its walkable patches
	//sectors joined by openings w or wider = one room; ids: per sector, its room
	static int RoomIds(array<double> ar,array<int> pa,array<int> pb,array<double> pw,double w,out array<int> ids){
		int ns=level.sectors.size();double mt=HDCONST_ONEMETRE;
		array<int> uf;uf.resize(ns);for(int i=0;i<ns;i++)uf[i]=i;
		for(int i=0;i<pa.size();i++)if(pw[i]>=w)Union(uf,pa[i],pb[i]);
		array<double> ra;ra.resize(ns);for(int i=0;i<ns;i++)ra[i]=0;
		for(int i=0;i<ns;i++)ra[Root(uf,i)]+=abs(ar[i])/2;
		for(int i=0;i<level.lines.size();i++){ //small leftovers: into the biggest room next to them
			Line ln=level.lines[i];if(!ln.frontsector||!ln.backsector)continue;
			int f=Root(uf,ln.frontsector.Index()),bk=Root(uf,ln.backsector.Index());if(f==bk)continue;
			bool fs=ra[f]<4*mt*mt,bs=ra[bk]<4*mt*mt;
			if(fs&&!bs||fs&&bs&&ra[bk]>=ra[f]){uf[f]=bk;ra[bk]+=ra[f];}
			else if(bs){uf[bk]=f;ra[f]+=ra[bk];}
		}
		ids.resize(ns);array<int> id;id.resize(ns);for(int i=0;i<ns;i++)id[i]=-1;
		int n=0;
		for(int i=0;i<ns;i++){int r=Root(uf,i);if(id[r]<0)id[r]=n++;ids[i]=id[r];}
		return n;
	}
	void BuildRooms(SquadRouteHandler h){
		int ns=level.sectors.size();double mt=HDCONST_ONEMETRE;
		array<double> ar;ar.resize(ns);
		for(int i=0;i<ns;i++)ar[i]=0;
		int cap=1024;while(cap<level.lines.size()*4)cap<<=1;
		array<int> hk;hk.resize(cap);for(int i=0;i<cap;i++)hk[i]=-1;
		array<int> pa,pb;array<double> pw;
		for(int i=0;i<level.lines.size();i++){
			Line ln=level.lines[i];
			vector2 a=ln.v1.p,b=ln.v2.p;double cr=a.x*b.y-b.x*a.y;
			int f=ln.frontsector?ln.frontsector.Index():-1,bk=ln.backsector?ln.backsector.Index():-1;
			if(f>=0)ar[f]+=cr;if(bk>=0)ar[bk]-=cr;
			if(f<0||bk<0||f==bk||ln.flags&Line.ML_BLOCKING)continue;
			if(SquadRouteHandler.DoorSpecial(ln)||Door(h,ln.frontsector)||Door(h,ln.backsector))continue;
			vector2 mid=(a+b)/2;
			double gap=min(ln.frontsector.ceilingplane.ZatPoint(mid),ln.backsector.ceilingplane.ZatPoint(mid))-max(ln.frontsector.floorplane.ZatPoint(mid),ln.backsector.floorplane.ZatPoint(mid));
			if(gap<SquadRouteHandler.RT_H)continue;
			int lo=min(f,bk),hi=max(f,bk),key=lo*ns+hi,sl=(key*40503)&(cap-1);
			while(hk[sl]>=0&&(pa[hk[sl]]!=lo||pb[hk[sl]]!=hi))sl=(sl+1)&(cap-1);
			if(hk[sl]<0){hk[sl]=pa.size();pa.push(lo);pb.push(hi);pw.push(0);}
			pw[hk[sl]]+=(b-a).length();
		}
		nwide=RoomIds(ar,pa,pb,pw,4*mt,wideof);nrooms=RoomIds(ar,pa,pb,pw,2*mt,roomof);
		//search areas: a room over 24 m across splits into 16 m squares (a big hall or yard has far corners worth a look); squares with
		//under 6 walkable patches (slivers along walls) aren't searched
		int np=h.px.size();double cs=16*mt;
		array<double> x0,y0,x1,y1;x0.resize(nrooms);y0.resize(nrooms);x1.resize(nrooms);y1.resize(nrooms);
		for(int i=0;i<nrooms;i++){x0[i]=y0[i]=1e9;x1[i]=y1[i]=-1e9;}
		for(int p=0;p<np;p++){if(!h.lknum[p])continue;int r=roomof[h.psec[p]];x0[r]=min(x0[r],h.px[p]);x1[r]=max(x1[r],h.px[p]);y0[r]=min(y0[r],h.py[p]);y1[r]=max(y1[r],h.py[p]);}
		array<int> base,cw;base.resize(nrooms);cw.resize(nrooms);int tot=0;
		for(int i=0;i<nrooms;i++){
			base[i]=tot;
			if(x0[i]>x1[i]){cw[i]=1;tot++;continue;}
			if(max(x1[i]-x0[i],y1[i]-y0[i])<=24*mt){cw[i]=0;tot++;continue;} //cw 0: one area
			cw[i]=int((x1[i]-x0[i])/cs)+1;tot+=cw[i]*(int((y1[i]-y0[i])/cs)+1);
		}
		array<int> cell,cn;cell.resize(np);cn.resize(tot);for(int i=0;i<tot;i++)cn[i]=0;
		for(int p=0;p<np;p++){
			cell[p]=-1;if(!h.lknum[p])continue;int r=roomof[h.psec[p]];
			int c=base[r];if(cw[r])c+=int((h.px[p]-x0[r])/cs)+int((h.py[p]-y0[r])/cs)*cw[r];
			cell[p]=c;cn[c]++;
		}
		array<int> aid;aid.resize(tot);for(int i=0;i<tot;i++)aid[i]=-1;
		nareas=0;parea.resize(np);
		for(int p=0;p<np;p++){int c=cell[p];parea[p]=-1;if(c<0||cn[c]<6)continue;if(aid[c]<0)aid[c]=nareas++;parea[p]=aid[c];}
		array<int> sn;sn.resize(nareas);rmx.resize(nareas);rmy.resize(nareas);
		for(int i=0;i<nareas;i++){rmx[i]=rmy[i]=0;sn[i]=0;}
		for(int p=0;p<np;p++){int a=parea[p];if(a<0)continue;rmx[a]+=h.px[p];rmy[a]+=h.py[p];sn[a]++;}
		for(int i=0;i<nareas;i++)if(sn[i]){rmx[i]/=sn[i];rmy[i]/=sn[i];}
		deads.clear();smalls.clear();
		roomsok=true;
	}
	static bool Door(SquadRouteHandler h,Sector s){return h.Moves(s)&&!h.IsLift(s);} //a sector whose ceiling moves (doors, crushers): splits rooms
	static int Root(array<int> uf,int i){while(uf[i]!=i){uf[i]=uf[uf[i]];i=uf[i];}return i;}
	static void Union(array<int> uf,int a,int b){a=Root(uf,a);b=Root(uf,b);if(a!=b)uf[a]=b;}
	override void WorldTick(){
		if(!roomsok&&!(level.time&7)){let h=SquadRouteHandler.Get();if(h&&h.done)BuildRooms(h);}
		if(level.time&7)return;
		SmokeTick();
		for(int i=groups.size()-1;i>=0;i--){
			let g=groups[i];
			if(!g){groups.delete(i);continue;}
			if(roomsok){let h=SquadRouteHandler.Get();if(h&&h.done)g.Spots(self,h);}
			for(int k=g.mem.size()-1;k>=0;k--){let m=g.mem[k];if(!m||m.health<1||m.SquadSrGroupOf()!=g){g.Release(m);g.mem.delete(k);}}
			if(!g.mem.size()||!g.pl||g.pl.health<1){for(int k=0;k<g.mem.size();k++)g.mem[k].SquadSrLeft();groups.delete(i);continue;}
			bool all=true;for(int k=0;all&&k<g.mem.size();k++)all=g.mem[k].SquadSrPhase()==6;
			if(all){After(g);groups.delete(i);}
		}
		if(!(level.time%TICRATE)){
			for(int i=cpl.size()-1;i>=0;i--)if(!cpl[i]||level.time-cat[i]>TICRATE*120){cpl.delete(i);cx.delete(i);cy.delete(i);cz.delete(i);cat.delete(i);}
			for(int i=bodies.size()-1;i>=0;i--)if(!bodies[i]||bodies[i].health>0||!killers[i]){bodies.delete(i);killers.delete(i);}
		}
	}
	//whole group's time up: sqai_srchstay in 10 stay where they are (guards first, odd numbers round up), the rest walk back; lone: a roll
	void After(SquadSearchGroup g){
		array<HDMobBase> o;
		for(int k=0;k<g.mem.size();k++)if(g.mem[k].SquadSrAsk(HDMobBase.SRA_GUARD))o.push(g.mem[k]);
		for(int k=0;k<g.mem.size();k++)if(!g.mem[k].SquadSrAsk(HDMobBase.SRA_GUARD))o.push(g.mem[k]);
		int n=o.size(),stay=n==1?(frandom(0,10)<sqai_srchstay?1:0):clamp(int(ceil(n*sqai_srchstay/10.-0.001)),0,n);
		for(int k=0;k<n;k++)o[k].SquadSrAfter(k<stay);
	}
	override void WorldThingDied(WorldEvent e){
		let d=HDMobBase(e.Thing);
		if(!d||!d.SquadTough()||d.bfriendly)return;
		actor k=e.Inflictor;
		if(k&&(k.bmissile||k is "HDBulletActor"))k=k.target; //shot or blast: the shooter
		if(!HDMobBase.SquadIsPlayer(k))k=HDMobBase.SquadIsPlayer(d.target)?d.target:null; //bled out after your hit
		if(!k)return;
		bodies.push(d);killers.push(k);
		if(bodies.size()>64){bodies.delete(0);killers.delete(0);}
	}
	override void WorldThingDamaged(WorldEvent e){
		let m=HDMobBase(e.Thing);
		if(m&&e.DamageSource&&HDMobBase.SquadIsPlayer(e.DamageSource)&&m.health>0&&e.DamageType!="bleedout"&&e.DamageType!="invisiblebleedout")m.SquadSrHit(e.DamageSource);
	}
}

extend class HDMobBase{
	enum SquadSrStage{SSR_GUARD=1,SSR_SEARCH,SSR_STAY,SSR_BACK,SSR_WAIT,SSR_DONE}
	virtual void SquadSrTick(){} //every tic (SquadRushHandler's marine loop)
	virtual int SquadSrPhase(){return 0;}
	virtual SquadSearchGroup SquadSrGroupOf(){return null;}
	virtual bool SquadSrJoinOk(actor pl){return false;}
	virtual void SquadSrJoin(SquadSearchGroup g,int role){}
	virtual void SquadSrAfter(bool stay){}
	virtual void SquadSrLeft(){}
	virtual void SquadSrHit(actor by){}
	enum SquadSrQuestion{SRA_GUARD,SRA_WAITS,SRA_CHECKING,SRA_CHECKOK,SRA_ROLL,SRA_GO,SRA_SKIPS}
	//one for all: a class has room for about 255 virtual functions and the Thunder marine is at the limit. Was a guard / waits outside smoke
	//on your last spot / on its way in to look / may go / rolls for it / sent in / didn't want to go into the smoke of room i
	virtual bool SquadSrAsk(int what,int i=0){return false;}
	virtual vector2 SquadSrSeenVel(){return (0,0);}
	virtual vector3 SquadSrCampAt(){return (0,0,0);}
	virtual vector2 SquadSrGuardAt(){return (0,0);}
	virtual bool SquadSrRecruitOk(){return false;}
	virtual void SquadSrRecruited(HDMobBase by,SquadSearchGroup g){}
}

mixin class SquadSearch{
	int squadsrfails;array<int> squadsrfailr;vector2 squadsrfailat; //squadsrfailat: where the last room walk failed
 //rooms in a row it found no way to (3 = it can't get there from here: stops, rooms stay open for the others)
	int squadsrph; //0 none, 1 guards your last spot, 2 searches rooms, 3 stays put after the search, 4 walks back, 5 waits where it lost you, 6 time up: waits for the others
	int squadsrend; //why it last stopped (log): 1 sees you, 2 new clue where you are, 3 hit by you, 4 morale broken, 5 other plan, 6 search off, 7 you're gone
	int squadsrtry,squadsrstart,squadsrtil,squadsrband,squadsrroom,squadsrlook,squadsrlook0,squadsrclue,squadsrno,squadsrrdy,squadsrchk,squadsrsec,squadsrbodychk,squadsrshot;
	int squadsrdark,squadsrdeep;vector2 squadsrdeeppt; //dark room (darkness.zs step 3): band of its look spot; sweep 0 none, 1 walk to the far point after the first look, 2 looking there; the far point
	bool squadsrguard,squadsrgok;
	double squadsrf,squadsrface,squadsrbase,squadsrback;
	vector2 squadsrhome,squadsrvel,squadsrtrail,squadsrgspot;vector3 squadsrlast,squadsrpsp,squadsrgsp;int squadsrpst,squadsrgat; //gsp/gat: the spot it gave up on and when (no new search there without a new clue) //pst/psp: a search put off for another plan (its start, its spot)
	SquadSearchGroup squadsrg;int squadsrgasadd; //tics its search time stood still for gas
	array<actor> squadsrbodies;
	vector3 squadblpos; //the drop it last followed (a spot it must stand on before it counts as checked, for 10 s)
	int squadbldat,squadblchk,squadbloodat; //bldat: when what it knows of you was new (saw you, or the drop it followed was made); bloodat: last followed a drop (log)
	//your blood (misc/blood.zs): the newest drop of yours made since it last knew where you were, under sqai_bloodfresh s old, within
	//sqai_bloodsee m with a clear line = its new guess of your spot (searchers drop the search and go there, the next drop leads on)
	void SquadBloodLook(){
		squadblchk=level.time+TICRATE/2+random(0,2);
		if(!sqai_bloodtrail||!sqai_bloodkeep)return;
		let bh=SquadBloodHandler.Get();if(!bh)return;
		vector3 eye=(pos.xy,pos.z+height*0.85);double r=sqai_bloodsee*HDCONST_ONEMETRE;
		int oldest=level.time-int(sqai_bloodfresh*TICRATE),checks=0;
		for(int i=bh.trail.size()-1;i>=0;i--){
			let p=bh.trail[i];if(!p)continue;
			if(p.made<oldest||p.made<=squadbldat)break;
			if(p.bleeder!=target||level.Vec3Diff(eye,p.pos).length()>r)continue;
			if(SquadLineFrom(eye,p.pos+(0,0,4))==2){if(++checks>=8)break;continue;}
			lasttargetpos=p.pos;squadblpos=p.pos;squadsrlast=lasttargetpos;squadsrclue=level.time;squadbldat=p.made;squadbloodat=level.time;
			SquadAILog.Mob(self,String.Format("blood: follows your blood (%.0f s old, %.1f m off)",(level.time-p.made)/double(TICRATE),level.Vec3Diff(pos,p.pos).length()/HDCONST_ONEMETRE));
			return;
		}
	}
	//Smoke on your last spot: not checked by looking at it. It waits outside, one marine walks in (SquadSmokeSpot); the search time runs
	//from the start of the wait, up before the spot is checked = the end of a search that found nothing
	int squadsrsmkat,squadsrsmkst,squadsrsmkgo;vector3 squadsrsmkp;int squadsrhidat;bool squadsrsmkgas; //last found the spot behind smoke / since when / sent in (level.time); tear gas is part of it: nobody goes in; squadsrhidat = last saw smoke over the spot, squadsrsmkp = the spot then
	bool squadsrsmkok;array<int> squadsrsmkr;int squadsrsmkrt; //goes into the smoke of the room it picked; rooms it didn't want to go into, till when
	bool SquadSrHid(vector3 eye,vector3 at){return SquadSmoke.BlocksPt(eye,at)||SquadSmoke.InCloud(at)||SquadGas.CloudAt(at);} //at is behind or in smoke or gas: not seen empty from eye
	bool SquadSmkWaits(){return !squadsrph&&squadsrsmkat&&level.time-squadsrsmkat<=TICRATE;}
	bool SquadSmkChecking(){return squadsmkwalk==1||squadsmkwalk==3||squadsrsmkgo&&level.time-squadsrsmkgo<=TICRATE;}
	bool SquadSmkCheckRoll(string what){
		double c=SquadMood()?sqai_smokewalk1:sqai_smokewalk0;bool r=SquadAI.Roll(c);
		SquadAILog.Mob(self,String.Format("smoke on %s: %s (%.1f in 10)",what,r?"goes in to look":"won't go in",c));
		return r;
	}
	void SquadSrSmokeSeen(SquadSearchHandler sh,vector3 eye,vector3 at){
		if(SquadSrBusy()||squadbustph||SquadMood()>=3)return;
		if(squadsrgat&&squadsrclue<squadsrgat&&level.Vec2Diff(lasttargetpos.xy,squadsrgsp.xy).length()<=sqai_srchgroup*HDCONST_ONEMETRE)return; //gave up on this spot already
		let s=sh.SmokeSpot(target,lasttargetpos);
		s.seen=level.time;if(s.mem.find(self)>=s.mem.size())s.mem.push(self);
		squadsrsmkgas=SquadSmoke.GasOnLine(eye,at)||SquadGasOn((lasttargetpos.xy,at.z-32));
		if(!squadsrsmkst){
			squadsrsmkst=level.time;squadsrsmkp=lasttargetpos;
			if(!squadsrpst||level.Vec3Diff(lasttargetpos,squadsrpsp).length()>=4*HDCONST_ONEMETRE){squadsrpst=level.time;squadsrf=frandom(0,1);squadsrgasadd=0;} //SquadSrJoin goes on with this clock
			if(!squadsmkwalk)SquadAILog.Mob(self,String.Format("search: %s hides your last spot, waits outside",squadsrsmkgas?"tear gas":"smoke"));
		}
		squadsrpsp=lasttargetpos;squadsrsmkat=level.time;
	}
	void SquadSrSmokeTick(){ //before the search: the wait is over
		if(squadsrclue>squadsrsmkst||level.time-squadsrsmkat>TICRATE*10&&!squadsmkwalk){squadsrsmkst=0;squadsrpst=0;return;} //knows more of you now, or long gone from there
		lasttargetpos=squadsrsmkp;squadsrlast=squadsrsmkp; //HD lets the guess of an unseen spot drift: not out of the smoke
		if(!SquadSmkWaits()||SquadSmkChecking()||SquadSrBusy()||squadbustph||level.time<squadsrpst+SquadSrSecs(clamp(SquadMood(),0,2)))return;
		let sh=SquadSearchHandler.Get();if(!sh)return;
		squadsrsmkst=0;
		let g=sh.Near(target,lasttargetpos);
		if(!g){g=new("SquadSearchGroup");g.mapok=true;g.pl=target;g.spot=lasttargetpos;g.began=level.time;g.spotroom=sh.RoomAt(g.spot.xy);sh.groups.push(g);sh.Fill(g);}
		g.Add(self,SSR_GUARD);squadsrsec=level.time; //its time is up: ends this tic
	}
	bool SquadSrSmokeHold(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(!squadsrsmkat||level.time-squadsrsmkat>8||squadsmkwalk||targetinsight||SquadSrBusy()||squadbustph)return false;
		if(squadsrsmkgo){
			bool go=level.time-squadsrsmkgo<=TICRATE;squadsrsmkgo=0;
			if(go)return SquadSmkWalkGo(3,meleestate,missilestate,flags,speedmult);
		}
		vector2 d=level.Vec2Diff(pos.xy,lasttargetpos.xy);
		SquadSrHold(meleestate,missilestate,flags,speedmult,d==(0,0)?angle:VectorAngle(d.x,d.y));
		return true;
	}
	override int SquadSrPhase(){return squadsrph;}
	override SquadSearchGroup SquadSrGroupOf(){return squadsrg;}
	override bool SquadSrAsk(int what,int i){
		switch(what){
			case SRA_GUARD:return squadsrguard;
			case SRA_WAITS:return SquadSmkWaits();
			case SRA_CHECKING:return SquadSmkChecking();
			case SRA_CHECKOK:return SquadSmkNear((lasttargetpos.xy,getzat(lasttargetpos.x,lasttargetpos.y,0,GZF_ABSOLUTEPOS)+32))&&!squadsrsmkgas&&!squadsmkwalk&&!SquadSrBusy()&&!squadbustph&&SquadMood()<=1&&!SquadStaysPut()&&!(self is "SniperMarine"||self is "BFGMarine");
			case SRA_ROLL:return SquadSmkCheckRoll("your last spot");
			case SRA_GO:squadsrsmkgo=level.time;return true;
			case SRA_SKIPS:return level.time<squadsrsmkrt&&squadsrsmkr.find(i)<squadsrsmkr.size();
		}
		return false;
	}
	override vector2 SquadSrSeenVel(){return squadsrvel;}
	override vector2 SquadSrGuardAt(){return squadsrph==SSR_GUARD&&squadsrgok?squadsrgspot:(0,0);}
	override vector3 SquadSrCampAt(){return squadnadeknew?squadcampspot:(0,0,0);} //a camp spot of yours it knew of
	override void SquadSrHit(actor by){if(squadsrph&&by==target)squadsrshot=level.time;}
	//search time by morale band (0 high, 1 normal, 2 shaken), same place in the range when the band changes
	int SquadSrSecs(int b){
		double lo=b==0?sqai_srchhi0:b==2?sqai_srchlow0:sqai_srch0,hi=b==0?sqai_srchhi1:b==2?sqai_srchlow1:sqai_srch1;
		return int((min(lo,hi)+squadsrf*abs(hi-lo))*TICRATE);
	}
	bool SquadSrBusy(){return squadwndstate||squadzerkend||squadsupon||squadlone||squadfl||squadfpon||squadrg||squadrushtil||squadtc||squadbev||SquadExecuting()||SquadHelpTarget()!=null;}
	bool SquadSrFoe(){return target&&SquadIsPlayer(target)&&target.health>0&&SquadFoe(target);}
	bool SquadSrOther(){return target&&target!=self&&!SquadIsPlayer(target)&&target.health>0&&target.bshootable&&IsHostile(target);} //fighting another enemy (a DERP, an ally)
	//ready to search: no idea where you are (no sight, hearing or report since its last known spot was checked empty), nothing else to do
	bool SquadSrReady(){
		if(!sqai_search||bfriendly||health<1||SquadZed()||squadraised||level.time<squadsrno||SquadSrBusy()||squadbustph)return false;
		if(!SquadSrFoe()||targetinsight||SquadMood()>=3)return false;
		if(squadsrgat&&squadsrclue<squadsrgat&&level.Vec2Diff(lasttargetpos.xy,squadsrgsp.xy).length()<=sqai_srchgroup*HDCONST_ONEMETRE)return false; //gave up on this spot already
		let sh=SquadSearchHandler.Get();
		return sh&&sh.IsChecked(target,lasttargetpos,squadsrclue);
	}
	override bool SquadSrJoinOk(actor pl){return !squadsrph&&target==pl&&level.time-squadsrrdy<=TICRATE&&SquadSrReady();} //reached the search hook in its chase within 1 s (busy elsewhere = not)
	override void SquadSrJoin(SquadSearchGroup g,int role){
		if(squadsrg&&squadsrg!=g)squadsrg.Release(self);
		bool back=squadsrpst&&level.Vec3Diff(g.spot,squadsrpsp).length()<4*HDCONST_ONEMETRE; //back to a search it put off for another plan: same clock
		squadsrg=g;squadsrph=role;squadsrguard=role==SSR_GUARD;squadsrend=0;squadsrstart=back?squadsrpst:level.time;if(!back)squadsrf=frandom(0,1);squadsrpst=0;
		if(!back)squadsrgasadd=0; //the gas it waited for still doesn't count
		squadsgmode=0;squadsrband=clamp(SquadMood(),0,2);squadsrtil=squadsrstart+SquadSrSecs(squadsrband)+squadsrgasadd;
		squadsrroom=-1;squadsrlook=0;squadsrgok=false;squadsrfails=0;squadsrfailr.clear();squadsrtrail=pos.xy;squadsrlast=lasttargetpos;squadsrshot=0;squadsrsec=level.time+random(0,TICRATE);squadsrdark=0;squadsrdeep=0;
		if(squadsrhome==(0,0))squadsrhome=pos.xy;
		squadsrsmkst=0;squadsrsmkgo=0;squadsrsmkok=false;squadsrsmkr.clear();
		SquadChStop(0,"search");
		if(squadsrtil>level.time)SquadAILog.Mob(self,String.Format("search: %s, gives up after %.0f s",role==SSR_GUARD?"guards your last spot":"searches rooms",(squadsrtil-level.time)/double(TICRATE)));
	}
	void SquadSrStop(int why){
		if(squadsrg)squadsrg.Release(self);
		if(squadsrph&&why)SquadAILog.Mob(self,String.Format("search: ends (%s)",why==1?"sees you":why==2?"new clue where you are":why==3?"hit by you":why==4?"morale broken":why==5?"other plan":why==6?"search off":why==8?"can't walk to any room near your last spot":why==9?"fighting something else":"you're gone"));
		if(why==5&&squadsrg&&(squadsrph==SSR_GUARD||squadsrph==SSR_SEARCH)){squadsrpst=squadsrstart;squadsrpsp=squadsrg.spot;}else squadsrpst=0;
		squadsrg=null;squadsrph=0;squadsrend=why;squadsrroom=-1;squadsrlook=0;squadsrguard=false;squadsrdark=0;squadsrdeep=0;
		SquadRwEnd(SRW_SEARCH);SquadRwEnd(SRW_RETURN);
		squadsrno=level.time+TICRATE*(why==8?20:2);squadsrfails=0;squadsrfailr.clear();
	}
	override void SquadSrLeft(){if(squadsrph==SSR_GUARD||squadsrph==SSR_SEARCH||squadsrph==SSR_DONE)SquadSrStop(7);}
	override void SquadSrAfter(bool stay){
		squadsrg=null;squadsrroom=-1;squadsrlook=0;SquadRwEnd(SRW_SEARCH);
		if(stay||level.Vec2Diff(pos.xy,squadsrhome).length()<2*HDCONST_ONEMETRE){squadsrph=stay?SSR_STAY:SSR_WAIT;squadsrface=squadsrback;}
		else squadsrph=SSR_BACK;
		SquadAILog.Mob(self,stay?"search over: stays put":"search over: walks back to where it lost you");
	}
	override bool SquadSrRecruitOk(){
		if(health<1||bdormant||bfriendly||SquadZed()||squadraised||SquadIsDown(self)||SquadStaysPut())return false;
		if(SquadSrOther())return false; //busy with another enemy: left to it
		if(squadsrph==SSR_STAY||squadsrph==SSR_WAIT)return true;
		if(squadsrph||SquadSrFoe())return false;
		return !SquadAsleep()||sqai_srchsleep;
	}
	override void SquadSrRecruited(HDMobBase by,SquadSearchGroup g){
		bool slept=SquadAsleep();
		squadsrph=0;bambush=false;
		if(target&&target!=g.pl)lastenemy=target;
		target=g.pl;lasttargetpos=g.spot;squadsrhome=pos.xy;
		if(slept||!InStateSequence(curstate,ResolveState("see")))SetStateLabel("see");
		if(slept)OnAlert(true);
		SquadAILog.Mob(self,"search: brought along by a teammate");
		g.Add(self,g.RoleFor());
	}
	//every tic (SquadRushHandler's loop): what it knows of you, your last spot checked, ends, bodies, bringing teammates along
	override void SquadSrTick(){
		if(health<1)return;
		if(!sqai_search||bfriendly||SquadZed()){if(squadsrph)SquadSrStop(6);return;}
		bool foe=SquadSrFoe();
		if(foe){
			if(level.Vec3Diff(lasttargetpos,squadsrlast).length()>HDCONST_ONEMETRE*1.5){ //heard, told or hit: a new spot (HD's own drift of an unseen spot is a few units a tic)
				let sh=SquadSearchHandler.Get();if(!sh||!sh.IsChecked(target,lasttargetpos,squadsrclue)&&!(squadblurat>=level.time-1&&sh.blindat>=level.time-1)){squadsrclue=level.time;squadbldat=level.time;} //a teammate's older spot of you, found empty or shouted blind, is no news
			}
			if(squadsmkwalk==1||squadsmkwalk==3||squadsrhidat&&level.time-squadsrhidat<=TICRATE*10){ //smoke hides the spot, or it is on its way in: the spot stays put unless it learns more (HD's guess drifts, out of the smoke in time)
				if(targetinsight||squadsrclue==level.time)squadsrsmkp=lasttargetpos;else lasttargetpos=squadsrsmkp;
			}
			squadsrlast=lasttargetpos;
			if(targetinsight){squadsrclue=level.time;squadsrhome=pos.xy;squadsrvel=target.vel.xy;squadbldat=level.time;}
			else if(level.time>=squadblchk)SquadBloodLook();
		}
		vector2 tb=level.Vec2Diff(pos.xy,squadsrtrail);if(tb.length()>HDCONST_ONEMETRE*1.5){squadsrback=VectorAngle(tb.x,tb.y);squadsrtrail=pos.xy;} //the way it came
		if(squadsrph){
			if(!foe){SquadSrStop(SquadSrOther()?9:7);return;}
			if(targetinsight){SquadSrStop(1);return;}
			if(squadsrshot){lasttargetpos=target.pos;squadsrlast=lasttargetpos;squadsrclue=level.time;SquadSrStop(3);return;} //your shot gives you away
			if(squadsrclue>squadsrstart){SquadSrStop(CheckSight(target)?1:2);return;} //HD moves its spot of you a tic before it counts you as seen
			if(SquadSrBusy()){SquadSrStop(5);return;}
		}else if(foe&&!targetinsight&&level.time>=squadsrchk)SquadSrCheckSpot();
		if(squadsrsmkst&&!squadsrph&&foe)SquadSrSmokeTick();
		SquadSrBodyLook();
		if(level.time<squadsrsec)return;
		squadsrsec=level.time+TICRATE;
		if(squadsrph!=SSR_GUARD&&squadsrph!=SSR_SEARCH)return;
		if(squadbustsr&&squadbustph>=11){squadsrgasadd+=TICRATE;squadsrtil+=TICRATE;} //throwing or waiting for the gas: the clock stands still
		int b=SquadMood();
		if(b>=3){SquadSrStop(4);return;}
		if(b>squadsrband){squadsrband=b;squadsrtil=squadsrstart+SquadSrSecs(b)+squadsrgasadd;} //shaken mid-search: its end moves up to the lower range
		if(level.time>=squadsrtil){
			if(squadsrg)squadsrg.Release(self);
			SquadRwEnd(SRW_SEARCH);squadsrroom=-1;squadsrlook=0;squadsrph=SSR_DONE;squadsrface=angle;squadsrgat=level.time;squadsrgsp=squadsrg?squadsrg.spot:lasttargetpos;
			SquadAILog.Mob(self,String.Format("search: gave up after %.0f s, waits for the others",(level.time-squadsrstart)/double(TICRATE)));
			return;
		}
		if(SquadSgHeard())return;
		SquadSrSeeRooms();
		SquadSrRecruit();
	}
	//its last known spot of you: stood on it, or saw it within 8 m (in front of it), and you weren't there = checked empty for everyone
	void SquadSrCheckSpot(){
		squadsrchk=level.time+4;
		vector2 d=level.Vec2Diff(pos.xy,lasttargetpos.xy);double l=d.length(),mt=HDCONST_ONEMETRE;
		if(l>8*mt)return;
		let sh=SquadSearchHandler.Get();if(!sh||sh.IsChecked(target,lasttargetpos,squadsrclue))return;
		double fz=getzat(lasttargetpos.x,lasttargetpos.y,0,GZF_ABSOLUTEPOS);
		bool on=l<1.5*mt&&abs(fz-floorz)<=maxstepheight;
		if(squadbloodat&&level.time-squadbloodat<TICRATE*10&&level.Vec2Diff(lasttargetpos.xy,squadblpos.xy).length()<2*mt){ //a drop of your blood (HD jitters its guess a few units a step): walks up to it to look for the next one
			if(!on&&level.Vec2Diff(pos.xy,squadblpos.xy).length()>=1.5*mt)return;
			on=true;
		}
		if(!on){
			vector3 eye=(pos.xy,pos.z+height*0.85),at=(lasttargetpos.xy,fz+32);
			if(absangle(angle,VectorAngle(d.x,d.y))>60||SquadLineFrom(eye,at)==2)return;
			if(SquadSrHid(eye,at)){
				if(!squadsrhidat||level.time-squadsrhidat>TICRATE*10)squadsrsmkp=lasttargetpos;
				squadsrhidat=level.time;SquadSrSmokeSeen(sh,eye,at);return;
			}
		}else if(SquadSmoke.Any()){ //in the smoke: right on it, and it would see you there
			if(!InStateSequence(curstate,FindState("see")))return; //aiming or shooting at it
			vector3 eye=(pos.xy,pos.z+height*0.8),at=(lasttargetpos.xy,fz+target.height*0.5);
			if(l>=mt&&SquadSmoke.InCloud(at)||SquadSmoke.BlocksPt(eye,at)){SquadSrSmokeSeen(sh,eye,at);return;}
		}
		if(SquadSmoke.Any()&&level.Vec2Diff(pos.xy,target.pos.xy).length()<3*mt&&checksight(target)&&!SquadSmoke.Blocks(self,target))return; //you stand right there: it sees you any moment
		squadsrhidat=0;
		sh.Checked(target,lasttargetpos);
		SquadAILog.Mob(self,String.Format("search: your last spot is empty (%s)",on?"stood on it":"saw it"));
	}
	//group members: rooms whose look spot it sees from within 8 m count checked (its own claimed one it walks to and looks round)
	void SquadSrSeeRooms(){
		let g=squadsrg;let sh=SquadSearchHandler.Get();let h=SquadRouteHandler.Get();
		if(!g||!sh||!h||!h.done||!g.mapok)return;
		vector3 eye=(pos.xy,pos.z+height*0.85);double r=8*HDCONST_ONEMETRE;
		for(int i=0;i<g.rooms.size();i++){
			if(g.rdone[i]||i==squadsrroom||g.GasSt(i)>=3)continue; //a gassed room takes a look inside
			int lp=g.rlp[i];
			vector2 v=(h.px[lp],h.py[lp]);
			if(level.Vec2Diff(pos.xy,v).length()>r||SquadLineFrom(eye,(v,h.FloorOf(lp)+32))==2||SquadSrHid(eye,(v,h.FloorOf(lp)+32)))continue;
			g.rdone[i]=true;
			SquadAILog.Mob(self,String.Format("search: room %d seen empty",g.rooms[i]));
		}
	}
	//searchers and guards: idle teammates in view within sqai_srchrecruit m join (sleeping ones only with sqai_srchsleep)
	void SquadSrRecruit(){
		let g=squadsrg;
		if(!g||!sqai_srchrecruit_on||sqai_srchrecruit<=0)return;
		double r=sqai_srchrecruit*HDCONST_ONEMETRE;
		let it=BlockThingsIterator.Create(self,r);
		while(it.Next()){
			let o=HDMobBase(it.thing);
			if(!o||o==self||o.health<1||o.bfriendly!=bfriendly||!o.SquadTeammate()||distance3d(o)>r||!o.SquadSrRecruitOk()||!checksight(o))continue;
			o.SquadSrRecruited(self,g);
		}
	}
	//a teammate's body you made, in front of it within sqai_srchbody m: wakes, joins the search for you there or starts one from the body
	void SquadSrBodyLook(){
		if(sqai_srchbody<=0||level.time<squadsrbodychk)return;
		squadsrbodychk=level.time+TICRATE/2+random(0,2);
		if(bdormant||SquadIsDown(self)||SquadSrOther())return; //asleep till a script wakes it, down, or fighting something else
		bool slept=SquadAsleep();
		if(!slept&&squadsrph!=SSR_STAY&&squadsrph!=SSR_WAIT&&SquadSrFoe())return; //busy with you already
		let sh=SquadSearchHandler.Get();if(!sh)return;
		double r=sqai_srchbody*HDCONST_ONEMETRE;
		for(int i=0;i<sh.bodies.size();i++){
			let b=sh.bodies[i],k=sh.killers[i];
			if(!b||!k||k.health<1||b.health>0||!SquadFoe(k)||squadsrbodies.find(b)<squadsrbodies.size())continue;
			if(distance3d(b)>r||absangle(angle,AngleTo(b))>60||!checksight(b))continue;
			squadsrbodies.push(b);
			if(squadsrph)SquadSrStop(0);
			bambush=false;
			if(target&&target!=k)lastenemy=target;
			target=k;lasttargetpos=b.pos;squadsrlast=lasttargetpos;squadsrhome=pos.xy;
			if(slept||!InStateSequence(curstate,ResolveState("see")))SetStateLabel("see");
			if(slept){A_Vocalize(seesound);OnAlert(true);}
			sh.Checked(k,b.pos);
			SquadAILog.Mob(self,"search: found a teammate's body");
			let g=sh.Near(k,b.pos);
			if(g)g.Add(self,g.RoleFor());else sh.Start(self,true);
			return;
		}
	}
	//guard's watch spot: a route map spot 2-8 m from your last spot with a view of it, nearest the guard, not on another guard's
	vector2 SquadSrGuardSpot(){
		let g=squadsrg;let h=SquadRouteHandler.Get();
		if(!g||!h||!h.done)return pos.xy;
		double mt=HDCONST_ONEMETRE;
		vector3 at=(g.spot.xy,getzat(g.spot.x,g.spot.y,0,GZF_ABSOLUTEPOS)+32);
		array<int> op;array<double> od;
		if(h.Reach(g.spot.xy,8*mt,op,od,2000)<0)return pos.xy;
		int gm=h.Near(pos.xy);if(gm<0)return pos.xy;
		array<double> sc;sc.resize(op.size());
		for(int i=0;i<op.size();i++){
			int p=op[i];vector2 v=(h.px[p],h.py[p]);sc[i]=-1;
			if(level.Vec2Diff(v,g.spot.xy).length()<2*mt||!h.SameWay(gm,p,false)||SquadSpotBad((v,h.FloorOf(p))))continue;
			bool taken=false;
			for(int k=0;!taken&&k<g.mem.size();k++){let o=g.mem[k];if(o&&o!=self){vector2 s=o.SquadSrGuardAt();taken=s!=(0,0)&&level.Vec2Diff(s,v).length()<2*mt;}}
			if(!taken)sc[i]=level.Vec2Diff(pos.xy,v).length();
		}
		for(int tries=0;tries<40;tries++){
			int bi=-1;for(int i=0;i<sc.size();i++)if(sc[i]>=0&&(bi<0||sc[i]<sc[bi]))bi=i;
			if(bi<0)break;
			int p=op[bi];sc[bi]=-1;
			if(SquadLineFrom((h.px[p],h.py[p],h.FloorOf(p)+height*0.85),at)!=2)return (h.px[p],h.py[p]);
		}
		return pos.xy;
	}
	//route walk to: 1 walking, 2 there, -1 no way
	int SquadSrWalk(int by,vector2 to,double mult=0.6){
		if(level.Vec2Diff(pos.xy,to).length()<HDCONST_ONEMETRE){SquadRwEnd(by);return 2;}
		int r=SquadRwStep(by,to,mult);
		if(r==2){SquadRwEnd(by);return 2;}
		if(r==-1){SquadRwEnd(by);return -1;}
		if(r==3&&!SquadRwAgain())return -1;
		if(!r||r==4)SquadRwGo(by,to,mult);
		return 1;
	}
	//dark room sweep (darkness.zs step 3): the walkable spot of search area `area` farthest from its look spot, 3 m+ away and
	//on the same walking platform as here; (0,0) = none. In a dark room the searcher walks on to it after the first look.
	vector2 SquadSrDeepSpot(int area,vector2 look){
		let h=SquadRouteHandler.Get();let sh=SquadSearchHandler.Get();
		if(!sqai_dark||!sqai_darksrch||!h||!h.done||!sh||!sh.roomsok)return (0,0);
		int gm=h.Near(pos.xy);if(gm<0)return (0,0);
		int best=-1;double bd=0;
		for(int p=0;p<h.px.size()&&p<sh.parea.size();p++){
			if(sh.parea[p]!=area)continue;
			double d=level.Vec2Diff((h.px[p],h.py[p]),look).length();
			if(d<=bd||d<3*HDCONST_ONEMETRE)continue;
			if(!h.SameWay(gm,p,false)||SquadSpotBad((h.px[p],h.py[p],h.FloorOf(p))))continue;
			bd=d;best=p;
		}
		return best<0?(0,0):(h.px[best],h.py[best]);
	}
	//stands, gun up, turning to face
	void SquadSrHold(statelabel meleestate,statelabel missilestate,int flags,double speedmult,double face){
		vel.xy=(0,0);state before=curstate;
		super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);
		if(curstate!=before)return;
		frame=4;angle+=clamp(deltaangle(angle,face),-10,10);
	}
	//gas for the dead-end room it just picked (searchgas.zs)? One roll per room and search, for everyone
	void SquadSgRoll(SquadSearchGroup g,int i){
		squadsgmode=0;
		if(sqai_srchgas<=0&&sqai_srchgassm<=0||!SquadGasDoorHas())return;
		g.GasSync();if(g.rgas[i]!=0&&g.rgas[i]!=2)return;
		let sh=SquadSearchHandler.Get();let h=SquadRouteHandler.Get();if(!sh||!h||!h.done)return;
		int lp=g.rlp[i];let e=sh.DeadOf(g.spot.xy,lp);if(!e)return;
		if(e.dead&&e.wide)lp=g.rlp[i]=e.lk; //the dead end is only a part of that room: looks round in there
		if(e.dead&&sqai_srchgas<=0){SquadAILog.Mob(self,String.Format("search gas: not in room %d: a dead end, those are switched off",g.rooms[i]));return;}
		string why=e.dead?"":"no dead end, "..e.why;int mode=1;
		vector2 look=(h.px[lp],h.py[lp]);
		if(!e.dead&&sqai_srchgassm>0){ //more ways out: a small room is worth blocking
			why=SquadSgSmall(sh,h,g,lp);
			if(why==""){mode=3;e=sh.WayIn(h,pos.xy,lp,false,true);if(e.why!="")why="no way in to throw through, "..e.why;} //from where it stands
			if(why==""&&e.door>=0&&!h.LineOpen(e.line,e.from))why="small room, its way in is shut now";
		}
		if(why==""&&mode!=3&&e.pts.Find(h.Near(pos.xy))<e.pts.size())why="it is in there itself";
		if(why==""&&mode!=3&&e.door>=0&&!h.LineOpen(e.line,e.from)){
			mode=2;let ln=level.lines[e.line];
			if(h.BustKey(e.door)||!SquadDoorShut.Kind(ln)||!ln.backsector||ln.backsector.Index()!=e.door)why="not a door it can open and shut";
			else if(!sqai_bust||hd_nodoorbuster==1)why="door tactics are off";
		}
		if(why==""&&SquadGasOn((look,h.FloorOf(lp))))why="gas in there already";
		if(why==""&&mode!=2){
			squadsgmode=mode;squadsgrm=e.area;squadsgat=e.at;squadsginw=e.inw;squadsglook=look;
			if(!SquadSgPickFrom(h,e))why="no throw into it";
			else if(mode==3)squadsgwait=squadsgfrom; //goes straight on
			else if(!SquadSgWaitSpot(h,e,squadgdspot.xy))why="no safe spot to wait at";
			squadsgmode=0;
		}
		if(why!=""){if(g.rgas[i]==2)g.rgas[i]=1;SquadAILog.Mob(self,String.Format("search gas: not in room %d: %s",g.rooms[i],why));return;}
		if(!g.rgas[i]){
			bool more=g.rcamp[i]||g.Headed(i);double ch=min(10,(mode==3?sqai_srchgassm:sqai_srchgas)+(more?sqai_srchgascamp:0));
			g.rgas[i]=ch>=10||SquadAI.Roll(ch)?2:1;
			SquadAILog.Mob(self,String.Format("search gas: room %d is a %s%s, %.1f in 10: %s",g.rooms[i],mode==3?"small room":"dead end",more?" (you camped there or headed that way)":"",ch,g.rgas[i]==2?"yes":"no"));
			if(mode==3)g.SmallSame(i,e.area);else g.GasSame(i,e);
			if(g.rgas[i]==1)return;
		}
		if(mode!=2)SquadRwEnd(SRW_SEARCH); //a walk to the last room still on: its end isn't the throwing spot
		squadsgmode=mode;squadsgsec=e.door;if(mode==2)squadbustno=0;
	}
	string SquadSgSmall(SquadSearchHandler sh,SquadRouteHandler h,SquadSearchGroup g,int lp){ //"" = a small room to block
		int r=sh.roomof[h.psec[lp]];let e=sh.SmallOf(r);if(!e)return "no small room";
		if(e.why!="")return "no small room, "..e.why;
		if(e.size>sqai_srchgassmm+0.5)return String.Format("no small room, %.1f m across",e.size);
		if(sh.roomof[level.PointInSector(g.spot.xy).Index()]==r)return "your last spot is inside";
		if(sh.roomof[level.PointInSector(pos.xy).Index()]==r)return "it is in there itself";
		return "";
	}
	override SquadDeadEnd SquadSgDead(){ //null: a small room, or no dead end any more
		let sh=SquadSearchHandler.Get();let g=squadsrg;
		let e=sh&&g&&squadsrroom>=0&&squadsrroom<g.rlp.size()?sh.DeadOf(g.spot.xy,g.rlp[squadsrroom]):null;
		return e&&e.dead?e:null;
	}
	override void SquadSgThrown(){
		let g=squadsrg;int i=squadsrroom;if(!g||i<0||i>=g.rooms.size())return;
		g.GasSync();g.rgas[i]=3;g.rgast[i]=level.time;g.rgx[i]=squadgdspot.x;g.rgy[i]=squadgdspot.y;g.rgz[i]=squadgdspot.z;
		vector2 x=squadbustdoor-squadbustside*3*HDCONST_ONEMETRE;g.rgex[i]=x.x;g.rgey[i]=x.y;if(squadsgmode==3)g.SmallSame(i,squadsgrm);else g.GasSame(i,SquadSgDead());
	}
	override bool SquadSgHears(){ //a noise of yours since the throw reaches it while it waits (cough, shots; steps come by themselves): it knows where, the search is over
		let n=SquadNoise.Get();if(!n||!target||n.Hears(self,target,false,squadgdthrew)!=1||n.heard<0)return false;
		lasttargetpos=(n.ex[n.heard],n.ey[n.heard],n.ez[n.heard]);squadsrlast=lasttargetpos;squadsrclue=level.time;
		SquadBustEnd("hears you, stops waiting");SquadSrStop(2);return true;
	}
	bool SquadSgHeard(){ //searching or guarding after a small room was gassed: your cough, shot or step in there ends the search
		let g=squadsrg;if(!g||!g.smat||squadbustph)return false;
		if(level.time-g.smat>TICRATE*(sqai_gassecs+60)){g.smat=0;return false;}
		let n=SquadNoise.Get();if(!n||n.Hears(self,target,false,g.smat)!=1||n.heard<0)return false;
		lasttargetpos=(n.ex[n.heard],n.ey[n.heard],n.ez[n.heard]);squadsrlast=lasttargetpos;squadsrclue=level.time;
		SquadAILog.Mob(self,"search gas: hears you, stops searching");SquadSrStop(2);return true;
	}
	override void SquadSgEnd(){ //never thrown: the room is searched as usual
		bool sm=squadsgmode==3;squadsgmode=0;
		let g=squadsrg;if(g&&g.GasSt(squadsrroom)==2){g.rgas[squadsrroom]=1;if(sm)g.SmallSame(squadsrroom,squadsgrm);else g.GasSame(squadsrroom,SquadSgDead());}
	}
	override bool SquadSgOver(int how){
		let g=squadsrg;int i=squadsrroom;if(!g||i<0||i>=g.rooms.size())return false;
		g.GasSync();
		if(how==1){g.rgas[i]=4;return true;}
		if(how==2){ //shaken: the side closets count as checked too
			g.rgas[i]=4;g.rdone[i]=true;
			let e=SquadSgDead();if(e)for(int j=0;j<g.rooms.size();j++)if(e.pts.Find(g.rlp[j])<e.pts.size()){g.rgas[j]=4;g.rdone[j]=true;}
		}
		g.Release(self);squadsrroom=-1;squadsrdeep=0;
		return true;
	}
	void SquadSrLookRound(int secs){squadsrlook0=level.time;squadsrlook=level.time+max(1,secs);squadsrbase=angle;}
	//chase hook (SquadQuickChase and the marines with their own chase, before the chase by route): true = it searched this tic
	int squadsrin; //search steps nested in this tic (a state that jumps straight back into the chase): 4 deep = stop, no engine overflow
	bool SquadSrMove(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(squadsrin>=4){vel.xy=(0,0);return true;}
		squadsrin++;
		bool r=SquadSrMoveBody(meleestate,missilestate,flags,speedmult);
		squadsrin--;
		return r;
	}
	bool SquadSrMoveBody(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		squadsrrdy=level.time;
		if(!squadsrph){
			if(SquadSrSmokeHold(meleestate,missilestate,flags,speedmult))return true;
			if(level.time<squadsrno||level.time<squadsrtry)return false;
			squadsrtry=level.time+8;
			if(!SquadSrReady())return false;
			let sh=SquadSearchHandler.Get();if(!sh)return false;
			let g=sh.Near(target,lasttargetpos);
			if(g)g.Add(self,g.RoleFor());else sh.Start(self);
			if(!squadsrph)return false;
		}
		let rs=FindState("roam");if(rs&&InStateSequence(curstate,rs))SetStateLabel("see"); //HD's own wander would stall the walks
		let g=squadsrg;
		if(squadsrph==SSR_GUARD){
			if(!g){SquadSrStop(5);return false;}
			if(!squadsrgok){squadsrgspot=SquadSrGuardSpot();squadsrgok=true;}
			if(SquadSrWalk(SRW_SEARCH,squadsrgspot)==1){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);return true;}
			squadsrgspot=pos.xy;
			vector2 d=level.Vec2Diff(pos.xy,g.spot.xy);
			SquadSrHold(meleestate,missilestate,flags,speedmult,d==(0,0)?angle:VectorAngle(d.x,d.y));
			return true;
		}
		if(squadsrph==SSR_SEARCH){
			if(!g){SquadSrStop(5);return false;}
			let sh=SquadSearchHandler.Get();let h=SquadRouteHandler.Get();
			if(h&&!h.done||!g.mapok){SquadSrHold(meleestate,missilestate,flags,speedmult,angle);return true;} //a loaded game: the map is still being made
			bool sd=sqai_dark&&sqai_darksrch; //dark rooms: slower, a walk further in, longer looks (darkness.zs step 3)
			if(squadsrlook){
				if(level.time<squadsrlook){
					double t=(level.time-squadsrlook0)/double(max(1,squadsrlook-squadsrlook0));
					SquadSrHold(meleestate,missilestate,flags,speedmult,squadsrbase+sin(t*360)*75);
					return true;
				}
				squadsrlook=0;
				if(squadsrdeep!=1){ //not between the first look and the walk to the far point: the room is checked
					if(squadsrroom>=0&&squadsrroom<g.rooms.size()){
						g.rdone[squadsrroom]=true;
						SquadAILog.Mob(self,String.Format("search: room %d checked",g.rooms[squadsrroom]));
					}
					squadsrroom=-1;squadsrdeep=0;
				}
			}
			if(squadsrroom>=0&&(squadsrroom>=g.rooms.size()||g.rdone[squadsrroom]||g.rown[squadsrroom]!=self)){squadsrroom=-1;squadsrdeep=0;} //seen by a teammate meanwhile
			if(squadsrroom<0){
				squadsrroom=g.Claim(self);squadsrdeep=0;squadsrdark=0;squadsrsmkok=false;
				if(squadsrroom<0&&g.AllDone()&&g.ring<3&&sh){g.ring++;sh.Fill(g);squadsrroom=g.Claim(self);if(squadsrroom>=0)SquadAILog.Mob(self,"search: wider ring");}
				if(squadsrroom<0){SquadSrLookRound(TICRATE*2);SquadSrHold(meleestate,missilestate,flags,speedmult,angle);return true;} //nothing left it can reach: looks round where it is
				int lr=g.rlp[squadsrroom];
				if(sd&&h&&lr<h.px.size())squadsrdark=SquadDarkHandler.SpotBand((h.px[lr],h.py[lr],h.FloorOf(lr)+height*0.5));
				SquadAILog.Mob(self,String.Format("search: heads for room %d (%.0f m walk from your last spot)",g.rooms[squadsrroom],g.rdist[squadsrroom]/HDCONST_ONEMETRE));
				SquadSgRoll(g,squadsrroom);
			}
			int lp=g.rlp[squadsrroom];
			if(!h||lp>=h.px.size()){g.rdone[squadsrroom]=true;squadsrroom=-1;squadsrdeep=0;return false;}
			bool dark=sd&&squadsrdark>1;
			vector2 st=(h.px[lp],h.py[lp]);
			if(!squadsrdeep&&SquadCrushSpot(st)){g.rdone[squadsrroom]=true;squadsrroom=-1;SquadAILog.Mob(self,"search: that room is under a crusher, leaves it out");return false;}
			if((squadsgmode==1||squadsgmode==3)&&g.GasSt(squadsrroom)==2){ //gas first: to beside the way in
				int gr=SquadSrWalk(SRW_SEARCH,squadsgfrom);
				if(gr==1){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);return true;}
				string gw=gr<0||level.Vec2Diff(pos.xy,squadsgfrom).length()>2.5*HDCONST_ONEMETRE?"no way to the throwing spot":SquadGasDoorHas()?SquadGasDoorSkip((st,h.FloorOf(lp)),null,true,true):"no can left";
				if(gw!=""){g.rgas[squadsrroom]=1;SquadAILog.Mob(self,"search gas: keeps the can, looks round in there as usual: "..gw);return false;}
				SquadSgStart();SquadSrHold(meleestate,missilestate,flags,speedmult,angle);return true;
			}
			if(!squadsrdeep&&!squadsrsmkok&&SquadSmoke.Any()&&level.Vec2Diff(pos.xy,st).length()<8*HDCONST_ONEMETRE){ //smoke in there: somebody has to go in, or it stays open
				vector3 at=(st,h.FloorOf(lp)+32);
				if(SquadSmoke.InCloud(at)&&SquadLineFrom((pos.xy,pos.z+height*0.85),at)!=2){
					string what=String.Format("room %d",g.rooms[squadsrroom]);
					squadsrsmkok=SquadMood()<=1&&SquadSmkNear(at)&&SquadSmkCheckRoll(what);
					if(!squadsrsmkok){
						if(level.time>=squadsrsmkrt)squadsrsmkr.clear();
						squadsrsmkr.push(squadsrroom);squadsrsmkrt=level.time+TICRATE*5;g.Release(self);squadsrroom=-1;SquadRwEnd(SRW_SEARCH);
						SquadSrHold(meleestate,missilestate,flags,speedmult,angle);return true;
					}
				}
			}
			if(squadsrdeep)st=squadsrdeeppt;
			int r=SquadSrWalk(SRW_SEARCH,st,dark?0.6*max(0.1,1.-sqai_darksrchslow/100.):0.6);
			if(r==1){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);return true;}
			if(r<0){
				g.rdone[squadsrroom]=true;squadsrfailr.push(squadsrroom);squadsrroom=-1;squadsrdeep=0;
				bool samesnag=squadsrfails>0&&level.Vec2Diff(squadsrfailat,pos.xy).length()<2*HDCONST_ONEMETRE;squadsrfailat=pos.xy; //failed again where the last room failed: the same snag
				if(++squadsrfails>=3||samesnag){ //can't get there from here: the rooms stay open for teammates who can
					for(int i=0;i<squadsrfailr.size();i++)if(squadsrfailr[i]<g.rdone.size())g.rdone[squadsrfailr[i]]=false;
					SquadSrStop(8);return false;
				}
				SquadAILog.Mob(self,"search: no way to that room");return false;
			}
			squadsrfails=0;squadsrfailr.clear(); //got there
			if(squadsrdeep==1){ //was walking to the far point: now looking round there
				squadsrdeep=2;
			}else if(dark&&squadsrdeep==0&&squadsrroom>=0&&squadsrroom<g.rooms.size()){
				vector2 dp=SquadSrDeepSpot(g.rooms[squadsrroom],st);
				if(dp!=(0,0)){squadsrdeeppt=dp;squadsrdeep=1;SquadAILog.Mob(self,String.Format("search: dark room, walks %.0f m further in",level.Vec2Diff(st,dp).length()/HDCONST_ONEMETRE));}
			}
			SquadSrLookRound(max(1,int(sqai_srchlook*TICRATE*(dark?1.+sqai_darksrchlook/100.:1.))));
			SquadSrHold(meleestate,missilestate,flags,speedmult,angle);
			return true;
		}
		if(squadsrph==SSR_BACK){
			vector3 hm=SquadPostClear((squadsrhome,0));squadsrhome=hm.xy;
			int r=SquadSrWalk(SRW_RETURN,squadsrhome);
			if(r==1){super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);return true;}
			squadsrph=SSR_WAIT;squadsrface=squadsrback;
			SquadAILog.Mob(self,r==2?"search over: back where it lost you, waits":"search over: no way back, waits here");
		}
		SquadSrHold(meleestate,missilestate,flags,speedmult,squadsrface); //stays, waits, or time up: gun ready, facing the way it came
		return true;
	}
}
