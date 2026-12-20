// Latency help for HD's own monsters (every HDMobBase that is not one of the Squad Tactics marines):
// when a monster's target changes to a player, it gets the same extra reaction time the shortest
// first-sight marine reaction gets for that player (the Sight0 latency-help delta).
// HD's own reactiontime is a count of A_HDChase calls: once that native count is nearly ready
// (under 2, as HD's melee gate needs) the extra wait runs as a level.time deadline, checked at the
// two attack gates in mob_ai.zs (melee and CanDoMissile). The extra is added to the native count,
// not a floor on the whole first-sight delay.
extend class HDMobBase{
	actor squadlatmobtarget;
	int squadlatmobuntil;
	int squadlatmobextra;
	bool squadlatmobarmed;
	int SquadLatMobExtraTics(){
		if(!target||!target.player||SquadLadder.IsMarine(self))return 0;
		return int(round((SquadLatComp.Sight0(target)-sqai_sight0)*TICRATE));
	}
	// called from A_HDChase every time: a changed target readies the wait for that player
	void SquadLatMobSync(){
		if(target==squadlatmobtarget)return;
		squadlatmobtarget=target;
		squadlatmobuntil=0;
		squadlatmobarmed=false;
		squadlatmobextra=SquadLatMobExtraTics();
	}
	// start the wait once HD's own reaction time is almost run out
	void SquadLatMobArm(){
		if(squadlatmobarmed||squadlatmobextra<=0)return;
		if(reactiontime>1)return;
		squadlatmobuntil=level.time+squadlatmobextra;
		squadlatmobarmed=true;
	}
	bool SquadLatMobHeld(){return squadlatmobarmed&&squadlatmobuntil>level.time;}
}
