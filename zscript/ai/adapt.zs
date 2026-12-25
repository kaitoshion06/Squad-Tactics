// Squad Tactics adaptation: each level measures what the player leans on, the marines of the next levels answer it
// (menu page Adaptive Tactics). Meters 0-1 live in a static thinker: kept from map to map, saved with the game, gone on a
// new game. Loading a save brings back that save's meters and counts, so reloads change nothing.
extend class HDMobBase{virtual bool SquadDerpShoot(actor d){return false;}}

class SquadAdapt:Thinker{
	enum EAdaptKind{SA_CLOSE,SA_LONG,SA_BOOM,SA_ROBOT,SA_BLUR,SA_BATTLE,SA_776,SA_CLEAN,SA_CAMP,SA_THUNDER,SA_N}
	array<double> meter; //0-1 per kind: how hard the marines answer it
	//this level: enemy damage by shotgun, SMG or pistol rounds (00, wad, 9 mm, .355), past 40 m by anything else, by fragments or the Thunder Buster's detonator mode, by your DERPs/HERPs;
	//seconds with the blur sphere up and an enemy within 20 m after you (BLURNEAR), in battle armour; 7.76 rounds fired
	array<double> lv;
	const BLURNEAR=20; //m: an enemy this close with you as its target
	double lvdmg,lvshots,lvkills,lvhurt,lvsecs,lvtotal,lvmaxhp;
	double lvfight; //fight seconds (SquadAdaptHandler.Fighting), shared out over living players; lv[SA_CAMP] = the camping part of them
	array<double> lvhurtp; //damage taken per player number (co-op: clean goes by whoever took the most); lvhurt = that most
	int lvbuckat; //one count per shotgun blast, not per pellet
	name lvmap; //map the counts belong to
	array<string> report; //on screen for the map's first 5 s

