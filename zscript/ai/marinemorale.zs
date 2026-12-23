//Shared morale, 0 to 10: one value for all hostile marines, one for allied marines, fresh each map.
//Bands: 8+ high, 4+ normal, 2+ shaken, under 2 broken. Behaviour reads the band through Mood/MoodV (sqai_mrfx off = always normal).
class SquadMoraleHandler:EventHandler{
	double mr[2]; //per side (bfriendly)
	int lastchg[2]; //tic of the last event change: settling back waits sqai_mrcalm s after it
	double pend[6],pendfrom[6];int pendn[6]; //small changes batched per side + kind, logged once a second
	static const string PENDWHY[]={"close calls","hits on you","hits on foes"};
	array<HDMobBase> downs; //marines counted as knocked down (till they get up)
	array<HDMobBase> nearm;array<int> nearat; //last close call per marine (one per 0.5 s)
	array<HDMobBase> nearq;array<int> nearqat; //close calls waiting a few tics: dropped if that marine gets hit (the bullet passed close on its way in)
	array<actor> bhit;array<int> bhitat; //marines a bullet hit lately (HD can work out the hit before or after the same bullet's close call)
	int phitat; //last counted hit on you (level.time): one per sqai_mrphitcool s, any attacker
	actor phitwho,phitmob;int phitpat,pwoundat,phitold,phithp,pwoundmar;string phitby; //pwoundmar: last time a marine's hit wounded you (smoke hunt, marinesmoke.zs) //a hit on you waiting a tic: HD works out its wound after the damage call (bullets: after the impact hit)
	int hitat[2]; //last counted hit on a foe per side (one per 0.5 s)
	double minor[2]; //close calls + hits on foes this second (capped at sqai_mrminor)
	bool pdown[MAXPLAYERS],pdead[MAXPLAYERS];
	int driftsecs; //hostile marines: seconds spent high (drops) or recovering (rises) since the last step
	bool recovering; //hostile marines fell below 4: rise nonstop until back at the settle level (Base)
	int killsteps; //sqai_mrkillpct steps of the map's kill count reached: each lowers marine morale and its settle-back level for good (never undone)
	int alive[2]; //living marines per side (counter shows the allies line only when there are some)
	SquadRushHandler rh;

	array<actor> fwho;array<int> fat; //monsters you fought lately (you hit them or they hit you): a lone marine in cover finds its courage (marinecover.zs SquadLoneTick)
	static void Fought(actor who){
		let h=Get();if(!h||!who)return;
		int k=h.fwho.find(who);if(k<h.fwho.size())h.fat[k]=level.time;else{h.fwho.push(who);h.fat.push(level.time);}
	}
	//you fought a monster other than m in the last second, that monster or you within r of m
	static bool FoughtNear(actor m,actor you,double r){
		let h=Get();if(!h)return false;
		bool younear=you&&m.distance3d(you)<=r;
		for(int i=0;i<h.fwho.size();i++){let w=h.fwho[i];if(w&&w!=m&&level.time-h.fat[i]<=TICRATE&&(younear||m.distance3d(w)<=r))return true;}
		return false;
	}
	array<actor> awho;array<int> aat; //monsters that shot at you or hit you lately: a lone marine near gets its courage back at once
	static void Attacked(actor who){
		let h=Get();if(!h||!who)return;
		int k=h.awho.find(who);if(k<h.awho.size())h.aat[k]=level.time;else{h.awho.push(who);h.aat.push(level.time);}
	}
	//a monster other than m shot at you or hit you in the last tic or two, that monster or you within r of m
	static bool AttackedNear(actor m,actor you,double r){
		let h=Get();if(!h)return false;
		bool younear=you&&m.distance3d(you)<=r;
		for(int i=0;i<h.awho.size();i++){let w=h.awho[i];if(w&&w!=m&&level.time-h.aat[i]<=2&&(younear||m.distance3d(w)<=r))return true;}
		return false;
	}
	int pfire[MAXPLAYERS]; //each player's last shot (level.time, 0 = none yet)
	static int FiredAgo(int pn){let h=Get();return !h||pn<0||pn>=MAXPLAYERS||!h.pfire[pn]?1<<30:level.time-h.pfire[pn];}
	array<actor> newshots; //bullets/projectiles spawned this tic: their shooter is only set after the spawn, checked next tic
	override void WorldThingSpawned(WorldEvent e){let b=e.Thing;if(b&&(b.bMISSILE||b is "HDBulletActor"))newshots.push(b);}
	void CheckShots(){ //a monster's bullet or projectile while it is after a player
		for(int i=0;i<newshots.size();i++){
			let b=newshots[i];let s=b?b.target:null;
			if(s&&s.player){int pn=s.PlayerNumber();if(pn>=0&&pn<MAXPLAYERS)pfire[pn]=level.time;} //you fired (marinecover.zs SquadLofSees)
			if(s&&!s.player&&s.bismonster&&!s.bfriendly&&s.target&&s.target.player)Attacked(s);
		}
		newshots.clear();
	}
	static SquadMoraleHandler Get(){return SquadMoraleHandler(EventHandler.Find("SquadMoraleHandler"));}
	static double Of(int side){let h=Get();return h?h.mr[clamp(side,0,1)]:sqai_mrstart;}
	clearscope static string Band(double v){return v>=8?"high":v>=4?"normal":v>=2?"shaken":"broken";}
	//band for behaviour: 0 high, 1 normal, 2 shaken, 3 broken (Morale tactics switch off = always normal)
	static int Mood(int side){if(!sqai_mrfx)return 1;double v=Of(side);return v>=8?0:v>=4?1:v>=2?2:3;}
	//normal = the usual setting; other bands read cvar k..band (none = the usual setting)
	static double MoodV(int b,double norm,string k){if(b==1)return norm;let cv=CVar.FindCVar(k..b);return cv?cv.GetFloat():norm;}
	static string Side(int s){return s?"allies":"marines";}
	//a death or knockdown weighs by how big a part of the force it is: costs are per tenth of the living marines (counted as at least 20)
	double Share(int s,int extra=0){
		int n=extra;
		if(rh)for(int i=0;i<rh.aimees.size();i++){let m=rh.aimees[i];if(m&&m.health>0&&m.bfriendly==s)n++;}
		return 10./max(20,n);
	}

