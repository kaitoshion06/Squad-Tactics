// Squad Tactics DERP kicks and DERP rush (mixed in by SquadQuickReact)
mixin class SquadDerp{
	//enemy DERP within 1.5 m and in sight: kick it (state squadkick). Alone: 1 in 2 kills it, flies 6-10 m.
	//Another kicking marine within 10 m: always kills it, and 1 in 2 passes it to the furthest one, who passes it to
	//the furthest from him (can be the first), who kicks it 6-10 m on.
	actor squadkickd; //DERP to kick (alive, or a passed wreck)
	int squadkickstep; //0 own kick, 1 first catch, 2 last catch
	actor squadkickfrom; //who passed it
	int squadkickat; //catch: level.time to start the wind-up
	//SquadRushHandler checks every 4 tics for marines within 1.5 m of each DERP: works from any state but these
	//in a state it finishes first: one of these, or the sniper's rifle reload (not in the list: its order and length are counted on)
	override bool SquadKickBusy(){return SquadBusyState();}
	bool SquadBusyState(){
		for(int i=0;i<SQUADNOKICK.size();i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return true;
		return InStateSequence(curstate,ResolveState("reloadboss"));
	}
	static const statelabel SQUADNOKICK[]={"reload","reloadmag","reloadgl","reloadrl","reloadrlloop","reloadsg","reloadsgloop","reloadsg2","reloadsgend","reloadssg","reloadzm66","reloadthunder","reloadbfg","chamber","chambersg","loadamag","pain","falldown","death","raise","ungib","squadkick","squadkickwait","squadshove","squadgrab","squadmshove","squadmshoveshot","squadshoveshot","squadnadekick","squadwild","squadwildf"};
	override void SquadDerpNear(actor d){
		if(squadselfish||health<1||d.health<1||SquadAI.DerpDry(d)||d.bfriendly==bfriendly||distance3d(d)>sqai_kickr*HDCONST_ONEMETRE||!checksight(d))return;
		if(SquadDerpShoot(d))return; //adaptation: bullets or explosives for this one, no kick
		if(SquadBusyState())return;
		squadkickd=d;squadkickstep=0;squadkickfrom=null;
		setstatelabel("squadkick");
	}
	override void SquadDerpCatch(actor d,int step,actor from,int at){
		squadkickd=d;squadkickstep=step;squadkickfrom=from;squadkickat=at;
		setstatelabel("squadkickwait");
	}
	//adaptation (your DERPs and HERPs): one roll per DERP, up to the menu's chances: explosives at it when it can
	//(marineherp.zs SquadHerpBoom), bullets instead of a kick
	actor squadderprolled,squadboomd;bool squadderpgun;int squadboomlook;
	override bool SquadDerpShoot(actor d){
		if(squadderprolled!=d){
			squadderprolled=d;
			squadderpgun=SquadAI.Roll(SquadAdapt.Tier(SquadAdapt.SA_ROBOT,sqai_adderpgun1,sqai_adderpgun2,sqai_adderpgun,0));
			if(SquadAI.Roll(SquadAdapt.Tier(SquadAdapt.SA_ROBOT,sqai_adderpboom1,sqai_adderpboom2,sqai_adderpboom,0)))squadboomd=d;
			if((squadderpgun||squadboomd==d)&&(!SquadFoe(target)||!checksight(target)))target=d; //nothing better in view: on the DERP
		}
		if(squadboomd&&(squadboomd.health<1||SquadAI.DerpDry(squadboomd)||squadboomd.bfriendly==bfriendly))squadboomd=null;
		return d.health>0&&!SquadAI.DerpDry(d)&&(squadderpgun||squadboomd==d);
	}
	//an enemy DERP in sight within 40 m, in front: roll for it (once a second, while your robots are being answered)
	void SquadDerpSpot(){
		if(squadboomd&&(squadboomd.health<1||SquadAI.DerpDry(squadboomd)||squadboomd.bfriendly==bfriendly))squadboomd=null;
		if(squadboomd||level.time<squadboomlook||SquadAdapt.S(SquadAdapt.SA_ROBOT)<=0)return;
		squadboomlook=level.time+TICRATE;
		let hh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!hh)return;
		for(int i=0;i<hh.derps.size();i++){
			let p=hh.derps[i];
			if(p&&p!=squadderprolled&&p.health>0&&!SquadAI.DerpDry(p)&&p.bfriendly!=bfriendly&&distance3d(p)<40*HDCONST_ONEMETRE&&abs(deltaangle(angle,AngleTo(p)))<=90&&checksight(p)){SquadDerpShoot(p);return;}
		}
	}
	//enemy DERPs are targets like you (SquadRushHandler calls these every tic, mid-burst too): every 0.5 s the nearest one in sight within sqai_dshoot m becomes the target when you are out
	//of its view or farther away; back on you when you are in view and closer, or the DERP is gone. Your crosshair on it = you first.
	//Crossfire (your crosshair on it and a DERP shooting it): decided the tic it starts, a sqai_xfcover roll + cover hidden from both that it
	//reaches within sqai_xfsecs of running (SquadRunTics' pace) = runs there on SquadTakeCover's run; otherwise it fights you
	actor squaddprev;int squaddlook,squadxfat;bool squadxfrun;
	//every tic your crosshair is on it (SquadRushHandler): back on you; with a DERP shooting it too, the crossfire decision right then (mid-burst too)
	override void SquadUnderFire(actor pl,actor dp){
		if(squadzerkend||squadraised||SquadZed()||health<1||squadderpgo)return;
		if(target!=pl&&(!target||SquadIsPlayer(target)||target is "DERPBot")){squaddprev=null;target=pl;lasttargetpos=pl.pos;}
		if(squadxfrun){ //run decided: attacks (HD's refire, back to aiming after pain) get cut short till it is there
			if(squadtc!=1){squadxfrun=false;return;}
			if(InStateSequence(curstate,ResolveState("see")))return;
			if(SquadBusyState())return;
			setstatelabel("see");
			return;
		}
		if(!dp)return;
		bool fresh=level.time-squadxfat>TICRATE;
		squadxfat=level.time;
		if(!fresh||squadselfish||squadwndstate||SquadLadBusy()||sqai_coverrange<=0||!SquadAI.Roll(sqai_xfcover))return; //wound care and ladder trips keep going
		if(!SquadFindCover(pl,max(speed*0.29,1.)*sqai_xfsecs*TICRATE,false,dp))return;
		squadtc=1;squadtcspot=squadcover;squadtchasvia=false;SquadFlStop();
		squadtcknew=level.time;squadtcpick=level.time+TICRATE;
		squadtcgive=level.time+int(sqai_xfsecs*TICRATE)+TICRATE; //+1 s: shots on the way
		squadtcforget=SquadCoverHold();
		squadxfrun=true;
		if(SquadBusyState())return; //reloads, pain, falls finish first
		setstatelabel("see"); //break off the burst: the run starts now
	}
	override void SquadDerpScan(){
		if(bfriendly||sqai_dshoot<=0)return; //allies: HD's own look handles enemy DERPs; 0 = off (HD's targeting)
		if(squadzerkend||squadraised||SquadZed()||health<1||squadderpgo||self is "BFGMarine")return;
		if(InStateSequence(curstate,ResolveState("spawn")))return; //asleep: HD's own look wakes it (a target set here would keep it from ever looking for you)
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!h)return;
		if(level.time<squaddlook)return;
		squaddlook=level.time+TICRATE/2;
		actor p=SquadIsPlayer(target)?target:squaddprev;
		if(p&&p.health<1)p=null;
		if(!p&&target is "DERPBot")p=SquadNearestPlayer(null,true); //on a DERP it didn't pick itself (HD's aggro, the DERP's hits): nearest player in view
		actor best=null;double bd=sqai_dshoot*HDCONST_ONEMETRE;
		for(int i=0;i<h.derps.size();i++){
			let d=h.derps[i];
			if(!d||d.health<1||SquadAI.DerpDry(d)||d.bfriendly==bfriendly)continue;
			double dd=distance3d(d);
			if(dd<bd&&SquadSees(d)){best=d;bd=dd;}
		}
		bool pseen=p&&SquadSees(p);
		double pd=p?distance3d(p):0;
		if(target is "DERPBot"){
			if(SquadAI.DerpDry(target)&&!best){target=p;if(p)lasttargetpos=p.pos;squaddprev=null;} //out of ammo: back on you (no one = HD's look finds someone)
			else if(pseen&&(!best||pd<bd)){target=p;lasttargetpos=p.pos;squaddprev=null;}
			else if(best&&best!=target){target=best;lasttargetpos=best.pos;}
		}else if(best&&(!target||target==p)&&(!pseen||bd<pd)){
			squaddprev=p;if(p)lastenemy=p; //HD's look falls back on you when the DERP is gone
			target=best;lasttargetpos=best.pos;
		}
	}
	bool SquadDerpFight(statelabel missilestate,int flags,double speedmult){ //the crossfire run, from the chase
		if(!squadxfrun)return false;
		if(squadtc==1&&SquadFoe(target)&&SquadTakeCover(null,flags,speedmult))return true; //no stops to shoot on the way
		squadxfrun=false; //there (or blocked): SquadTakeCover carries on as usual
		return false;
	}
	//picked by SquadRushHandler to run at a DERP that targets someone else: flat out until the 1.5 m kick check fires (10 s cap)
	actor squadderpgo;
	int squadderpgotil;
	override actor SquadDerpRushing(){return squadderpgo;}
	override void SquadDerpRush(actor d){
		squadpingo=0; //sent at something else: no longer the pin rush (SquadHeardNade sets it after this)
		squadderpgo=d;squadderpgotil=level.time+int(sqai_derprushtime*TICRATE);
		if(squadholdtil>0)squadholdtil=-1;
		if(!target||target.health<1)target=d; //idle: HD's chase drops a targetless mob back to spawn
		if(SquadBusyState())return; //reloads etc. finish first
		setstatelabel("see"); //wake / break off an attack now
	}
	bool SquadDerpRunAt(int flags,double speedmult){
		let d=squadderpgo;
		if(!d)return false;
		if(squadfleefrag){squadderpgo=null;return false;} //a live frag near it: the frag flee comes first (SquadFragFleeRun)
		if(d.health<1||SquadAI.DerpDry(d)||!SquadRushee(d)&&SquadCrushHandler.Under(d)||level.time>=squadderpgotil||health<1||(SquadRushee(d)&&distance3d(d)<=2*HDCONST_ONEMETRE)){squadderpgo=null;return false;} //player rush: done at 2 m
		if(SquadExecuting()&&d==target)SquadExecPush(distance3d(d));
		double sm=(self is "VulcanetteMarine"&&!(d is "HDFragGrenade"||d is "HDFragGrenadeRoller"))?1.:1.7; //max allowed: HD's hurry (shotgun roam2 asks 0.6); Vulcanette marines sprint only for a frag (throw-back, kick, kamikaze)
		vector2 to=level.Vec2Diff(pos.xy,d.pos.xy);
		double l=max(to.length(),1.);
		to/=l;
		double e=min(l,radius+8),hs=max(1,speed*sm*0.085);
		bool straight=CheckMove(pos.xy+to)&&CheckMove(pos.xy+to*e);
		for(double k=hs;straight&&k<e;k+=hs)straight=CheckMove(pos.xy+to*k); //every half step: a corner can sit between two free spots
		movepos.xy=d.pos.xy;
		actor tg=target;vector3 lp=lasttargetpos;
		target=d; //HD's path check only lets a mob push into its target: else the DERP itself blocks wide marines at about 2.4 m
		super.A_HDChase("squadnomelee",null,flags|CHF_DONTCHANGEMOVEPOS|(straight?CHF_DONTMOVE:0),sm);
		if(tg&&tg!=d){target=tg;lasttargetpos=lp;}
		if(straight){ //clear line: straight at it (HD's walk zig-zags at a target in view); blocked = HD's walk steers round
			vel.xy=to*min(vel.xy.length()+speed*sm*0.16,speed*sm*0.17); //HD's own push per chase call, capped at its measured run (4.6 units/tic at speed 16, 1.7x)
			A_FaceMovementDirection(0,20,20);
		}
		squadwndknown=lasttargetpos;
		return true;
	}
	//furthest kicking marine on its side within 10 m and in sight (the kick state comes with this mixin)
	actor SquadKickMate(){
		actor best=null;double bd=0;
		let it=BlockThingsIterator.Create(self,sqai_passr*HDCONST_ONEMETRE);
		while(it.Next()){
			let a=it.thing;
			if(a==self||a.health<1||a.bfriendly!=bfriendly||!a.FindState("squadkick")||(a is "HDMobBase"&&HDMobBase(a).squadselfish))continue;
			let hm=HDMobBase(a);if(!hm||hm.SquadKickBusy())continue; //down, in pain or reloading
			double dd=distance3d(a);
			if(dd>sqai_passr*HDCONST_ONEMETRE||dd<=bd||!checksight(a))continue;
			best=a;bd=dd;
		}
		return best;
	}
	void SquadKickIt(){
		let d=squadkickd;int step=squadkickstep;let from=squadkickfrom;
		squadkickd=null;squadkickstep=0;squadkickfrom=null;
		if(d==squadderpgo)squadderpgo=null; //got there: the handler picks again if it still targets someone
		if(!d||(!step&&d.health<1)||distance3d(d)>sqai_kickr*HDCONST_ONEMETRE+HDCONST_ONEMETRE*(step?1.5:0.5)){ //it crawled off during the wind-up, or the pass bounced past (catches get 1 m more)
			A_StartSound("misc/fwoosh",CHAN_WEAPON,CHANF_OVERLAP,0.3);
			return;
		}
		A_StartSound("weapons/smack",CHAN_WEAPON,CHANF_OVERLAP);
		if(pos.z<=floorz+1||bonmobj)vel=(0,0,sqrt(2*max(GetGravity(),0.01)*HDCONST_ONEMETRE*0.5)); //hop half a metre in place as the DERP flies (v = sqrt(2 g h))
		actor to=step<2?SquadKickMate():null;
		if(!step){
			if((to||SquadAI.Roll(sqai_kickkill))&&d.health>0)d.DamageMobj(self,self,d.health+1,"bashing",DMG_FORCED|DMG_NO_FACTOR|DMG_NO_ARMOR);
			if(to&&!SquadAI.Roll(sqai_kickpass))to=null; //1 in 2: no passing, just the kick
		}
		double g=max(d.GetGravity(),0.01);
		if(to){ //pass: lands half a metre short of the catcher, who winds up to meet it
			vector2 dir=to.pos.xy-d.pos.xy;
			double len=max(dir.length()-HDCONST_ONEMETRE*0.5,HDCONST_ONEMETRE);
			dir=dir.unit();
			double v=sqrt(len*g/sin(60));
			d.vel=(dir*v*cos(30),v*sin(30));
			HDMobBase(to).SquadDerpCatch(d,step+1,self,level.time+int(v/g)-6); //flight time = 2 v sin30 / g, wind-up 6 tics
			return;
		}
		SquadKickFly.Away(d,from?from:actor(self)); //own kick away from the kicker, last catch onward from the passer
	}
	states{
	squadkickwait: //catching a passed DERP: watch it come, wind up 6 tics before it lands
		#### A 1{
			A_Face(squadkickd,30,30);
			if(!squadkickd||level.time>=squadkickat)setstatelabel("squadkick");
		}
		loop;
	squadkick: //HD's own kick frames (mob.zs meleekick)
		#### B 3 A_Face(squadkickd,30,30);
		#### C 3 A_Face(squadkickd,30,30);
		#### A 6 SquadKickIt();
		#### A 0 setstatelabel("see");
	}
}
//kick away 6-10 m from 'from' (SquadDerp kicks, chainsaw marine): 30 degree arc that lands 6-10 m out (flight = v^2 sin60 / g),
//FLY of it in the air, the rest slides
class SquadKickFly play{
	const FLY=0.77; //measured: landing slide adds about 30% (1.0 gave 8-13 m)
	static void Away(actor d,actor from){
		vector2 dir=d.pos.xy-from.pos.xy;
		dir=dir==(0,0)?Actor.AngleToVector(from.angle):dir.unit();
		double g=max(d.GetGravity(),0.01);
		double v=sqrt(frandom(sqai_kickdist0,sqai_kickdist1)*HDCONST_ONEMETRE*FLY*g/sin(60));
		d.vel=(dir*v*cos(30),v*sin(30));
	}
}
