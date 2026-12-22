// Thunder Buster scope zoom, with the same keys as the ZM66: hold Zoom + Firemode, then look up/down or press Fire/Altfire.
// Status slot 5 (unused by HD) holds 10x the scope's field of view in degrees; 0 = never set = HD's fixed 3.0.
extend class ThunderBuster{
	const SQZOOMSLOT=5;
	const SQZOOMMIN=16; //the ZM66's and Vulcanette's limits
	const SQZOOMMAX=70;
	clearscope int SquadZoom(){
		int z=weaponstatus[SQZOOMSLOT];
		return z?clamp(z,SQZOOMMIN,SQZOOMMAX):30;
	}
	//true while the zoom keys are held: the gun's other actions wait
	action bool SquadZoomKeys(){
		if(!PressingZoom()||!(player.cmd.buttons&BT_USER2))return false;
		invoker.weaponstatus[SQZOOMSLOT]=invoker.SquadZoom();
		A_ZoomAdjust(SQZOOMSLOT,SQZOOMMIN,SQZOOMMAX);
		return true;
	}
}