	static SquadAdapt Get(){
		let a=SquadAdapt(ThinkerIterator.Create("SquadAdapt",STAT_STATIC).Next());
		if(!a){a=new("SquadAdapt");a.ChangeStatNum(STAT_STATIC);a.meter.resize(SA_N);a.lv.resize(SA_N);}
		else if(a.meter.size()<SA_N||a.lv.size()<SA_N){ //save from before newer kinds: keep the old meters, new ones start at 0
			int n=a.meter.size(),k=a.lv.size();
			a.meter.resize(SA_N);a.lv.resize(SA_N);
			for(int i=n;i<SA_N;i++)a.meter[i]=0;
			for(int i=k;i<SA_N;i++)a.lv[i]=0;
		}
		else if(a.meter.size()!=SA_N){a.meter.clear();a.meter.resize(SA_N);a.lv.clear();a.lv.resize(SA_N);} //save from a version with other kinds: start over
		return a;
	}
	//how hard marines answer kind k: 0-1 (meter x menu strength). Map things spawn before WorldLoaded, so this starts the new map itself.
	static double S(int k){
		if(!sqai_adapton||sqai_adapt<=0)return 0;
		let h=SquadAdaptHandler(EventHandler.Find("SquadAdaptHandler"));
		if(!h)return 0;
		if(!h.a)h.a=Get();
		h.a.Ensure();
		return h.a.Eff(k)*sqai_adapt/10.;
	}
	//menu multiplier by report tier: 1 (unchanged) while it isn't answered
	static double X(int k,double little,double mid,double lot){return Tier(k,little,mid,lot,1);}
	//chance (in 10) plus the tier's add; a chance the menu sets to 0 (off) stays off
	static double Add(int k,double base,double little,double mid,double lot){return base<=0?base:min(10,base+Tier(k,little,mid,lot,0));}
	//meter = maps of heavy use, as a share of sqai_adaptmaps (8): nothing before sqai_adaptstart (3), then even steps to full at 8
	double Eff(int k){
		double n=meter[k]*sqai_adaptmaps,w=clamp(sqai_adaptstart,1,sqai_adaptmaps)-1;
		return n<w+0.5?0:min(1,(n-w)/(sqai_adaptmaps-w));
	}
	void Ensure(){
		if(lvmap==level.mapname)return; //same map again (restart after death, no save) = WorldLoaded drops that try's counts
		if(lvmap!='')Learn();
		lvmap=level.mapname;
		Reset();
	}
	void Reset(){
		for(int i=0;i<SA_N;i++)lv[i]=0;
		lvdmg=0;lvshots=0;lvkills=0;lvhurt=0;lvsecs=0;lvtotal=0;lvmaxhp=0;lvfight=0;
		lvhurtp.clear();
	}
	//one map moves it up 1/8 at most, down sqai_adaptdecay times that
	void Move(int k,double score,double rate){meter[k]+=clamp(clamp(score,0,1)-meter[k],-rate*sqai_adaptdecay,rate);}
	static const string SAY[]={
		"More rifle and Vulcanette marines, and they look for cover farther away",
		"More sniper marines, and they dodge your aim more, stay in cover longer and flank more",
		"They throw your grenades back from farther away, carry and throw more frags, more are fearless and rocket marines lob grenades",
		"More rocket, Thunder and engineer marines, explosives and bullets for your robots instead of kicks, and they spot HERPs sooner",
		"They pass your position to each other from farther away",
		"More rocket, Thunder and shotgun marines",
		"More of them wear battle armour",
		"More marines, quicker to open fire, more covering fire",
		"More of them carry tear gas and they throw grenades at your camping spot more often",
		"Garrison-armoured marines switch to insulated armour"
	};
	//what the marines say, per kind: light, medium, strong; | = pick one at random
	static const string FLAVOR[]={
		"Watch it, he's got a boomstick!|He likes it personal.","Keep him at arm's length!|Nobody gets within spitting distance!","Stay away from me!",
		"Keep your heads down.","Stay off the skyline!|Sniper! Hug the walls!","One shot, one kill...",
		"Fire in the hole... again?","Spread out, one grenade'll get us all!","Is he trying to Michael Bay us?|Kaboom!",
		"Stop kicking it, shoot it!","Blow the bots, then the man.|Watch the sentries!","It can't be bargained with, it can't be reasoned with!|Dead or alive, that robot's scrap!",
		"Did anyone see that shimmer?","Call out everything you see!","There's something out there, and it ain't no man.|He's a ghost! Shout if you see him!",
		"He's wearing a tin can.","Bring out the big guns.|He's a walking tank!","We're gonna need a bigger gun.|Juggernaut!",
		"Those rounds go right through!","Suit up!|Plate up, boys.","Full metal jacket? Full metal vest!",
		"Who is this guy?","We need more men!|He's untouchable!","He's a demon...",
		"He's dug in.|He isn't moving.","Flush him out!|Smoke him out of that hole!","Gas, gas, gas!|Make him cry.",
		"Those sparks are conductive.","Rubber up!|Ground yourselves!","Insulate everything!"
	};
	//full answer at: 6 in 10 of your damage by shotgun/SMG/pistol rounds, 5 in 10 from afar, 4 in 10 by explosives or robots; 6 in 10 of your
	//rounds 7.76; BlurFull s blurred with an enemy close and after you, battle armour 7 in 10 of it; Clean: see CleanNeed;
	//Thunder Buster the same 4 in 10 share and 200 minimum as explosives
	static const string LOGNAME[]={"close guns","long range","explosives","robots","Blur Sphere","battle armour","7.76","taking little damage","camping","Thunder Buster"};
	//AI log: what the last map counted and how far each answer moved, in maps of heavy use (sqai_adaptmaps = full)
	void LogLast(array<double> was){
		SquadAILog.Log(String.Format("adaptive, last map %s: %.0f damage dealt (close guns %.0f, long range %.0f, explosives %.0f, robots %.0f, Thunder Buster %.0f), %.0f rounds (%.0f of them 7.76), %.0f of %.0f killed, %.0f damage taken, %.0f s fighting (%.0f s camping), %.0f s blurred with enemies close, %.0f s in battle armour",
			""..lvmap,lvdmg,lv[SA_CLOSE],lv[SA_LONG],lv[SA_BOOM],lv[SA_ROBOT],lv[SA_THUNDER],lvshots,lv[SA_776],lvkills,lvtotal,lvhurt,lvfight,lv[SA_CAMP],lv[SA_BLUR],lv[SA_BATTLE]));
		string s="";
		for(int i=0;i<SA_N;i++)if(abs(meter[i]-was[i])>0.001)s=s..String.Format(", %s %.1f -> %.1f",LOGNAME[i],was[i]*sqai_adaptmaps,meter[i]*sqai_adaptmaps);
		SquadAILog.Log("adaptive, moved (maps of heavy use): "..(s==""?"nothing":s.Mid(2)));
	}
	//AI log at map start: the answers in force. Only reads (never Ensure, which can start a new count)
	static void LogNow(){
		let h=SquadAdaptHandler(EventHandler.Find("SquadAdaptHandler"));
		if(!h||!h.a)return;
		if(!sqai_adapton||sqai_adapt<=0){SquadAILog.Log("adaptive: switched off");return;}
		string s="";
		for(int i=0;i<SA_N;i++){
			double e=h.a.Eff(i)*sqai_adapt/10.;
			if(e>0)s=s..String.Format(", %s %s (%.1f of %d maps)",SquadAdapt.LOGNAME[i],e<0.4?"a little":e<0.7?"medium":"a lot",h.a.meter[i]*sqai_adaptmaps,int(sqai_adaptmaps));
		}
		SquadAILog.Log("adaptive, answers now: "..(s==""?"none":s.Mid(2)));
	}
	void Learn(){
		array<double> was;was.Copy(meter);
		double rate=1./max(3,sqai_adaptmaps);
		if(lvdmg>=200){
			Move(SA_CLOSE,lv[SA_CLOSE]/lvdmg/0.6,rate);
			Move(SA_LONG,lv[SA_LONG]/lvdmg/0.5,rate);
			Move(SA_BOOM,lv[SA_BOOM]/lvdmg/0.4,rate);
			Move(SA_ROBOT,lv[SA_ROBOT]/lvdmg/0.4,rate);
			Move(SA_THUNDER,lv[SA_THUNDER]/lvdmg/0.4,rate);
		}
		if(lvshots>=20)Move(SA_776,lv[SA_776]/lvshots/0.6,rate);
		if(lvfight>=60)Move(SA_CAMP,lv[SA_CAMP]/lvfight/0.5,rate); //camping: full at half your fight time spent camping
		if(lvsecs>=60){Move(SA_BLUR,lv[SA_BLUR]/BlurFull(lvtotal),rate);Move(SA_BATTLE,lv[SA_BATTLE]/lvsecs/0.7,rate);}
		//clean: on a map with 50+ monsters, kill CleanNeed of them: under a third of your max health in damage taken (any source,
		//healing doesn't undo it) = meter up 1/10, more = down 1/10; fewer kills or monsters = no change
		if(lvtotal>=50&&lvkills>=ceil(lvtotal*CleanNeed(lvtotal)))meter[SA_CLEAN]=clamp(meter[SA_CLEAN]+(lvhurt<max(lvmaxhp,1)/3.?0.1:-0.1),0,1);
		if(SquadAILog.LogOn()&&(lvdmg>0||lvtotal>0))LogLast(was);
		report.clear();
		if(!sqai_adaptreport||!sqai_adapton||sqai_adapt<=0)return;
		for(int i=0;i<SA_N;i++){
			double e=Eff(i)*sqai_adapt/10.; //the strength slider moves the actual response tier too
			if(e<=0)continue;
			int tier=e<0.4?0:e<0.7?1:2;
			array<string> opt;FLAVOR[i*3+tier].Split(opt,"|");
			report.push("\cj\""..opt[random(0,opt.size()-1)].."\"");
			if(i==SA_THUNDER)report.push("\cc   "..String.Format("%g in 10",tier==0?sqai_adinsul1:tier==1?sqai_adinsul2:sqai_adinsul).." garrison-armoured marines wear insulated armour"..(tier==0?" (a little).":tier==2?" (a lot).":"."));
			else report.push("\cc   "..SAY[i]..(tier==0?" (a little).":tier==2?" (a lot).":"."));
		}
	}
	//blurred seconds near a hunting enemy for a full score: 120 s up to 100 monsters on the map, sliding to 200 s at 300 and up
	static double BlurFull(double m){return 120+80*clamp((m-100)/200.,0,1);}
	//share of the map's monsters to kill for clean: 80% at 50 monsters, sliding to 40% at 85, to 30% at 115 and up
	static double CleanNeed(double m){return m<85?0.8-0.4*(max(m,50)-50)/35:m<115?0.4-0.1*(m-85)/30:0.3;}
	static double CoverX(){return max(X(SA_CLOSE,sqai_adclosecover1,sqai_adclosecover2,sqai_adclosecover),X(SA_LONG,sqai_adlongcover1,sqai_adlongcover2,sqai_adlongcover));} //cover search range
	//battle armour chance (in 10) at spawn: lots of 7.76 lifts it to the tier's sqai_adbattle*, never lowers it, 0 (off) stays off
	static double Battle(double b){return b>0?max(b,Tier(SA_776,sqai_adbattle1,sqai_adbattle2,sqai_adbattle,0)):b;}
	//BFG marines' battle armour chance (in 10), the rest insulated: any answer to 7.76 = all battle, to the Thunder Buster = all
	//insulated; both answered = the stronger one, a tie battle
	static double BfgBattle(double b){double s=S(SA_776),t=S(SA_THUNDER);return s<=0&&t<=0?b:s>=t?10:0;}
	//value by report tier: the menu's "a little", medium or "a lot" value, 'none' while it isn't answered
	static double Tier(int k,double little,double mid,double lot,double none){double e=S(k);return e<=0?none:e<0.4?little:e<0.7?mid:lot;}
	//the share of GarrisonArmourWorn marines that receive SquadInsulatedArmourWorn instead
	static double Insulant(){return Tier(SA_THUNDER,sqai_adinsul1,sqai_adinsul2,sqai_adinsul,0)/10.;}
	//spawn mix multiplier by report tier
	//share of the map's sniper slots (in 10) that always hold a sniper when answering long range shots
	static double SnGuarShare(){return Tier(SA_LONG,sqai_adlongsnguar1,sqai_adlongsnguar2,sqai_adlongsnguar,0);}
	//extra snipers allowed per sqai_capper enemies when answering long range shots
	static int SnCapAdd(){return int(Tier(SA_LONG,sqai_adlongsnipercap1,sqai_adlongsnipercap2,sqai_adlongsnipercap,0));}
	//your robots: chance (in 10) of an engineer beside an enemy HERP and beside a map weapon, never under the Spawning page's; 0 there (off) stays off
	static double EngiHerp(){return sqai_engchance<=0?0:max(sqai_engchance,Tier(SA_ROBOT,sqai_adrobotherp1,sqai_adrobotherp2,sqai_adrobotherp,0));}
	static double EngiGun(){return sqai_engnearwep<=0?0:max(sqai_engnearwep,Tier(SA_ROBOT,sqai_adrobotgun1,sqai_adrobotgun2,sqai_adrobotgun,0));}
	static int TopUp(){return int(Tier(SA_CLEAN,sqai_adtopup1,sqai_adtopup2,sqai_adtopup,0));} //more marines per 100 enemies at map start
	static double Mix(int k,double little,double mid,double lot){return Tier(k,little,mid,lot,1);}
	//explosives: rocket marine launcher shots in grenade mode (in 10), extra frags carried, frag throw chances (x)
	static double BoomRL(){return Tier(SA_BOOM,sqai_adboomrl1,sqai_adboomrl2,sqai_adboomrl,0);}
	static int BoomFrags(){return int(Tier(SA_BOOM,sqai_adboomfrags1,sqai_adboomfrags2,sqai_adboomfrags,0));}
	static double BoomUse(){return Tier(SA_BOOM,sqai_adboomuse1,sqai_adboomuse2,sqai_adboomuse,1);}
	//marine kind by weight: close range = more ZM66/Vulcanette, your robots or battle armour = more rocket/Thunder (+shotgun for armour), long range = more snipers
	static name Pick(double zm,double smg,double sg,double vu,double rk,double th,double sn=0,double saw=0,double bfg=0){ //saw/bfg: Chaingunner "any marine type" list only, not nudged
		double c=Mix(SA_CLOSE,sqai_adclosemix1,sqai_adclosemix2,sqai_adclosemix),h=max(Mix(SA_ROBOT,sqai_adrobotmix1,sqai_adrobotmix2,sqai_adrobotmix),Mix(SA_BATTLE,sqai_adarmourheavy1,sqai_adarmourheavy2,sqai_adarmourheavy));
		zm*=c;vu*=c;sg*=Mix(SA_BATTLE,sqai_adarmourmix1,sqai_adarmourmix2,sqai_adarmourmix);rk*=h;th*=h;sn*=Mix(SA_LONG,sqai_adlongsniper1,sqai_adlongsniper2,sqai_adlongsniper); //robots + armour don't stack
		if(zm+smg+sg+vu+rk+th+sn+saw+bfg<=0)return '';
		double x=frandom(0,zm+smg+sg+vu+rk+th+sn+saw+bfg);
		if(x<zm)return 'ZM66Marine';x-=zm;
		if(x<smg)return 'SMGMarine';x-=smg;
		if(x<sg)return 'ShotgunMarine';x-=sg;
		if(x<vu)return 'VulcanetteMarine';x-=vu;
		if(x<rk)return 'RocketMarine';x-=rk;
		if(x<th||sn+saw+bfg<=0)return 'ThunderMarine';x-=th;
		if(x<sn||saw+bfg<=0)return 'SniperMarine';x-=sn;
		if(x<saw||bfg<=0)return 'ChainsawMarine';
		return 'BFGMarine';
	}
}

