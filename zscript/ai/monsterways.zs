//Smart pathfinding for ordinary monsters: one shared map of ways instead of a route each.
//From a place where a player was last seen or heard the search runs outward ONCE over the walkable map (marineroute.zs), against the
//walking direction, and notes on every piece of floor the crossing that comes next on the way there. A monster only looks up the floor
//it stands on. The search is paused and goes on just as far as the farthest monster asking for it, up to WAY_MAX of walking.
//Labels sit on crossings (links): a small patch with lines through it can hold both sides of a ledge, each side has its own next crossing.
//No switches, no lifts to ride, no locked doors: only floor as it is now, doors that open when a monster walks into them and teleporters that
//take monsters (sqai_mobtele). A teleporter is a crossing like the links, numbered after them: lkto.size() + its number.
class SquadWay{
	vector3 at;int pl,ver,goalp; //the place, player number, version (1 steps up 30, 4 the second way in, from 16 on the headroom it needs, none = RT_H), its patch
	int used,need,made,state; //last lookup, last ask for floor not reached yet, when it was made; 0 searching (or paused), 1 all of it done
	double reach; //walking distance settled so far
	array<int> bp;array<double> dp; //per patch: next crossing (link index, -1 not reached, -2 the place itself is in it) + walking distance
	array<double> dl;array<int> ls; //per link: distance by it; 0 unknown, 1 found, 2 settled
	array<int> hp;array<double> hf;
	array<int> wl;array<double> wx,wy;array<int> wv;int wn; //lift/door lines it looked at, from where, and what it found: another answer now = made again
	array<bool> mk; //second way in: per patch, on or beside the shortest way = counts as longer
	bool stale;SquadWay nxt; //its replacement being made
	double ms;int pops;
	transient array<int> ap;transient array<double> ax,ay; //per patch: the spot to walk to from there (worked out once for everybody)
}
extend class SquadRouteHandler{
	const WAY_MAX=3700; //farthest walk it covers (100 m)
	const WAY_NEAR=111; //a place this close to the remembered one is used for it (3 m)
	const WAY_PLACES=4; //places kept per player, each in up to two versions
	const WAY_MS=1.; //most ms per tic for it, out of what marine routes left of RT_BUDGET
	const WAY_WORK=9; //co-op work units per crossing settled
	const WAY_ALT=1.8; //second way in: the shortest way counts as this much longer, so another one is taken if it is less than that
	const WAY_LOW=60; //headroom for bodies taller than RT_H: a door framed 64 high opens to 60. Those a little taller are cut to it right at such an opening (SquadDuck)
	const WAY_CUT=68; //the tallest that are (big Pain Lords and Mages reach 67.2): anything taller needs its own height
	const WAY_LOWTOP=200; //openings from here up count as high enough for anything
	transient array<int> wlfirst,wlline,wlnext; //low openings: per cell its first entry (-1 none); per entry its line and the next one
	transient array<double> wclow; //per cell: the lowest opening a body fits under at all (9999 = none)
	transient double whead; //headroom of the map being worked on, set next to rstep
	transient array<int> wzero,wnone;transient array<bool> wfalse; //empty lists to copy: filling a new one entry by entry took several ms in one tic
	transient array<SquadWay> ways;transient array<int> wrfirst,wrnum,wrlk,wsrc;transient array<bool> wcbm; //per patch: links leading into it (link indexes); per link: where it starts; per cell: a line that stops monsters or moves
	transient bool waytelon; //the maps were made with teleporters
	transient int wstage,wit,wayfree[MAXPLAYERS];transient bool wbmany;transient double wayms,wayworst;transient int waymade;

	//ready lists of the links the other way round, a little each tic
	bool WayPrep(double end){
		int np=px.size(),nl=lkto.size(),na=nl+tlfrom.size();
		if(wstage==4)return true;
		if(wstage==0){wrfirst.clear();wrnum.clear();wrlk.clear();wsrc.clear();wcbm.clear();wrnum.resize(np);wrfirst.resize(np);wrlk.resize(nl);wsrc.resize(na);for(int t=0;t<na-nl;t++)wsrc[nl+t]=tlfrom[t];wcbm.resize(gw*gh);wclow.resize(gw*gh);wlfirst.resize(gw*gh);wlline.clear();wlnext.clear();wbmany=false;
			for(int i=0;i<gw*gh;i++)wcbm[i]=false;wzero.clear();wzero.resize(na);wnone.clear();wnone.resize(np);wfalse.clear();wfalse.resize(np);wit=0;wstage=5;return false;}
		if(wstage==6){
			for(int n=level.lines.size();wit<n;wit++){WayLowAdd(wit);if(!(wit&63)&&WayOver(end,0.5)){wit++;return false;}}
			wstage=4;return false;
		}
		if(wstage==5){
			for(int n=max(np,na);wit<n;wit++){if(wit<na)wzero[wit]=0;if(wit<np){wrnum[wit]=0;wnone[wit]=-1;wfalse[wit]=false;}if(!(wit&127)&&WayOver(end,0.5)){wit++;return false;}}
			wit=0;wstage=1;return false;
		}
		if(wstage==1){
			for(;wit<np;wit++){for(int j=lkfirst[wit],e=lkfirst[wit]+lknum[wit];j<e;j++){wsrc[j]=wit;wrnum[lkto[j]]++;}if(!(wit&63)&&WayOver(end,0.5)){wit++;return false;}}
			int s=0;for(int i=0;i<np;i++){wrfirst[i]=s;s+=wrnum[i];wrnum[i]=0;}wit=0;wstage=2;return false;
		}
		if(wstage==2){
			for(;wit<nl;wit++){int n=lkto[wit];wrlk[wrfirst[n]+wrnum[n]++]=wit;if(!(wit&127)&&WayOver(end,0.5)){wit++;return false;}}
			wit=0;wstage=3;return false;
		}
		for(;wit<gw*gh;wit++){wclow[wit]=9999;wlfirst[wit]=-1;for(int k=cstart[wit],e=cstart[wit]+ccount[wit];k<e;k++)if(level.lines[clines[k]].flags&WAY_BMF||lflag[clines[k]]&LF_MOVE){wcbm[wit]=true;wbmany=true;break;}if(!(wit&63)&&WayOver(end,0.5)){wit++;return false;}}
		wit=0;wstage=6;return false;
	}
	//line i has an opening bodies fit under but not all: on the list of every cell it touches. The marines' cell lists leave out lines with the same floor on both sides
	void WayLowAdd(int i){
		let ln=level.lines[i];if(!ln.backsector||lflag[i]&(LF_MOVE|LF_HARD))return;
		double g=LineGap(ln);if(g>=WAY_LOWTOP)return;
		vector2 a=ln.v1.p,b=ln.v2.p;
		int cx0=max(0,int((min(a.x,b.x)-1-ox)/RT_CELL)),cx1=min(gw-1,int((max(a.x,b.x)+1-ox)/RT_CELL));
		int cy0=max(0,int((min(a.y,b.y)-1-oy)/RT_CELL)),cy1=min(gh-1,int((max(a.y,b.y)+1-oy)/RT_CELL));
		for(int cy=cy0;cy<=cy1;cy++)for(int cx=cx0;cx<=cx1;cx++){
			double x0=ox+cx*RT_CELL,y0=oy+cy*RT_CELL;
			if(!SegBox(a,b,x0-1,y0-1,x0+RT_CELL+1,y0+RT_CELL+1))continue;
			int c=cy*gw+cx;wclow[c]=min(wclow[c],g);
			wlline.push(i);wlnext.push(wlfirst[c]);wlfirst[c]=wlline.size()-1;
		}
	}
	const WAY_BMF=Line.ML_BLOCKMONSTERS;
	bool WayOver(double end,double w=WAY_WORK){if(!multiplayer)return MSTimeF()>end;work+=w;return work>end;}
	//between two spots in the same or neighbouring patches: a line that stops monsters, or a lift or other moving floor that is up now closer
	//than rad (the links leave moving edges out: a gap between a raised bridge and a wall looked wide enough)
	bool WayBarred(vector2 a,vector2 b,double rad=RT_RAD){
		if(whead>RT_H){int c=CellOf(a.x,a.y),d=CellOf(b.x,b.y);if(WayLowIn(c,a,b,whead)||d!=c&&WayLowIn(d,a,b,whead))return true;}
		if(!wbmany)return false;
		int c0=CellOf(a.x,a.y),c1=CellOf(b.x,b.y);
		for(int i=0;i<2;i++){
			int c=i?c1:c0;if(c<0||i&&c1==c0||!wcbm[c])continue;
			for(int k=cstart[c],e=cstart[c]+ccount[c];k<e;k++){
				let ln=level.lines[clines[k]];bool mv=rad>0&&lflag[clines[k]]&LF_MOVE&&ln.backsector;
				if(!mv&&!(ln.flags&WAY_BMF))continue;
				if(SegT(a,b,ln.v1.p,ln.v2.p)>=0){if(ln.flags&WAY_BMF)return true;continue;}
				if(!mv||SegDist(a,b,ln.v1.p,ln.v2.p)>=rad)continue;
				vector2 m=(ln.v1.p+ln.v2.p)*0.5;double up=ln.backsector.floorplane.ZatPoint(m)-ln.frontsector.floorplane.ZatPoint(m);
				if((FrontOf(a,ln)?up:-up)>rstep)return true;
			}
		}
		return false;
	}
	//the crossing of link j: xs, xe, xfl, xrise, dynline (Crossing without looking the link up)
	bool WayCross(int j){
		if(j>=lkto.size()){ //teleporter: from just in front of its line to where it comes out
			int t=j-lkto.size();let ln=level.lines[tlline[t]];
			xs=(tlx[t],tly[t])+(ln.delta.y,-ln.delta.x).unit()*20;xe=(tdx[t],tdy[t]);xfl=0;dynline=-1;xrise=0;return true;
		}
		if(xcst.size()!=lkto.size()||!xcst[j])return Crossing(wsrc[j],lkto[j]);
		if(xcst[j]==2)return false;
		xe=(xcxe[j],xcye[j]);xs=(xcxs[j],xcys[j]);xfl=xcfl[j];dynline=xcdl[j];xrise=xcri[j];return true;
	}
	int WayDest(int j){return j<lkto.size()?lkto[j]:tlto[j-lkto.size()];} //patch crossing j leads into
	//teleporter t takes a monster of w's sort right now
	bool WayTele(SquadWay w,int t){
		int li=tlline[t];let ln=level.lines[li];
		if(!sqai_mobtele||!TeleLive(li)||!ln.backsector||ln.locknumber||ln.flags&(WAY_BMF|Line.ML_BLOCKING|Line.ML_BLOCKEVERYTHING))return false;
		if(!(ln.activation&SPAC_MCross)&&!(ln.flags&Line.ML_MONSTERSCANACTIVATE&&ln.activation&TRIG_CROSS))return false; //for players only
		vector2 m=(tlx[t],tly[t]),d=(tdx[t],tdy[t]);double f=ln.backsector.floorplane.ZatPoint(m);
		if(f-ln.frontsector.floorplane.ZatPoint(m)>rstep||ln.backsector.ceilingplane.ZatPoint(m)-f<RT_H)return false;
		let s=level.PointInSector(d);return s.ceilingplane.ZatPoint(d)-s.floorplane.ZatPoint(d)>=WayHead(w.ver);
	}
	//a door a monster opens by walking into it: the engine lets monsters use plain doors of Doom format maps, and whatever the mapper marked for them
	bool WayDoor(int li,vector2 v){
		let ln=level.lines[li];
		if(ln.locknumber||ln.flags&Line.ML_SECRET||!ln.backsector||!FrontOf(v,ln))return false;
		if(level.maptype==1&&ln.special==12&&!ln.args[0]&&ln.args[1]<64&&ln.activation&TRIG_USE)return true; //Doom format; the other formats' doors only open for monsters if marked
		return ln.flags&Line.ML_MONSTERSCANACTIVATE&&ln.activation&TRIG_USE&&TrigKind(ln)==1&&(!ln.args[0]||HasTag(ln.backsector,ln.args[0]));
	}
	//a lift/door line crossed from v as it is now: extra cost, -1 shut. e: a spot past it (li -1: only headroom there counts)
	int WayDynNow(int li,vector2 v,vector2 e){
		let sv=level.PointInSector(v);if(Moves(sv)&&sv.ceilingplane.ZatPoint(v)-sv.floorplane.ZatPoint(v)<max(whead,RT_H)&&!IsLift(sv))return 0; //from inside a shut door: whoever gets there has it open, the way in was checked
		if(li<0){let s=level.PointInSector(e);return s.ceilingplane.ZatPoint(e)-s.floorplane.ZatPoint(e)>=max(whead,RT_H)?0:-1;}
		if(LineOpen(li,v)&&(whead<=RT_H||LineGap(level.lines[li])>=whead))return 0;
		if(!WayDoor(li,v))return -1;
		let ln=level.lines[li];vector2 m=(ln.v1.p+ln.v2.p)*0.5; //shut door: its floor must be in reach
		double d=ln.backsector.floorplane.ZatPoint(m)-ln.frontsector.floorplane.ZatPoint(m);
		if(whead>RT_H&&TrigTarget(ln,1,ln.backsector,0,0)-max(ln.backsector.floorplane.ZatPoint(m),ln.frontsector.floorplane.ZatPoint(m))<whead)return -1; //doesn't open that high
		return d<=rstep&&d>=-RT_DROP?RT_DOORCOST:-1;
	}
	int WayDyn(SquadWay w,int li,vector2 v,vector2 e){
		int c=WayDynNow(li,v,e);
		if(li>=0&&w.wl.size()<96&&w.wl.Find(li)==w.wl.size()&&!WayDoor(li,v)){w.wl.push(li);w.wx.push(v.x);w.wy.push(v.y);w.wv.push(c);}
		return c;
	}
	//link j walked by a monster of w's sort: extra cost, -1 no
	int WayLink(SquadWay w,int j){
		int f=lkflag[j];
		if(f&LK_CLIMB||f&LK_TLINE&&!tfree||!WayCross(j)||xrise>rstep)return -1;
		int dl=dynline;vector2 a=xs,b=xe;
		if(WayBarred(a,b))return -1;
		int c=f&LK_DROP?32:0;
		if(f&LK_DYN){int d=WayDyn(w,dl,a,b);if(d<0)return -1;c+=d;}
		else if(whead>RT_H){
			Sector sa=SecIn(wsrc[j],a),sb=SecIn(lkto[j],b);
			if(min(sa.ceilingplane.ZatPoint(a),sb.ceilingplane.ZatPoint(b))-max(sa.floorplane.ZatPoint(a),sb.floorplane.ZatPoint(b))<whead)return -1;
		}
		return c;
	}
	//across patch p, in by link k and out by link j (fixed geometry: kept in the same cache as the marine search's, same keys)
	bool WayInside(SquadWay w,int p,int k,int j){
		if(!WayCross(k))return false;vector2 a=xe;
		if(!WayCross(j))return false;vector2 b=xs;
		int o=j-lkfirst[p],key=o<64?k*64+o:-1,slot=-1,hit=key>=0?CacheSlot(ikk,key,slot):-1,f;
		if(hit>=0){f=ikf[hit];dynline=ikd[hit];wrise=ikr[hit];}
		else{
			bool tf=tfree;tfree=true;f=Walk(p,p,a,b);tfree=tf; //kept for everybody: the flag tells
			if(key>=0){
				if(ikf.size()!=RT_CACHESZ){ikf.resize(RT_CACHESZ);ikd.resize(RT_CACHESZ);ikr.resize(RT_CACHESZ);}
				ikk[slot]=key;ikf[slot]=f;ikd[slot]=dynline;ikr[slot]=wrise;
			}
		}
		if(f<0||f&LK_CLIMB||f&LK_TLINE&&!tfree||wrise>rstep||WayBarred(a,b))return false;
		return !(f&LK_DYN)||WayDyn(w,dynline,a,b)>=0;
	}
	//across patch p from spot a to spot b, as it is now. No wall clearance: one of the two is where somebody stands, maybe right on a ledge
	bool WaySpots(int p,vector2 a,vector2 b){
		int f=Walk(p,p,a,b,0);
		if(f<0||f&LK_CLIMB||wrise>rstep||WayBarred(a,b,0))return false;
		return !(f&LK_DYN)||WayDynNow(dynline,a,b)>=0;
	}
	//both sides of a patch can differ: a ledge, or for tall ones a low ceiling edge, runs through it
	bool WayEdge(int p){
		if(pflag[p]&PF_EDGE)return true;
		if(whead<=RT_H)return false;
		int c=CellOf(px[p],py[p]);return c>=0&&wclow[c]<whead;
	}
	SquadWay WayMake(int pl,int ver,vector3 at,int g,SquadWay marks=null){
		let w=new("SquadWay");int np=px.size(),nl=wsrc.size();
		w.pl=pl;w.ver=ver;w.at=at;w.goalp=g;w.made=level.time;w.used=level.time;w.need=level.time;
		w.bp.Copy(wnone);w.dp.resize(np);w.dl.resize(nl);w.ls.Copy(wzero);
		if(marks)w.mk.Copy(marks.mk);
		w.bp[g]=-2;w.dp[g]=0;waymade++;
		double st=rstep;bool tf=tfree;rstep=ver&1?RT_STEP:24;whead=WayHead(ver);tfree=!sqai_mobtele;WayFrom(w,g,-1,0);rstep=st;tfree=tf;
		return w;
	}
	//floor p is settled by its crossing j (-1 = the place itself): what leads into it
	void WayFrom(SquadWay w,int p,int j,double d){
		bool edge=WayEdge(p);
		for(int i=wrfirst[p],e=wrfirst[p]+wrnum[p];i<e;i++){
			int k=wrlk[i],q=wsrc[k];
			if(w.ls[k]==2||w.bp[q]!=-1&&!WayEdge(q))continue;
			double nd=(px[q]-px[p],py[q]-py[p]).length();if(w.mk.size()&&w.mk[q])nd*=WAY_ALT;nd+=d;
			if(w.ls[k]==1&&w.dl[k]<=nd)continue;
			int c=WayLink(w,k);if(c<0)continue;
			nd+=c;if(w.ls[k]==1&&w.dl[k]<=nd)continue;
			if(edge&&(j>=0?!WayInside(w,p,k,j):!WayCross(k)||!WaySpots(p,xe,w.at.xy)))continue;
			w.ls[k]=1;w.dl[k]=nd;HeapPush(w.hp,w.hf,k,nd);
		}
		if(sqai_mobtele&&pflag[p]&PF_TELEIN)for(int t=0;t<tlto.size();t++){ //teleporters that come out here
			if(tlto[t]!=p)continue;
			int k=lkto.size()+t,q=tlfrom[t];
			if(w.ls[k]==2||w.bp[q]!=-1&&!WayEdge(q)||!WayTele(w,t))continue;
			double nd=(tlx[t]-px[q],tly[t]-py[q]).length()+(tdx[t]-px[p],tdy[t]-py[p]).length()+64;if(w.mk.size()&&w.mk[q])nd*=WAY_ALT;nd+=d;
			if(w.ls[k]==1&&w.dl[k]<=nd)continue;
			if(edge&&(j>=0?!WayInside(w,p,k,j):!WaySpots(p,(tdx[t],tdy[t]),w.at.xy)))continue;
			w.ls[k]=1;w.dl[k]=nd;HeapPush(w.hp,w.hf,k,nd);
		}
	}
	void WayRun(SquadWay w,double end){
		double st=rstep,s0=MSTimeF();bool tf=tfree;tfree=!sqai_mobtele;rstep=w.ver&1?RT_STEP:24;whead=WayHead(w.ver);
		while(w.hp.size()){
			double d=w.hf[0];int j=HeapPop(w.hp,w.hf);
			if(d>WAY_MAX){w.hp.clear();w.hf.clear();break;}
			int p=wsrc[j];
			if(w.ls[j]==2||d>w.dl[j]||w.bp[p]!=-1&&!WayEdge(p))continue;
			w.ls[j]=2;w.reach=d;w.pops++;
			if(w.bp[p]==-1){w.bp[p]=j;w.dp[p]=d;}
			WayFrom(w,p,j,d);
			if(WayOver(end))break;
		}
		if(!w.hp.size())w.state=1;
		rstep=st;tfree=tf;w.ms+=MSTimeF()-s0;
	}
	//each tic after the marine routes: goes on with the maps somebody asked more of
	void WaysTick(){
		if(!sqai_mobways||!done)return;
		if(waytelon!=sqai_mobtele){waytelon=sqai_mobtele;ways.clear();}
		double n0=MSTimeF(),end=multiplayer?min(work+WAY_MS*1000,RT_BUDGET*1000):n0+min(WAY_MS,RT_BUDGET-(n0-t0));
		if(WayOver(end,0))return;
		if(!WayPrep(end))return;
		for(int i=0;i<ways.size();i++){
			let w=ways[i];
			if(level.time-w.used>TICRATE*20){ways.Delete(i);i--;continue;}
			if(w.nxt){ //the new one takes over once it reaches as far
				if(!w.nxt.state&&w.nxt.reach<w.reach)WayRun(w.nxt,end);
				if(w.nxt.state||w.nxt.reach>=w.reach){w.nxt.used=w.used;w.nxt.need=w.need;ways[i]=w.nxt;w=ways[i];}
			}else if(w.stale&&level.time-w.used<TICRATE&&level.time-w.made>=TICRATE*2&&level.time>=wayfree[w.pl]){wayfree[w.pl]=level.time+TICRATE;w.nxt=WayMake(w.pl,w.ver,w.at,w.goalp,w.mk.size()?w:null);}
			else if(!w.state&&level.time-w.need<=TICRATE)WayRun(w,end);
			if(w.wl.size()&&!w.stale&&level.time-w.used<TICRATE){ //one lift/door line a tic: still as it was?
				int k=w.wn++%w.wl.size();vector2 v=(w.wx[k],w.wy[k]);
				double st=rstep;rstep=w.ver&1?RT_STEP:24;whead=WayHead(w.ver);if((WayDynNow(w.wl[k],v,v)<0)!=(w.wv[k]<0))w.stale=true;rstep=st;
			}
			if(WayOver(end,0))break;
		}
		if(!multiplayer){double ms=MSTimeF()-n0;wayms+=ms;wayworst=max(wayworst,ms);}
	}
	static int WayVer(Actor a){double n=WayNeed(a);return (a.maxstepheight>=RT_STEP?1:0)|(n>RT_H?int(ceil(n))<<4:0);}
	static double WayHead(int ver){return ver>>4?ver>>4:RT_H;}
	//own height, also while it is cut at a low opening or lies down
	static double WayFull(Actor a){let m=HDMobBase(a);return !m?a.height:m.squadhcap?m.squadhcap.full:m.liveheight;}
	//headroom its ways need
	static double WayNeed(Actor a){double h=WayFull(a);return h<=RT_H?RT_H:h<=WAY_CUT?WAY_LOW:h;}
	static double LineGap(Line ln){
		if(!ln.backsector)return 0;
		vector2 m=(ln.v1.p+ln.v2.p)*0.5;let f=ln.frontsector,b=ln.backsector;
		return min(f.ceilingplane.ZatPoint(m),b.ceilingplane.ZatPoint(m))-max(f.floorplane.ZatPoint(m),b.floorplane.ZatPoint(m));
	}
	//an opening lower than need on the straight line from a to b, in cell c (doors and lifts are looked at as they are now, elsewhere)
	bool WayLowIn(int c,vector2 a,vector2 b,double need){
		if(c<0||wclow[c]>=need)return false;
		for(int k=wlfirst[c];k>=0;k=wlnext[k]){
			let ln=level.lines[wlline[k]];
			if(LineGap(ln)<need&&SegT(a,b,ln.v1.p,ln.v2.p)>=0)return true;
		}
		return false;
	}
	bool WayLow(vector2 a,vector2 b,double need){
		if(need<=RT_H||wstage!=4)return false;
		int n=int((b-a).length()/(RT_CELL/4))+1,l=-1;
		for(int i=0;i<=n;i++){vector2 v=a+(b-a)*(double(i)/n);int c=CellOf(v.x,v.y);if(c!=l&&WayLowIn(c,a,b,need))return true;l=c;}
		return false;
	}
	//the map to the place nearest to at (where a monster remembers player pl), made if there is none; null = not now
	SquadWay WayTo(int pl,int ver,vector3 at){
		if(wstage!=4)return null;
		SquadWay best=null,old=null;double bd=WAY_NEAR;int n=0,places=0;
		for(int i=0;i<ways.size();i++){
			let w=ways[i];if(w.pl!=pl)continue;
			places++;
			if(w.ver!=ver)continue;
			n++;
			double d=level.Vec2Diff(w.at.xy,at.xy).length();
			if(d<bd&&abs(w.at.z-at.z)<48){bd=d;best=w;}
			if(!old||w.used<old.used)old=w;
		}
		if(best){best.used=level.time;return best;}
		if(level.time<wayfree[pl])return null;
		if(n>=WAY_PLACES||places>=WAY_PLACES*3){if(!old||level.time-old.used<TICRATE)return null;ways.Delete(ways.Find(old));}
		int g=Near(at.xy);if(g<0)return null;
		wayfree[pl]=level.time+TICRATE;
		let w=WayMake(pl,ver,at,g);ways.push(w);return w;
	}
	//the second way in to where map m leads, for a monster at v: made from the shortest way it would take, everything on and beside that counts as longer.
	//null = not ready (it goes on with m)
	SquadWay WayAlt(SquadWay m,vector2 v){
		int p=Near(v),n=0;if(p<0)return null;
		SquadWay old=null;
		for(int i=0;i<ways.size();i++){
			let w=ways[i];if(w.pl!=m.pl||w.ver!=(m.ver|4))continue;
			if(w.at==m.at){w.used=level.time;if(w.bp[p]!=-1||w.state)return w.bp[p]!=-1?w:null;w.need=level.time;return null;}
			n++;if(!old||w.used<old.used)old=w;
		}
		if(level.time<wayfree[m.pl])return null;
		int j=WayNext(m,p,v);if(j<0)return null;
		if(n>=WAY_PLACES){if(level.time-old.used<TICRATE)return null;ways.Delete(ways.Find(old));}
		let mk=new("SquadWay");mk.mk.Copy(wfalse);
		for(int i=0;i<400&&j>=0&&WayCross(j);i++){
			vector2 e=xe;
			for(int x=-1;x<2;x++)for(int y=-1;y<2;y++){int q=PatchAt(e.x+x*64,e.y+y*64);if(q>=0)mk.mk[q]=true;}
			j=WayAfter(m,j);
		}
		if(j!=-2)return null;
		wayfree[m.pl]=level.time+TICRATE;
		let w=WayMake(m.pl,m.ver|4,m.at,m.goalp,mk);ways.push(w);return null;
	}
	//the crossing a monster at v in patch p takes next: link index, -2 straight to the place, -1 none (known), -3 not worked out yet
	int WayNext(SquadWay w,int p,vector2 v){
		double st=rstep;bool tf=tfree;tfree=!sqai_mobtele;rstep=w.ver&1?RT_STEP:24;whead=WayHead(w.ver);int r=-1;
		if(!WayEdge(p))r=w.bp[p];
		else if(p==w.goalp&&WaySpots(p,v,w.at.xy))r=-2;
		else{ //nearest way out that can be walked to from where it stands
			double lo=-1;
			for(int t=0;t<4&&r==-1;t++){
				double b=1e9;int bj=-1;
				for(int j=lkfirst[p],e=lkfirst[p]+lknum[p];j<e;j++){if(w.ls[j]!=2||!WayCross(j))continue;double d=w.dl[j]+(xs-v).length();if(d>lo&&d<b){b=d;bj=j;}}
				if(pflag[p]&PF_TELE)for(int i=0;i<tlfrom.size();i++){int j=lkto.size()+i;if(tlfrom[i]!=p||w.ls[j]!=2||!WayCross(j))continue;double d=w.dl[j]+(xs-v).length();if(d>lo&&d<b){b=d;bj=j;}}
				if(bj<0)break;
				lo=b;WayCross(bj);if(WaySpots(p,v,xs))r=bj;
			}
		}
		rstep=st;tfree=tf;
		return r==-1&&!w.state?-3:r;
	}
}
//What one monster keeps while it follows a map of ways
class SquadMobWay play{
	transient SquadWay w;
	int lost,lostchk; //when it was found to have lost track of you (0 = it hasn't), next check for a noise
	bool on,have; //follows it; has a spot to walk to
	bool drop; //the spot is down a drop its own chase would refuse
	vector2 prev; //where it was the last time: a jump = it came out of a teleporter
	vector2 to,wasat,last,rolled;vector3 been; //spot; where it was at the last progress check; the place it hunted then; place it already got to
	double best;int gain,seen,chk,off,look,upd,heal,calls,fails; //closest it got; since when; last sight of its target; next checks (level.time)
	bool arrived;
	bool alt; //takes the second way in
	bool tail; //somebody walks close ahead of it
	bool open; //the spot is on open floor: room to walk beside the way and to weave
	double lane,weave,crowd;int wait; //how far beside the way it walks; how far off its line it heads now (degrees); tics it bumps about after losing sight (-1 not rolled)
}
extend class SquadWay{transient array<int> ln;} //per link: the one after it (+4, 0 = not worked out yet), once for everybody
extend class SquadRouteHandler{
	//a straight walk for its body over plain floor, nothing it can't step up, no drop, no door or lift. Round clearance is enough: testing
	//the exact square body brought no more of them there, a clipped corner just slides them along
	bool WayStraight(Actor a,vector2 to){int f=WalkAs(a,a.pos.xy,to);return f>=0&&!(f&(LK_CLIMB|LK_DROP|LK_DYN))&&!WayLow(a.pos.xy,to,WayNeed(a));}
	//a spot moved off the walls near it until this body has room there (between two walls: the middle), kept if the floor is the same
	vector2 WayRoom(Actor a,vector2 v){
		double need=a.radius*1.2+2;vector2 o=v;
		for(int i=0;i<4;i++){
			double worst=need;vector2 off=(0,0);int c0=-1;
			for(int k=0;k<4;k++){
				int c=CellOf(v.x+(k&1?need:-need),v.y+(k&2?need:-need));if(c<0||c==c0)continue;c0=c;
				for(int n=cstart[c],e=cstart[c]+ccount[c];n<e;n++){
					if(!(lflag[clines[n]]&LF_HARD))continue;
					let ln=level.lines[clines[n]];vector2 w=v-ln.v1.p;
					vector2 q=ln.v1.p+ln.delta*clamp((w dot ln.delta)/max(0.01,ln.delta dot ln.delta),0,1);double d=(v-q).length();
					if(d<worst&&d>0.01){worst=d;off=(v-q)/d;}
				}
			}
			if(worst>=need-0.5)break;
			v+=off*(need-worst)*(i<2?1:0.5);
		}
		if(v==o)return o;
		return abs(level.PointInSector(v).floorplane.ZatPoint(v)-level.PointInSector(o).floorplane.ZatPoint(o))<=8?v:o;
	}
	//beside the way instead of on it, each monster on its own side: only where its body has room there and can get back on the way
	void WayLane(Actor a,SquadMobWay m){
		vector2 d=m.to-a.pos.xy;double l=d.length();
		if(abs(m.lane)<8||l<abs(m.lane)*2)return;
		d=(-d.y,d.x)/l*m.lane;
		for(int i=0;i<2;i++){
			vector2 q=m.to+d;int f;
			if(WayStraight(a,q)&&(f=WalkAs(a,q,m.to))>=0&&!(f&(LK_CLIMB|LK_DROP|LK_DYN))){m.to=q;return;}
			d*=0.5;
		}
	}
	//who walks close beside it: above 0 = room on its left, below 0 = on its right, 0 nobody near
	double WayCrowd(HDMobBase a,vector2 to){
		double l=to.length(),r=0;a.squadmw.tail=false;if(l<1)return 0;
		vector2 u=to/l;let it=BlockThingsIterator.Create(a,111);
		while(it.Next()){
			let o=HDMobBase(it.thing);if(!o||o==a||o.health<1||o.bfriendly!=a.bfriendly)continue;
			vector2 d=level.Vec2Diff(a.pos.xy,o.pos.xy);double dl=d.length();
			if(dl>111||abs(o.pos.z-a.pos.z)>64)continue;
			if(dl<80&&(u dot d)>dl*0.7)a.squadmw.tail=true;
			double side=u.x*d.y-u.y*d.x;if(abs(side)<4)side=a.squadmw.lane>0?-1:1; //right in front or behind: to its own side
			r+=(side>0?-1:1)*(1-dl/140);
		}
		return r;
	}
	//HD's own 10 to 40 degrees off the straight line, where there is floor for it
	double WayWeave(HDMobBase a,vector2 to){
		double g=a.DecideOnHandedness(-frandom[sqway](10,40)),l=min(to.length(),111);
		if(a.squadmw.crowd)g=a.squadmw.crowd>0?abs(g):-abs(g);
		if(to.length()<96)return 0;
		vector2 u=to.unit()*l;
		for(int i=0;i<2;i++){if(WayStraight(a,a.pos.xy+Actor.RotateVector(u,g)))return g;g*=-0.5;}
		return 0;
	}
	int WayAfter(SquadWay w,int j){
		if(w.ln.size()!=wzero.size()){w.ln.Copy(wzero);}
		if(w.ln[j])return w.ln[j]-4;
		if(!WayCross(j))return -1;
		int r=WayNext(w,WayDest(j),xe);if(r!=-3)w.ln[j]=r+4;
		return r;
	}
	bool WayTeleNow(SquadWay w,int t){double st=rstep;rstep=w.ver&1?RT_STEP:24;whead=WayHead(w.ver);bool r=WayTele(w,t);rstep=st;return r;}
	//where a monster on this map of ways walks now. 1 found, 0 not worked out yet, -1 no way, 2 the place itself
	int WaySpot(SquadWay w,Actor a,SquadMobWay m){
		int p=Near(a.pos.xy);
		if(p<0||abs(pz[p]-a.pos.z)>RT_STEP+8)return -1;
		int j=WayNext(w,p,a.pos.xy);m.drop=false;m.open=false;
		if(j==-3){w.need=level.time;return 0;}
		if(j==-1||j>=0&&!WayCross(j))return -1;
		if(j==-2){m.to=w.at.xy;return 2;}
		if(j>=lkto.size()){ //teleporter: up to the front of its line, then straight over it
			int t=j-lkto.size();
			if(!WayTeleNow(w,t)){w.stale=true;return -1;} //used up, shut or switched off since
			vector2 fr=xs,mid=(tlx[t],tly[t]);
			m.crowd=0;m.tail=false;
			m.to=(fr-a.pos.xy).length()>a.radius+8&&(mid-a.pos.xy).length()>22?fr:mid+(mid-fr)*1.2;
			return 1;
		}
		vector2 s0=xs,e0=xe;bool dr=(lkflag[j]&LK_DROP)!=0,shut=(lkflag[j]&LK_DYN)!=0;
		//farther along the way if it can walk there straight, so it doesn't go from tile to tile
		vector2 f1=e0,f2=e0;int n=0,k=j;
		if(!dr&&!shut)for(;n<6;n++){
			k=WayAfter(w,k);if(k<0||k>=lkto.size()||lkflag[k]&(LK_DROP|LK_DYN)||!WayCross(k))break;
			f1=xe;if(n==2)f2=xe;
		}
		if(n>0&&WayStraight(a,f1)){m.to=f1;m.open=true;}
		else if(n>3&&WayStraight(a,f2)){m.to=f2;m.open=true;}
		else if((s0-a.pos.xy).length()>a.radius+8&&(e0-a.pos.xy).length()>(e0-s0).length()+2)m.to=s0; //a body can't stand closer than its own width to a shut door
		else{m.to=e0;m.drop=dr;}
		if(!dr&&!shut)m.to=WayRoom(a,m.to);
		m.crowd=0;m.tail=false;
		if(m.open&&sqai_mobwaylane){
			let b=HDMobBase(a);if(b)m.crowd=WayCrowd(b,m.to-a.pos.xy);
			if(m.crowd*m.lane<0)m.lane=-m.lane; //somebody on that side: the other one
			if(m.crowd&&abs(m.lane)<46)m.lane=m.crowd>0?46:-46;
			WayLane(a,m);
		}
		return 1;
	}
}
extend class HDMobBase{
	SquadMobWay squadmw;int squadmwno; //0 not looked at yet, 1 can use the map of ways, 2 never
	//from A_HDChase once it chose its direction (build.py MOB_WAYS): the way round to its target if it needs one, else v as it was. Wandering counts too: Pain Lords stroll like that while their target is out of sight
	vector2 SquadWayDir(vector2 v,int flags){
		v=SquadWayOn(v,flags);
		if(sqai_mobways&&!(flags&CHF_DONTMOVE))SquadDuck(v);
		return v;
	}
	//a body a little too tall for the opening right ahead (or the one it stands in) is cut to it until it is through (SquadHeightCap)
	void SquadDuck(vector2 d){
		if(max(liveheight,height)<=SquadRouteHandler.WAY_LOW&&!squadhcap||health<1||d==(0,0))return;
		double full=SquadRouteHandler.WayFull(self);
		if(full<=SquadRouteHandler.WAY_LOW||full>SquadRouteHandler.WAY_CUT)return;
		double o=ceilingz-floorz;bool low=o>=SquadRouteHandler.WAY_LOW&&o<full;
		vector2 u=d.unit(),w=(-u.y,u.x)*(radius*0.9);
		for(double l=0;l<=radius+48&&!low;l+=8)for(int i=-1;i<2&&!low;i++){
			vector2 q=pos.xy+u*l+w*i;let s=level.PointInSector(q);
			double g=s.ceilingplane.ZatPoint(q)-max(floorz,s.floorplane.ZatPoint(q));
			low=g>=SquadRouteHandler.WAY_LOW&&g<full;
		}
		if(!low)return;
		if(!squadhcap)SquadAILog.Every(self,"duck",20,String.Format("way round: ducks through a low opening (%.0f tall)",full));
		let c=SquadHeightCap.Cap(self,SquadRouteHandler.WAY_LOW);c.held=max(c.held,level.time+12); //until its next steps
	}
	vector2 SquadWayOn(vector2 v,int flags){
		vector2 bl=SquadBloodDir(flags);if(bl!=(0,0))return bl; //follows blood (mobblood.zs)
		if(
			squadmwno>1||!sqai_mobways||!target||!target.player||target.health<1||goal
			||bfriendly||bfrightened||threat||squadpainp||target.bfrightening||flags&(CHF_FLEE|CHF_DONTMOVE|CHF_DONTCHANGEMOVEPOS)
			||meleethreshold<0&&lasttargetdist<-meleethreshold||pos.z>floorz
		)return v;
		if(!squadmwno){squadmwno=bfloat||radius>20&&!(self is "Mancubus")&&!(self is "SatanRobo")||self is "HDOperator"||SquadLadder.IsMarine(self)?2:1;if(squadmwno>1)return v;}
		int t=level.time;let m=squadmw;
		if(!m){m=new("SquadMobWay");squadmw=m;m.best=1e9;m.gain=t;m.seen=t-18;m.wait=-1;m.lane=frandom[sqway](-92,92);m.alt=SquadAI.Roll(sqai_mobwayaltn);m.wasat=pos.xy;m.last=lasttargetpos.xy;m.rolled=m.last;}
		if(targetinsight){m.seen=t;m.wait=-1;}
		else if(m.wait<0)m.wait=sqai_mobwaywait?random[sqway](0,TICRATE*4):0;
		if(t<m.off)return v;
		if(!SquadAI.Known(lasttargetpos)){ //lost track of you: HD's own wandering till it hears you again
			if(!m.lost){m.lost=t;m.on=false;m.have=false;SquadAILog.Every(self,"lost",60,"lost track of you");}
			if(t<m.lostchk)return v;
			m.lostchk=t+8;if(!SquadLostHears(m.lost))return v;
		}
		m.lost=0;
		let h=SquadRouteHandler.Get();if(!h||!h.done)return v;
		if(t>=m.chk){
			m.chk=t+20+(int(abs(pos.x))&7);
			double d=level.Vec2Diff(pos.xy,lasttargetpos.xy).length();
			if(level.Vec2Diff(m.last,lasttargetpos.xy).length()>111){
				if(level.Vec2Diff(m.rolled,lasttargetpos.xy).length()>555){m.rolled=lasttargetpos.xy;m.alt=SquadAI.Roll(sqai_mobwayaltn);} //you are somewhere else (15 m): it chooses again
				m.last=lasttargetpos.xy;m.best=d;
			}
			else if(d<m.best-32){m.best=d;m.gain=t;}
			if(m.arrived&&level.Vec3Diff(m.been,lasttargetpos).length()>111)m.arrived=false;
			bool was=m.on;
			m.on=!m.arrived&&(m.on||(t-m.seen>18?t-m.seen>18+max(0,m.wait):t-m.gain>=TICRATE*2))&&(d>640||t<squaddsalt||!h.WayStraight(self,lasttargetpos.xy));
			if(m.on&&!was){m.have=false;m.w=null;m.upd=0;m.calls=0;m.wasat=pos.xy;m.fails=0;SquadAILog.Every(self,"way",20,String.Format("way round: heads for where it knows you, %.0f m off",d/HDCONST_ONEMETRE));}
			if(!m.on&&was){m.best=d;m.gain=t;}
		}
		if(!m.on)return v;
		if(t>=m.heal&&!targetinsight&&findstate("heal")){ //something to raise goes first, as in HD's chase
			m.heal=t+TICRATE*2;
			let it=BlockThingsIterator.Create(self,HDCONST_SPEEDOFSOUND);
			while(it.Next())if(HDMobBase.CanHealThis(self,it.thing,0)){m.off=m.heal;m.have=false;return v;}
		}
		if(!m.w||t>=m.upd){
			let w=h.WayTo(target.PlayerNumber(),SquadRouteHandler.WayVer(self),lasttargetpos);
			if(w&&(m.alt||t<squaddsalt)&&sqai_mobwayalt){let v2=h.WayAlt(w,pos.xy);if(v2){w.used=t;w=v2;}}
			if(w!=m.w)m.have=false;
			m.w=w;m.upd=t+(w?TICRATE:8);
			if(!w){m.off=t+8;return v;}
		}
		m.w.used=t;
		if(++m.calls>=10){ //ten steps and still here: somebody or something is in the way, HD's own turning for a moment
			m.calls=0;bool stuck=level.Vec2Diff(m.wasat,pos.xy).length()<(flags&CHF_WANDER?8:24);m.wasat=pos.xy;
			if(stuck){m.have=false;m.fails++;
				if(m.fails>3)SquadAILog.Every(self,"waystuck",10,"way round: gives up for 5 s, blocked by "..SquadMobLog.Blk(self));
				if(m.fails==2&&sqai_mobwayalt&&blockingmobj&&blockingmobj.bismonster&&blockingmobj.health>0)m.alt=!m.alt; //behind others in a doorway: the other way in
				m.off=t+(m.fails>3?TICRATE*5:12+8*m.fails);if(m.fails>3)m.fails=0;return v;}
			m.fails=0;
		}
		if(level.Vec2Diff(m.prev,pos.xy).length()>96)m.have=false;
		m.prev=pos.xy;
		vector2 to=level.Vec2Diff(pos.xy,m.to);
		if(!m.have||t>=m.look||to.length()<radius+4){
			int r=h.WaySpot(m.w,self,m);
			m.have=r>0;m.look=t+TICRATE;
			if(r<=0){if(r)SquadAILog.Every(self,"wayno",10,"way round: gives up for 3 s, no way from here");m.off=t+(r?TICRATE*3:4);return v;}
			to=level.Vec2Diff(pos.xy,m.to);
			m.weave=m.open&&sqai_mobwayweave?h.WayWeave(self,to):0;
			if(r==2&&to.length()<48){m.arrived=true;m.been=lasttargetpos;m.on=false;m.have=false;return v;} //there: HD's own behaviour takes over
			if(r==1&&m.open&&m.tail&&random[sqway](0,2)){m.off=t+random[sqway](12,35);m.have=false;return v;} //too close behind another one: HD's own wandering for up to a second, so it falls back
		}
		if(to==(0,0))return v;
		if(m.drop)bnodropoff=false;
		to=to.unit()*1024;
		return m.weave&&m.open?RotateVector(to,m.weave):to;
	}
}
