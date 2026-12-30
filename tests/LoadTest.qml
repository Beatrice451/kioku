import QtQuick

// Attached only to --demo with MEGURI_PAGE=loadtest. This exercises the real
// Rust worker with a large TSV and keeps a GUI heartbeat while it runs.
Item {
    property int ticks: 0
    property int phase: 0
    property double started: 0
    Component.onCompleted: {
        started=Date.now()
        jobs.run({op:"import",id:1,path:db.dataRoot+"/large.tsv"},"Importing")
    }
    Timer {
        interval:16;repeat:true;running:true
        onTriggered:{
            if(phase===0){
                if(jobs.busy){ticks++;return}
                if(jobs.titleText!=="Import complete")throw Error(jobs.details)
                console.log("Import took",Date.now()-started,"ms. Active GUI ticks",ticks)
                if(ticks<1)throw Error("GUI stalled")
                jobs.close()
                navigate(1)
                search.text="fixture"
                phase=1
            }else if(!loading&&phase===1){
                if(db.matches!==10000||db.cards.length!==40)throw Error("First page")
                offset=9960;refresh();phase=2
            }else if(!loading&&phase===2){
                if(db.cards[39].front!=="Fixture 10000")throw Error("Last page")
                navigate(0)
                phase=3
            }else if(!loading&&phase===3){
                if(db.total!==10020||db.cards.length)throw Error("Home snapshot")
                console.log("MEGURI_LOAD_OK");phase=4;Qt.quit()
            }
        }
    }
}
