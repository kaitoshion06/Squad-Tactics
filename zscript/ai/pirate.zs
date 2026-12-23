// Ninja Pirate stalking (sqai_piratestalk): cloaked and hunting a player, it walks round to 6.5-9 m behind the player's back, never nearer than 6 m on the
// way, and waits there up to sqai_piratewait s until the player is busy. Alone with the player it attacks at once. Looked at from close by, or hit, it
// attacks straight away. The plan itself is SquadImpPlan PI_STALK (imps.zs). Running away when hurt goes first (build.py PIRATE).
extend class NinjaPirate{
	int squadstno;
	bool SquadStalks(){return SquadImpPlan.Of(self)==SquadImpPlan.PI_STALK;} //HD's cloaked chase: no walking and no uncloaking of its own
	string SquadBusy(Actor foe){ //a good moment to strike, "" = none
		let p=foe.player;
		if(p){
			if(p.cmd.buttons&BT_RELOAD)return "you reload";
			if(p.cmd.buttons&(BT_ATTACK|BT_ALTATTACK))return "you shoot";
		}
		if(level.time%7)return "";
		bool any=false;let it=ThinkerIterator.Create("HDMobBase");HDMobBase m;
		while(m=HDMobBase(it.Next())){
			if(m==self||m.target!=foe||m.health<1||!m.bismonster||m.bfriendly||m.bdormant||m is "HDBarrel"||m.Distance3D(foe)>30*HDCONST_ONEMETRE)continue;
			any=true;
			if(SquadLooksAt(foe,m,25)&&foe.CheckSight(m))return "you face another enemy";
		}
		return any?"":"you are alone";
	}
	override void Tick(){
		super.Tick();
		if(!self||!sqai_piratestalk||!cloaked||squadpainp||health<1||bfriendly||bdormant||isFrozen()||bfrightened||level.time<squadstno)return;
		if(!SquadImpHunts()||!SquadImpUp()||!InStateSequence(curstate,FindState("seecloaked"))||Distance2D(target)<7*HDCONST_ONEMETRE)return;
		squadstno=level.time+TICRATE*3;
		int others=0;let it=ThinkerIterator.Create("NinjaPirate");NinjaPirate n; //only so many round one player at a time, counted till they bite or give up
		while(n=NinjaPirate(it.Next()))if(n!=self&&n.health>0&&n.SquadStalks()&&n.squadpainp.foe==target)others++;
		if(others>=sqai_piratestalkn){squadstno=level.time+TICRATE;SquadAILog.Every(self,"stalkfull",15,String.Format("stalks: not now, %d already at it, comes as usual",others));return;}
		let p=SquadImpPlan.Go(self,target,SquadImpPlan.PI_STALK,25,5);
		if(!p.StalkSpot()){p.Finish("");SquadAILog.Every(self,"nostalk",15,"stalks: no way round behind you, comes as usual");return;}
		p.ph=1;p.seen=target.pos;p.nextat=level.time+TICRATE;
		SquadAILog.Mob(self,String.Format("stalks: goes round behind you, %.1f m from you",Distance2D(target)/HDCONST_ONEMETRE));
	}
}
