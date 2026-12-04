//Squad Tactics: encumbrance resists knockback. Full push up to 600 bulk, then less, down to sqai_pushkept in 10 of it at 1500 bulk and over.
//Every push on the player goes through Mult: engine damage knockback (melee, projectiles) below, HD's blast push, armour/shield bullet push, SquadShove.
class SquadPushResist play{
	const START=600.; //bulk where resistance begins
	const FULL=1500.; //bulk where it tops out
	static double Mult(actor a){
		let p=HDPlayerPawn(a);
		if(!p)return 1.;
		return 1.-(1.-clamp(sqai_pushkept,0.,10.)/10.)*clamp((p.enc-START)/(FULL-START),0.,1.);
	}
}

extend class HDPlayerPawn{
	override void ApplyKickback(Actor inflictor,Actor source,int damage,double angle,Name mod,int flags){
		vector3 v=vel;
		super.ApplyKickback(inflictor,source,damage,angle,mod,flags);
		vel=v+(vel-v)*SquadPushResist.Mult(self);
	}
}
