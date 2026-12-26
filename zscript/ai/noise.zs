//How far weapons carry, and enemies that stop walking into a place where others keep dying.
//The engine marks every open connected area whatever the distance, and HD's look reads those marks. Here each noise a player makes is
//noted with its reach, and an enemy only acts on the mark if one of them carries as far as it by walking distance. Whoever stands
//where the player could not walk to (closets, areas behind walls that open later) always hears it, or it would sleep there for good;
//with sqai_nstele on, in a closet with teleporters out it counts from where those come out.
class SquadHearMap{ //walking distance from one place outward over the walkable map, the way a player goes
	vector3 at;bool strict;double lim; //lim: searched no farther than this, 0 = everywhere
	int goalp,made,used,state; //its patch; 0 searching, 1 all of it done
	array<int> bp,ls,sr;array<double> dp,dl; //per patch: the link it is reached by (-1 not, -2 the place itself), distance; per link: 1 found 2 settled, patch it starts in, distance
	array<int> vt,pj;array<double> vx,vy,ux,uy;array<bool> vtl;bool tele;int nl; //ways only a player has are not in the map: these come after its links, with the patch and spot each leads to, the spot it leaves from, whether it is a teleporter. pj: per link the one before it
	array<Actor> cm;array<double> cx,cy,cd;array<bool> cf; //tight distances worked out: to whom, where it stood, distance, as short as it gets
	array<int> hp;array<double> hf;
	array<int> xof,xa,xn,xt; //teleporter closets: per patch 0 not looked at, 1 no way out by teleporter only, else 2+list; per list: first and number of its teleporters in xt
}
extend class SquadRouteHandler{
	const HEAR_NEAR=296; //a place this close to the remembered one uses it (8 m)
	const HEAR_KEEP=6; //above this many, one nobody asked for lately makes room
	const HEAR_IDLE=70; //that long not asked for
	const HEAR_MAX=64; //never more: a long fight on the move asks for one per place it was fought from, and they must not push each other out
	const HEAR_MS=1.; //most ms per tic
	transient array<SquadHearMap> hears;
	//the map knows a floor that moves at one height only: whoever is on one counts as on the map, wherever it is by now
	double HearZ(vector2 v,double z){
		int i=level.PointInSector(v).Index();if(i>=smove.size()||!smove[i]&&shset.Find(i)==shset.size())return z;
		int g=PatchAt(v.x,v.y);return g<0||!lknum[g]?z:pz[g];
	}
	SquadHearMap HearFrom(vector3 at){
		at.z=HearZ(at.xy,at.z);
		SquadHearMap best=null,fresh=null,old=null;int now=level.time;
		for(int i=0;i<hears.size();i++){
			let w=hears[i];
			if(w.strict==sqai_nsstrict&&level.Vec2Diff(w.at.xy,at.xy).length()<HEAR_NEAR&&abs(w.at.z-at.z)<48){
				if(now-w.made<TICRATE*30)fresh=w;
				if(!best||w.state>best.state||w.state==best.state&&w.made>best.made)best=w;
			}
			if(!old||w.used<old.used)old=w;
		}
		if(best)best.used=now;
		if(fresh){fresh.used=now;return best;} //an older one serves till the new one is done
		let w=HearNew(at,0,true);if(!w)return best;
		if(hears.size()>=HEAR_KEEP&&old&&(now-old.used>=HEAR_IDLE||hears.size()>=HEAR_MAX))hears.Delete(hears.Find(old));
		hears.push(w);
		return best?best:w;
	}
	SquadHearMap HearNew(vector3 at,double lim=0,bool later=false){ //later: its lists are only filled when its turn comes (HearTick), till then nothing is known
		at.z=HearZ(at.xy,at.z);int now=level.time,g=PatchAt(at.x,at.y);if(g<0||!lknum[g]||abs(pz[g]-at.z)>64)g=Near(at.xy);
		if(g<0||abs(pz[g]-at.z)>96)return null;
		let w=new("SquadHearMap");w.at=at;w.lim=lim;w.strict=sqai_nsstrict;w.goalp=g;w.made=w.used=now;
		if(!later)HearFill(w);
		return w;
	}
	void HearFill(SquadHearMap w){
		int g=w.goalp,np=px.size(),nl=lkto.size();w.nl=nl;w.bp.resize(np);w.dp.resize(np);w.ls.resize(nl);w.sr.resize(nl);w.dl.resize(nl);w.pj.resize(nl);
		for(int i=0;i<np;i++)w.bp[i]=-1;
		for(int i=0;i<nl;i++)w.ls[i]=0;
		w.bp[g]=-2;w.dp[g]=0;
		double st=rstep;bool tf=tfree;rstep=RT_STEP;tfree=false;rfall=true;HearOn(w,g,-1,0);rfall=false;rstep=st;tfree=tf;
	}
	int HearTo(SquadHearMap w,int j){return j<w.nl?lkto[j]:w.vt[j-w.nl];}
	bool HearCross(SquadHearMap w,int j){if(j<w.nl)return Crossing(w.sr[j],lkto[j]);xe=(w.vx[j-w.nl],w.vy[j-w.nl]);return true;}
	void HearWay(SquadHearMap w,int p,int q,vector2 e,double nd,int j,vector2 u,bool tl=false){w.pj.push(j);w.ux.push(u.x);w.uy.push(u.y);w.vtl.push(tl);if(tl)w.tele=true;w.vt.push(q);w.vx.push(e.x);w.vy.push(e.y);w.ls.push(1);w.dl.push(nd);w.sr.push(p);HeapPush(w.hp,w.hf,w.ls.size()-1,nd);}
	int HearNo(){return LK_TLINE|(sqai_nsstrict?0:LK_CLIMB);} //stricter rules: a ledge open to where the player walks is no closet, however high
	//a door or lift on the way: as it is now, a door that opens on use, or a lift that comes back. A wall that opens once is not a way
	//stricter rules: whatever can move counts as open, its floor in reach; only places nobody can ever walk to are left out
	bool HearDyn(int li,vector2 v,vector2 e){
		if(li<0||sqai_nsstrict)return true;
		if(LineOpen(li,v)||WayDoor(li,v))return true;
		let sv=level.PointInSector(v);if(Moves(sv)&&!IsLift(sv)&&sv.ceilingplane.ZatPoint(v)-sv.floorplane.ZatPoint(v)<RT_H)return true; //out of a shut door: the way in was checked
		let ln=level.lines[li];
		if(ln.backsector&&!ln.locknumber&&ln.activation&SPAC_Use&&(ln.special==11||ln.special==12)&&(!ln.args[0]||HasTag(ln.backsector,ln.args[0]))&&FrontOf(v,ln))return true; //one only players open
		let ds=FrontOf(v,ln)?ln.backsector:ln.frontsector;
		if(ds&&Moves(ds)&&!IsLift(ds))for(int q=tfirst[ds.Index()];q>=0;q=tpnext[q]){ //one that opens each time somebody walks up to it or uses a switch beside it; those that open only once are often traps
			let t=level.lines[tpline[q]];
			if(t.flags&Line.ML_REPEAT_SPECIAL&&TrigKind(t)==1&&level.Vec2Diff(v,(t.v1.p+t.v2.p)*0.5).length()<370)return true;
		}
		return ln.backsector&&(IsLift(ln.backsector)||IsLift(ln.frontsector));
	}
	void HearOn(SquadHearMap w,int p,int j,double d){
		bool edge=(pflag[p]&PF_EDGE)!=0;vector2 a=w.at.xy;
		if(edge&&j>=0){if(!HearCross(w,j))return;a=xe;}
		for(int k=lkfirst[p],e=lkfirst[p]+lknum[p];k<e;k++){
			int q=lkto[k],f=lkflag[k];
			if(f&HearNo()||w.ls[k]==2||w.bp[q]!=-1&&!(pflag[q]&PF_EDGE))continue;
			double nd=d+(px[q]-px[p],py[q]-py[p]).length();
			if(w.ls[k]==1&&w.dl[k]<=nd||!Crossing(p,q))continue;
			vector2 b=xs;
			if(f&LK_DYN&&!HearDyn(dynline,xs,xe))continue;
			if(edge){ //both sides of a ledge can lie in one patch
				int r=Walk(p,p,a,b,0);
				if(r<0||r&HearNo()||r&LK_DYN&&!HearDyn(dynline,a,b))continue;
			}
			w.ls[k]=1;w.dl[k]=nd;w.sr[k]=p;w.pj[k]=j;HeapPush(w.hp,w.hf,k,nd);
		}
		//deeper drops than any marine takes, short jumps
		double h=psz[p]*0.5;int last=-1;
		for(int s=0;s<4;s++)for(double o=-h+minsz*0.5;o<h;o+=minsz){
			int q=PatchAt(px[p]+(s==0?h+0.5:s==1?-h-0.5:o),py[p]+(s==2?h+0.5:s==3?-h-0.5:o));
			if(q<0||q==last)continue;
			last=q;
			if(!lknum[q]||w.bp[q]!=-1||LinkIdx(p,q)>=0||!CrossingTry(p,q)||xfl&HearNo()||xfl&LK_DYN&&!HearDyn(dynline,xs,xe))continue;
			vector2 e=xe,u=xs;
			if(edge){vector2 b=xs;int r=Walk(p,p,a,b,0);if(r<0||r&HearNo()||r&LK_DYN&&!HearDyn(dynline,a,b))continue;}
			HearWay(w,p,q,e,d+(px[q]-px[p],py[q]-py[p]).length(),j,u);
		}
		if(pflag[p]&PF_TELE)for(int i=0;i<tlfrom.size();i++)if(tlfrom[i]==p&&w.bp[tlto[i]]==-1&&level.lines[tlline[i]].activation&SPAC_Cross) //teleporters a player can take
			HearWay(w,p,tlto[i],(tdx[i],tdy[i]),d+(tlx[i]-px[p],tly[i]-py[p]).length(),j,(tlx[i],tly[i]),true);
		if(pflag[p]&PF_JUMP)for(int i=jhead[p];i>=0;i=jnext[i]){
			int q=jto[i];if(jkind[i]!=JK_GAP||q<0||w.bp[q]!=-1)continue;
			if(edge){int r=Walk(p,p,a,(jax[i],jay[i]),0);if(r<0||r&(HearNo()|LK_DYN))continue;}
			HearWay(w,p,q,(jbx[i],jby[i]),d+(px[q]-px[p],py[q]-py[p]).length(),j,(jax[i],jay[i]));
		}
	}
	void HearTick(){
		HearRooms();
		double n0=MSTimeF(),end=multiplayer?min(work+HEAR_MS*1000,RT_BUDGET*1000):n0+min(HEAR_MS,RT_BUDGET-(n0-t0));
		for(int i=0;i<hears.size();i++){
			let w=hears[i];if(w.state)continue;
			if(!w.bp.size()){HearFill(w);if(WayOver(end,lkto.size()*0.01))return;} //filled first: on a huge map that alone is a whole tic's share
			if(!HearRun(w,end))return;
		}
		for(int i=0;i<MAXPLAYERS;i++)if(hroom[i]&&!hroom[i].state&&!HearRun(hroom[i],end))return;
	}
	bool HearRun(SquadHearMap w,double end){ //true = done; a limited one is done in one go
			double st=rstep;bool tf=tfree;rstep=RT_STEP;tfree=false;rfall=true;
			while(w.hp.size()&&(w.lim>0||!WayOver(end))){
				double d=w.hf[0];if(w.lim>0&&d>w.lim)break;
				int j=HeapPop(w.hp,w.hf),p=HearTo(w,j);
				if(w.ls[j]==2||d>w.dl[j]||w.bp[p]!=-1&&!(pflag[p]&PF_EDGE))continue;
				w.ls[j]=2;if(w.bp[p]==-1){w.bp[p]=j;w.dp[p]=d;}
				HearOn(w,p,j,d);
			}
			rstep=st;tfree=tf;rfall=false;
			if(!w.hp.size()||w.lim>0)w.state=1;
			return w.state>0;
	}
	//steps, a pin, Second Flesh, going down: a short search of their own from the spot, never pushing out the ones above
	transient SquadHearMap hstep;
	transient SquadHearMap hroom[MAXPLAYERS]; //everywhere each player can walk to: tells too far off from no way at all
	void HearRooms(){
		if(level.time%35)return;
		for(int i=0;i<MAXPLAYERS;i++)HearRoom(i);
	}
	void HearRoom(int i){
			let p=playeringame[i]?players[i].mo:null;if(!p||p.health<1)return;
			let w=hroom[i];
			if(w&&w.strict==sqai_nsstrict){
				if(!w.state||level.time-w.made<TICRATE*5)return;
				int g=PatchAt(p.pos.x,p.pos.y);
				if(g<0||!lknum[g]||abs(pz[g]-HearZ(p.pos.xy,p.floorz))>64||w.bp[g]!=-1&&(sqai_nsstrict||level.time-w.made<TICRATE*30))return;
			}
			let n=HearNew((p.pos.xy,p.floorz));if(n)hroom[i]=n;
	}
	//a teleporter line that takes monsters, shut off by a wall for now or not
	bool MobTele(int t){let ln=level.lines[tlline[t]];return TeleSpec(ln.special)&&(ln.activation&SPAC_MCross||ln.flags&Line.ML_MONSTERSCANACTIVATE&&ln.activation&TRIG_CROSS);}
	//the closet m is in (its list in k) if teleporters are its only way to where the player walks; -1 = no such closet
	int ExitsOf(SquadHearMap k,Actor m){
		int p=PatchAt(m.pos.x,m.pos.y),np=k.bp.size();if(p<0||p>=np)return -1;
		if(!k.xof.size()){k.xof.resize(np);for(int i=0;i<np;i++)k.xof[i]=0;}
		if(k.xof[p])return k.xof[p]-2;
		array<int> q,got;array<bool> been;been.resize(np);for(int i=0;i<np;i++)been[i]=false;
		q.push(p);been[p]=true;bool walks=false;
		for(int i=0;i<q.size()&&!walks;i++){
			int c=q[i];
			for(int j=lkfirst[c],e=lkfirst[c]+lknum[c];j<e;j++){
				int n=lkto[j];if(been[n]||lkflag[j]&LK_TLINE)continue;
				if(k.bp[n]!=-1){walks=true;break;}
				been[n]=true;q.push(n);
			}
			if(pflag[c]&PF_TELE)for(int t=0;t<tlfrom.size();t++){
				if(tlfrom[t]!=c||!MobTele(t))continue;
				int n=tlto[t];
				if(k.bp[n]!=-1)got.push(t);else if(!been[n]){been[n]=true;q.push(n);} //on into the next closet
			}
		}
		int id=1;
		if(!walks&&got.size()){id=k.xa.size()+2;k.xa.push(k.xt.size());k.xn.push(got.size());for(int i=0;i<got.size();i++)k.xt.push(got[i]);}
		for(int i=0;i<q.size();i++)if(psec[q[i]]==psec[p]&&!k.xof[q[i]])k.xof[q[i]]=id;
		return id-2;
	}
	bool HearStep(Actor p,Actor m,double r){ //a walk of r or less from p to m; no way at all, or not known = true, the straight distance counts
		let w=hstep;
		if(!w||w.strict!=sqai_nsstrict||w.lim<r*1.6||level.time-w.made>TICRATE||level.Vec2Diff(w.at.xy,p.pos.xy).length()>37||abs(w.at.z-HearZ(p.pos.xy,p.floorz))>24){
			w=HearNew((p.pos.xy,p.floorz),r*1.6);if(!w)return true; //the rough distance reads up to half too long
			HearRun(w,0);hstep=w;
		}
		int c=hcnt,ct=htic;htic=level.time;hcnt=0; //not out of the guns' share
		double d=HearReal(w,m,r,true);
		hcnt=c;htic=ct;
		if(d>=0)return d<=r;
		int pl=p.PlayerNumber();let k=pl>=0?hroom[pl]:null;
		return !k||HearAt(k,m)==-2;
	}
	//walking distance from the place to m; -1 not worked out yet, -2 no way there or can't tell
	double HearAt(SquadHearMap w,Actor m){return HearAtP(w,m.pos.xy,m.floorz);}
	double HearAtP(SquadHearMap w,vector2 v,double z){
		int p=PatchAt(v.x,v.y);
		if(p<0||!lknum[p]||abs(pz[p]-HearZ(v,z))>RT_STEP&&!(pflag[p]&PF_EDGE))return -2;
		if(!w.bp.size())return -1;
		int j=w.bp[p];if(j==-1)return w.state?-2:-1;
		hearj=j;
		if(pflag[p]&PF_EDGE){
			bool tf=tfree;tfree=false;rfall=true;double d=HearSide(w,p,v,j);tfree=tf;rfall=false;
			return d>=0?d+(v.x-px[p],v.y-py[p]).length():w.state?-2:-1;
		}
		return w.dp[p]+(v.x-px[p],v.y-py[p]).length();
	}
	//a patch with a wall or ledge through it: the shortest way in that leads to v's side of it, first the one the patch was reached by (first). -1 = none
	transient int hearj; //the way in the last HearAtP went by
	double HearSide(SquadHearMap w,int p,vector2 v,int first){
		if(HearInto(w,p,v,first))return w.dp[p];
		double best=-1;int n=w.vt.size();
		if(wstage==4&&wrfirst.size()==px.size())for(int i=wrfirst[p],e=wrfirst[p]+wrnum[p];i<e;i++)best=HearBest(w,p,v,wrlk[i],first,best);
		else for(int k=lkfirst[p],e=lkfirst[p]+lknum[p];k<e;k++){int j=LinkIdx(lkto[k],p);if(j>=0)best=HearBest(w,p,v,j,first,best);}
		for(int i=0;i<n;i++)if(w.vt[i]==p)best=HearBest(w,p,v,w.nl+i,first,best);
		if(best<0)for(int k=lkfirst[p],e=lkfirst[p]+lknum[p];k<e;k++){ //in a nook none of them sees into: a straight walk to where the squares next to it are reached
			int q=lkto[k],j=w.bp[q];if(j==-1)continue;
			for(int i=pflag[q]&PF_EDGE?1:0;i<2;i++){
				vector2 u=(px[q],py[q]);if(i){u=w.at.xy;if(j>=0){if(!HearCross(w,j))break;u=xe;}}
				int r=Walk(-1,-1,v,u,0,true);if(r<0||r&HearNo())continue;
				double d=w.dp[q]+(u-v).length();if(best<0||d<best){best=d;hearj=j;}
				break;
			}
		}
		return best;
	}
	double HearBest(SquadHearMap w,int p,vector2 v,int j,int first,double best){
		if(j==first||w.ls[j]!=2||best>=0&&w.dl[j]>=best||!HearInto(w,p,v,j))return best;
		hearj=j;return w.dl[j];
	}
	bool HearInto(SquadHearMap w,int p,vector2 v,int j){ //from way in j (-2 = the place itself) to v
		vector2 a=w.at.xy;if(j>=0){if(!HearCross(w,j))return false;a=xe;}
		int r=Walk(p,p,a,v,0);return r>=0&&!(r&HearNo());
	}
	//the same way pulled tight round the corners: the rough distance goes from middle to middle of the map's squares and reads up to half too long
	//where they are big. Only worked out where the rough one is too far for r and the straight line is not. -1 this tic's share is used up
	const HEAR_TIGHT=4; //so many per tic
	const HEAR_LOOKS=140; //most straight walks tried for one
	transient int htic,hcnt,hlook;transient array<double> twx,twy;transient array<int> hhop; //the way: its points, 1 = the one after it is out of a teleporter
	double HearReal(SquadHearMap w,Actor m,double r,bool late=false){return HearRealP(w,m,m.pos.xy,m.floorz,r,late);} //late: rather the rough one than none
	double HearRealP(SquadHearMap w,Actor m,vector2 v,double z,double r,bool late){ //m null: a place, known by where it is
		double d=HearAtP(w,v,z);if(d<=r)return d;
		int c=0;if(m)c=w.cm.find(m);else while(c<w.cm.size()&&(w.cm[c]||(v-(w.cx[c],w.cy[c])).length()>1))c++;
		if(c<w.cm.size()&&(v-(w.cx[c],w.cy[c])).length()<37&&(w.cf[c]||w.cd[c]<=r))return w.cd[c];
		if(!w.tele&&(v-w.at.xy).length()>r)return d;
		if(htic!=level.time){htic=level.time;hcnt=0;}
		if(hcnt>=HEAR_TIGHT)return late?d:-1;
		hcnt++;
		double st=rstep;bool tf=tfree;rstep=RT_STEP;tfree=false;rfall=true;
		bool all=true;double nd=d;
		if(HearPath(w,v)){
			HearPull();nd=HearLen();
			if(nd>r){HearCut();HearCut();nd=HearLen();}else all=false;
			nd=min(d,nd);
		}
		rstep=st;tfree=tf;rfall=false;
		if(c>=w.cm.size()){w.cm.push(m);w.cx.push(0);w.cy.push(0);w.cd.push(0);w.cf.push(false);}
		w.cx[c]=v.x;w.cy[c]=v.y;w.cd[c]=nd;w.cf[c]=all;
		return nd;
	}
	bool HearPath(SquadHearMap w,vector2 v){ //from v back to the place
		twx.clear();twy.clear();hhop.clear();hlook=0;
		int j=hearj;HearPt(v);
		for(int g=0;j>=0;g++){
			if(g>4000)return false;
			vector2 a,b;bool hop=false;
			if(j<w.nl){if(!Crossing(w.sr[j],lkto[j]))return false;a=xs;b=xe;}
			else{int n=j-w.nl;a=(w.ux[n],w.uy[n]);b=(w.vx[n],w.vy[n]);hop=w.vtl[n];}
			HearPt(b);if(hop)hhop[hhop.size()-1]=1;
			HearPt(a);j=w.pj[j];
		}
		HearPt(w.at.xy);return true;
	}
	void HearPt(vector2 v){twx.push(v.x);twy.push(v.y);hhop.push(0);}
	bool HearClear(vector2 a,vector2 b){
		if(++hlook>HEAR_LOOKS)return false;
		int r=Walk(-1,-1,a,b,8,true);return r>=0&&!(r&HearNo())&&(sqai_nsstrict||!(r&LK_DYN));
	}
	void HearPull(){ //from each point on to the farthest one in a clear line
		array<double> kx,ky;array<int> kh;int n=twx.size(),i=0;
		while(i<n){
			kx.push(twx[i]);ky.push(twy[i]);kh.push(hhop[i]);
			if(hhop[i]||i>=n-2){i++;continue;}
			int e=i+1;while(e<n-1&&!hhop[e])e++; //not past a teleporter
			vector2 a=(twx[i],twy[i]);int lo=i+1;
			if(e>lo){
				if(HearClear(a,(twx[e],twy[e])))lo=e;
				else{
					int hi=e,s=2;
					while(i+s<hi){if(HearClear(a,(twx[i+s],twy[i+s])))lo=i+s;else{hi=i+s;break;}s*=2;}
					while(hi-lo>1){int mid=(lo+hi)/2;if(HearClear(a,(twx[mid],twy[mid])))lo=mid;else hi=mid;}
				}
			}
			i=lo;
		}
		twx.move(kx);twy.move(ky);hhop.move(kh);
	}
	void HearCut(){ //each corner taken as short as the walls let it
		for(int i=1;i<twx.size()-1;i++){
			if(hhop[i]||hhop[i-1])continue;
			vector2 b=(twx[i],twy[i]),a=(twx[i-1],twy[i-1])-b,c=(twx[i+1],twy[i+1])-b;double la=a.length(),lc=c.length();
			if(la<1||lc<1||la+lc-(a-c).length()<8)continue;
			double s=min(la,lc);
			for(int k=0;k<5&&s>8;k++,s*=0.5){
				vector2 u=b+a*(s/la),v=b+c*(s/lc);
				if(!HearClear(u,v))continue;
				twx[i]=u.x;twy[i]=u.y;twx.insert(i+1,v.x);twy.insert(i+1,v.y);hhop.insert(i+1,0);i++;break;
			}
		}
	}
	double HearLen(){double d=0;for(int i=0;i<twx.size()-1;i++)if(!hhop[i])d+=(twx[i+1]-twx[i],twy[i+1]-twy[i]).length();return d;}
}
class SquadNoise:EventHandler{
	enum ESqNoise{NS_SMG,NS_PISTOL,NS_355,NS_SAW,NS_HUNTER,NS_SLAYER,NS_ZM66,NS_LIB,NS_THUNDER,NS_ROCKET,NS_BOSS,NS_VULC,NS_BLAST,NS_BFG,NS_BRONTO,NS_OTHER,NS_BFGHIT,NS_SCATTER,NS_VOICE,NS_COUGH} //from NS_VOICE on no weapon: no closet hears it at any distance
	const NS_NEAR=20; //m: a loud noise this close in a straight line is always heard, over a pit or through a window
	const NS_WAIT=6; //s: the walking distance still isn't known, straight distance counts
	array<double> ex,ey,ez,ox,oy,oz;array<int> ek,et,ep; //each noise: where, where the player stood, kind, when, player
	int noted[MAXPLAYERS],heard; //when each last made one; the one the last Hears went by, -1 none
	static SquadNoise Get(){return SquadNoise(EventHandler.Find("SquadNoise"));}
	static int Reach(int k){ //m, 0 = no limit
		switch(k){
			case NS_SMG:return sqai_nssmg;case NS_PISTOL:return sqai_nspistol;case NS_355:return sqai_ns355;case NS_SAW:return sqai_nssaw;
			case NS_HUNTER:return sqai_nshunter;case NS_SLAYER:return sqai_nsslayer;case NS_ZM66:return sqai_nszm66;case NS_LIB:return sqai_nslib;
			case NS_THUNDER:return sqai_nsthunder;case NS_ROCKET:return sqai_nsrocket;case NS_BOSS:return sqai_nsboss;case NS_VULC:return sqai_nsvulc;
			case NS_BLAST:return sqai_nsblast;case NS_BFG:return sqai_nsbfg;case NS_BRONTO:return sqai_nsbronto;case NS_BFGHIT:return sqai_nsbfghit;case NS_SCATTER:return sqai_nsscatter;
			case NS_VOICE:return sqai_nsvoice;case NS_COUGH:return sqai_nscough;
		}
		return sqai_nsother;
	}
	static actor By(actor who){return !who?null:who.player?who:who.target&&who.target.player?who.target:null;}
	//written into HD's own alert calls: notes the noise and gives the engine its limit, none for a player's (the reach is checked by whoever hears it)
	static double Made(actor who,int k,double was=0){
		let p=By(who);let h=Get();
		if(!p||!h)return was;
		if(k==NS_VOICE)SquadBustHandler.Noise(p); //taunts, yells: heard through a door too
		h.Note(who,p,k);return 0;
	}
	//a BFG ball going off: HD tells nobody
	static void BfgHit(actor b){if(b.target&&b.target.player)b.A_AlertMonsters(Made(b,NS_BFGHIT));}
	void Note(actor who,actor p,int k){
		int pl=p.PlayerNumber(),now=level.time;if(pl<0)return;
		noted[pl]=now;
		for(int i=ek.size()-1;i>=0;i--)if(ek[i]==k&&ep[i]==pl&&level.Vec3Diff((ex[i],ey[i],ez[i]),who.pos).length()<111&&level.Vec3Diff((ox[i],oy[i],oz[i]),p.pos).length()<111){et[i]=now;return;}
		if(ek.size()>=64)Drop(0);
		ex.push(who.pos.x);ey.push(who.pos.y);ez.push(who.pos.z);ox.push(p.pos.x);oy.push(p.pos.y);oz.push(p.floorz);ek.push(k);et.push(now);ep.push(pl);
	}
	void Drop(int i){ex.Delete(i);ey.Delete(i);ez.Delete(i);ox.Delete(i);oy.Delete(i);oz.Delete(i);ek.Delete(i);et.Delete(i);ep.Delete(i);}
	//a fresh mark where a player stands that no known noise made: another mod's gun, a yell (also before SquadRushHandler.SoundFade takes the marks off)
	void Detect(){
		for(int i=0;i<MAXPLAYERS;i++){
			let p=playeringame[i]?players[i].mo:null;
			if(p&&p.cursector.soundtarget==p&&level.time-noted[i]>5)Note(p,p,NS_OTHER);
		}
	}
	//the walk can't be measured from there: straight distance, but whoever the player can never walk to still hears it
	int Unsure(SquadRouteHandler h,int pl,HDMobBase m,bool near){
		if(near)return 1;
		let k=h.hroom[pl];if(!k)return -1;
		double d=h.HearAt(k,m);return d==-2?1:d==-1?-1:0;
	}
	//noise i for somebody in teleporter closet x of k, with the reach r: as if it stood where its teleporters come out
	int ExitHears(SquadRouteHandler h,SquadHearMap k,int x,int i,double r,bool late){
		bool any=false,wait=false,quiet=ek[i]<=NS_355;
		vector3 e=(ex[i],ey[i],ez[i]),o=(ox[i],oy[i],oz[i]);if(level.Vec2Diff(e.xy,o.xy).length()>SquadRouteHandler.HEAR_NEAR)o=e; //a blast away from the player: measured from there
		for(int a=k.xa[x],b=k.xa[x]+k.xn[x];a<b;a++){
			int t=k.xt[a];if(!h.MobTele(t))continue; //used up
			any=true;
			vector2 v=(h.tdx[t],h.tdy[t]);double z=level.PointInSector(v).floorplane.ZAtPoint(v),st=level.Vec3Diff(e,(v,z)).length();
			if(st<=(quiet?r:min(r,NS_NEAR*HDCONST_ONEMETRE)))return 1;
			if(quiet)continue;
			let w=h.HearFrom(o);double d=w?h.HearRealP(w,null,v,z,r,late):-2;
			if(d==-1&&!late){wait=true;continue;}
			if(d<0?st<=r:d<=r)return 1;
		}
		return !any?1:wait?-1:0;
	}
	//1 m hears one of p's noises, 0 too far, -1 not known yet. mark: only its sector is marked, the engine didn't tell it by itself
	int Hears(HDMobBase m,actor p,bool mark,int since=-1){ //since: only noises made after that
		heard=-1;
		let h=SquadRouteHandler.Get();if(!h)return 1;
		if(!h.done)return -1; //the map is still being made: first moments of a level, a loaded game
		int now=level.time,pl=p.PlayerNumber(),life=sqai_soundfade<=0?int.max:int(max(sqai_soundfade,30)*TICRATE);
		bool any=false,wait=false;double mt=HDCONST_ONEMETRE;
		SquadHearMap k=null;int cx=-1;bool early=false; //in a closet teleporters lead out of: the noise counts from where they come out
		if(sqai_nstele&&h.tlfrom.size()&&pl>=0){
			if(!h.hroom[pl])h.HearRoom(pl);
			k=h.hroom[pl];
			if(k){double d=h.HearAt(k,m);if(d==-1)early=true;else if(d==-2&&!m.checksight(p))cx=h.ExitsOf(k,m);}
		}
		for(int i=ek.size()-1;i>=0;i--){
			if(ep[i]!=pl||now-et[i]>life||et[i]<=since)continue;
			heard=i;
			if(ek[i]<NS_VOICE&&(early||cx>=0)){
				bool late=now-et[i]>NS_WAIT*TICRATE;double r=Reach(ek[i])*mt;
				if(early&&!late){wait=true;continue;}
				if(cx>=0&&(r>0||mark&&ek[i]==NS_OTHER)){
					int v=ExitHears(h,k,cx,i,r>0?r:int.max,late);if(v==1)return 1;
					if(v<0)wait=true;else any=true;
					continue;
				}
			}
			if(mark&&ek[i]==NS_OTHER){ //a limit of its own kept it from m: only a closet still hears it
				let w=h.HearFrom((ox[i],oy[i],oz[i]));double d=w?h.HearAt(w,m):0;
				if(d==-2)return 1;
				if(d==-1)wait=true;
				continue;
			}
			any=true;
			double r=Reach(ek[i])*mt;if(r<=0)return 1;
			double st=level.Vec3Diff((ex[i],ey[i],ez[i]),m.pos).length();bool quiet=ek[i]<=NS_355;
			if(ek[i]>=NS_VOICE){ //in view, or no way to walk between them: straight distance; else the walk
				bool near=st<=r,gave=now-et[i]>NS_WAIT*TICRATE;
				if(near&&level.Vec3Diff((ex[i],ey[i],ez[i]),p.pos).length()<111&&m.checksight(p))return 1;
				let w=h.HearFrom((ox[i],oy[i],oz[i]));double d=w?h.HearReal(w,m,r,gave):-2;
				if(d==-1&&!gave)wait=true;
				else if(d<0?near:d<=r)return 1;
				continue;
			}
			if(st<=(quiet?r:min(r,NS_NEAR*mt)))return 1;
			let w=h.HearFrom((ox[i],oy[i],oz[i]));if(!w){int u=Unsure(h,pl,m,st<=r);if(u>0)return 1;if(u<0)wait=true;continue;}
			bool late=now-et[i]>NS_WAIT*TICRATE;double d=quiet?h.HearAt(w,m):h.HearReal(w,m,r,late);
			if(d==-2)return 1; //nowhere the player could walk to
			if(d<0){if(late){int u=Unsure(h,pl,m,st<=r);if(u>0)return 1;if(!u)continue;}wait=true;continue;}
			if(quiet)continue;
			if(level.Vec2Diff((ex[i],ey[i]),(ox[i],oy[i])).length()>SquadRouteHandler.HEAR_NEAR){ //a blast away from the player: measured from there
				if(st>r)continue;
				let b=h.HearFrom((ex[i],ey[i],ez[i]));d=b?h.HearReal(b,m,r,late):st;
				if(d==-1){if(late)return 1;wait=true;continue;}
				if(d<0)d=st;
			}
			if(d<=r)return 1;
		}
		heard=-1;
		if(wait)return -1;
		if(any){m.squadnsno=true;m.squadnsw=0;return 0;}
		if(mark||m.squadnsno)return 0;
		if(!m.squadnsw)m.squadnsw=now; //told by a noise this handler hasn't seen yet
		if(now-m.squadnsw<=6)return -1;
		m.squadnsw=0;return 1;
	}

