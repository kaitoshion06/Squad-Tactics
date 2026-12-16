// Night vision under the HUD (sqai_nvscene): HD's "NiteVis" goggle shader runs on the whole screen, HUD and menus
// included. "SquadNiteVis" (GLDEFS from build.py) is the same nitevis.fp on the 3D view only; HD's shader calls go
// through here (hooks in pickup.zs, player.zs, pl_ticker.zs). Off = HD's own shader, unchanged.
class SquadNiteVis play{
	static string Name(string n){
		return (n=="NiteVis"&&sqai_nvscene)?"SquadNiteVis":n;
	}
	// Turning NiteVis on enables the chosen copy and switches the other off; off switches both off.
	static void Enable(string n,bool on){
		if(n!="NiteVis"){PPShader.SetEnabled(n,on);return;}
		PPShader.SetEnabled("NiteVis",on&&!sqai_nvscene);
		PPShader.SetEnabled("SquadNiteVis",on&&sqai_nvscene);
	}
}
