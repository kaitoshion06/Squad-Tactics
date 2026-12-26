//ZM66/SMG marine: after the player dies, sqai_teabag in 10 walk over to the body (a real route when walls are between) and crouch
//up and down on it (SQTB A: crouched, gun held, not firing). Pain, a shot or any other state ends it for that death.
mixin class SquadTeabag{
	int squadtbph,squadtbat,squadtbn,squadtbstuck;actor squadtbbody;SpriteID squadtbspr;double squadtblastd; //0 none, 1 waiting, 2 walking, 3 bagging, 4 done for this body
	override void Tick(){
		super.Tick();
		if(isfrozen()||health<1||bfriendly)return;
		if(squadtbph>=2&&!InStateSequence(curstate,ResolveState("squadteabag"))){squadtbph=4;SquadRwEnd(SRW_TBAG);} //something else took over
		if(squadtbph==4&&(!squadtbbody||squadtbbody.health>0||!squadtbbody.player)){squadtbph=0;squadtbbody=null;} //body gone or back up
		if(!squadtbph){
			for(int i=0;i<MAXPLAYERS;i++){
				let pm=playeringame[i]?players[i].mo:null;
				if(!pm||pm.health>0||distance2d(pm)>40*HDCONST_ONEMETRE)continue;
				squadtbbody=pm;
				squadtbph=SquadAI.Roll(CVar.FindCVar("sqai_teabag").GetFloat())?1:4;
				squadtbat=level.time+random(TICRATE,TICRATE*3);
				break;
			}
		}
		if(squadtbph==1&&level.time>=squadtbat){
			if(squadtbbody&&target&&target!=squadtbbody&&target.health>0&&SquadFoe(target)&&(targetinsight||level.time-squadsrclue<TICRATE*10)){squadtbat=level.time+TICRATE;return;} //co-op: the fight with a living player comes first
			if(!squadtbbody||SquadCrushSpot(squadtbbody.pos.xy)||SquadIsDown(self)||InStateSequence(curstate,ResolveState("pain"))){squadtbph=4;return;}
			squadtbspr=sprite;squadtbph=2;squadtbstuck=0;squadtblastd=0;target=null;
			if(SquadRwPlan(squadtbbody.pos.xy))SquadRwGo(SRW_TBAG,squadrwto,1);
			SetStateLabel("squadteabag");
		}
	}
	void A_SquadTeabag(){
		let b=squadtbbody;
		if(!b){squadtbph=4;SetStateLabel("see");return;}
		if(squadtbph==2){
			double d=distance2d(b);
			if(d<=radius+4){squadtbph=3;squadtbn=10;squadtbat=level.time;SquadRwEnd(SRW_TBAG);vel.xy=(0,0);return;}
			sprite=squadtbspr;frame=(level.time/6)%4;
			int r=SquadRwStep(SRW_TBAG,b.pos.xy,1);
			if(r==1)return; //the route walker moves it
			if(r==-1){squadtbph=4;SetStateLabel("see");return;}
			if(r==2)SquadRwEnd(SRW_TBAG);
			angle=AngleTo(b);
			double st=min(speed*0.35,d-radius);
			if(!TryMove(pos.xy+AngleToVector(angle,st),false))squadtbstuck++;
			if(level.time%TICRATE==0){if(squadtblastd>0&&d>squadtblastd-HDCONST_ONEMETRE*0.3)squadtbstuck+=TICRATE;squadtblastd=d;}
			if(squadtbstuck>TICRATE*3){ //stuck: one route try, else gives up
				squadtbstuck=0;
				if(!SquadRwOf(SRW_TBAG)&&SquadRwPlan(b.pos.xy))SquadRwGo(SRW_TBAG,squadrwto,1);
				else{squadtbph=4;SetStateLabel("see");}
			}
			return;
		}
		//bagging: 8 tics down, 8 up
		vel.xy=(0,0);
		if(level.time>=squadtbat){
			if(squadtbn--<=0){squadtbph=4;sprite=squadtbspr;SetStateLabel("see");return;}
			squadtbat=level.time+(squadtbn&1?random(6,9):random(7,12));
		}
		if(squadtbn&1){sprite=GetSpriteIndex("SQTB");frame=0;}else{sprite=squadtbspr;frame=4;}
	}
	states{
	squadteabag:
		#### # 1 A_SquadTeabag();
		loop;
	}
}
