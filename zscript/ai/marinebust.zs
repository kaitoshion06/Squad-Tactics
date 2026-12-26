//door busters (sqai_bust): a marine heading for you out of sight (chase, flank or walk-round route, rush, HD's own chase), with you hurt (health at or under sqai_busthp) or right
//after one of its bullets hit you (you broke its line of sight within sqai_bustwindow s of the hit), that reaches a shut door
//on its route (never a key door, never a lift) plants one of HD's door busters on it instead of opening it. It walks back the
//way it came till it is sqai_bustsafe m off (out of view of the buster when the route allows), waits for teammates to clear,
//sets it off, then rushes through (sqai_bustnade in 10: a frag through the hole first). Teammates near the door hold back
//meanwhile, ones inside that range step away first. sqai_bustcarry in 10 marines carry one; an unused one drops sqai_bustdrop in 10 on death.
//Door roll (SquadBustAt, rolled last so other refusals keep it; again 10 s later): weights buster sqai_doorbust / tear gas sqai_doorgas / nothing
//sqai_doornone (morale: SquadDoorW); an outcome it can't do (no buster, no gas can, gas checks fail) drops out and the others share its part.
//Door gas (phases 11-15): steps to the frame's side, opens the door with the can in hand, throws it in as soon as the door is open and the
//wind-up done (at you if it sees you, else 3-5 m past the door), shuts the door, backs off like the buster and waits in an ambush hold
//(fires fast on sight). Gas gone: high morale rushes in at once, normal 5-10 s later; shaken holds 20 s, broken 30 s, then the usual
//lost-you behaviour. Teammates hold back and keep off the door meanwhile (as at a buster).
//Seeing you mid-way ends it (you within 4 m of the buster and it far enough: sets it off at once; the buster stays on the door), except a frag
//it already meant to throw: that one still flies, at you if it sees you.
extend class SquadRouteHandler{
	array<HDMobBase> bustby;array<int> bustsec; //marines busting a door now, the door's sector
	array<int> bustkeys; //per sector: 0 not checked, 1 a key door, 2 no key
	HDMobBase BustOn(int sec){
		for(int i=bustby.size()-1;i>=0;i--){
			if(!bustby[i]||bustby[i].health<1||!bustby[i].squadbustph){bustby.delete(i);bustsec.delete(i);continue;}
			if(bustsec[i]==sec)return bustby[i];
		}
		return null;
	}
	static bool BustLocked(Line l){int s=l.special;return l.locknumber>0||s==13&&l.args[3]||s==202&&l.args[4]||(s==83||s==85)&&l.args[4];} //Door_LockedRaise, Generic_Door, ACS_LockedExecute(Door)
	static bool BustAcs(int s){return s>=80&&s<=85||s==226;} //arg 0 is a script number, not a tag
	//a key door: a locked line on it, or a locked line elsewhere aimed at it by tag
	bool BustKey(int sec){
		if(bustkeys.size()!=level.sectors.size()){bustkeys.clear();for(int i=0;i<level.sectors.size();i++)bustkeys.push(0);}
		if(bustkeys[sec])return bustkeys[sec]==1;
		Sector ds=level.sectors[sec];bool key=false;
		for(int i=0;i<ds.lines.size()&&!key;i++)if(BustLocked(ds.lines[i]))key=true;
		for(int i=0;i<level.lines.size()&&!key;i++){
			let l=level.lines[i];
			if(!BustLocked(l)||BustAcs(l.special)||!l.args[0])continue;
			let it=level.CreateSectorTagIterator(l.args[0]);int s;
			while((s=it.Next())>=0)if(s==sec){key=true;break;}
		}
		bustkeys[sec]=key?1:2;
		return key;
	}
}
class SquadHuntGroup play{
	actor pl;HDMobBase leader;array<HDMobBase> mem;int began,til;
}
class SquadHuntHandler:EventHandler{
	array<SquadHuntGroup> groups;
	static SquadHuntHandler Get(){return SquadHuntHandler(EventHandler.Find("SquadHuntHandler"));}
	//the one live hurt-player hunt group for this player, if any: a second leader is never made while one exists
	SquadHuntGroup ForPlayer(actor pl){
		for(int i=groups.size()-1;i>=0;i--){
			let g=groups[i];
			if(!g||g.til<=level.time||!g.pl||g.pl.health<1){groups.delete(i);continue;}
			if(g.pl==pl)return g;
		}
		return null;
	}
	override void WorldTick(){
		for(int i=groups.size()-1;i>=0;i--){
			let g=groups[i];
			if(!g){groups.delete(i);continue;}
			if(g.til<=level.time||!g.pl||g.pl.health<1){
				for(int k=0;k<g.mem.size();k++){let m=g.mem[k];if(m&&m.squadhuntg==g){m.squadhuntg=null;if(m.squadhunttil==g.til)m.squadhunttil=0;}}
				groups.delete(i);continue;
			}
			for(int k=g.mem.size()-1;k>=0;k--){let m=g.mem[k];if(!m||m.health<1||m.squadhuntg!=g||m.squadhunttil<g.til)g.mem.delete(k);}
			if(!g.mem.size())groups.delete(i);
		}
	}
	void Enlist(SquadHuntGroup g,HDMobBase o){
		if(g.mem.find(o)>=g.mem.size())g.mem.push(o);
		o.squadhuntg=g;o.squadhunttil=g.til;o.squadhuntnext=level.time;o.squadhuntready=false;
		if(!o.target||o.target.health<1)o.target=g.pl;
		o.lasttargetpos=g.leader.lasttargetpos;o.lasttargetheight=g.leader.lasttargetheight;
		if(!o.InStateSequence(o.curstate,o.ResolveState("see")))o.SetStateLabel("see");
	}
	SquadHuntGroup Start(HDMobBase leader){
		let g=new("SquadHuntGroup");g.pl=leader.target;g.leader=leader;g.began=level.time;g.til=level.time+TICRATE*60;groups.push(g);
		Enlist(g,leader);
		double r=sqai_huntrecruit*HDCONST_ONEMETRE;
		array<HDMobBase> cand;array<double> cd;
		let it=BlockThingsIterator.Create(leader,r);
		while(it.Next()){
			let o=HDMobBase(it.thing);
			if(!o||o==leader||o.bfriendly!=leader.bfriendly||!o.SquadTeammate()||!o.SquadHuntCanJoin(g.pl)||level.Vec2Diff(o.pos.xy,leader.pos.xy).length()>r||!leader.checksight(o))continue;
			double d=level.Vec2Diff(o.pos.xy,leader.pos.xy).length();int k=0;while(k<cand.size()&&cd[k]<=d)k++;
			cand.insert(k,o);cd.insert(k,d);
		}
		int mx=clamp(int(sqai_huntmax),0,10),got=0;
		for(int k=0;k<cand.size()&&got<mx;k++){
			Enlist(g,cand[k]);got++;
			SquadAILog.Mob(leader,String.Format("hurt-door hunt: recruits %s (%.1f m)",SquadAILog.Name(cand[k]),cd[k]/HDCONST_ONEMETRE));
		}
		return g;
	}
}
extend class HDMobBase{
	int squaddbs;bool squaddbset; //door busters carried (rolled the first time it matters)
	int squadbusthit,squadbustseen; //level.time one of its bullets last hit its player target / it last saw that target (only tracked for a minute after a hit)
	int squadhunttil,squadhuntnext;bool squadhuntready;SquadHuntGroup squadhuntg; //hurt-player hunt: latched till (level.time), next route look; the target was in sight and hurt/hit; its shared hunt group
	int squadbustph,squadbustt0,squadbustno,squadbustli,squadbustsec,squadbusttic;bool squadbusthold; //phase (0 none, 1 planting, 2 backing off, 3 waiting to set it off, 4 just went off, 5 frag wind-up, 6 frag thrown); phase start; no new try till; door line, its sector
	vector2 squadbustdoor,squadbustback,squadbustside;vector3 squadbustnadeat;DoorBusterPlanted squadbustdb; //door spot, where to back off to, unit vector from the door to its own side, frag spot
	vector2 squadbustaway,squadbustback2;int squadbustlook,squadbustblock,squadbustawayre;bool squadbustyield;
	bool squadbustnouse,squadbustcuw; //door use switched off (HD's chase opens a door it is blocked by even when told not to move), its own setting //teammate stepping away from someone else's buster: its spot, next look
	virtual bool SquadBustZed(){return false;} //raised as a zombie (SquadQuickReact)
	virtual void SquadBustRush(){} //rush through the hole (SquadQuickReact)
	virtual bool SquadBustRushTo(vector3 spot,double r){return false;} //rushing through a busted door toward spot (within r + 4 m of where it heads): frags/grenades keep off it (SquadQuickReact)
	virtual bool SquadBustJoin(vector3 ltp,double lth){return false;} //a teammate's buster went off nearby: true = rushes through with it (SquadQuickReact)
	bool squadbustfpnear; //its frag spot reaches only a spot by you, not you
	vector2 squadbustfp; //where it steps to for a frag at you (SquadBustFragPos)
	bool squadbustyou,squadbustnear;int squadbustgone,squadbustrushtil; //its frag spot is you; when its frag went off (phase 6); its rush through the hole lasts till (no flank meanwhile)
	virtual int SquadBustNadeOk(vector3 spot){return 1;} //0 = a frag it can lob there: winds up (SquadNades); 1 none, 2 a teammate near the spot, 3 no clear arc
	virtual bool SquadBustThrow(vector3 spot){return false;}
	virtual void SquadBustHideFrag(){} //frag wind-up dropped: out of its hand (SquadNades)
	virtual bool SquadBustArcAt(vector3 spot){return false;} //a frag through the hole could reach spot from here, straight or banked (SquadNades; no wind-up) //false = no clear arc after all, frag kept
	//door gas (SquadNades): has a can to throw; why not at spot ("" = fine; door: its own side of it doesn't count); a tight-gap arc to spot (kept);
	//can in hand on/off; the throw (null = no arc after all); hurt mid wind-up: can at its feet. SquadQuickReact: ambush reaction (fires fast on sight)
	virtual bool SquadGasDoorHas(){return false;}
	virtual string SquadGasDoorSkip(vector3 spot,Line door,bool noself=false,bool nowind=false){return "no tear gas";}
	virtual bool SquadGasDoorArc(vector3 spot){return false;}
	virtual void SquadGasDoorShow(bool on){}
	virtual Actor SquadGasDoorThrow(vector3 spot){return null;}
	virtual void SquadGasDoorDrop(){}
	virtual void SquadGasDoorAmbush(){}
	bool squadbustgas,squadgdgo,squadgdgoin; //this door run throws gas, not a buster; its walk started; goes in once the gas is gone
	vector3 squadgdspot;vector2 squadgdfp;Actor squadgdcan; //where the can goes, frame-side spot, the can in the air
	int squadgdwind,squadgdopen,squadgdthrew,squadgdclear,squadgdwait,squadgdamb; //can out since; door first seen open; thrown; gas gone since; wait after that (tics); teammate ambush set till
	//door roll weight: morale full (10) sqai_mrd*max, high/shaken/broken sqai_mrd*0/2/3, else sqai_doorbust/sqai_doorgas
	double SquadDoorW(bool gas){
		if(sqai_mrfx&&SquadMoraleHandler.Of(bfriendly?1:0)>=10)return gas?sqai_mrdgasmax:sqai_mrdbustmax;
		return gas?SquadMoodV(sqai_doorgas,"sqai_mrdgas"):SquadMoodV(sqai_doorbust,"sqai_mrdbust");
	}
	void SquadBustHitNote(bool boom){if(!boom)squadbusthit=level.time;} //SquadHitPlayer: bullets only
	bool SquadBustHitOk(){return squadbusthit&&level.time-squadbusthit<TICRATE*60&&squadbustseen>=squadbusthit&&squadbustseen-squadbusthit<=sqai_bustwindow*TICRATE;}
	bool SquadBustEligible(){return target&&SquadBustPl(target)&&(target.health<=sqai_busthp||SquadBustHitOk());}
	bool SquadBustHas(){
		if(!squaddbset){squaddbset=true;squaddbs=SquadAI.Roll(sqai_bustcarry)?1:0;}
		return squaddbs>0;
	}
	void SquadBustDrop(){if(SquadBustHas()&&SquadAI.Roll(sqai_bustdrop))DropNewItem("DoorBuster");} //death: an unused one falls out sqai_bustdrop in 10
	static bool SquadBustPl(actor t){return t&&(t.player||t is "BotBot");}
	static vector2 SquadBustNearest(Line l,vector2 p,double edge=0){ //edge: keep that share of the line off each end
		vector2 d=l.delta;double ll=d dot d;
		double t=ll>0?clamp(((p-l.v1.p) dot d)/ll,edge,1.-edge):0.5;
		return l.v1.p+d*t;
	}
	//a clear view between a spot on the floor and the door spot (props stop it, monsters don't)
	bool SquadBustView(vector2 from,double fz){
		vector3 a=(from,fz+40),b=(squadbustdoor+squadbustside*8,0);
		b.z=level.PointInSector(b.xy).floorplane.ZAtPoint(b.xy)+24;
		vector3 dd=level.Vec3Diff(a,b);double l=dd.length();if(l<1)return true;
		let tr=new("SquadArcTracer");
		return !tr.Trace(a,level.PointInSector(a.xy),dd/l,l,0)||tr.results.HitType==TRACE_HitNone;
	}
	//HD's chase walked it into a line it would open (mob_ai.zs patch): true = busts it instead, the line stays shut. Only heading for its
	//target's last spot out of sight (a rush, fighting from cover, HD's own chase), never running away
	bool SquadBustBump(Line ln,vector2 vecto,int flags){
		if(!ln||!ln.special||!(ln.activation&SPAC_Use))return false;
		if(SquadBustMateDoor(ln))return true; //a teammate's buster going on this door: never opened under it
		if(flags&CHF_FLEE||bfrightened||squadbustph&&!(squadbustph==10&&squadbustli==ln.Index())||level.time<squadbustno&&squadbustph!=10||!sqai_bust||!SquadTeammate()||!SquadBustPl(target))return false;
		if((vecto dot level.Vec2Diff(pos.xy,lasttargetpos.xy))<=0||checksight(target))return false;
		let h=SquadRouteHandler.Get();if(!h||!h.done)return false;
		Sector ds=h.Moves(ln.frontsector)||!ln.backsector?ln.frontsector:ln.backsector;
		if(!h.Moves(ds)||h.LineOpen(ln.Index(),pos.xy))return false;
		return SquadBustAt(null,ln.Index(),ds.Index());
	}
	//a teammate planting or about to set off a buster on this door (either side's sector)
	bool SquadBustMateDoor(Line ln){
		let h=SquadRouteHandler.Get();if(!h||!h.bustby.size())return false;
		for(int k=0;k<2;k++){
			Sector s=k?ln.backsector:ln.frontsector;if(!s)continue;
			let bb=h.BustOn(s.Index());if(bb&&bb!=self&&(bb.squadbustph>=1&&bb.squadbustph<=3||bb.squadbustph>=10))return true; //buster on it / door gas going / claimed
		}
		return false;
	}
	//a teammate within the frag's flight line (to spot) or near where it lands: the arc check ignores actors, a frag hitting one drops at its feet
	bool SquadBustMateInPath(vector3 spot){
		if(SquadBlastTeam(spot,sqai_teamfrag*HDCONST_ONEMETRE))return true;
		vector2 a=pos.xy,d=level.Vec2Diff(a,spot.xy);double l=d.length();if(l<1)return false;vector2 u=d/l;
		let it=BlockThingsIterator.Create(self,l+64);
		while(it.Next()){
			let o=it.thing;
			if(o==self||o==target||o.health<1||!(o.bismonster&&o.bshootable&&o.bfriendly==bfriendly||bfriendly&&o.player))continue;
			vector2 v=level.Vec2Diff(a,o.pos.xy);double t=v dot u;if(t<0||t>l)continue;
			if((v-u*t).length()<o.radius+24)return true;
		}
		return false;
	}
	//the walker reached shut door line li (moves sector sec) on a route toward its target (chase, flank, walking round down after it), first in line;
	//w null = HD's chase walked into it (SquadBustBump): true = it busts it (the walker holds)
	//claim: rolled on the way (the walker sees the door within 15 m ahead): buster or gas = the door is its (phase 10), teammates keep off it and
	//don't open it; at the door (claimed earlier, by route or HD's chase bump) the roll is kept. Claim dropped: not there in 30 s, its route no longer
	//through it, sees you, door opened, refused at the door
	int squadbustclaim; //claimed outcome (1 buster, 2 gas)
	bool SquadBustAt(SquadRouteWalker w,int li,int sec,bool claim=false){
		bool mine=!claim&&squadbustph==10&&squadbustli==li;
		bool ok=SquadBustAt2(w,li,sec,claim,mine);
		if(mine&&squadbustph==10){squadbustph=0;squadbustno=level.time+TICRATE*5;SquadAILog.Mob(self,String.Format("door claim on line %d dropped at the door, opens it",li));}
		return ok;
	}
	bool SquadBustAt2(SquadRouteWalker w,int li,int sec,bool claim,bool mine){
		if(w&&!(squadrwby==SRW_CHASE||squadrwby==SRW_FLANK||squadrwby==SRW_LEDGE&&squadwkfor==3||squadrwby==SRW_SEARCH&&(sqai_srchbust||SquadSgDoor(sec))||squadrwby==SRW_HUNT))return false;
		bool srg=w&&squadrwby==SRW_SEARCH&&SquadSgDoor(sec); //a dead-end room it searches and means to gas (searchgas.zs)
		if(squadbustph&&!mine||!mine&&level.time<squadbustno||!sqai_bust||hd_nodoorbuster==1||health<1||SquadBustZed()||!SquadBustPl(target)||target.health<1)return false;
		if(!mine)squadbustno=level.time+TICRATE;
		bool hurt=target.health<=sqai_busthp||level.time<squadhunttil;
		bool hit=SquadBustHitOk();
		Line ln=level.lines[li];
		bool canbust=SquadBustHas(),cangas=sqai_gas&&SquadGasDoorHas()&&ln.backsector&&ln.backsector.Index()==sec&&SquadDoorShut.Kind(ln); //gas: a door it opens and shuts itself
		if(!mine&&!hurt&&!hit&&!srg||!canbust&&!cangas||srg&&!cangas&&!hurt&&!hit)return false;
		let h=SquadRouteHandler.Get();
		let bo=h?h.BustOn(sec):null;
		if(!h||w&&!w.rt||h.IsLift(level.sectors[sec])||bo&&bo!=self||h.BustKey(sec)){squadbustno=level.time+TICRATE*5;return false;}
		double m=HDCONST_ONEMETRE;
		squadbustdoor=SquadBustNearest(ln,pos.xy);
		vector2 nrm=(ln.delta.y,-ln.delta.x).unit(); //front side
		squadbustside=level.PointOnLineSide(pos.xy,ln)==0?nrm:-nrm;
		if(SquadBustMateThrough(m)){squadbustno=level.time+TICRATE*5;SquadAILog.Mob(self,String.Format("door buster: teammate already through line %d, opens it",li));return false;} //nobody to reach: the blast would only hit the teammate
		if(claim){ //on the way: roll now, the back-off spot is picked at the door
			int oc=srg?SquadSgRollDoor(ln,li,canbust,cangas,hurt||hit,"claim"):SquadDoorRoll(ln,li,canbust,cangas,"claim");
			if(!oc)return false;
			squadbustph=10;squadbustclaim=oc;squadbustgas=oc==2;squadbustt0=level.time;squadbustli=li;squadbustsec=sec;
			squadbustback=squadbustdoor+squadbustside*sqai_bustsafe*m; //rough, for teammates stepping away meanwhile
			h.bustby.push(self);h.bustsec.push(sec);
			return false;
		}
		//where to back off to, sqai_bustsafe m+ from the door: a spot on its side of the door within a straight walk out of view of
		//the door (that far, then 1.5 and 2 times it), else a route point behind it out of view, else the straight-walk spot, else the route point that far, else the farthest seen.
		//squadbustback2: a straight-walk spot kept for when the walk back would lead through the door itself
		double safe=sqai_bustsafe*m,fd=0;vector2 far=pos.xy,sfar=pos.xy,rfar=pos.xy,pick=pos.xy;bool sgot=false,rgot=false,hid=false;
		double a0=VectorAngle(squadbustside.x,squadbustside.y);
		for(int j=0;j<3&&!hid;j++)for(int k=0;k<9;k++){
			vector2 c=squadbustdoor+AngleToVector(a0+(k&1?1:-1)*((k+1)/2)*22.5,safe*(j==2?2.:j?1.5:1.));
			int sw=h.Walk(-1,-1,pos.xy,c,radius,true);
			if(sw<0||sw&SquadRouteHandler.LK_DYN||SquadCrushSpot(c))continue;
			if(!SquadBustView(c,level.PointInSector(c).floorplane.ZAtPoint(c))){pick=c;hid=true;break;}
			if(!sgot&&!j){sfar=c;sgot=true;}
			double d=(c-squadbustdoor).length();if(d>fd){fd=d;far=c;}
		}
		squadbustback2=sgot?sfar:fd>=safe?far:(0,0);
		for(int k=w?min(w.wi,w.rt.wx.size())-1:-2;k>=-1&&!hid;k--){
			vector2 q=k>=0?(w.rt.wx[k],w.rt.wy[k]):w.rt.from;
			if(SquadCrushSpot(q))continue;
			double d=(q-squadbustdoor).length();
			if(d>fd){fd=d;far=q;}
			if(d<safe)continue;
			if(!rgot){rfar=q;rgot=true;}
			if(!SquadBustView(q,level.PointInSector(q).floorplane.ZAtPoint(q))){pick=q;hid=true;break;}
			if(d>safe*2.5)break;
		}
		if(!hid&&!sgot&&!rgot&&fd<safe){squadbustno=level.time+TICRATE*10;SquadAILog.Mob(self,String.Format("door buster: no room to back off (%.1f m)",fd/m));return false;}
		int outc=mine?squadbustclaim:srg?SquadSgRollDoor(ln,li,canbust,cangas,hurt||hit,"at the door"):SquadDoorRoll(ln,li,canbust,cangas,"at the door");
		if(mine&&(outc==1&&!canbust||outc==2&&!cangas))outc=0;
		if(!outc)return false;
		string wl=mine?"claimed on the way":"rolled at the door";
		squadbustback=hid?pick:sgot?sfar:rgot?rfar:far;bool gotfirst=hid||sgot||rgot;
		squadbustph=outc==2?11:1;squadbustt0=level.time;squadbustli=li;squadbustsec=sec;squadbustdb=null;
		squadhunttil=0;squadhuntready=false; //the buster/gas phases own the marine from here
		squadbustgas=outc==2;squadbustsr=srg&&outc==2;squadgdgo=false;squadgdwind=0;squadgdopen=0;squadgdcan=null;squadgdspot=(0,0,0);squadbustheardf=false;squadbustheardw=false;
		if(!mine){h.bustby.push(self);h.bustsec.push(sec);} //a claim is already listed
		if(squadbustgas){
			squadgdfp=SquadGasDoorFrame(h,ln);
			squadbustdoor=(ln.v1.p+ln.v2.p)*0.5; //aims and steps in through the middle of the doorway, not the edge nearest where it came from
			SquadAILog.Mob(self,String.Format("door gas: starts at line %d (%s; %s), backs off %.1f m after",li,wl,squadbustsr?"dead-end room":hurt?"you hurt":"hit you",(squadbustback-squadbustdoor).length()/m));
			return true;
		}
		SquadAILog.Mob(self,String.Format("door buster: starts at line %d (%s)",li,wl));
		SquadAILog.Mob(self,String.Format("door buster: plants it on line %d (%s), backs off %.1f m%s",li,hurt?"you hurt":"hit you",(squadbustback-squadbustdoor).length()/m,hid?" out of view":gotfirst?"":" (all it has)"));
		return true;
	}
	//a dead-end room behind it to gas (rolled already): the throw if nothing speaks against it, else the usual door roll by its own rules
	int SquadSgRollDoor(Line ln,int li,bool canbust,bool cangas,bool usual,string when){
		string why=cangas?"":"no can or not that kind of door";
		if(cangas){vector2 fx=squadbustdoor-squadbustside*4*HDCONST_ONEMETRE;why=SquadGasDoorSkip((fx,level.PointInSector(fx).floorplane.ZAtPoint(fx)),ln);}
		if(why=="")return 2;
		SquadAILog.Mob(self,"search gas: keeps the can: "..why);SquadSgEnd();
		return usual&&sqai_srchbust?SquadDoorRoll(ln,li,canbust,cangas,when):0;
	}
	//the door roll: 0 nothing (opens it; no new roll for 10 s), 1 buster, 2 gas
	int SquadDoorRoll(Line ln,int li,bool canbust,bool cangas,string when){
		double m=HDCONST_ONEMETRE;
		string gwhy=cangas?"":"no gas can";
		if(cangas){vector2 fx=squadbustdoor-squadbustside*4*m;gwhy=SquadGasDoorSkip((fx,level.PointInSector(fx).floorplane.ZAtPoint(fx)),ln);}
		double wb=canbust?max(0,SquadDoorW(false)):0,wg=gwhy==""?max(0,SquadDoorW(true)):0,wn=max(0,sqai_doornone),tot=wb+wg+wn;
		double r=tot>0?frandom(0,tot):0;
		int outc=tot<=0?0:r<wb?1:r<wb+wg?2:0;
		string wl=String.Format("buster %.1f, gas %.1f, nothing %.1f%s",wb,wg,wn,gwhy!=""&&cangas?" (no gas: "..gwhy..")":"");
		if(!outc)squadbustno=level.time+TICRATE*10;
		SquadAILog.Mob(self,String.Format("door roll at line %d (%s, %.1f m off): %s (%s)",li,when,level.Vec2Diff(pos.xy,squadbustdoor).length()/m,outc==2?"tear gas":outc?"buster":"nothing, opens it",wl));
		return outc;
	}
	//phase 10 (door claimed on the way): never holds it; drops the claim when it can't keep it
	void SquadBustClaimTick(){
		if(level.time%4)return;
		let h=SquadRouteHandler.Get();
		bool ahead=false;let w=squadrw; //its route still leads through that door
		if(w&&w.rt)for(int k=w.wi;k<w.rt.wcross.size()&&!ahead;k++)if(w.rt.wcross[k]==squadbustli)ahead=true;
		bool lost=health<1||!SquadBustPl(target)||target.health<1,seen=!lost&&checksight(target);
		string why=lost?"target gone":seen?"sees you":level.time-squadbustt0>TICRATE*30?"not there in 30 s":!ahead&&level.time-squadbustt0>TICRATE*2?"its route no longer goes through it"
			:h&&h.LineOpen(squadbustli,squadbustdoor+squadbustside*(radius+16))?"door opened":"";
		if(why=="")return;
		squadbustph=0;if(lost||seen)squadbustno=level.time+TICRATE*5;
		SquadAILog.Mob(self,String.Format("door claim on line %d dropped: %s",squadbustli,why));
	}
	//door gas: where to stand to open it, beside the frame on its own side (out of the straight line through the doorway), the end nearer it first
	vector2 SquadGasDoorFrame(SquadRouteHandler h,Line ln){
		vector2 u=ln.delta.unit(),mid=(ln.v1.p+ln.v2.p)*0.5;double hl=ln.delta.length()*0.5,s=(pos.xy-mid) dot u;
		for(int k=0;k<2;k++)for(int j=0;j<2;j++){
			double sg=(k==0)==(s>=0)?1:-1;
			vector2 c=mid+u*sg*(hl+(j?-8:radius+4))+squadbustside*(radius+12); //past the frame's edge, else just inside it
			int sw=h.Walk(-1,-1,pos.xy,c,radius,true);
			if(sw>=0&&!(sw&SquadRouteHandler.LK_DYN)&&!SquadCrushSpot(c))return c;
		}
		return squadbustdoor+squadbustside*(radius+16);
	}
	//hurt with the can out: it drops at its feet, backs off
	bool SquadGasDoorHurt(){
		if(squadbustph!=12&&squadbustph!=21||!squadgdwind)return false;
		squadgdwind=0;SquadGasDoorDrop();
		squadbustph=squadbustph==21?22:14;squadbustt0=level.time;squadgdgo=false;squadgdthrew=level.time;squadgdspot=pos;
		if(squadbustsr)SquadSgThrown();
		return true;
	}
	//door gas: where the can goes. You in sight: at you (straight or banked), a spot by you round a corner, else the nearest spot toward you
	//it can reach; out of sight: 5, 4 or 3 m straight in past the door
	bool SquadGasDoorPick(){
		double m=HDCONST_ONEMETRE;squadgdyou=false;
		if(SquadSees(target)){
			vector3 p=target.pos;
			if(SquadGasDoorArc(p)){squadgdspot=p;squadgdyou=true;return true;}
			array<double> nx;array<double> ny;array<double> nz;SquadBustByYou(nx,ny,nz);
			for(int i=0;i<nx.size();i++){p=(nx[i],ny[i],nz[i]);if(SquadGasDoorArc(p)){squadgdspot=p;squadgdyou=true;return true;}}
			vector2 hole=squadbustdoor-squadbustside*m,dv=level.Vec2Diff(hole,target.pos.xy);double l=dv.length();
			if(l>1)for(double d=l-1.5*m;d>=2*m;d-=1.5*m){
				vector2 q=hole+dv/l*d;p=(q,level.PointInSector(q).floorplane.ZAtPoint(q));
				if(SquadGasDoorArc(p)){squadgdspot=p;squadgdyou=true;return true;}
			}
		}
		for(int k=5;k>=3;k--){
			vector2 fx=squadbustdoor-squadbustside*k*m;vector3 p=(fx,level.PointInSector(fx).floorplane.ZAtPoint(fx));
			if(SquadGasDoorArc(p)){squadgdspot=p;return true;}
		}
		squadgdspot=(0,0,0);return false;
	}
	bool squadgdyou; //its can goes at (or by) you
	void SquadBustEnd(string why){
		if(squadgdwind){squadgdwind=0;SquadGasDoorShow(false);}
		if(why!="")SquadAILog.Mob(self,String.Format("door %s: %s",squadbustgas?"gas":"buster",why));
		squadbustph=0;SquadRwEnd(SRW_BUST);squadchnext=level.time;
		if(squadbustsr){squadbustsr=false;SquadSgEnd();}
	}
	bool SquadBustFace(vector2 at,double turn=20){angle+=clamp(deltaangle(angle,VectorAngle(at.x-pos.x,at.y-pos.y)),-turn,turn);return abs(deltaangle(angle,VectorAngle(at.x-pos.x,at.y-pos.y)))<5;}
	bool SquadBustPlant(){
		Line ln=level.lines[squadbustli];
		double oz=min(height*0.6,ceilingz-pos.z-8);
		flinetracedata dlt;Sector ds=level.sectors[squadbustsec];bool ok=false;
		for(int k=0;k<4&&!ok;k++){ //a door edge right at a corner: the trace can graze past it
			vector2 at=k?ln.v1.p+ln.delta*(k==1?0.5:k==2?0.25:0.75):SquadBustNearest(ln,pos.xy,0.2);
			double a=VectorAngle(at.x-pos.x,at.y-pos.y);
			LineTrace(a,radius+80,0,TRF_THRUACTORS,offsetz:oz,data:dlt);
			ok=dlt.hitline&&dlt.hitline.backsector&&!HDF.linetracehitsky(dlt)&&(dlt.hitline.frontsector==ds||dlt.hitline.backsector==ds); //a door face (two-sided), never the one-sided track wall beside it
			if(ok){angle=a;squadbustdoor=at;}
		}
		if(!ok)return false;
		vector3 spot=dlt.hitlocation-dlt.hitdir*3;
		let ddd=DoorBusterPlanted(spawn("DoorBusterPlanted",spot,ALLOW_REPLACE));
		if(!ddd)return false;
		//as HD's own plant (DoorBuster.A_PlantDB)
		ddd.botid=1;ddd.ChangeTid(HDDB_TID);ddd.A_StartSound("doorbuster/stick",CHAN_BODY);
		ddd.stuckline=dlt.hitline;ddd.master=self;ddd.detonating=false;ddd.squadmarine=true;
		let delta=dlt.hitline.delta;if(dlt.lineside==line.back)delta=-delta;
		ddd.angle=VectorAngle(-delta.y,delta.x);
		if(!dlt.hitline.backsector){ddd.stuckheight=ddd.pos.z;ddd.stucktier=0;}
		else{
			sector os=hdmath.oppositesector(dlt.hitline,dlt.hitsector);
			ddd.stuckpoint=spot.xy;ddd.stuckbacksector=os;
			double cz=os.ceilingplane.zatpoint(spot.xy),fz=os.floorplane.zatpoint(spot.xy),dz=ddd.pos.z;
			if(dz-ddd.height>cz){ddd.stuckheight=dz-ddd.height-cz;ddd.stucktier=1;}
			else if(dz<fz){ddd.stuckheight=dz-fz;ddd.stucktier=-1;}
			else{ddd.stuckheight=dz;ddd.stucktier=0;}
		}
		squadbustdb=ddd;squaddbs--;
		SquadBustMark.Make(ddd,self); //other monsters notice it (sqai_bustmonsters)
		return true;
	}
	//a teammate within sqai_bustsafe m of the door on its far side (squadbustdoor/squadbustside set): already through to you
	bool SquadBustMateThrough(double m){
		double r=sqai_bustsafe*m;
		let it=BlockThingsIterator.CreateFromPos(squadbustdoor.x,squadbustdoor.y,pos.z,0,r,false);
		while(it.Next()){
			let a=HDMobBase(it.thing);
			if(!a||a==self||a.health<1||a.bfriendly!=bfriendly||!a.SquadTeammate())continue;
			vector2 d=level.Vec2Diff(squadbustdoor,a.pos.xy);
			if(d.length()<r+a.radius&&(d dot squadbustside)<0)return true;
		}
		return false;
	}
	bool SquadBustMates(double r){ //a teammate within r of the buster, in view of the door
		vector3 s=squadbustdb.pos;
		let it=BlockThingsIterator.CreateFromPos(s.x,s.y,s.z,0,r,false);
		while(it.Next()){let a=HDMobBase(it.thing);if(a&&a!=self&&a.health>0&&a.bfriendly==bfriendly&&a.SquadTeammate()&&level.Vec3Diff(s,a.pos).length()<r+a.radius&&SquadBustView(a.pos.xy,a.pos.z))return true;} //out of the door's view counts as clear (as its own back-off spot)
		return false;
	}
	//frag spot through the hole: where you really are (it cheats: the blast just went off, it lobs at you), else 5 then 3 m past the door; true = winding up (squadbustnadeat).
	//first: rolled now (squadbustnadeat = (0,0,0) if it has no frag at all, else a spot to keep trying)
	//youonly: only at you (squadbustnadeat = you if it has a frag and wants a closer try, else (0,0,0))
	bool SquadBustNadeSpot(bool first,bool youonly=false,bool near=true){ //near: a spot by you will do
		double m=HDCONST_ONEMETRE;
		vector3 spot=target.pos;int why=SquadBustNadeOk(spot),whyn=3;
		if(why==3&&near){ //no arc at you: a spot by you it can reach (you round a corner past the door)
			array<double> nx;array<double> ny;array<double> nz;SquadBustByYou(nx,ny,nz);
			if(!nx.size())whyn=4;
			for(int i=0;i<nx.size()&&whyn;i++){vector3 p=(nx[i],ny[i],nz[i]);whyn=SquadBustNadeOk(p);if(!whyn)spot=p;}
		}
		squadbustyou=!why||!whyn;squadbustnear=why&&!whyn;
		if(squadbustyou){squadbustnadeat=spot;return true;}
		if(youonly){squadbustnadeat=why==1?(0,0,0):spot;return false;}
		int why2=3;
		for(int k=5;k>=3&&why2;k-=2){
			vector2 fx=squadbustdoor-squadbustside*k*m;spot=(fx,level.PointInSector(fx).floorplane.ZAtPoint(fx));
			if(k==5&&level.PointInSector(fx)!=level.PointInSector(squadbustdoor-squadbustside*m))continue; //5 m only in the same room
			why2=SquadBustNadeOk(spot);
		}
		if(!why2){squadbustnadeat=spot;return true;}
		if(first){
			Sector ds=level.sectors[squadbustsec];vector2 c=ds.centerspot;
			SquadAILog.Mob(self,String.Format("door buster: no frag from %.1f m (your spot: %d, by you: %d, past the door: %d; hole %.0f high)",level.Vec2Diff(pos.xy,squadbustdoor).length()/m,why,whyn,why2,ds.ceilingplane.ZAtPoint(c)-ds.floorplane.ZAtPoint(c)));
			squadbustnadeat=why==1&&why2==1?(0,0,0):spot;
		}
		return false;
	}
	//spots 1.5 and 3 m from you a frag through the hole still gets you from (you round a corner past the door): open line on to you and from just
	//past the door, the 4 nearest that point first (easiest arc). Its frag aims there when no arc reaches you
	void SquadBustByYou(array<double> nx,array<double> ny,array<double> nz){
		double m=HDCONST_ONEMETRE;vector3 you=target.pos,yc=you+(0,0,target.height*0.5);
		vector2 hole=squadbustdoor-squadbustside*m;vector3 h3=(hole,level.PointInSector(hole).floorplane.ZAtPoint(hole)+32);
		let tr=new("SquadArcTracer");array<double> nd;
		for(int r=1;r<=2;r++)for(int k=0;k<8;k++){
			vector2 p=you.xy+AngleToVector(k*45,r*1.5*m);
			sector ps=level.PointInSector(p);double pz=ps.floorplane.ZAtPoint(p);
			if(!level.IsPointInLevel((p,pz+1))||abs(pz-you.z)>24||ps.ceilingplane.ZAtPoint(p)-pz<24)continue;
			vector3 a=(p,pz+8);
			if(SquadBustShut(tr,a,yc)||SquadBustShut(tr,a,h3))continue;
			double d=level.Vec2Diff(hole,p).length();int at=0;while(at<nd.size()&&nd[at]<=d)at++;
			nd.insert(at,d);nx.insert(at,p.x);ny.insert(at,p.y);nz.insert(at,pz);
		}
		while(nx.size()>4){nx.pop();ny.pop();nz.pop();}
	}
	bool SquadBustShut(SquadArcTracer tr,vector3 a,vector3 b){vector3 d=level.Vec3Diff(a,b);double l=d.length();return l>1&&tr.Trace(a,level.PointInSector(a.xy),d/l,l,0)&&tr.results.HitType!=TRACE_HitNone;}
	//a spot in front of the blown door it could throw a frag at you from (it cheats: knows where you are): 1.5, 2.25, 3 and 4.5 m out, the door's middle,
	//a sixth and a third of its width to each side (a frag through the hole round a corner needs the right angle), nearest to it first; none = 4.5 m out in the middle
	vector2 SquadBustFragPos(){
		double m=HDCONST_ONEMETRE;
		vector2 dl=level.lines[squadbustli].delta,across=dl.unit();double hw=dl.length()/6;
		vector3 back=pos;
		vector2 best=squadbustdoor+squadbustside*4.5*m;bool got=false;
		array<double> nx;array<double> ny;array<double> nz;SquadBustByYou(nx,ny,nz);
		squadbustfpnear=false;
		for(int pass=0;pass<2&&!got;pass++){ //every spot for a throw at you first, then for one by you (no spot reaches you)
		if(pass&&!nx.size())break;
		array<double> cx;array<double> cy;array<double> cd;
		for(int i=0;i<20;i++){
			int ro=i/5;double fo=ro==0?1.5:ro==1?2.25:ro==2?3.:4.5;
			vector2 p=squadbustdoor+squadbustside*fo*m+across*hw*((i%5)-2);
			if(SquadCrushSpot(p))continue;
			cx.push(p.x);cy.push(p.y);cd.push(level.Vec2Diff(back.xy,p).length());
		}
		squadbustfpnear=pass;
		while(cd.size()&&!got){ //nearest first; the throw must also work 10 units off each way (it never stops exactly on the spot)
			int b=0;for(int i=1;i<cd.size();i++)if(cd[i]<cd[b])b=i;
			vector2 p=(cx[b],cy[b]);cx.delete(b);cy.delete(b);cd.delete(b);
			bool ok=true;int tgt=-1;
			for(int k=0;k<5&&ok;k++){
				vector2 q=p+(k==1?across:k==2?-across:k==3?squadbustside:k==4?-squadbustside:(0,0))*10;
				sector qs=level.PointInSector(q);double qz=qs.floorplane.ZAtPoint(q);
				if(!level.IsPointInLevel((q,qz))||abs(qz-floorz)>24||qs.ceilingplane.ZAtPoint(q)-qz<height){ok=false;break;}
				SetXYZ((q,qz));
				ok=CheckPosition(q);
				if(ok&&!k){ok=false;for(int j=pass?0:-1;j<(pass?nx.size():0)&&!ok;j++)if(SquadBustArcAt(j<0?target.pos:(nx[j],ny[j],nz[j]))){ok=true;tgt=j;}} //the middle picks the spot, the 4 off it must reach it too
				else if(ok)ok=SquadBustArcAt(tgt<0?target.pos:(nx[tgt],ny[tgt],nz[tgt]));
				SetXYZ(back);
			}
			if(ok){best=p;got=true;}
		}
		}
		SquadAILog.Mob(self,String.Format("door buster: %s",!got?"no spot with a frag throw at you, steps up anyway":squadbustfpnear?"steps to a spot with a frag throw by you (none reaches you)":"steps to a spot with a frag throw at you"));
		return best;
	}
	void SquadBustBoom(){
		squadbustdb.bincombat=true;squadbustdb.setstatelabel("death"); //as HD's detonator (SetDB)
		squadbustph=4;squadbustt0=level.time;
		int near=0,knew=0;double r=sqai_bustsafe*HDCONST_ONEMETRE; //other monsters still inside the back-off distance (they take the blast)
		let it=BlockThingsIterator.Create(squadbustdb,r+64);
		while(it.Next()){let o=HDMobBase(it.thing);if(!o||o==self||o.health<1||!o.bismonster||o.SquadTeammate()||squadbustdb.Distance2D(o)>=r+o.radius)continue;near++;if(o.squadbmk&&o.squadbmk.db==squadbustdb)knew++;}
		SquadAILog.Mob(self,String.Format("door buster: sets it off %.1f m away%s%s",Distance2D(squadbustdb)/HDCONST_ONEMETRE,squadbustheardf?" (heard you)":"",near?String.Format(", %d other monster%s still near it (%d knew it)",near,near>1?"s":"",knew):""));
	}
	void SquadBustUse(bool off){
		if(off&&!squadbustnouse){squadbustcuw=bcanusewalls;bcanusewalls=false;squadbustnouse=true;}
		else if(!off&&squadbustnouse){bcanusewalls=squadbustcuw;squadbustnouse=false;}
	}
	//every chase tic (SquadChaseBody in quickreact.zs; the chainsaw marine through SquadRouteChase): true = it stands (or its bust walk moves it), the caller runs its chase with CHF_DONTMOVE
	bool SquadBustStep(double speedmult){
		if(squadbusttic==level.time)return squadbusthold;
		squadbusttic=level.time;
		squadbusthold=SquadBustStep2(speedmult);
		SquadBustUse(squadbusthold&&(squadbustph>=1&&squadbustph<=3||squadbustph>=11||!squadbustph)); //planting, backing off, waiting, door gas / keeping clear of a teammate's
		return squadbusthold;
	}
	bool SquadBustStep2(double speedmult){
		squadbusthold=false;
		bool seen=false;
		if(squadbusthit&&target&&level.time-squadbusthit<TICRATE*60){seen=checksight(target);if(seen)squadbustseen=level.time;}
		if(!squadbustph){squadbusthold=SquadBustGiveWay();return squadbusthold;}
		if(squadbustph==10){SquadBustClaimTick();return false;} //on its way to a door it claimed
		double m=HDCONST_ONEMETRE;
		if(health<1||!SquadBustPl(target)||target.health<1||SquadBustZed()){SquadBustEnd("target gone");return false;}
		if(squadbustph>=2&&squadbustph<=3&&(!squadbustdb||!squadbustdb.stuckline)){SquadBustEnd("buster knocked off the door");return false;}
		if(!squadbusthit||level.time-squadbusthit>=TICRATE*60)seen=checksight(target);
		if(seen&&squadbustph!=5&&squadbustph!=7&&squadbustph!=12&&squadbustph!=13&&!(squadbustph==6&&SquadBustOwnFrag()>=0)){ //door gas: the can in hand still goes (at you), then the door shuts //a frag it meant to throw goes on (at you, if it sees you); one in the air or rolling: it waits it out where it is
			if(squadbustph>=2&&squadbustph<=3&&SquadSees(target)&&target.Distance3D(squadbustdb)<4*m&&Distance3D(squadbustdb)>=sqai_bustsafe*m){SquadBustBoom();squadbusthold=true;return true;} //you right at it: now
			SquadBustEnd(String.Format("sees its target (phase %d)",squadbustph));return false;
		}
		let h=SquadRouteHandler.Get();
		int t=level.time-squadbustt0;
		if(squadbustsr&&squadbustph>=15&&SquadSrPhase()!=SSR_SEARCH){SquadBustEnd("its search is over");return false;}
		squadbusthold=true;
		let rs=FindState("roam");if(rs&&InStateSequence(curstate,rs))SetStateLabel("see"); //HD's unseen-target search wanders off (and opens the door)
		if(squadbustph==1){ //face the door, plant it
			if(SquadRwOf(SRW_CHASE))SquadChStop(0,"door buster"); //a flank or walk-round route: its owner picks it up again from here afterwards
			vel.xy*=0.5;
			SquadBustFace(squadbustdoor);
			if(t<18)return true;
			if(h&&h.LineOpen(squadbustli,squadbustdoor+squadbustside*(radius+16))){squadbustno=level.time+TICRATE*5;SquadBustEnd("door opened before it planted");return false;}
			if(!SquadBustPlant()){squadbustno=level.time+TICRATE*10;SquadBustEnd("couldn't plant it");return false;}
			SquadRwGo(SRW_BUST,squadbustback,max(speedmult,1.));
			squadbustph=2;squadbustt0=level.time;return true;
		}
		if(squadbustph==2){ //back off
			double d=Distance2D(squadbustdb);
			int r=SquadRwStep(SRW_BUST,squadbustback,max(speedmult,1.));
			if(r==3)SquadRwAgain();
			if(squadbustblock>=squadbustt0&&squadbustback2!=(0,0)&&squadbustback!=squadbustback2){ //the walk back led through the door itself: the straight-walk spot instead
				squadbustback=squadbustback2;SquadRwGo(SRW_BUST,squadbustback,max(speedmult,1.));
				SquadAILog.Mob(self,"door buster: walk back led through the door, backs off straight instead");return true;
			}
			if(!squadbustheardf&&SquadBustHeard()){squadbustheardf=true;SquadAILog.Mob(self,String.Format("door buster: hears you at the door (%.1f m off it)",d/m));}
			if(squadbustheardf&&d>=sqai_bustsafe*m&&SquadBustMates(sqai_bustsafe*m)&&!squadbustheardw){squadbustheardw=true;SquadAILog.Mob(self,"door buster: heard you, but a teammate is near it: waits");}
			if(squadbustheardf&&d>=sqai_bustsafe*m&&!SquadBustMates(sqai_bustsafe*m)){SquadRwEnd(SRW_BUST);vel.xy*=0.3;SquadBustBoom();return true;} //heard you: now, once far enough
			bool there=r==2||r<=0||t>TICRATE*12||d>=sqai_bustsafe*m&&!(t%8)&&!SquadBustView(pos.xy,pos.z);
			if(!there)return true;
			SquadRwEnd(SRW_BUST);vel.xy*=0.3;
			if(d<sqai_bustsafe*m-radius){SquadBustEnd(String.Format("couldn't back off (%.1f m), leaves it",d/m));return false;}
			squadbustph=3;squadbustt0=level.time;return true;
		}
		if(squadbustph==3){ //teammates clear: set it off
			SquadBustFace(squadbustdoor,10);
			if(!squadbustheardf&&SquadBustHeard()){squadbustheardf=true;SquadAILog.Mob(self,"door buster: hears you at the door");}
			if(t<15&&!squadbustheardf)return true;
			if(squadbustheardf&&!squadbustheardw&&SquadBustMates(sqai_bustsafe*m)){squadbustheardw=true;SquadAILog.Mob(self,"door buster: heard you, but a teammate is near it: waits");}
			if(!SquadBustMates(sqai_bustsafe*m)){SquadBustBoom();return true;}
			if(t>TICRATE*12){SquadBustEnd("teammates stayed near it, leaves it");return false;}
			return true;
		}
		if(squadbustph==4){ //the blast: through, frag first or not
			if(t<20)return true;
			vector2 near=squadbustdoor+squadbustside*(radius+16);
			if(!h||!h.LineOpen(squadbustli,near)){Sector ds=level.sectors[squadbustsec];
				SquadBustEnd(String.Format("door held, opens it as usual (hole %.1f high, %s)",ds.CenterCeiling()-ds.CenterFloor(),h&&SquadRouteHandler.Jam(ds)?"blown open":"not blown open"));return false;}
			squadbustnadeat=(0,0,0);
			if(SquadAI.Roll(SquadLatComp.Bustnade(target))&&SquadBustNadeSpot(true,true,false)){squadbustph=5;squadbustt0=level.time;return true;}
			if(squadbustnadeat!=(0,0,0)){ //wants a frag but no throw at you from here: to a spot in front of the door that has one (else 4.5 m in front) for up to 3 s, then past the door will do
				squadbustfp=SquadBustFragPos();
				SquadRwGo(SRW_BUST,squadbustfp,max(speedmult,1.));
				squadbustph=7;squadbustt0=level.time;return true;
			}
			SquadAILog.Mob(self,"door buster: door gone, rushes");
			SquadBustEnd("");SquadBustRush();return false;
		}
		if(squadbustph==5){ //frag wind-up
			SquadBustFace(squadbustnadeat.xy);vel.xy=(0,0); //stands still: the arc it checked holds
			if(t<18)return true;
			if(SquadBustMateInPath(squadbustyou&&!squadbustnear?target.pos:squadbustnadeat)){ //waits up to 3 s for the teammate to move
				if(t==18)SquadAILog.Mob(self,"door buster: teammate in the frag's way, waits");
				if(t<TICRATE*3)return true;
				SquadBustHideFrag();SquadBustEnd("teammate stayed in the frag's way, keeps the frag and rushes");SquadBustRush();return false;
			}
			bool thr=squadbustyou&&!squadbustnear&&SquadBustThrow(target.pos); //at you: where you are by now
			if(!thr&&!SquadBustThrow(squadbustnadeat)){SquadBustEnd("arc blocked at the throw, keeps the frag and rushes");SquadBustRush();return false;}
			SquadAILog.Mob(self,String.Format("door buster: frag %s",squadbustnear?"by you (no arc reaches you)":squadbustyou?"at you":"past the door")); //a bank throw logs its own line
			squadbustph=6;squadbustt0=level.time;squadbustgone=0;return true;
		}
		if(squadbustph==7){ //stepping closer for a clear frag throw
			int r=SquadRwStep(SRW_BUST,squadbustfp,max(speedmult,1.));
			if(!(t%4)&&SquadBustNadeSpot(false,true,squadbustfpnear)){SquadRwEnd(SRW_BUST);vel.xy=(0,0);squadbustph=5;squadbustt0=level.time;return true;}
			if(r!=1&&r!=3||t>TICRATE*3){
				SquadRwEnd(SRW_BUST);
				if(SquadBustNadeSpot(true)){vel.xy*=0.3;squadbustph=5;squadbustt0=level.time;return true;} //past the door then
				SquadAILog.Mob(self,"door buster: no clear frag throw, rushes");SquadBustEnd("");SquadBustRush();return false;
			}
			return true;
		}
		if(squadbustph>=21&&h)return SquadSgStep(h,t,speedmult);
		if(squadbustph>=11)return SquadGasDoorStep(h,t,speedmult);
		if(squadbustph==6){ //till its frag has gone off (at most 6 s), then rush; its frag close by (a bounce off the frame): HD's fear moves it off meanwhile
			double fd=SquadBustOwnFrag();
			if(fd<0&&!squadbustgone)squadbustgone=level.time;
			if(squadbustgone&&level.time-squadbustgone>=TICRATE&&t>=20||t>TICRATE*6){SquadBustEnd(fd<0?"rushes 1 s after its frag went off":"frag still live after 6 s, rushes");SquadBustRush();return false;} //1 s after the blast
			if(fd<8*m&&SquadBustOwnFrag(true)>=0){squadbusthold=false;return false;} //landed close (only a roller: right after the throw the frag is still by its hand)
			return true;
		}
		SquadBustEnd("");return false;
	}
	//door gas phases: 11 to the frame's side, 12 opens it with the can out and throws, 13 waits for the can to clear the door then shuts it,
	//14 backs off, 15 ambush hold till the gas is gone, then by morale
	bool SquadGasDoorStep(SquadRouteHandler h,int t,double speedmult){
		double m=HDCONST_ONEMETRE;Line ln=null;if(squadbustli>=0)ln=level.lines[squadbustli]; //none: a room gassed through an open way in, only the wait (15) runs here
		vector2 near=squadbustdoor+squadbustside*(radius+16);
		if(!h){SquadBustEnd("no route map");return false;}
		if(squadbustph==11){
			if(SquadRwOf(SRW_CHASE))SquadChStop(0,"door gas");
			if(!squadgdgo){squadgdgo=true;SquadRwGo(SRW_BUST,squadgdfp,max(speedmult,1.));}
			int r=SquadRwStep(SRW_BUST,squadgdfp,max(speedmult,1.));
			if(r==3)SquadRwAgain();
			if((r==1||r==3)&&level.Vec2Diff(pos.xy,squadgdfp).length()>12&&t<TICRATE*2)return true; //3 = walking again after a replan
			SquadRwEnd(SRW_BUST);vel.xy*=0.3;squadgdgo=false;
			squadbustph=12;squadbustt0=level.time;return true;
		}
		if(squadbustph==12){
			vel.xy*=0.5;
			bool open=h.LineOpen(squadbustli,near);
			if(!squadgdwind){ //presses it, can out
				if(!open)SquadRouteHandler.Press(self,squadbustli);
				squadgdwind=level.time;squadgdopen=0;SquadGasDoorShow(true);
				SquadAILog.Mob(self,String.Format("door gas: opens line %d with the can in hand",squadbustli));
				return true;
			}
			if(!open){
				SquadBustFace(squadbustdoor);
				if(level.time-max(squadbustt0,squadgdopen)>TICRATE*4){squadbustno=level.time+TICRATE*10;SquadBustEnd(squadgdopen?"door shut again before the throw, keeps the can":"door didn't open, keeps the can");return false;} //shut again (its wait ran out): pressed again below
				if(!(t%35))SquadRouteHandler.Press(self,squadbustli);
				return true;
			}
			if(!squadgdopen)squadgdopen=level.time;
			if(!(t%4)||squadgdspot==(0,0,0))SquadGasDoorPick();
			if(squadgdspot==(0,0,0)){ //no throw from beside the frame: steps in front of the doorway after 1 s
				SquadBustFace(squadbustdoor-squadbustside*3*m);
				if(level.time-squadgdopen>TICRATE*3){
					squadbustno=level.time+TICRATE*10;Sector ds=ln.backsector;vector2 c=ds.centerspot,f3=squadbustdoor-squadbustside*3*m,f5=squadbustdoor-squadbustside*5*m;
					SquadBustEnd(String.Format("no throw through the door, keeps the can (door %.0f high, floor %.0f; it stands %.0f; 3 m past %.0f, 5 m past %.0f; %.1f m from the door)",
						ds.ceilingplane.ZAtPoint(c)-ds.floorplane.ZAtPoint(c),ds.floorplane.ZAtPoint(c),pos.z,level.PointInSector(f3).floorplane.ZAtPoint(f3),level.PointInSector(f5).floorplane.ZAtPoint(f5),level.Vec2Diff(pos.xy,squadbustdoor).length()/m));
					return false;
				}
				if(level.time-squadgdopen>TICRATE){
					vector2 fp=squadbustdoor+squadbustside*(radius+24);
					if(!squadgdgo){squadgdgo=true;squadgdfp=fp;SquadRwGo(SRW_BUST,fp,max(speedmult,1.));}
					int r=SquadRwStep(SRW_BUST,squadgdfp,max(speedmult,1.));if(r==3)SquadRwAgain();else if(r!=1)SquadRwEnd(SRW_BUST);
				}
				return true;
			}
			if(squadgdgo){squadgdgo=false;SquadRwEnd(SRW_BUST);}
			vel.xy=(0,0);
			SquadBustFace(squadgdspot.xy);
			if(level.time-squadgdwind<30)return true; //wind-up
			string why=SquadGasDoorSkip(squadgdspot,ln);
			if(why!=""){squadbustno=level.time+TICRATE*10;SquadBustEnd("keeps the can: "..why);return false;}
			squadgdwind=0;
			let c=SquadGasDoorThrow(squadgdspot);
			if(!c){squadbustno=level.time+TICRATE*10;SquadBustEnd("arc blocked at the throw, keeps the can");return false;}
			squadgdcan=c;squadgdthrew=level.time;if(squadbustsr)SquadSgThrown();
			SquadAILog.Mob(self,String.Format("door gas: thrown %s, %.1f m past the door, %.1f s after the press",squadgdyou?"at you":"past the door",level.Vec2Diff(squadbustdoor,squadgdspot.xy).length()/m,(level.time-squadbustt0)/double(TICRATE)));
			squadbustph=13;squadbustt0=level.time;return true;
		}
		if(squadbustph==13){ //the can through, then shut it
			vel.xy=(0,0);
			int my=level.PointOnLineSide(pos.xy,ln);
			bool past=!squadgdcan||level.PointOnLineSide(squadgdcan.pos.xy,ln)!=my&&SquadDoorShut.SegDist(squadgdcan.pos.xy,ln)>16;
			if(!past&&t<TICRATE*3/2)return true;
			Sector ds=ln.backsector;
			if(!past)SquadAILog.Mob(self,"door gas: the can stayed on its side, backs off");
			else if(SquadDoorShut.Blocked(ds,ln,self))SquadAILog.Mob(self,"door gas: someone in the doorway, leaves it open");
			else if(!SquadDoorShut.Open(ds))SquadAILog.Mob(self,"door gas: door already shutting");
			else{SquadDoorShut.Shut(self,ln,ds);SquadAILog.Mob(self,String.Format("door gas: shut it %.1f s after the throw",t/double(TICRATE)));}
			squadbustph=14;squadbustt0=level.time;squadgdgo=false;return true;
		}
		if(squadbustph==14){ //back off (as the buster)
			if(!squadgdgo){squadgdgo=true;SquadRwGo(SRW_BUST,squadbustback,max(speedmult,1.));SquadGasDoorAmbush();}
			double d=level.Vec2Diff(pos.xy,squadbustdoor).length();
			int r=SquadRwStep(SRW_BUST,squadbustback,max(speedmult,1.));
			if(r==3)SquadRwAgain();
			if(squadbustblock>=squadbustt0&&squadbustback2!=(0,0)&&squadbustback!=squadbustback2){
				squadbustback=squadbustback2;SquadRwGo(SRW_BUST,squadbustback,max(speedmult,1.));
				SquadAILog.Mob(self,"door gas: walk back led through the door, backs off straight instead");return true;
			}
			bool there=r==2||r<=0||t>TICRATE*10||d>=sqai_bustsafe*m&&!(t%8)&&!SquadBustView(pos.xy,pos.z);
			if(!there)return true;
			SquadRwEnd(SRW_BUST);vel.xy*=0.3;squadgdclear=0;
			SquadAILog.Mob(self,String.Format("door gas: waits %.1f m from the door",d/m));
			squadbustph=15;squadbustt0=level.time;return true;
		}
		if(squadbustph==15){ //ambush hold on the door till the gas is gone, then by morale
			if(squadbustsr&&!(t%5)&&SquadSgHears()){squadbusthold=false;return false;}
			if(squadbustsr&&SquadSgDrift(h)){squadbusthold=squadbustph>0;return squadbusthold;}
			vel.xy*=0.5;SquadBustFace(squadbustdoor,10);
			vector2 fx=squadbustdoor-squadbustside*3*m;vector3 f3=(fx,level.PointInSector(fx).floorplane.ZAtPoint(fx)+m);
			let gh=SquadGasHandler.Get();
			bool gas=level.time-squadgdthrew<TICRATE*3||SquadGas.CloudAt(f3)||SquadGas.CloudAt(squadgdspot+(0,0,m))||gh&&(gh.Pending(squadgdspot.xy,6*m)||gh.Pending(fx,6*m))||SquadGasDoorCloud();
			if(gas){
				squadgdclear=0;
				if(t>TICRATE*(sqai_gassecs+40)){bool sg=squadbustsr;SquadBustEnd("gas still there, stops waiting");if(sg)SquadSgOver(3);return false;}
				return true;
			}
			if(!squadgdclear){
				squadgdclear=level.time;int b=SquadMood();
				squadgdgoin=b<=1;squadgdwait=b==0?0:b==1?SquadAI.Secs(5,10):squadbustsr?0:b==2?TICRATE*20:TICRATE*30;
				SquadAILog.Mob(self,String.Format("door gas: gas gone, %s %.0f s",squadgdgoin?"goes in after":squadbustsr?"leaves the room, done in":"holds the door",squadgdwait/double(TICRATE)));
			}
			if(level.time-squadgdclear<squadgdwait)return true;
			squadbustno=level.time+TICRATE*20; //no new door roll while it goes in
			if(squadbustsr){bool go=squadgdgoin;SquadBustEnd(go?"goes in and looks round":"counts the room as checked");SquadSgOver(go?1:2);return false;}
			if(squadgdgoin){SquadBustEnd("goes in");SquadBustRush();return false;}
			SquadBustEnd("done holding the door");return false;
		}
		SquadBustEnd("");return false;
	}
	//its can's gas still there: the can still puffing, or its tail still at the door (0-5 m past it) or on the spot (a spot check alone ends the wait
	//early: the plume drifts; the cloud itself lingers far longer, drifting off); can still in the air counts
	bool SquadGasDoorCloud(){
		if(squadgdcan&&squadgdcan.bmissile)return true;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));if(!h)return false;
		double m=HDCONST_ONEMETRE;
		for(int i=0;i<h.clouds.size();i++){
			let c=h.clouds[i];
			if(!c||!c.gas||!(squadgdcan&&c.can==squadgdcan||level.Vec2Diff(c.at.xy,squadgdspot.xy).length()<8*m))continue;
			if(c.age<=c.emit)return true; //the can still puffs
			if(c.Holds(squadgdspot+(0,0,m)))return true;
			for(int k=0;k<=5;k++){vector2 q=squadbustdoor-squadbustside*(k?k*m:radius);if(c.Holds((q,level.PointInSector(q).floorplane.ZAtPoint(q)+m)))return true;} //the tail still at the door
		}
		return false;
	}
	bool squadbustheardw; //its 'teammate near, waits' line logged
	bool squadbustheardf; //heard you at the door while backing off / waiting: sets it off as soon as it can
	//a player's noise (gunfire, pain grunt, grenade pin or throw) in the last 4 tics within sqai_bustheard m of the door on its far side
	bool SquadBustHeard(){
		if(sqai_bustheard<=0)return false;
		let bh=SquadBustHandler.Get();if(!bh)return false;
		Line ln=level.lines[squadbustli];int my=level.PointOnLineSide(pos.xy,ln);double r=sqai_bustheard*HDCONST_ONEMETRE;
		for(int i=0;i<MAXPLAYERS;i++){
			if(!playeringame[i]||!players[i].mo||players[i].mo.health<1||!bh.noiseat[i]||level.time-bh.noiseat[i]>4)continue;
			let pm=players[i].mo;
			if(level.PointOnLineSide(pm.pos.xy,ln)!=my&&level.Vec2Diff(squadbustdoor,pm.pos.xy).length()<=r)return true;
		}
		return false;
	}
	//---- other monsters (sqai_bustmonsters; never Babuins, too dumb) at a marine's planted buster they noticed (SquadBustMark): inside sqai_bustsafe m = walks off,
	//out of its view if a short walk allows, waits there till it went off (15 s at most); just outside heading toward it = holds there ----
	int squadbmph,squadbmt0,squadbmw0,squadbmchk,squadbmhold;vector2 squadbmto;SquadBustMark squadbmk; //1 walking off, 2 waiting, 3 held at the edge
	bool SquadBustMonOn(){return !(self is "Babuin")&&sqai_bustmonsters&&sqai_bust&&health>0&&bismonster&&!player&&!SquadTeammate();}
	//chase hook (HAZ_CHASE -> SquadMonHaz): 2 = its own walk (chase skipped), 1 = stays put (still turns and attacks), 0 = usual chase
	int SquadBustMon(double speedmult){
		if(squadbmph==1){
			if(!squadbmk||!squadbmk.Live()){squadbmph=0;return 0;}
			bool late=level.time-squadbmw0>TICRATE*5;
			if(late||SquadMonWalk(squadbmto,speedmult)){
				squadbmph=2;vel.xy*=0.3;squadbmchk=level.time+4;squadbmhold=1;
				SquadAILog.Mob(self,String.Format("door buster: %s, waits %.1f m from it%s",late?"walk off cut short after 5 s":"backed off",Distance2D(squadbmk.db)/HDCONST_ONEMETRE,SquadWire.Sees(pos+(0,0,height*0.8),squadbmk.db.pos,1e9)?"":" out of its view"));
			}
			return 2;
		}
		if(level.time<squadbmchk)return squadbmhold;
		squadbmchk=level.time+4;squadbmhold=0;
		if(!SquadBustMonOn()){squadbmph=0;squadbmk=null;return 0;}
		double m=HDCONST_ONEMETRE,safe=sqai_bustsafe*m;
		if(squadbmk&&(!squadbmk.Live()||level.time-squadbmt0>TICRATE*15)){
			if(squadbmph==2)SquadAILog.Mob(self,squadbmk.Live()?"door buster: waited 15 s, back to its chase":"door buster: went off, back to its chase");
			if(squadbmk.Live())squadbmk.tired.push(self);
			squadbmk=null;squadbmph=0;
		}
		SquadBustMark bk=null;double bd=1e9;
		let it=ThinkerIterator.Create("SquadBustMark",SquadBustMark.STATNUM);SquadBustMark k;
		while(k=SquadBustMark(it.Next())){if(k.tired.Find(self)<k.tired.size()||!k.Live()||!k.Knows(self))continue;double d=Distance2D(k.db);if(d<bd){bd=d;bk=k;}}
		if(!bk){if(squadbmph==3)SquadAILog.Mob(self,"door buster: gone, back to its chase");squadbmph=0;return 0;}
		if(bk!=squadbmk){squadbmk=bk;squadbmt0=level.time;squadbmph=0;}
		if(bd<safe+radius){ //inside: walks off
			if(!SquadBustMonSpot(bk,safe)){squadbmto=pos.xy+level.Vec2Diff(bk.db.pos.xy,pos.xy).unit()*(safe+radius+16-bd);}
			squadbmph=1;squadbmw0=level.time;
			SquadAILog.Mob(self,String.Format("door buster: backs off %.1f m",level.Vec2Diff(pos.xy,squadbmto).length()/m));
			return 2;
		}
		if(squadbmph==2){squadbmhold=1;return 1;} //backed off: waits it out
		vector2 g=target?level.Vec2Diff(pos.xy,target.pos.xy):AngleToVector(angle),b=level.Vec2Diff(pos.xy,bk.db.pos.xy);
		bool toward=bd<safe+2*m+radius&&g.length()>1&&((g.unit()) dot (b.unit()))>0.3;
		if(toward){if(squadbmph!=3)SquadAILog.Mob(self,"door buster: holds off at its edge");squadbmph=3;squadbmhold=1;return 1;}
		if(squadbmph==3){squadbmph=0;SquadAILog.Mob(self,"door buster: no longer heading at it, back to its chase");}
		return 0;
	}
	//its back-off spot: sqai_bustsafe m+ from the buster on its own side of the door, a straight walk of 6 m at most; out of the buster's view first, then the shortest walk
	bool SquadBustMonSpot(SquadBustMark k,double safe){
		double m=HDCONST_ONEMETRE;let h=SquadRouteHandler.Get();
		vector3 b=k.db.pos;double best=1e9;bool bhid=false;vector2 bv;Line ln=k.db.stuckline;int my=ln?level.PointOnLineSide(pos.xy,ln):0;
		for(int i=0;i<16;i++){
			vector2 dir=AngleToVector(i*22.5);
			for(double dd=safe+radius+16;dd<=safe+3*m;dd+=24){
				vector2 v=b.xy+dir*dd;double wl=level.Vec2Diff(pos.xy,v).length();
				if(wl>6*m||ln&&level.PointOnLineSide(v,ln)!=my)continue;
				if(h&&h.done){int sw=h.Walk(-1,-1,pos.xy,v,radius,true);if(sw<0||sw&SquadRouteHandler.LK_DYN)continue;}
				double fz=level.PointInSector(v).floorplane.ZAtPoint(v);
				bool fits=SquadFitsAt((v,bnogravity?max(pos.z,fz):fz));
				if(!fits)continue;
				bool hid=!SquadWire.Sees((v,fz+height*0.8),b,1e9);
				if(hid&&!bhid||hid==bhid&&wl<best){best=wl;bv=v;bhid=hid;}
			}
		}
		if(best>=1e9)return false;
		squadbmto=bv;return true;
	}
	//HAZ_CHASE hook on mob_ai.zs (A_HDChase, every monster but marines): marine door busters and tripwires it knows
	int SquadMonHaz(double speedmult){
		if(player||health<1||SquadTeammate())return 0;
		int r=SquadBustMon(speedmult);if(r)return r;
		return SquadWireMonChase(speedmult);
	}
	//distance to its own live frag (thrown or rolling), -1 = none left
	double SquadBustOwnFrag(bool landed=false){ //landed: rolling ones only
		double best=-1;
		for(int k=landed;k<2;k++){
			let it=ThinkerIterator.Create(k?"HDFragGrenadeRoller":"HDFragGrenade");Actor a;
			while(a=Actor(it.Next())){if(a.target!=self||a.bnointeraction)continue;double d=Distance3D(a);if(best<0||d<best)best=d;}
		}
		return best;
	}
	//someone else's buster: within sqai_bustsafe m of it = steps away, within 2 m more = waits
	bool SquadBustGiveWay(){
		let w=SquadRwOf(SRW_BUST);
		if(level.time<squadbustlook)return squadbustyield;
		squadbustyield=SquadBustYield2(w);return squadbustyield;
	}
	bool SquadBustYield2(SquadRouteWalker w){
		squadbustlook=level.time+4;
		let h=SquadRouteHandler.Get();
		if(!h||!h.bustby.size()||health<1){if(w)SquadRwEnd(SRW_BUST);return false;}
		double m=HDCONST_ONEMETRE,safe=sqai_bustsafe*m;HDMobBase by=null;
		for(int i=0;i<h.bustby.size();i++){
			let b=h.bustby[i];
			if(!b||b==self||b.health<1||b.squadbustph<1||b.squadbustph>7&&b.squadbustph<10||b.bfriendly!=bfriendly)continue;
			if(level.Vec2Diff(pos.xy,b.squadbustdoor).length()<safe+2*m){by=b;break;}
		}
		if(!by||target&&checksight(target)){if(w)SquadRwEnd(SRW_BUST);return false;}
		if(by.squadbustgas&&level.time>=squadgdamb){squadgdamb=level.time+TICRATE*30;SquadGasDoorAmbush();} //door gas: same ambush hold on the door
		squadbustlook=level.time+1;squadbustyield=true;squadbusthold=true; //the see state's chase call runs inside SetStateLabel: it must hold too (else it starts a reload HD's chase cancels next)
		let rs=FindState("roam");if(rs&&InStateSequence(curstate,rs))SetStateLabel("see");
		if(SquadRwOf(SRW_CHASE))SquadChStop(0,by.squadbustgas?"teammate's door gas":"teammate's door buster");
		vector2 dv=level.Vec2Diff(by.squadbustdoor,pos.xy);double d=dv.length();
		if(d>=safe+radius+8||!by.SquadBustView(pos.xy,pos.z)){if(w)SquadRwEnd(SRW_BUST);vel.xy*=0.5;return true;} //the planter counts a teammate within safe + its radius of the buster and in view of the door as near
		if(w){if(SquadRwStep(SRW_BUST,squadbustaway)==1)return true;SquadRwEnd(SRW_BUST);vel.xy*=0.5;return true;}
		double a0=d>1?VectorAngle(dv.x,dv.y):VectorAngle(by.squadbustside.x,by.squadbustside.y);
		for(int j=0;j<3;j++)for(int k=0;k<12;k++){ //a straight walk: far enough, else nearer but out of the door's view
			vector2 c=by.squadbustdoor+AngleToVector(a0+(k&1?1:-1)*((k+1)/2)*30,j?safe*(j==1?0.75:0.55):safe+radius+16);
			int sw=h.Walk(-1,-1,pos.xy,c,radius,true);
			if(sw<0||sw&SquadRouteHandler.LK_DYN||SquadCrushSpot(c)||j&&by.SquadBustView(c,level.PointInSector(c).floorplane.ZAtPoint(c)))continue;
			squadbustaway=c;SquadRwGo(SRW_BUST,c,1.5);
			return true;
		}
		if(level.time>=squadbustawayre&&(by.squadbustback-by.squadbustdoor).length()>=radius){ //none: a route to the planter's own back-off spot
			squadbustawayre=level.time+TICRATE*2; //a failed walk tries again in 2 s, not every tic
			squadbustaway=by.squadbustback;SquadRwGo(SRW_BUST,squadbustaway,1.5);
			return true;
		}
		vel.xy*=0.5;return true;
	}
}
//a marine's buster knocked off its door breaks apart instead of dropping a pickup
extend class DoorBusterPlanted{
	bool squadmarine;
	//a marine's buster never leaves a hole too low for a marine, as far as the ceilings beside the door allow
	void SquadBustHole(bool busted){
		if(!busted||!squadmarine||!stuckline||!stuckline.backsector)return;
		for(int k=0;k<2;k++){
			let s=k?stuckline.backsector:stuckline.frontsector;
			if(!SquadRouteHandler.JamC(s))continue;
			double f0=s.CenterFloor(),fz=f0,c=s.CenterCeiling(),low=1e9;
			for(int i=0;i<s.lines.size();i++){
				let l=s.lines[i];if(!l.backsector||l.frontsector==l.backsector)continue;
				let o=l.frontsector==s?l.backsector:l.frontsector;
				double of=o.CenterFloor();if(of<=f0+SquadRouteHandler.RT_STEP)fz=max(fz,of);
				low=min(low,o.CenterCeiling());
			}
			double up=min(fz+SquadRouteHandler.RT_H+1,low)-c;
			if(up<=0)continue;
			s.ceilingdata.Destroy();
			level.CreateCeiling(s,Ceiling.ceilRaiseByValue,null,65536.,0.,up);
			if(s.ceilingdata){s.ceilingdata.Tick();if(s.ceilingdata)s.ceilingdata.Destroy();}
			level.CreateCeiling(s,Ceiling.ceilLowerByValue,null,0.,0.,1); //stays put, as HD leaves it
		}
	}
	bool SquadBustBreak(){
		if(!squadmarine)return false;
		A_SpawnChunks("BigWallChunk",15);
		A_StartSound("weapons/bigcrack",CHAN_BODY,CHANF_OVERLAP);
		return true;
	}
}
//a marine's planted buster: other monsters (not marines) within 10 m with a clear line roll once each time it comes into view,
//sqai_tripmissmon in 10 miss it (flyers too: the blast reaches them)
class SquadBustMark:Thinker{
	const STATNUM=Thinker.STAT_USER+9;
	DoorBusterPlanted db;HDMobBase by;array<HDMobBase> known,inview,tired;int seeat; //tired: waited it out already
	static void Make(DoorBusterPlanted d,HDMobBase by){let k=new("SquadBustMark");k.ChangeStatNum(STATNUM);k.db=d;k.by=by;}
	bool Live(){return db&&db.stuckline&&!db.bnointeraction;}
	bool Knows(HDMobBase m){return m&&known.Find(m)<known.size();}
	override void Tick(){
		if(!Live()){Destroy();return;}
		if(level.time<seeat)return;
		seeat=level.time+9;
		array<HDMobBase> now;double r=10*HDCONST_ONEMETRE;
		if(sqai_bustmonsters){
			vector3 b=db.pos;
			let it=BlockThingsIterator.CreateFromPos(b.x,b.y,b.z,0,r,false);
			while(it.Next()){
				let m=HDMobBase(it.thing);
				if(!m||!m.SquadBustMonOn()||Knows(m)||now.Find(m)<now.size())continue;
				if(!SquadWire.Sees(m.pos+(0,0,m.height*0.9),b,r))continue;
				now.push(m);
				if(inview.Find(m)<inview.size())continue;
				if(SquadAI.Roll(10-sqai_tripmissmon)){known.push(m);SquadAILog.Mob(m,"door buster: notices a marine's buster");}
				else SquadAILog.Mob(m,"door buster: misses a marine's buster");
			}
		}
		inview.Move(now);
	}
}
//player noises a marine at its door buster hears through the door (SquadBustHeard): gunfire (PlayerShot), pain grunts, taunts and
//yells (SquadNoise.Made), a grenade pin pulled or the grenade leaving the hand
class SquadBustHandler:EventHandler{
	int noiseat[MAXPLAYERS],pin[MAXPLAYERS];
	static SquadBustHandler Get(){return SquadBustHandler(EventHandler.Find("SquadBustHandler"));}
	static void Noise(Actor pm){let h=Get();if(h&&pm&&pm.player)h.noiseat[pm.PlayerNumber()]=level.time;}
	override void WorldTick(){
		for(int i=0;i<MAXPLAYERS;i++){
			if(!playeringame[i]||!players[i].mo)continue;
			let pm=players[i].mo;
			let w=HDGrenadeThrower(players[i].readyweapon);int ps=w?w.weaponstatus[0]&FRAGF_PINOUT:0;
			if(ps!=pin[i]){pin[i]=ps;noiseat[i]=level.time;}
			if(pm.InStateSequence(pm.curstate,pm.FindState("pain"))||pm.InStateSequence(pm.curstate,pm.FindStateByString("pain.slime")))noiseat[i]=level.time; //never the sounds playing: those differ per computer
		}
	}
}
