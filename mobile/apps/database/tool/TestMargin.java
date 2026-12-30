package app.database.vault;

/** Run with assertions enabled. The contents here are generated test data. */
public class TestMargin {
    static String band(String label, int y){
        return "q\n0 0 600 840 re W n\n1 0 0 1 0 0 cm\nBT /F 10 Tf ET\n"+
               "0 0 .3 rg 0 "+y+" 600 22 re f* 1 1 1 rg\n"+
               "BT 1 0 0 1 209 "+(y+7)+" Tm ("+label+") Tj T* ET Q";
    }
    public static void main(String[] args){
        String stamp="q .82 g BT /F1 48 Tf 1 0 0 1 200 420 Tm [(DRA) -12 (FT)] TJ ET Q";
        assert TextStamp.matches(stamp,false);
        assert TextStamp.matches(stamp.replace(".82 g","/GS1 gs"),true);
        assert TextStamp.matches(stamp.replace("[(DRA) -12 (FT)] TJ","<53414D504C45> Tj"),false);
        for(String keep:new String[]{stamp.replace(".82 g","0 g"),stamp.replace("48 Tf","12 Tf"),
                stamp.replace("DRA","Chapter "),stamp.replace("ET Q","(body) Tj ET Q"),
                stamp.replace("ET Q","ET /Art Do Q"),stamp.replace("ET Q","ET")})
            assert !TextStamp.matches(keep,false):keep;
        String body="q BT /F 11 Tf 1 0 0 1 70 350 Tm (Notes) Tj ET Q\n";
        String header="q BT /F 12 Tf 1 0 0 1 165 826 Tm (Made with Xodo PDF Reader and Editor) Tj ET Q";
        String button="q BT /F 12 Tf 1 0 0 1 175 18 Tm (CLICK HERE - ALL SUBJECT PDF) Tj ET Q";
        assert MarginAd.strip(body+header,600,840,false).trim().equals(body.trim());
        assert MarginAd.strip(body+button,600,840,true).trim().equals(body.trim());
        assert MarginAd.strip(body+button,600,840,false).equals(body+button);
        for(String keep:new String[]{header.replace("826","425"),header.replace("Made","Notes made"),
                button.replace("18 Tm","400 Tm"),button.replace("PDF","PDF answer key")}){
            assert MarginAd.strip(body+keep,600,840,true).equals(body+keep);
        }
        String call="CLICK HERE — ALL SUBJECT PDF";
        assert MarginAd.edgeLabel(call,.30f,.96f,.69f,.99f,true);
        assert !MarginAd.edgeLabel(call,.30f,.96f,.69f,.99f,false);
        assert !MarginAd.edgeLabel(call,.30f,.46f,.69f,.49f,true);
        assert MarginAd.edgeLabel("ExamShip",.74f,.03f,.98f,.07f,false);
        assert !MarginAd.edgeLabel("ExamShip",.74f,.21f,.98f,.25f,false);
        assert !MarginAd.edgeLabel("Notes for ExamShip",.74f,.03f,.98f,.07f,false);
        String ad=band("Join \\100exam_sheets",818);
        String bottom=band("Follow us @examples",0);
        assert MarginAd.decode("(Join \\100exam_sheets)").equals("Join @exam_sheets");
        assert MarginAd.decode("<4a6f696e204074657374>").equals("Join @test");
        assert MarginAd.strip(body+ad,600,840,true).trim().equals(body.trim());
        assert MarginAd.strip(body+ad+"\n"+bottom,600,840,false).trim().equals(body.trim());
        for(String negative:new String[]{
            band("Notes by @classroom",818),band("Join @exam_sheets",390),
            band("Chapter 4",818),band("Join @exam_sheets",0).replace(" ET Q"," ET /Logo Do Q"),
            ad.substring(0,ad.length()-1), "BI /W 1 /H 1 ID "+ad+" EI"
        }){
            String input=body+negative;
            assert MarginAd.strip(input,600,840,true).equals(input):negative;
        }
        String channel="q BT /F 10 Tf 1 0 0 1 70 21 Tm [(https://t.me/) -10 (examplechannel)] TJ ET Q";
        assert MarginAd.strip(body+channel,600,840,false).trim().equals(body.trim());
        for(String keep:new String[]{channel.replace("21 Tm","420 Tm"),
                channel.replace("examplechannel","examplechannel/123"),
                channel.replace("t.me/","t.me.example.org/"),
                channel.replace("https","Read https")}){
            assert MarginAd.strip(body+keep,600,840,false).equals(body+keep);
        }
        assert PatternStamp.invitationText("BT (CLICK HERE - ALL SUBJECT PDF) Tj ET");
        assert PatternStamp.invitationText("BT (Join now - Notes!) Tj ET");
        assert !PatternStamp.invitationText("BT (Approved) Tj ET");
        assert !PatternStamp.invitationText("BT (CLICK HERE - PDF) Tj (Answer) Tj ET");
        assert !PatternStamp.invitationText("BT (CLICK HERE - PDF) Tj ET /Diagram Do");
        System.out.println("Passed header/footer, escape, mixed content and ordinary text checks");
    }
}
