// Lost Souls hanging on a player hold on like Babuins (sqai_skullgrip): weapon forced down, off by mashing Use, a roll or a wall (babuin.zs has all of
// that; own settings sqai_skull*). Included by HD's own Lost Soul file, which only loads with the Doom games: nothing else may name FlyingSkull. Off = HD's own.
extend class FlyingSkull{
	actor squadoff;int squadofft; //who it was just thrown off, when: they don't block each other on the way out
	override actor SquadGrip(){
		if(!sqai_skullgrip||health<1||!latched||!InStateSequence(curstate,FindState("latched")))return null;
		return latched;
	}
	override bool SquadGripSkull(){return true;}
	override void SquadGripEnd(){squadoff=latched;squadofft=level.time;latched=null;}
	bool SquadSkullPass(actor o){return o&&o==squadoff&&level.time-squadofft<10;}
	bool SquadSkullSlips(vector2 q){ //every tic it hangs on; q: its place on the victim now. True = it lets go
		let p=HDPlayerPawn(SquadGrip());
		bool pl=p&&p.player&&!p.player.bot&&p.player.mo==p;
		if(pl){p.squadskullt=level.time;SquadGripStamp();}
		if(!pl||!sqai_skullmash)return absangle(latched.angle,latchedlastangle)>30||!trymove(q,true);
		SetZ(clamp(pos.z,floorz,max(floorz,ceilingz-height))); //a crouch doesn't push it into the floor
		if((q-pos.xy).length()>100||!level.IsPointInLevel((q,pos.z))||!SquadCheckWalls(q)){ //teleport or squeezed against a wall
			squadoff=latched;squadofft=level.time;
			vel=(AngleToVector(AngleTo(latched),5),3); //HD turns this round to about straight away
			return true;
		}
		vel=(0,0,0);
		SetOrigin((q,pos.z),true);
		return false;
	}
}
