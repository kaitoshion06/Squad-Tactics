// Night vision under the HUD (sqai_nvscene): HD's "NiteVis" goggle shader runs on the whole screen, HUD and menus
// included. "SquadNiteVis" (GLDEFS from build.py) is the same nitevis.fp on the 3D view only; HD's shader calls go
// through here (hooks in pickup.zs, player.zs, pl_ticker.zs). Off = HD's own shader, unchanged.
class SquadNiteVis play{
	// per-player setting, the viewer's own value (screen shaders only, nothing in the game reads it)
	static bool Mine(){
		let c=CVar.GetCVar('sqai_nvscene',players[consoleplayer]);
		return c&&c.GetBool();
	}
	static string Name(string n){
		return (n=="NiteVis"&&Mine())?"SquadNiteVis":n;
	}
	// Turning NiteVis on enables the chosen copy and switches the other off; off switches both off.
	static void Enable(string n,bool on){
		if(n!="NiteVis"){PPShader.SetEnabled(n,on);return;}
		bool m=Mine();
		PPShader.SetEnabled("NiteVis",on&&!m);
		PPShader.SetEnabled("SquadNiteVis",on&&m);
	}
}
