// Squad Tactics marines vs player HERPs (mixed in by SquadQuickReact)
mixin class SquadHerp{
	//Player HERPs: a marine that knows where one is (saw it, or heard it: HD's HERP shots alert monsters to the HERP itself)
	//blows it up first with whatever explosive it has; one that heard it keeps out of its view (hides if seen, won't step into it).
	HERPBot squadherp; //known player HERP
	bool squadherpheard;
	int squadherplook; //next sight check (level.time)
	int squadherpnext; //next explosive try (level.time)
	int squadherpat; //explosive wind-up due (level.time), 0 = none
	int squadherpkind; //1 frag, 2 grenade launcher/rocket, 3 detonator
	actor squadherpprev; //target before aiming at the HERP, given back after the shot
	vector3 squadherpprevpos;
	int squadherpcovert; //next cover pick while seen by the HERP (level.time)
	vector2 squadherplastpos;int squadherplastat; //progress check on the straight run
	int squadherpwalktil; //straight run made no progress: HD's walk till then (level.time)
	int squadherpfleeat; //started running from the HERP's view (level.time), 0 = not running
	bool squadherpgaveup; //gave up running (3.25 s unhit / 5 s): HD's AI till it is out of the HERP's view
	//the HERP's scan: 4096 units, its sweep of 35 degrees each side of where it was set down (+5 for the body), line clear
	//pt = this marine's eye spot (feet + 0.85 height)
	bool SquadHerpSees(HERPBot h,vector3 pt){
		vector3 eye=h.pos+(0,0,9.5); //HD's scan lines start 9.5 up
		vector3 dd=level.Vec3Diff(eye,pt);
		if(dd.length()>4096||abs(deltaangle(h.startangle,VectorAngle(dd.x,dd.y)))>40)return false;
		if(h.target!=self){ //not locked on it: its 4 scan lines run pitch -1 to +2 off its home pitch (+1 spare each way, and its current aim), the body must cross them
			double d=dd.xy.length(),feet=pt.z-height*0.85;
			if(feet>eye.z-d*tan(min(h.pitch,h.startpitch)-2)||pt.z+height*0.15<eye.z-d*tan(max(h.pitch,h.startpitch)+3))return false;
		}
		return SquadPointSeen(eye,pt,h);
	}
	void SquadHerpLearn(){
		if(!sqai_herp){if(squadherp)squadherpat=0;squadherp=null;squadherpheard=false;return;} //a wind-up for a DERP goes on
		if(squadherp&&(squadherp.health<1||squadherp.bfriendly==bfriendly)){squadherp=null;squadherpheard=false;squadherpat=0;}
		//heard: HD's HERP alert (AMF_TARGETEMITTER) marks the HERP as the sound
		let h=HERPBot(lastheard);
		if(!h)h=HERPBot(SquadRushHandler.SoundMark(cursector));
		if(!h)h=HERPBot(target);
		if(h&&h.bfriendly!=bfriendly&&h.health>0){squadherp=h;squadherpheard=true;return;}
		if(squadherp||level.time<squadherplook)return;
		squadherplook=level.time+8;
		//seen: within 40 m, in front (180 degrees), line clear
		let hh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!hh)return;
		for(int i=0;i<hh.herps.size();i++){
			let p=hh.herps[i];
			if(
				p&&p.bfriendly!=bfriendly&&p.health>0
				&&distance3d(p)<sqai_herpsee*HDCONST_ONEMETRE*SquadAdapt.X(SquadAdapt.SA_ROBOT,sqai_adherpsee1,sqai_adherpsee2,sqai_adherpsee)
				&&abs(deltaangle(angle,AngleTo(p)))<=90
				&&SquadSees(p)
			){squadherp=p;return;}
		}
	}
	//explosive at the HERP: grenade launcher/rocket or detonator (needs a clear line), else a lobbed frag (arc over cover is fine)
	bool SquadHerpBoom(){
		if(squadherpprev){ //shot done: back on the player
			if(squadherpprev.health>0){target=squadherpprev;lasttargetpos=squadherpprevpos;}
			squadherpprev=null;
		}
		if(squadraised)return false;
		SquadHerpLearn();
		SquadDerpSpot();
		actor h=squadherp;
		if(!h)h=squadboomd; //no HERP: an enemy DERP picked for explosives (marinederp.zs)
		if(!h){squadherpat=0;return false;}
		let op=HDOperator(self);
		let tm=ThunderMarine(self);
		double m=HDCONST_ONEMETRE;
		double d=level.Vec2Diff(pos.xy,h.pos.xy).length();
		if(squadherpat){
			if(level.time>squadherpat+10){squadherpat=0;return false;} //interrupted (pain etc.): dropped
			if(level.time<squadherpat){ //wind-up: gun up, turn to it
				frame=4;
				angle+=clamp(deltaangle(angle,VectorAngle(h.pos.x-pos.x,h.pos.y-pos.y)),-20,20);
				return true;
			}
			squadherpat=0;
			squadherpnext=level.time+int(SquadAI.Secs(sqai_herpretry0,sqai_herpretry1)*SquadAdapt.X(SquadAdapt.SA_ROBOT,sqai_adherpretry1,sqai_adherpretry2,sqai_adherpretry)); //3-5 s before another try at it
			if(squadherpkind==1){if(!SquadBlastTeam(h.pos,sqai_herpfrag*m))SquadThrowFrag(h.pos,true);return false;}
			squadherpprev=target;squadherpprevpos=lasttargetpos;
			target=h;
			lasttargetpos=h.pos;
			lasttargetdist=distance3d(h);
			angle=VectorAngle(h.pos.x-pos.x,h.pos.y-pos.y);
			if(squadherpkind==3){
				op.wep=abs(op.wep);
				tm.tbscatter=false;
				tm.SquadAimFloor(0);
				setstatelabel("shootthunder");
			}else{
				if(abs(op.wep)==HDOperator.HDMW_ROCKET)op.wep=HDOperator.HDMW_ROCKET; //launcher up, not the pistol
				setstatelabel("shootgl");
			}
			return true;
		}
		if(level.time<squadherpnext)return false;
		squadherpnext=level.time+TICRATE; //checked once a second
		bool sees=checksight(h);
		squadherpkind=0;
		if(sees&&d>=12*m&&tm&&op.gunloaded>0&&!tm.tbpistol)squadherpkind=3; //detonator needs 12 m
		else if(sees&&d>=8*m&&op&&!tm&&(abs(op.wep)==HDOperator.HDMW_ROCKET?op.gunloaded>0:op.glloaded))squadherpkind=2;
		else if(d>=8*m&&d<=30*m&&SquadHas("HDFragGrenadeAmmo")>0&&SquadArcClear(h.pos)){
			squadherpkind=1;
			A_Vocalize(seesound);
			A_StartSound("weapons/pocket",CHAN_WEAPON);
		}
		if(!squadherpkind)return false;
		squadherpat=level.time+(squadherpkind==1?30:random(15,25));
		if(squadholdtil>0)squadholdtil=-1;
		return true;
	}
	//heard a HERP: seen by it = run for a spot out of its view; else no step into it (call after HD's chase moved it)
	bool SquadHerpHide(int flags,double speedmult){
		if(squadraised)return false;
		SquadHerpLearn();
		let h=squadherp;
		if(!h||!squadherpheard||!SquadHerpSees(h,pos+(0,0,height*0.85))){squadherpfleeat=0;squadherpgaveup=false;return false;}
		if(squadherpgaveup)return false;
		if(!squadherpfleeat)squadherpfleeat=level.time;
		int t=level.time-squadherpfleeat;
		if(t>=sqai_herpgiveup*TICRATE||(t>=sqai_herpunhit*TICRATE&&!SquadHerpHitSince(squadherpfleeat))){ //fail-safes: 3.25 s and the HERP never hit it, or 5 s regardless
			squadherpgaveup=true;squadcovert=0;squadhascover=false;
			return false;
		}
		if(level.time>=squadherpcovert){squadherpcovert=level.time+TICRATE;SquadFindCover(h);}
		vector2 spot=squadcover;
		if(!squadhascover){ //nowhere hidden close by: sideways out of its cone (the near side), no stopping to shoot
			double off=deltaangle(h.startangle,VectorAngle(pos.x-h.pos.x,pos.y-h.pos.y));
			spot=pos.xy+AngleToVector(h.startangle+(off<0?-90:90),10*HDCONST_ONEMETRE);
			squadcover=spot;
		}
		if(level.time-squadherplastat>=8){ //straight run gained under 4 units in 8 tics: stuck on something, walk instead for 1 s
			if(level.time-squadherplastat<12&&level.time>=squadherpwalktil&&level.Vec2Diff(squadherplastpos,pos.xy).length()<4)squadherpwalktil=level.time+TICRATE;
			squadherplastpos=pos.xy;squadherplastat=level.time;
		}
		if(!squadhascover||level.time<squadherpwalktil||!SquadRunTo(flags,speedmult)){ //straight run blocked: HD's own walk there (steers round things), no stopping to shoot
			movepos.xy=spot;
			super.A_HDChase("squadnomelee",null,flags|CHF_DONTCHANGEMOVEPOS,speedmult*1.7);
			squadwndknown=lasttargetpos;
		}
		return true;
	}
	bool SquadHerpHitSince(int t){
		let hh=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!hh)return false;
		int i=hh.herphit.find(self);
		return i<hh.herphit.size()&&hh.herphitat[i]>=t;
	}
	void SquadHerpStep(){
		let h=squadherp;
		if(!h||!squadherpheard||squadraised||vel.xy==(0,0))return;
		vector3 next=pos+(vel.xy*8,height*0.85);
		if(SquadHerpSees(h,next)&&!SquadHerpSees(h,pos+(0,0,height*0.85)))vel.xy=(0,0);
	}
}
