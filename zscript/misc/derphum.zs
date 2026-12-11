// Every DERP not in idle mode whirs (sqai_derphum): HD's crawl noise at least every 4 tics,
// half the turret's pace. HD's own crawl noises reset the count (A_DerpCrawlSound hook).
extend class DERPBot{
	int squadhumtic;
	override void Tick(){
		super.Tick();
		if(
			!sqai_derphum
			||cmd==DERP_IDLE
			||health<1
			||isfrozen()
			||bdestroyed
		)return;
		if(++squadhumtic>=4)A_DerpCrawlSound();
	}
}
