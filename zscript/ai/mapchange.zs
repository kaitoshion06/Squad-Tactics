//Maps that change shape after they start. Floors and ceilings the map can move count as movable in the walkable map (marineroute.zs): no
//room kept beside their edges, no jumps, climbs or ladders. One that has moved, come to rest and can't be worked by marines or monsters is a
//lasting change: the map is updated round it at its new height, on a second handler in the background, and swapped in whole. Every line of a floor
//that can move is in the cell lists from the start, so the patches and their numbers always stay the same: only links, jumps and groups change.
extend class SquadRouteHandler{
	const SH_WAIT=70; //rest this long after the last one stopped, so floors that change together are done together
	const SH_MAXWAIT=700; //unless others go on moving for this long
	const SH_MS=1.; //ms per tic for an update
	array<int> shset,shpend; //sectors counted as fixed since their last move; moved ones not looked at yet. Saved
	transient array<double> shz,shc; //per sector: heights when the map was made
	transient SquadRouteHandler shn,shsrc; //the update being made; in the update: the map in use
	transient array<bool> shdc,shdj; //per cell of the update: links made anew, jumps made anew
	transient int shscan,shlast,shfirst,shn0,shtics,shdone;transient double shms,shworst;
	transient array<int> jln;transient int jli; //per jump: its ledge line

	//lines that block or let through since the map was made: a window shot or blown out, a wall a script opens or shuts
	const SH_LINES=3; //a line that keeps switching is left as blocking after this many openings
	transient array<bool> shlb;transient array<int> shln,shlc;transient int shls,shlp; //per line: blocks, times it opened; changed ones not in the map yet, next one to look at
	static bool ShBlocks(Line l){return l.flags&(Line.ML_BLOCKING|Line.ML_BLOCKEVERYTHING|Line.ML_3DMIDTEX);}
	void ShLineTick(){
		int n=min(shlb.size(),level.lines.size());
		for(int k=min(n,128);k>0;k--){
			if(shls>=n)shls=0;
			int i=shls++;let l=level.lines[i];bool b=ShBlocks(l);
			if(b==shlb[i]||!l.backsector)continue;
			if(!b&&++shlc[i]>SH_LINES)continue;
			if(!shpend.size()&&!shln.size())shfirst=level.time;
			shlb[i]=b;shln.push(i);shlast=level.time;
		}
	}
	//ladders put up already: which platforms of the new map they join
	void ShLadders(){
		ladct=-1;ladcs.clear();
		let li=ThinkerIterator.Create("SquadLadder");SquadLadder l;
		while(l=SquadLadder(li.Next()))if(l.grouped){int a=Near(l.foot.xy),b=Near(l.top.xy);l.grpFoot=a<0?-1:pgrp[a];l.grpTop=b<0?-1:pgrp[b];}
	}
	void ShapeReset(){ //end of Start: what is known of fixed floors goes into the new map
		shlb.clear();shlc.clear();shln.clear();shls=0;shlp=0;for(int i=0;i<level.lines.size();i++){shlb.push(ShBlocks(level.lines[i]));shlc.push(0);}
		shz.clear();shc.clear();shscan=0;shlast=level.time;shfirst=level.time;shn=null;
		for(int i=0;i<level.sectors.size();i++){let s=level.sectors[i];shz.push(s.CenterFloor());shc.push(s.CenterCeiling());}
		for(int i=shset.size()-1;i>=0;i--){
			int s=shset[i];if(s>=smove.size()||Busy(level.sectors[s])){if(s<smove.size()&&shpend.Find(s)==shpend.size())shpend.push(s);shset.Delete(i);continue;}
			smove[s]=false;
		}
	}
	bool ShWorked(int s){for(int q=tfirst[s];q>=0;q=tpnext[q])if(TrigKind(level.lines[tpline[q]]))return true;return false;} //a door or lift for marines
	bool ShMoved(int i){let s=level.sectors[i];return abs(s.CenterFloor()-shz[i])>0.5||abs(s.CenterCeiling()-shc[i])>0.5;}
	void ShapeTick(){
		ShapeWake();
		if(shn){
			shn.ShWatch();
			double t=MSTimeF();shn.ShapeRun();t=MSTimeF()-t;shms+=t;shworst=max(shworst,t);shtics++;
			if(shn.stage==9)ShapeAdopt();
			return;
		}
		ShLineTick();
		int ns=level.sectors.size();
		for(int k=min(ns,256);k>0;k--){
			if(shscan>=ns)shscan=0;
			int i=shscan++;
			if(!smove[i]||!ShMoved(i)||Busy(level.sectors[i])||shpend.Find(i)<shpend.size()||ShWorked(i))continue;
			if(!shpend.size()&&!shln.size())shfirst=level.time;
			shpend.push(i);shlast=level.time;
		}
		if(!shpend.size()&&!shln.size())return;
		int rest=shln.size();
		for(int i=shpend.size()-1;i>=0;i--){
			int s=shpend[i];if(Busy(level.sectors[s])){shlast=level.time;continue;}
			if(ShWorked(s)){shpend.Delete(i);shz[s]=level.sectors[s].CenterFloor();shc[s]=level.sectors[s].CenterCeiling();continue;}
			rest++;
		}
		if(rest&&(level.time-shlast>=SH_WAIT||level.time-shfirst>=SH_MAXWAIT))ShapeBegin();
	}
	//a fixed one that moves again: read as it is at once, updated again when it rests
	void ShapeWake(){
		bool any=false;
		for(int i=shset.size()-1;i>=0;i--){
			int s=shset[i];if(!Busy(level.sectors[s])&&!ShMoved(s))continue;
			shset.Delete(i);if(!shpend.size())shfirst=level.time;
			if(shpend.Find(s)==shpend.size())shpend.push(s);
			shlast=level.time;smove[s]=true;
			let sc=level.sectors[s];for(int k=0;k<sc.lines.size();k++){int li=sc.lines[k].Index();lflag[li]=LineFlag(sc.lines[k]);}
			if(!any){shdc.resize(gw*gh);for(int c=0;c<shdc.size();c++)shdc[c]=false;any=true;}
			ShMark(s,shdc,1);
		}
		if(!any)return;
		for(int c=0;c<shdc.size();c++)if(shdc[c]){
			for(int p=pfirst[c],e=pfirst[c]+pnum[c];p<e;p++)for(int k=lkfirst[p],f=lkfirst[p]+lknum[p];k<f;k++)lkflag[k]|=LK_DYN;
			if(wstage==4){wcbm[c]=true;wbmany=true;}
		}
		ShForget();for(int i=0;i<ways.size();i++){ways[i].stale=true;ways[i].nxt=null;} //a half-made replacement holds the old floors too
	}
	void ShForget(){ //everything worked out from heights
		ckk.clear();ckv.clear();ckl.clear();xcst.clear();ikk.clear();ikf.clear();ikd.clear();ikx.clear();ikr.clear();ikw.clear();dynm.clear();dxl.clear();tkk.clear();tkf.clear();wturny.clear();wthin.clear();
	}
	//cells sector s lies in or borders, and those up to r cells round them
	void ShMark(int s,array<bool> m,int r){
		let sc=level.sectors[s];
		for(int k=0;k<sc.lines.size();k++)ShMarkLine(sc.lines[k],m,r);
	}
	void ShMarkLine(Line ln,array<bool> m,int r){
		vector2 a=ln.v1.p,b=ln.v2.p;
		int cx0=max(0,int((min(a.x,b.x)-1-ox)/RT_CELL)),cx1=min(gw-1,int((max(a.x,b.x)+1-ox)/RT_CELL));
		int cy0=max(0,int((min(a.y,b.y)-1-oy)/RT_CELL)),cy1=min(gh-1,int((max(a.y,b.y)+1-oy)/RT_CELL));
		for(int cy=cy0;cy<=cy1;cy++)for(int cx=cx0;cx<=cx1;cx++){
			double x0=ox+cx*RT_CELL,y0=oy+cy*RT_CELL;
			if(SegBox(a,b,x0-1,y0-1,x0+RT_CELL+1,y0+RT_CELL+1))ShRing(cx,cy,m,r);
		}
	}
	void ShRing(int cx,int cy,array<bool> m,int r){for(int y=max(0,cy-r);y<=min(gh-1,cy+r);y++)for(int x=max(0,cx-r);x<=min(gw-1,cx+r);x++)m[y*gw+x]=true;}

	void ShapeBegin(){
		let n=SquadRouteHandler(new("SquadRouteHandler"));
		n.shset.Copy(shset);array<int> c;
		for(int i=0;i<shpend.size();i++)if(!Busy(level.sectors[shpend[i]])){c.push(shpend[i]);n.shset.push(shpend[i]);}
		n.Start(minsz);n.ox=ox;n.oy=oy;n.gw=gw;n.gh=gh; //the same cells as the map in use: a destroyed polyobject is moved to 32000,32000, far outside the first bounds
		n.shln.Move(shln);
		n.shsrc=self;n.shn0=c.size()+n.shln.size();shn=n;shms=0;shworst=0;shtics=0;
		n.ccount.Copy(ccount);n.cstart.Copy(cstart);n.clines.Copy(clines);n.pfirst.Copy(pfirst);n.pnum.Copy(pnum);
		n.px.Copy(px);n.py.Copy(py);n.pz.Copy(pz);n.pc.Copy(pc);n.psz.Copy(psz);n.psec.Copy(psec);n.pflag.Copy(pflag);
		n.ShLines();
		int nc=gw*gh;n.shdc.resize(nc);n.shdj.resize(nc);for(int i=0;i<nc;i++){n.shdc[i]=false;n.shdj[i]=false;}
		int r=int(max(sqai_gap,max(sqai_gaplight,sqai_gapheavy))*HDCONST_ONEMETRE/RT_CELL)+4; //as far as a jump or drop reaches
		n.shr=r;n.shl.Move(c);n.shchg.resize(level.sectors.size());for(int i=0;i<n.shchg.size();i++)n.shchg[i]=false;
		n.shpi=0;n.shpp=0;n.shlk=-1;
	}
	//a line with the same flat floor on both sides is not in the cell lists: one that blocks now goes in (runs in the update). Patches keep their
	//size, so those it runs through get two sides
	void ShLines(){
		array<int> hd,nx,al;int nc=gw*gh;
		for(int i=0;i<shln.size();i++){
			int li=shln[i];let ln=level.lines[li];if(!ShBlocks(ln)||shln.Find(li)<i)continue;
			vector2 a=ln.v1.p,b=ln.v2.p;
			int cx0=max(0,int((min(a.x,b.x)-1-ox)/RT_CELL)),cx1=min(gw-1,int((max(a.x,b.x)+1-ox)/RT_CELL));
			int cy0=max(0,int((min(a.y,b.y)-1-oy)/RT_CELL)),cy1=min(gh-1,int((max(a.y,b.y)+1-oy)/RT_CELL));
			for(int cy=cy0;cy<=cy1;cy++)for(int cx=cx0;cx<=cx1;cx++){
				double x0=ox+cx*RT_CELL,y0=oy+cy*RT_CELL;
				if(!SegBox(a,b,x0-1,y0-1,x0+RT_CELL+1,y0+RT_CELL+1))continue;
				int c=cy*gw+cx,k=cstart[c],e=cstart[c]+ccount[c];
				while(k<e&&clines[k]!=li)k++;
				if(k<e)continue; //in it already
				if(!hd.size()){hd.resize(nc);for(int q=0;q<nc;q++)hd[q]=-1;}
				al.push(li);nx.push(hd[c]);hd[c]=al.size()-1;
				for(int p=pfirst[c],pe=pfirst[c]+pnum[c];p<pe;p++){double h=psz[p]*0.5;if(SegBox(a,b,px[p]-h,py[p]-h,px[p]+h,py[p]+h))pflag[p]|=PF_EDGE;}
			}
		}
		if(!al.size())return;
		for(int c=nc-1;c>=0;c--)for(int k=hd[c];k>=0;k=nx[k]){clines.Insert(cstart[c],al[k]);ccount[c]++;} //from the back: the places before stay right
		int s=0;for(int c=0;c<nc;c++){cstart[c]=s;s+=ccount[c];}
	}
	transient array<int> shl;transient array<bool> shchg;transient int shr,shpi,shpp,shlk; //the update's changed sectors, and how far its setup is
	bool ShPrep(){ //what has to be made anew, over several tics: true = done
		for(;shpi<shl.size();){int s=shl[shpi++];shchg[s]=true;ShMark(s,shdc,1);ShMark(s,shdj,shr);if(Over())return false;}
		while(shlp<shln.size()){let l=level.lines[shln[shlp++]];ShMarkLine(l,shdc,1);ShMarkLine(l,shdj,shr);if(Over())return false;}
		while(shpp<px.size()){
			int p=shpp++;pflag[p]&=~(PF_JUMP|PF_TELE|PF_TELEIN);
			if(shchg[psec[p]]){
				vector2 v=(px[p],py[p]);let s=level.sectors[psec[p]];pz[p]=s.floorplane.ZatPoint(v);pc[p]=s.ceilingplane.ZatPoint(v);
				int k=CellOf(v.x,v.y);if(k>=0&&k!=shlk){shlk=k;ShRing(k%gw,k/gw,shdc,1);} //always its neighbours too: floors can touch without a line between them
			}
			if(!(shpp&63)&&Over())return false;
		}
		return true;
	}
	transient array<int> shdirt; //moved while the update was made: links may be from any height in between, even if it is back where it was
	void ShWatch(){
		for(int i=0;i<shset.size();i++)ShNote(shset[i]);
		int ns=level.sectors.size(); //and the ones still counted as movable: links over them are made at the height they have right then
		for(int k=min(ns,256);k>0;k--){if(shscan>=ns)shscan=0;int s=shscan++;if(smove[s]&&(Busy(level.sectors[s])||ShMoved(s))&&!ShWorked(s))ShNote(s);}
	}
	void ShNote(int s){if((Busy(level.sectors[s])||ShMoved(s))&&shdirt.Find(s)==shdirt.size())shdirt.push(s);}
	//one tic of the update (runs in the new handler)
	void ShapeRun(){
		t0=MSTimeF()-(RT_BUDGET-SH_MS);work=(RT_BUDGET-SH_MS)*1000;
		if(!ShPrep())return;
		while(stage<8&&!Over()){
			if(stage==1)StepLines();
			else if(stage==2){stage=4;it=0;sub=0;}
			else if(stage==4)ShLinks();
			else if(stage==5)ShJumps();
			else if(stage==6)StepGroups();
			else{
				let h=shsrc;for(int p=0;p<px.size();p++)if(lknum[p]&&h.lknum[p]&&h.glive[h.pgrp[p]])glive[pgrp[p]]=true; //in play before = still is
				Finish();stage=8;
			}
		}
		if(stage==8&&(!sqai_mobways||WayPrep(multiplayer?RT_BUDGET*1000:t0+RT_BUDGET)))stage=9;
	}
	void ShLinks(){
		let h=shsrc;int np=px.size();
		while(it<np){
			lkfirst.push(lkto.size());int c=CellOf(px[it],py[it]);bool d=c>=0&&shdc[c];
			if(d)LinksOf(it);
			else for(int k=h.lkfirst[it],e=k+h.lknum[it];k<e;k++){lkto.push(h.lkto[k]);lkflag.push(h.lkflag[k]);}
			lknum.push(lkto.size()-lkfirst[it]);it++;
			if((d||!(it&31))&&Over())return;
		}
		BuildTele();for(int i=0;i<np;i++)jhead.push(-1);
		it=0;sub=0;stage=5;
	}
	bool ShNear(Line ln){
		vector2 a=ln.v1.p,b=ln.v2.p;
		int cx0=max(0,int((min(a.x,b.x)-ox)/RT_CELL)),cx1=min(gw-1,int((max(a.x,b.x)-ox)/RT_CELL)),cy0=max(0,int((min(a.y,b.y)-oy)/RT_CELL)),cy1=min(gh-1,int((max(a.y,b.y)-oy)/RT_CELL));
		for(int y=cy0;y<=cy1;y++)for(int x=cx0;x<=cx1;x++)if(shdj[y*gw+x])return true;
		return false;
	}
	void ShJumps(){
		let h=shsrc;int nl=level.lines.size();
		while(it<nl){
			bool d=ShNear(level.lines[it]);
			while(sub<h.jln.size()&&h.jln[sub]<=it){
				int j=sub++;if(d||h.jln[j]<it)continue;
				int f=h.jfrom[j];
				jfrom.push(f);jto.push(h.jto[j]);jkind.push(h.jkind[j]);jln.push(it);jmx.push(h.jmx[j]);jmy.push(h.jmy[j]);jax.push(h.jax[j]);jay.push(h.jay[j]);
				jbx.push(h.jbx[j]);jby.push(h.jby[j]);jaz.push(h.jaz[j]);jbz.push(h.jbz[j]);jw.push(h.jw[j]);
				jnext.push(jhead[f]);jhead[f]=jfrom.size()-1;pflag[f]|=PF_JUMP;
			}
			if(d)JumpsOf(it);
			it++;if((d||!(it&31))&&Over())return;
		}
		it=0;sub=0;stage=6;
	}
	//jump j in the updated map n, -1 = gone
	int ShJump(SquadRouteHandler n,int j){
		if(j<0||j>=jfrom.size())return -1;
		for(int q=n.jhead[jfrom[j]];q>=0;q=n.jnext[q])
			if(n.jto[q]==jto[j]&&n.jkind[q]==jkind[j]&&abs(n.jmx[q]-jmx[j])<1&&abs(n.jmy[q]-jmy[j])<1&&abs(n.jaz[q]-jaz[j])<=8&&abs(n.jbz[q]-jbz[j])<=8)return q;
		return -1;
	}
	bool ShThrough(SquadRouteHandler n,SquadRouteWalker w){ //the rest of its route goes where links changed
		vector2 a=w.mo.pos.xy;
		for(int k=max(0,w.wi);k<w.rt.wx.size();k++){
			vector2 b=(w.rt.wx[k],w.rt.wy[k]);
			if(!(w.rt.wflag[k]&LK_TELEOUT)){int m=int((b-a).length()/64)+1;for(int i=0;i<=m;i++){vector2 v=a+(b-a)*(double(i)/m);int c=CellOf(v.x,v.y);if(c>=0&&n.shdc[c])return true;}}
			a=b;
		}
		return false;
	}
	void ShapeAdopt(){
		let n=shn;shn=null;int nre=0;
		let srh=SquadSearchHandler.Get();if(srh){srh.deads.clear();srh.smalls.clear();} //dead ends and small rooms: looked at again
		//walkers: jump numbers carried over, a new route where the old one goes through what changed
		array<SquadRouteWalker> again;
		let wi=ThinkerIterator.Create("SquadRouteWalker");SquadRouteWalker w;
		while(w=SquadRouteWalker(wi.Next())){
			if(!w.mo||!w.rt||w.rt.state!=2||w.status<0||w.status>1)continue;
			bool gone=false;let r=w.rt;
			for(int k=0;k<r.wjump.size();k++){
				if(r.wjump[k]<0)continue;
				int q=k<w.wi?-1:ShJump(n,r.wjump[k]);if(k>=w.wi&&q<0)gone=true;
				if(k==w.wi&&q>=0&&w.jgo)w.mo.SquadRtMove(4,self,q);
				r.wjump[k]=q;
			}
			let on=w.mo.floorsector;
			if(gone||!w.jgo&&!w.trip&&!(on&&Busy(on))&&ShThrough(n,w))again.push(w);
		}
		let mi=ThinkerIterator.Create("HDMobBase");HDMobBase m;array<HDMobBase> drop;
		while(m=HDMobBase(mi.Next())){
			if(m.squadmw){m.squadmw.w=null;m.squadmw.upd=0;}
			m.squadcrowdtil=0;
			if(m.squadladclaim&&m.squadladclaimj>=0){int q=ShJump(n,m.squadladclaimj);if(q<0)drop.push(m);else m.squadladclaimj=q;}
		}
		if(cur){cur.state=0;queue.Insert(0,cur);cur=null;}
		ccount.Move(n.ccount);cstart.Move(n.cstart);clines.Move(n.clines);lflag.Move(n.lflag);smove.Move(n.smove);pz.Move(n.pz);pc.Move(n.pc);pflag.Move(n.pflag);pgrp.Move(n.pgrp);garea.Move(n.garea);
		lkfirst.Move(n.lkfirst);lknum.Move(n.lknum);lkto.Move(n.lkto);lkflag.Move(n.lkflag);gsize.Move(n.gsize);glive.Move(n.glive);
		tfirst.Move(n.tfirst);tpline.Move(n.tpline);tpnext.Move(n.tpnext);
		tlfrom.Move(n.tlfrom);tlto.Move(n.tlto);tlline.Move(n.tlline);tlx.Move(n.tlx);tly.Move(n.tly);tdx.Move(n.tdx);tdy.Move(n.tdy);
		jfrom.Move(n.jfrom);jto.Move(n.jto);jkind.Move(n.jkind);jln.Move(n.jln);jhead.Move(n.jhead);jnext.Move(n.jnext);gj.Move(n.gj);
		jmx.Move(n.jmx);jmy.Move(n.jmy);jax.Move(n.jax);jay.Move(n.jay);jbx.Move(n.jbx);jby.Move(n.jby);jaz.Move(n.jaz);jbz.Move(n.jbz);jw.Move(n.jw);
		ngroups=n.ngroups;nlivegrp=n.nlivegrp;nlive=n.nlive;nlivelinks=n.nlivelinks;ndrop=n.ndrop;ndyn=n.ndyn;nclimb=n.nclimb;biggest=n.biggest;
		shset.Move(n.shset);shz.Move(n.shz);shc.Move(n.shc);
		for(int i=0;i<n.shdirt.size();i++)shz[n.shdirt[i]]=1000000; //done again: ShapeWake below takes it as moved
		for(int i=shpend.size()-1;i>=0;i--)if(shset.Find(shpend[i])<shset.size())shpend.Delete(i);
		for(int i=0;i<n.shpend.size();i++)if(shpend.Find(n.shpend[i])==shpend.size())shpend.push(n.shpend[i]);
		shlast=level.time;shfirst=level.time;
		ShForget();ways.clear();hears.clear();hstep=null;for(int i=0;i<MAXPLAYERS;i++)hroom[i]=null;ladct=-1;ladcs.clear();
		tgx.clear();tgy.clear();tgr.clear();tgs.clear();tgt.clear();tghard.clear();
		for(int i=banl.size()-1;i>=0;i--)if(banl[i]<0&&banl[i]>RT_SKIPSEC){banl.Delete(i);banto.Delete(i);}
		if(n.wstage==4){
			wrfirst.Move(n.wrfirst);wrnum.Move(n.wrnum);wrlk.Move(n.wrlk);wsrc.Move(n.wsrc);wcbm.Move(n.wcbm);wclow.Move(n.wclow);wlfirst.Move(n.wlfirst);wlline.Move(n.wlline);wlnext.Move(n.wlnext);
			wbmany=n.wbmany;wzero.Move(n.wzero);wnone.Move(n.wnone);wfalse.Move(n.wfalse);
			clfrom.Move(n.clfrom);clto.Move(n.clto);clfit.Move(n.clfit);cloutf.Move(n.cloutf);cloutn.Move(n.cloutn);clinf.Move(n.clinf);clinn.Move(n.clinn);clcf.Move(n.clcf);clcn.Move(n.clcn);
			clx.Move(n.clx);cly.Move(n.cly);cldx.Move(n.cldx);cldy.Move(n.cldy);clh.Move(n.clh);clz.Move(n.clz);clg.Move(n.clg);clit=n.clit;clhave=n.clhave;
			pbit=-1;pbq.clear();pba.clear();pbm.clear();pbx.clear();pby.clear();pbu.clear();pbv.clear();wstage=4;
		}else{wstage=0;clit=0;}
		ShLadders();
		for(int i=0;i<again.size();i++)if(again[i]){again[i].Replan();nre++;}
		for(int i=0;i<drop.size();i++)if(drop[i])drop[i].SquadLadClaimDrop("the floors changed");
		shdone++;n.shsrc=null;
		ShapeWake(); //moved again while the update was made
		SquadAILog.Log(String.Format("route map updated: %d floors/ceilings/blocking lines settled, %d fixed so far, %d waiting, %d jumps/ladders/climbs, %d groups (%d in play), %d routes asked again, %.0f ms over %d tics, worst %.1f",
			n.shn0,shset.size(),shpend.size(),jfrom.size(),ngroups,nlivegrp,nre,shms,shtics,shworst));
	}
}