	//AI log: the noise the last Hears went by
	string HeardWhat(actor m){
		static const string KINDS[]={"SMG","pistol","revolver","chainsaw","Hunter","Slayer","ZM66","Liberator","Thunder Buster","rocket launcher","boss rifle","Vulcanette","blast","BFG","Brontornis","unknown weapon","BFG ball impact","Thunder Buster scattershot","voice or jetpack","cough"};
		if(heard<0||heard>=ek.size())return "hears you, no noise on record";
		int k=ek[heard];double r=Reach(k),d=level.Vec3Diff((ex[heard],ey[heard],ez[heard]),m.pos).length()/HDCONST_ONEMETRE;
		return String.Format("hears a noise of yours: %s, %.1f s ago, %.0f m off in a straight line, %s",KINDS[k],(level.time-et[heard])/double(TICRATE),d,
			r<=0?"no limit":d>r?String.Format("carries %.0f m but no way to walk there",r):String.Format("carries %.0f m",r));
	}

	//---- places where enemies keep dying
	const DS_RAD=185; //5 m
	array<double> rx,ry,rz;array<int> rt,rp; //deaths by a player lately
	array<double> dx,dy,dz,qx,qy;array<int> dt,dp,dgo,dopen,dn; //each such place: where, where the player was, last death, player, next group from, since when it goes, how many still may
	void DsDrop(int i,string why){
		SquadAILog.Log(String.Format("deadly place at %.0f,%.0f forgotten: %s",dx[i],dy[i],why));
		dx.Delete(i);dy.Delete(i);dz.Delete(i);qx.Delete(i);qy.Delete(i);dt.Delete(i);dp.Delete(i);dgo.Delete(i);dopen.Delete(i);dn.Delete(i);
	}
	int DsWaitTics(){return SquadAI.Secs(sqai_learnwait0,sqai_learnwait1);}
	override void WorldThingDied(WorldEvent e){
		let d=HDMobBase(e.Thing);
		if(!sqai_learn||!d||d.bfriendly||!d.bismonster||d is "HDBarrel")return;
		actor k=e.Inflictor;
		if(k&&!k.player)k=k.target;
		if(!k||!k.player)k=d.target&&d.target.player?d.target:null; //bled out after your hit
		if(!k)return;
		int pl=k.PlayerNumber(),now=level.time;
		for(int i=0;i<dx.size();i++)if(dp[i]==pl&&level.Vec2Diff((dx[i],dy[i]),d.pos.xy).length()<=DS_RAD&&abs(dz[i]-d.pos.z)<96){
			dt[i]=now;qx[i]=k.pos.x;qy[i]=k.pos.y;dgo[i]=now+DsWaitTics();dopen[i]=0;return;
		}
		rx.push(d.pos.x);ry.push(d.pos.y);rz.push(d.pos.z);rt.push(now);rp.push(pl);
		int n=0;double sx=0,sy=0;
		for(int i=rx.size()-1;i>=0;i--){
			if(now-rt[i]>TICRATE*60){rx.Delete(i);ry.Delete(i);rz.Delete(i);rt.Delete(i);rp.Delete(i);continue;}
			vector2 v=level.Vec2Diff(d.pos.xy,(rx[i],ry[i]));
			if(rp[i]==pl&&v.length()<=DS_RAD&&abs(rz[i]-d.pos.z)<96){n++;sx+=v.x;sy+=v.y;}
		}
		if(n<sqai_learnn)return;
		dx.push(d.pos.x+sx/n);dy.push(d.pos.y+sy/n);dz.push(d.pos.z);qx.push(k.pos.x);qy.push(k.pos.y);dt.push(now);dp.push(pl);dgo.push(now+DsWaitTics());dopen.push(0);dn.push(0);
		SquadAILog.Log(String.Format("deadly place at %.0f,%.0f: %d died there, the others wait",d.pos.x+sx/n,d.pos.y+sy/n,n));
	}
	override void WorldTick(){
		Detect();
		if(level.time%18)return;
		for(int i=dx.size()-1;i>=0;i--){
			let p=playeringame[dp[i]]?players[dp[i]].mo:null;
			if(!sqai_learn||!p||p.health<1)DsDrop(i,"off or you are gone");
			else if(level.time-dt[i]>TICRATE*60)DsDrop(i,"no death for 60 s");
			else if(level.Vec2Diff(p.pos.xy,(qx[i],qy[i])).length()>15*HDCONST_ONEMETRE)DsDrop(i,"you moved 15 m");
		}
	}
	//how far along its way m gets to place i; -1 not on its way, -2 not known yet
	double DsAlong(int i,SquadRouteHandler h,SquadWay w,HDMobBase m){
		vector2 c=(dx[i],dy[i]),v=m.pos.xy;double tot=0,z=m.pos.z;
		int p=h.Near(v);if(p<0)return -1;
		int j=h.WayNext(w,p,v);
		for(int n=0;n<400;n++){
			if(j==-3){w.need=level.time;return -2;}
			if(j==-1)return -1;
			vector2 to=w.at.xy;double tz=w.at.z;
			if(j>=0){if(!h.WayCross(j))return -1;to=h.xe;p=h.WayDest(j);tz=h.pz[p];}
			if(min(abs(z-dz[i]),abs(tz-dz[i]))<96&&SquadZap.SegDist(c,v,to)<111)return tot+level.Vec2Diff(v,c).length();
			if(j==-2)return -1;
			tot+=(to-v).length();v=to;z=tz;
			j=h.WayEdge(p)?h.WayNext(w,p,v):w.bp[p];if(j==-1&&!w.state)j=-3;
		}
		return -1;
	}
	//its turn to go in with a group
	bool DsGo(int i){
		int now=level.time;
		if(now<dgo[i])return false;
		if(!dopen[i]){dopen[i]=now;dn[i]=sqai_learngroup;}
		if(dn[i]<=0||now-dopen[i]>TICRATE*10){dgo[i]=now+DsWaitTics();dopen[i]=0;return false;}
		dn[i]--;return true;
	}
	bool DsWait(HDMobBase m){
		let p=m.target;int pl=p.PlayerNumber(),now=level.time;let h=SquadRouteHandler.Get();
		if(!h||!h.done||now<m.squaddsgo||!SquadAI.Known(m.lasttargetpos)||m.CheckSight(p))return false;
		bool looked=false,marine=SquadLadder.IsMarine(m);SquadWay w=null;
		for(int i=0;i<dx.size();i++){
			if(dp[i]!=pl||level.Vec2Diff(m.pos.xy,(dx[i],dy[i])).length()<=DS_RAD&&abs(dz[i]-m.pos.z)<96)continue; //already in it
			if(!looked){
				looked=true;
				let e=h.HearFrom((p.pos.xy,p.floorz));if(!e||h.HearAt(e,m)<0)return false; //in a closet or on floor the map doesn't know: never held back
				if(m.findstate("heal")){let it=BlockThingsIterator.Create(m,HDCONST_SPEEDOFSOUND);while(it.Next())if(HDMobBase.CanHealThis(m,it.thing,0))return false;}
				w=h.WayTo(pl,SquadRouteHandler.WayVer(m),m.lasttargetpos);if(w)w.used=now;
			}
			if(!m.squaddsr)m.squaddsr=frandom[sqnoise](6,13)*HDCONST_ONEMETRE; //each stops at its own distance: no heap
			double d;
			if(w)d=DsAlong(i,h,w,m);
			else d=SquadZap.SegDist((dx[i],dy[i]),m.pos.xy,m.lasttargetpos.xy)<111?level.Vec2Diff(m.pos.xy,(dx[i],dy[i])).length():-1;
			if(d==-2){if(m.squaddson)return true;continue;}
			if(d<0)continue;
			if(w&&!marine&&sqai_mobwayalt){let a=h.WayAlt(w,m.pos.xy);if(a){a.used=now;double ad=DsAlong(i,h,a,m);
				if(ad==-1){if(now>=m.squaddsalt)SquadAILog.Every(m,"dsalt",20,"deadly place ahead: takes another way in");m.squaddsalt=now+TICRATE*3;continue;}}}
			if(d>m.squaddsr)continue;
			if(DsGo(i)){m.squaddsgo=now+TICRATE*20;SquadAILog.Mob(m,"deadly place: goes in with a group");return false;}
			return true;
		}
		return false;
	}
}
extend class HDMobBase{
	//the sound got here within r in a straight line: also by foot? In view, or with no way to walk between them, the straight distance is enough
	bool SquadHearsQuiet(actor p,double r){
		if(distance3d(p)>r)return false;
		if(checksight(p))return true;
		let h=SquadRouteHandler.Get();
		return !h||!h.done||h.HearStep(p,self,r);
	}
	actor squadhearby;int squadhearat; //the player whose noise reached it; when
	bool squadnsno;int squadnsw; //turned one down; waiting for one to be noted since
	void SquadHeardIt(actor p){lastheard=p;squadhearby=p;squadhearat=level.time;} //idle ones wake to it (HD's look)
	//lastheard still stands for a noise that reached it: none of that player's since, or it is not forgotten yet. A later one may be far off: that one is checked by itself
	bool SquadHearOk(actor a,SquadNoise n){
		if(!a||squadhearby!=a)return false;
		int pl=a.PlayerNumber();
		if(!n||pl<0||n.noted[pl]<=squadhearat||sqai_soundfade<=0||level.time-squadhearat<=max(sqai_soundfade,30)*TICRATE)return true;
		squadhearby=null;squadnsno=true; //that noise is accounted for, not one nobody noted
		return false;
	}
	//who it heard, for HD's look: lastheard or the sector's mark, a player only if the noise carries this far
	actor SquadHeardWho(){
		actor a=lastheard;bool mark=!a;
		if(mark){squadhearby=null;a=SquadRushHandler.SoundMark(cursector);}
		let n=SquadNoise.Get();
		if(!a||!a.player||bfriendly||!n||SquadHearOk(a,n))return a;
		int r=n.Hears(self,a,mark);
		if(r==1){
			squadhearby=a;squadhearat=level.time;squadnsno=false;
			if(SquadAILog.LogOn())SquadAILog.Every(self,"heard",30,n.HeardWhat(self));
			return a;
		}
		if(!r&&!mark)SquadAILog.Every(self,"farshot",60,"a noise of yours is too far off to wake it");
		return null;
	}
	//after a long time without seeing you HD wipes where a monster knows you, though it still hunts you. A new noise that reaches it tells it again; true = it knows
	bool SquadLostHears(int since){
		let n=SquadNoise.Get();if(!n||lastheard!=target||n.Hears(self,target,false,since)!=1||n.heard<0)return false;
		lasttargetpos=(n.ex[n.heard],n.ey[n.heard],n.ez[n.heard]);bouncecount=0;
		SquadAILog.Every(self,"lostheard",20,"had lost track of you: goes for a noise it heard");
		return true;
	}
	int squaddschk,squaddsgo,squaddsalt;bool squaddson;double squaddsr; //next check, may go in till, other way in till; waits; how far off it stops
	//waits out of sight before a place where others keep dying
	bool SquadDsHold(int flags){
		if(
			!sqai_learn||bfriendly||health<1||!target||!target.player||target.health<1||targetinsight||goal||threat||bfrightened||squadpainp||bfloat
			||flags&(CHF_FLEE|CHF_DONTMOVE)||self is "Babuin"||self is "Boner"||self is "SatanRobo"||self is "Spiderdemon"||self is "NinjaPirate"
		){squaddson=false;return false;}
		let n=SquadNoise.Get();if(!n||!n.dx.size()){squaddson=false;return false;}
		if(level.time<squaddschk)return squaddson;
		squaddschk=level.time+10+(int(abs(pos.x))&7);
		bool was=squaddson;squaddson=n.DsWait(self);
		if(squaddson&&!was)SquadAILog.Every(self,"dshold",10,"deadly place ahead: waits out of sight");
		return squaddson;
	}
	//from HD's chase: everybody but marines, who have it in their own list of plans
	int SquadDsChase(int flags){
		if(SquadLadder.IsMarine(self)||self is "HDOperator"||!SquadDsHold(flags))return 0;
		frame=0;return CHF_DONTMOVE|CHF_NODIRECTIONTURN;
	}
}