	override void WorldLoaded(WorldEvent e){if(!e.IsSaveGame){mr[0]=mr[1]=sqai_mrstart;killsteps=0;recovering=false;driftsecs=0;}}
	//level morale settles back to: the start, minus the kill-count steps for hostile marines
	double Base(int s){return s?sqai_mrstart:max(0,sqai_mrstart-killsteps*sqai_mrkillpen);}
	void Say(int s,double o,double n,string why){
		if(!SquadAILog.LogOn())return;
		string b=Band(o)!=Band(n)?" now "..Band(n):"";
		SquadAILog.Log(String.Format("morale %s %.2f -> %.2f (%s)%s",Side(s),o,n,why,b));
	}
	//d points; k>=0 = a small kind batched into one log line a second (k 1 unused)
	void Add(int s,double d,string why,int k=-1){
		if(k==0||k==2){ //small stuff: at most sqai_mrminor points a second, gains and losses together
			double room=sqai_mrminor-minor[s];
			if(room<=0)return;
			d=clamp(d,-room,room);minor[s]+=abs(d);
		}
		if(!d)return;
		double o=mr[s];mr[s]=clamp(round((o+d)*100)/100,0,10);lastchg[s]=level.time; //rounded: 4.0 stays 4.0, not 3.9999
		if(k<0){Flush();Say(s,o,mr[s],String.Format("%+.2f %s",d,why));return;}
		int i=s*3+k;if(!pendn[i])pendfrom[i]=o;
		pend[i]+=mr[s]-o;pendn[i]++;
		if(SquadAILog.LogOn()&&Band(o)!=Band(mr[s]))Flush();
	}
	void Flush(){
		for(int i=0;i<6;i++)if(pendn[i]){
			int s=i/3;
			Say(s,pendfrom[i],pendfrom[i]+pend[i],String.Format("%+.2f %d %s",pend[i],pendn[i],PENDWHY[i%3]));
			pend[i]=0;pendn[i]=0;
		}
	}
	//a foe's bullet flew a straight stretch from a to e (HD's bullet code, each stretch between ricochets: build.py MORALE_BULLET):
	//passing within sqai_mrnearr m of a marine's body without hitting it = a close call (counted 4 tics later unless that marine got hit)
	static void BulletSeg(HDBulletActor b,vector3 a,vector3 e){
		let h=Get();if(!h||!b||!b.target)return;
		if(b.target.player){int pn=b.target.PlayerNumber();if(pn>=0&&pn<MAXPLAYERS)h.pfire[pn]=level.time;} //you fired (marinecover.zs SquadLofSees): every bullet passes here, even one that stops in its first tic
		if(!h.rh)return;
		vector3 seg=e-a;double len=seg.length();if(len<1)return;
		vector3 dir=seg/len,mid=a+seg*0.5;
		double r=sqai_mrnearr*HDCONST_ONEMETRE,rs=b.target.player&&sqai_sup?sqai_supr*HDCONST_ONEMETRE:0,rw=b.target.player&&sqai_wake?sqai_wakebullet*HDCONST_ONEMETRE:0,rr=max(max(r,rs),rw);
		for(int j=0;j<h.rh.aimees.size();j++){
			let m=h.rh.aimees[j];
			if(!m||m.health<1||m==b.target||!m.SquadFoe(b.target))continue;
			vector3 c=m.pos+(0,0,m.height*0.5);
			if((c-mid).length()>len*0.5+rr+m.radius)continue;
			vector3 p=a+dir*clamp((c-a) dot dir,0,len);
			double dd=(c-p).length();
			if(dd<=m.radius+rw)m.SquadWakeShot(b.target); //your bullet near a sleeping marine wakes it (marinewake.zs)
			if(dd<=m.radius+rs)m.SquadSupNear(); //your bullet near it: pinned-down meter (marinecover.zs)
			if(dd<m.radius||dd>m.radius+r)continue;
			int k=h.nearm.find(m);
			int bk=h.bhit.find(m);if(bk<h.bhit.size()&&level.time-h.bhitat[bk]<4)continue; //that bullet just hit him
			if(k<h.nearm.size()){if(level.time-h.nearat[k]<TICRATE/2)continue;h.nearat[k]=level.time;}
			else{h.nearm.push(m);h.nearat.push(level.time);}
			h.nearq.push(m);h.nearqat.push(level.time);
		}
	}
	override void WorldThingDied(WorldEvent e){
		let d=HDMobBase(e.Thing);
		if(!d||!d.SquadTough()||!rh)return;
		HDMobBase.SquadWakeDeath(d,e.Inflictor); //sleeping teammates seeing it wake (marinewake.zs)
		int k=downs.find(d);if(k<downs.size())downs.delete(k);
		if(d.squadmrspent)return; //got back up or was raised once: its death no longer moves morale
		int s=d.bfriendly;bool seen=false;
		for(int i=0;!seen&&i<rh.aimees.size();i++){let m=rh.aimees[i];seen=m&&m!=d&&m.health>0&&m.bfriendly==s&&!HDMobBase.SquadIsDown(m)&&m.distance3d(d)<=sqai_mrseen*HDCONST_ONEMETRE&&m.checksight(d);}
		Add(s,-(seen?sqai_mrkill:sqai_mrkillu)*Share(s,1),seen?"teammate killed in view":"teammate killed out of view");
	}
	override void WorldThingRevived(WorldEvent e){let d=HDMobBase(e.Thing);if(d&&d.SquadTough())d.squadmrspent=true;}
	override void WorldThingDamaged(WorldEvent e){
		let src=e.DamageSource;
		if(!src||!e.Thing||src==e.Thing)return;
		let m=HDMobBase(e.Thing);
		bool bled=e.DamageType=="bleedout"||e.DamageType=="invisiblebleedout";
		if(m&&!bled)BulletHit(m,src);
		if(e.Damage<1||bled)return;
		if(e.Thing.player)return; //hits on you: PlayerHit
		if(src.player&&e.Thing.bismonster&&!e.Thing.bfriendly&&e.Thing.health>0)Fought(e.Thing);
		let a=HDMobBase(src);
		if(a&&a.SquadFoe(e.Thing))FoeHit(a);
	}
	//a bullet hit this actor (build.py RUSH_HIT; other damage via WorldThingDamaged): its close calls from the last few tics were that bullet on its way in
	static void BulletHit(actor m,actor by=null){
		let hm=HDMobBase(m);if(hm&&by&&(by.player?!hm.bfriendly:by.bfriendly!=hm.bfriendly))hm.squadhurtat=level.time; //by the other side: you, your robots and allies
		let h=Get();if(!h||!m)return;
		for(int k=h.nearq.size()-1;k>=0;k--)if(h.nearq[k]==m){h.nearq.delete(k);h.nearqat.delete(k);}
		int k=h.bhit.find(m);if(k<h.bhit.size())h.bhitat[k]=level.time;else{h.bhit.push(m);h.bhitat.push(level.time);}
	}
	//any monster hit you (HD's player damage, build.py MORALE_PDMG: HD turns hits into wounds, so WorldThingDamaged misses most): marines gain, once per sqai_mrphitcool s whoever hits
	static void PlayerHit(actor a,actor you=null){
		let h=Get();if(!h||!a||a.player||!a.bismonster||a.bfriendly)return;
		Fought(a);Attacked(a);
		if(h.phitat&&level.time-h.phitat<sqai_mrphitcool*TICRATE)return;
		if(h.phitwho||!you)return; //a hit this tic already waits
		let p=HDPlayerPawn(you);
		h.phitwho=you;h.phitmob=a;h.phitpat=level.time;h.phitby=a.GetTag();h.phithp=you.health;
		h.phitold=p?p.burncount+p.aggravateddamage+p.oldwoundcount:0;
	}
	//HD gave you a bleeding wound (build.py MORALE_WOUND on wounds.zs)
	static void PlayerWounded(actor who){
		if(!who||!who.player)return;
		let h=Get();if(h)h.pwoundat=level.time;
	}
	//the waiting hit: full gain if it wounded you (bleeding wound, burn, lasting damage), sqai_mrphitarmor if not (armour stopped it, bruise only)
	void PlayerHitCheck(){
		if(level.time<=phitpat)return;
		let p=HDPlayerPawn(phitwho);
		bool w=pwoundat>=phitpat||(p&&p.burncount+p.aggravateddamage+p.oldwoundcount>phitold)||((hd_nobleed||hd_disintegrator)&&phitwho&&phitwho.health<phithp);
		if(w&&HDMobBase(phitmob)&&HDMobBase(phitmob).SquadTeammate())pwoundmar=level.time;
		phitwho=null;phitmob=null;phitat=phitpat;
		Add(0,w?sqai_mrphit:sqai_mrphitarmor,"hit on you by "..phitby..(w?"":" (no wound)"));
	}
	//a marine hit a foe that is not you (allies hitting monsters, marines hitting allies): once per 0.5 s per side
	static void FoeHit(HDMobBase a){
		let h=Get();if(!h||!a||!a.SquadTough()||a.health<1)return;
		int s=a.bfriendly;
		if(level.time-h.hitat[s]>=TICRATE/2){h.hitat[s]=level.time;h.Add(s,sqai_mrallyhit,"",2);}
	}
	override void WorldTick(){
		if(!rh)rh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(newshots.size())CheckShots();
		if(phitwho)PlayerHitCheck();
		for(int i=nearq.size()-1;i>=0;i--)if(!nearq[i]||level.time-nearqat[i]>=4){if(nearq[i])Add(nearq[i].bfriendly,-sqai_mrnear,"",0);nearq.delete(i);nearqat.delete(i);}
		if(!(level.time%TICRATE)){
			double b0=Base(0); //hostile marines: high slowly drops, shaken/broken slowly rises nonstop up to the settle level; normal stays put
			if(mr[0]<4)recovering=true;
			if(mr[0]>=b0)recovering=false;
			if(mr[0]>=8||recovering){
				bool hi=mr[0]>=8;
				if(++driftsecs>=(hi?sqai_mrhighdropt:sqai_mrlowriset)){
					driftsecs=0;double o=mr[0];
					mr[0]=hi?max(0,round((o-sqai_mrhighdrop)*100)/100):min(b0,round((o+sqai_mrlowrise)*100)/100);
					if(mr[0]>=b0)recovering=false;
					if(Band(o)!=Band(mr[0])||(!hi&&!recovering))Say(0,o,mr[0],hi?"cooling off":recovering?"recovering":"recovered");
				}
			}else driftsecs=0;
			for(int s=1;s<2;s++){ //allies, quiet spell: settles back toward the starting level
				double bs=Base(s);
				if(level.time-lastchg[s]<sqai_mrcalm*TICRATE||mr[s]==bs)continue;
				double o=mr[s];
				mr[s]=o<bs?min(bs,o+sqai_mrdrift):max(bs,o-sqai_mrdrift);
				if(Band(o)!=Band(mr[s])||mr[s]==bs)Say(s,o,mr[s],mr[s]==bs?"settled":"settling");
			}
			for(int i=nearm.size()-1;i>=0;i--)if(!nearm[i]||level.time-nearat[i]>TICRATE){nearm.delete(i);nearat.delete(i);}
			for(int i=bhit.size()-1;i>=0;i--)if(!bhit[i]||level.time-bhitat[i]>TICRATE){bhit.delete(i);bhitat.delete(i);}
			for(int i=awho.size()-1;i>=0;i--)if(!awho[i]||level.time-aat[i]>TICRATE){awho.delete(i);aat.delete(i);}
			for(int i=fwho.size()-1;i>=0;i--)if(!fwho[i]||level.time-fat[i]>TICRATE*2){fwho.delete(i);fat.delete(i);}
			Flush();
			minor[0]=minor[1]=0;
			int pct=sqai_mrkillpct; //kill-count steps (the map's kill stat: any monster killed, by anyone)
			if(pct>0&&level.total_monsters>0){
				int st=min(100/pct,level.killed_monsters*100/(level.total_monsters*pct));
				while(killsteps<st){killsteps++;Add(0,-sqai_mrkillpen,String.Format("%d%% of the map's monsters killed",killsteps*pct));}
			}
		}
		if(level.time&3)return;
		alive[0]=alive[1]=0;
		if(rh)for(int i=0;i<rh.aimees.size();i++){ //knocked down / got back up
			let m=rh.aimees[i];if(!m||m.health<1)continue;
			alive[m.bfriendly]++;
			int k=downs.find(m);bool dn=HDMobBase.SquadIsDown(m);
			if(dn&&k>=downs.size()){downs.push(m);if(!m.squadmrspent)Add(m.bfriendly,-sqai_mrdown*Share(m.bfriendly),"teammate knocked down");} //got up/raised before: no morale change
			else if(!dn&&k<downs.size()){downs.delete(k);m.squadmrspent=true;} //got back up: a later death costs no morale
		}
		for(int i=0;i<MAXPLAYERS;i++){ //you down or dead: marines up, allies down
			let hp=HDPlayerPawn(playeringame[i]?players[i].mo:null);
			if(hp&&hp.incapacitated<=0)hp.squadfakingincap=false;
			bool dead=hp&&hp.health<1,dn=hp&&hp.incapacitated>0&&!dead&&!hp.squadfakingincap;
			if((dn||dead)&&!pdown[i]&&!pdead[i])Add(1,-sqai_mrallypdown,dead?"you killed":"you knocked down");
			if(dn&&!pdown[i])Add(0,sqai_mrpknock,"you knocked down");
			if(dead&&!pdead[i])Add(0,sqai_mrpdead,"you killed"); //counts even after a knockdown
			pdown[i]=dn||(dead&&pdown[i]);pdead[i]=dead;
		}
	}
	//marine morale counter (sqai_mrshow): top right, coloured by band
	override void RenderOverlay(RenderEvent e){
		if(!sqai_mrshow||automapactive)return;
		int sc=max(1,Screen.GetHeight()/360);
		CounterLine(0,sc,0);
		if(alive[1])CounterLine(1,sc,1);
	}
	ui void CounterLine(int s,int sc,int row){
		double v=mr[s];
		string t=String.Format("%s %.1f (%s)",s?"Ally morale":"Marine morale",v,Band(v));
		int col=v>=8?Font.CR_GREEN:v>=4?Font.CR_WHITE:v>=2?Font.CR_YELLOW:Font.CR_RED;
		Screen.DrawText(SmallFont,col,Screen.GetWidth()-(SmallFont.StringWidth(t)+6)*sc,(6+row*(SmallFont.GetHeight()+2))*sc,t,DTA_ScaleX,sc,DTA_ScaleY,sc);
	}
}

extend class HDPlayerPawn{
	bool squadfakingincap; //true while lying down via Play Dead (HDINCAP_FAKING, build.py MORALE_INCAP)
}

extend class HDMobBase{
	bool squadmrspent; //got back up from a knockdown or was raised: its knockdowns and death no longer change morale
	//this marine's morale band (fearless ones never act below normal)
	int SquadMood(){int b=SquadMoraleHandler.Mood(bfriendly?1:0);return b>1&&bNOFEAR?1:b;}
	double SquadMoodV(double norm,string k){return SquadMoraleHandler.MoodV(SquadMood(),norm,k);}
}
