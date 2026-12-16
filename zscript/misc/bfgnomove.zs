// BFG ball ignores a player's movement (sqai_bfgnomove): ball, tail and gun sparks.
// Marines and a dropped BFG firing by itself keep HD's behaviour.
extend class BFG9k{
	static bool SquadBfgNoMove(actor shooter){
		return sqai_bfgnomove&&shooter&&shooter.player;
	}
	static vector3 SquadBfgMove(actor shooter){
		return SquadBfgNoMove(shooter)?(0,0,0):shooter.vel;
	}
}