class SquadAdaptHandler:EventHandler{
	SquadAdapt a;
	override void WorldLoaded(WorldEvent e){
		a=SquadAdapt.Get();
		if(e.IsSaveGame||e.IsReopen)return;
		a.Ensure();
		a.Reset(); //nothing counted yet on a new map; drops a restarted map's earlier try
	}
	override void WorldTick(){
		if(!a)return;
		if(level.maptime==1&&a.report.size()){ //console + log copy; the screen shows it via RenderOverlay
			Console.PrintfEx(PRINT_HIGH|PRINT_NONOTIFY,"\cdMarine counter-doctrine:");
			for(int i=0;i<a.report.size();i++)Console.PrintfEx(PRINT_HIGH|PRINT_NONOTIFY,"  %s",a.report[i]);
		}
		if(level.maptime%TICRATE)return;
		//every player counts the same on every machine (co-op runs one shared game): a second counts while anyone lives,
		//blurred if any living player is blurred and hunted, battle armour as the share of living players wearing it
		int alive=0,armoured=0;bool blur=false;
		double fight=0,camp=0;
		CampArrays();
		for(int i=0;i<MAXPLAYERS;i++){
			let pm=playeringame[i]?players[i].mo:null;
			if(!pm||pm.health<1)continue;
			alive++;
			a.lvmaxhp=max(a.lvmaxhp,pm.GetMaxHealth(true));
			let bs=HDBlurSphere(pm.FindInventory("HDBlurSphere"));
			if(!blur&&bs&&bs.intensity>0&&Hunted(pm))blur=true;
			if(pm.FindInventory("BattleArmourWorn"))armoured++;
			bool cp=Camping(pm,i); //keeps its spot memory current every second
			if(Fighting(pm,i)){fight++;if(cp)camp++;}
		}
		if(!alive)return;
		a.lvsecs++;
		a.lvtotal=max(a.lvtotal,level.total_monsters);
		if(blur)a.lv[SquadAdapt.SA_BLUR]++;
		a.lv[SquadAdapt.SA_BATTLE]+=armoured/double(alive);
		a.lvfight+=fight/double(alive);
		a.lv[SquadAdapt.SA_CAMP]+=camp/double(alive);
	}
	//camping, per player once a second: a fight second = an enemy after it (within 80 m) saw it or it fired in the last 5 s;
	//a camp second = one of those spent within sqai_camprad of one spot after its first sqai_campknow0 s there (the camping frags'
	//test, with their spot memory: a spot left stays while it is within sqai_campouter of it, then sqai_camplinger s)
	array<int> seenat,ancsince,oldsince,oldleft;array<double> ax,ay,az,ox,oy,oz;
	void CampArrays(){
		if(seenat.size()==MAXPLAYERS)return;
		seenat.clear();ancsince.clear();oldsince.clear();oldleft.clear();ax.clear();ay.clear();az.clear();ox.clear();oy.clear();oz.clear();
		for(int i=0;i<MAXPLAYERS;i++){seenat.push(0);ancsince.push(0);oldsince.push(0);oldleft.push(0);ax.push(0);ay.push(0);az.push(0);ox.push(0);oy.push(0);oz.push(0);}
	}
	bool Fighting(actor pm,int pn){
		let it=BlockThingsIterator.Create(pm,80*HDCONST_ONEMETRE);
		while(it.Next()){
			let m=it.thing;
			if(m&&m.bIsMonster&&!m.bFriendly&&m.health>0&&m.target==pm&&m.CheckSight(pm)){seenat[pn]=level.time;break;}
		}
		return seenat[pn]&&level.time-seenat[pn]<=TICRATE*5||SquadMoraleHandler.FiredAgo(pn)<=TICRATE*5;
	}
	bool Camping(actor pm,int pn){
		double m=HDCONST_ONEMETRE,r=sqai_camprad*m;
		vector3 p=pm.pos,a=(ax[pn],ay[pn],az[pn]),o=(ox[pn],oy[pn],oz[pn]);
		if(oldleft[pn]&&level.Vec3Diff(o,p).length()<=max(r,sqai_campouter*m))oldleft[pn]=level.time;
		if(!ancsince[pn]||level.Vec3Diff(a,p).length()>r){
			bool back=oldleft[pn]&&level.time-oldleft[pn]<=sqai_camplinger*TICRATE&&level.Vec3Diff(o,p).length()<=r;
			int asn=ancsince[pn];
			if(back){ax[pn]=o.x;ay[pn]=o.y;az[pn]=o.z;ancsince[pn]=oldsince[pn];}
			else{ax[pn]=p.x;ay[pn]=p.y;az[pn]=p.z;ancsince[pn]=level.time;}
			if(asn){ox[pn]=a.x;oy[pn]=a.y;oz[pn]=a.z;oldsince[pn]=asn;oldleft[pn]=level.time;}else oldleft[pn]=0;
		}
		return level.time-ancsince[pn]>=SquadLatComp.Campknow0(pm)*TICRATE;
	}
	//a living enemy within BLURNEAR m has you as its target (walls in between don't matter)
	static bool Hunted(actor pm){
		let it=BlockThingsIterator.Create(pm,SquadAdapt.BLURNEAR*HDCONST_ONEMETRE);
		while(it.next()){
			let m=it.thing;
			if(m&&m.bIsMonster&&!m.bFriendly&&m.health>0&&m.target==pm&&m.Distance3D(pm)<=SquadAdapt.BLURNEAR*HDCONST_ONEMETRE)return true;
		}
		return false;
	}
	//report on screen for the map's first 5 s, upper left, shrunk to fit the widest line
	override void RenderOverlay(RenderEvent e){
		if(!a||!a.report.size()||level.maptime>=TICRATE*5||automapactive)return;
		Font f=NewSmallFont;
		string head="\cdMarine counter-doctrine:";
		int w=f.StringWidth(head);
		for(int i=0;i<a.report.size();i++)w=max(w,f.StringWidth(a.report[i]));
		int sc=CleanXfac_1;
		while(sc>1&&(w+16)*sc>Screen.GetWidth())sc--;
		int x=8*sc,y=Screen.GetHeight()/6,lh=f.GetHeight()*sc;
		Screen.DrawText(f,Font.CR_UNTRANSLATED,x,y,head,DTA_ScaleX,sc,DTA_ScaleY,sc);
		for(int i=0;i<a.report.size();i++)Screen.DrawText(f,Font.CR_UNTRANSLATED,x,y+(i+1)*lh,a.report[i],DTA_ScaleX,sc,DTA_ScaleY,sc);
	}
	//rounds you fired, counted when they end (shooter known by then)
	override void WorldThingDestroyed(WorldEvent e){
		let b=HDBulletActor(e.Thing);
		if(!a||!b||!b.target||!b.target.player||b is "HDB_frag")return;
		if(b is "HDB_00"||b is "HDB_wad"){int at=level.maptime-b.GetAge();if(at==a.lvbuckat)return;a.lvbuckat=at;}
		a.lvshots++;
		if(b is "HDB_776")a.lv[SquadAdapt.SA_776]++;
	}
	override void WorldThingDamaged(WorldEvent e){
		let t=e.Thing,src=e.DamageSource,inf=e.Inflictor;
		if(!a||!t||e.Damage<1||t.health+e.Damage<=0)return; //corpse hits don't count
		if(t.player){ //all damage you take, any source
			int pn=t.PlayerNumber();
			if(pn<0)return;
			while(a.lvhurtp.size()<=pn)a.lvhurtp.push(0);
			a.lvhurtp[pn]+=e.Damage;
			a.lvhurt=max(a.lvhurt,a.lvhurtp[pn]);
			return;
		}
		if(!src)return;
		bool bot=(src is "DERPBot"||src is "HERPBot")&&src.bfriendly;
		if(!(src.player||bot)||!t.bISMONSTER||t.bFRIENDLY)return;
		if(t.health>0&&(e.DamageType=="bleedout"||e.DamageType=="invisiblebleedout"))return; //bleeding has no weapon: only the kill counts
		if(t.health<1)a.lvkills++;
		double d=min(e.Damage,100);
		a.lvdmg+=d;
		if(bot){a.lv[SquadAdapt.SA_ROBOT]+=d;return;}
		if(inf is "BeamSpot"||inf is "BeamSpotFlash"||inf is "LingeringThunder"
			||(!inf&&e.DamageType=='electrical'&&src.player.readyweapon is "ThunderBuster"))a.lv[SquadAdapt.SA_THUNDER]+=d;
		if(inf is "HDB_frag"&&!(inf is "HDB_fragBronto"))a.lv[SquadAdapt.SA_BOOM]+=d;
		else if(inf is "BeamSpot"||inf is "LingeringThunder"||(!inf&&(e.DamageType=='electrical'||e.DamageType=='Balefire')))a.lv[SquadAdapt.SA_BOOM]+=d; //Thunder Buster detonator mode: beam hit (no inflictor), spot blast, lingering zaps; scattershot (BeamSpotFlash) doesn't count
		if(inf is "HDB_00"||inf is "HDB_wad"||inf is "HDB_9"||inf is "HDB_355")a.lv[SquadAdapt.SA_CLOSE]+=d; //shotguns, SMG, pistol, revolver: distance alone would flag every Doom map
		else if(src.Distance3D(t)>=40*HDCONST_ONEMETRE||(inf is "HDB_776"&&src.player.readyweapon is "BossRifle"))a.lv[SquadAdapt.SA_LONG]+=d; //Boss rifle counts at any distance
	}
}
