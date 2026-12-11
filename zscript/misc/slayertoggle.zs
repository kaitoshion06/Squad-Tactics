// Slayer double-barrel mode as a toggle (sqai_slayertoggle): tapping firemode flips it, and it stays
// set through reloads, gun swaps and saves. Firemode+reload still loads the side saddle and leaves the
// mode as it was. Off = HD's hold-to-double.
extend class Slayer{
	bool sqDbl,sqDblWas,sqFmHeld;
	// called from the ready state instead of HD's firemode check; true = go load the side saddle
	bool SquadSlayerMode(bool fm,bool rl){
		if(fm&&!sqFmHeld){sqDblWas=sqDbl;sqDbl=!sqDbl;}
		sqFmHeld=fm;
		if(fm&&rl&&weaponstatus[SHOTS_SIDESADDLE]<12){
			sqDbl=sqDblWas;
			weaponstatus[0]&=~SLAYF_DOUBLE;
			return true;
		}
		if(sqDbl)weaponstatus[0]|=SLAYF_DOUBLE;
		else weaponstatus[0]&=~SLAYF_DOUBLE;
		return false;
	}
}
